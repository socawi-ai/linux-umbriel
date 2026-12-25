#!/usr/bin/env bash
# Post-install setup for a machine arch-umbriel-setup.sh has set up: what
# depends on the machine and its network rather than on the desktop, run
# once the desktop is installed and the PC has rebooted. Safe to re-run.
#
#   Moonshine -- game streaming server for Moonlight clients (AUR), with
#                the Vulkan driver it encodes with, started at boot.
#   lsfg-vk   -- frame generation for Lossless Scaling owners (AUR).
#   Firewall  -- ufw: incoming connections only from the home network, and
#                only to what the installed apps need (streaming, LocalSend,
#                Steam Remote Play, discovery, SSH when it runs).
#
# Every setting is an environment variable below. With a terminal and
# whiptail, a checklist picks the steps; --no-menu uses the variables.
set -Eeuo pipefail

ASSUME_YES="${ASSUME_YES:-1}"
INSTALL_MOONSHINE="${INSTALL_MOONSHINE:-1}"
INSTALL_LSFG_VK="${INSTALL_LSFG_VK:-1}"
CONFIGURE_FIREWALL="${CONFIGURE_FIREWALL:-1}"
SETUP_MENU="${SETUP_MENU:-1}"

# paru installs the AUR packages, as in arch-umbriel-setup.sh (which
# normally installed it already).
PARU_PACKAGE="${PARU_PACKAGE:-paru-bin}"
PARU_REVIEW="${PARU_REVIEW:-0}"

# Moonshine, from its author's prebuilt AUR package. Each stream runs in a
# headless session of its own (a game or Steam Big Picture), not on the
# desktop, and Moonshine finds the Steam games itself; its settings are in
# ~/.config/moonshine/config.toml, made on first start. Needs a GPU with
# Vulkan video encoding (AMD RDNA2+, NVIDIA RTX, Intel Arc).
MOONSHINE_PACKAGE="${MOONSHINE_PACKAGE:-moonshine-bin}"
# Enable and start its system service, moonshine@<user>, which runs as the
# user and needs their systemd instance up at boot, hence lingering.
ENABLE_MOONSHINE_AUTOSTART="${ENABLE_MOONSHINE_AUTOSTART:-1}"
# The Vulkan driver, picked from lspci: vulkan-radeon, vulkan-intel or
# nvidia-utils. Or name the packages; "none" installs none.
VULKAN_DRIVER_PACKAGES="${VULKAN_DRIVER_PACKAGES:-auto}"
# Steam runs once per user: with Steam open on the desktop, a stream's
# Steam launch goes to that one and the stream fails. This adds Moonshine's
# recipe (its TIPS.md) to the config: a pre_command on the Steam
# application and the Steam scanner's games that shuts the desktop Steam
# down first. Entries with a profile (their own Steam) or a pre_command of
# their own are left alone.
MOONSHINE_CLOSE_DESKTOP_STEAM="${MOONSHINE_CLOSE_DESKTOP_STEAM:-1}"

LSFG_VK_PACKAGES="${LSFG_VK_PACKAGES:-lsfg-vk lib32-lsfg-vk}"
# vulkan-tools ships vkcube, to check the layer loads.
INSTALL_VULKAN_TOOLS="${INSTALL_VULKAN_TOOLS:-1}"

# The networks allowed in, space-separated. "auto": the IPv4 networks of
# the interface with the default route, plus IPv6 link-local (fe80::/10).
FIREWALL_LAN_SUBNETS="${FIREWALL_LAN_SUBNETS:-auto}"
# Comment on every rule this script adds, to tell them apart in ufw status.
FIREWALL_RULE_TAG="${FIREWALL_RULE_TAG:-umbriel}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
LOG_FILE="${LOG_FILE:-$HOME/arch-umbriel-postinstall-$TIMESTAMP.log}"
# The same backup folder as arch-umbriel-setup.sh's system backups.
SYSTEM_BACKUP_ROOT="${SYSTEM_BACKUP_ROOT:-/var/backups/arch-umbriel-setup/$TIMESTAMP}"

# The whiptail theme of arch-umbriel-setup.sh.
NEWT_COLORS="${NEWT_COLORS:-root=,black
window=black,white
border=black,white
title=black,white
label=black,white
listbox=black,white
actlistbox=white,red
checkbox=black,white
actcheckbox=white,red
button=black,green
actbutton=white,red
entry=black,white
textbox=black,white
acttextbox=white,red
helpline=white,black
roottext=white,black}"
export NEWT_COLORS

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  COLOR_RESET=$'\033[0m'
  COLOR_BLUE=$'\033[1;34m'
  COLOR_GREEN=$'\033[1;32m'
  COLOR_YELLOW=$'\033[1;33m'
  COLOR_RED=$'\033[1;31m'
else
  COLOR_RESET="" COLOR_BLUE="" COLOR_GREEN="" COLOR_YELLOW="" COLOR_RED=""
fi

declare -a CHANGES=()
declare -a WARNINGS=()
declare -a SYSTEM_BACKUPS=()
declare -a FIREWALL_ALLOWED=()
MOONSHINE_INSTALLED=0
MOONSHINE_STARTED=0
LSFG_VK_INSTALLED=0
FIREWALL_ENABLED=0
SUNSHINE_PACKAGES_LEFT=""

trap 'die "Failed on or near line $LINENO. Review $LOG_FILE, fix the reported problem, then re-run the script."' ERR

section() {
  printf '\n%s  ━━ %s ━━%s\n' "$COLOR_BLUE" "$*" "$COLOR_RESET"
}

log() {
  printf '  %s✓%s  %s\n' "$COLOR_GREEN" "$COLOR_RESET" "$*"
}

warn() {
  WARNINGS+=("$*")
  printf '  %s⚠%s  %s\n' "$COLOR_YELLOW" "$COLOR_RESET" "$*" >&2
}

die() {
  printf '\n  %s✗  ERROR:%s %s\n\n' "$COLOR_RED" "$COLOR_RESET" "$*" >&2
  exit 1
}

record_change() {
  CHANGES+=("$*")
}

have_command() {
  command -v "$1" >/dev/null 2>&1
}

run_sudo() {
  sudo "$@"
}

usage() {
  cat <<EOF
Usage: $(basename "$0") [--no-menu]

Sets up Moonshine game streaming, lsfg-vk frame generation and a ufw
firewall that only lets the home network in. Run it after
arch-umbriel-setup.sh and a reboot. Settings are environment variables
(see the top of the script), e.g.:

  CONFIGURE_FIREWALL=0 $(basename "$0") --no-menu
  FIREWALL_LAN_SUBNETS="192.168.1.0/24" $(basename "$0")

Log: ~/arch-umbriel-postinstall-<time>.log
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --no-menu) SETUP_MENU=0 ;;
      -h|--help) usage; exit 0 ;;
      *) die "Unknown argument: $1 (see --help)." ;;
    esac
    shift
  done
}

require_arch() {
  [[ "$EUID" -ne 0 ]] || die "Run this script as your normal user, not as root (makepkg and paru refuse to run as root)."
  [[ -f /etc/arch-release ]] && have_command pacman || die "This script is intended for Arch Linux."
}

have_terminal() {
  { : </dev/tty >/dev/tty; } 2>/dev/null
}

# The checklist sets INSTALL_MOONSHINE, INSTALL_LSFG_VK and
# CONFIGURE_FIREWALL. Cancelling exits before anything changes.
onoff() {
  if [[ "$1" == "1" ]]; then printf ON; else printf OFF; fi
}

choose_steps() {
  [[ "$SETUP_MENU" == "1" ]] && have_terminal && have_command whiptail || return 0
  local answer status=0 tmp
  tmp="$(mktemp)"
  whiptail --title "Arch Umbriel post-install" --separate-output --checklist \
    "Space toggles, Enter starts. Run again any time to change things." 13 66 3 \
    moonshine "Moonshine game streaming (AUR)" "$(onoff "$INSTALL_MOONSHINE")" \
    lsfg "lsfg-vk frame generation (AUR)" "$(onoff "$INSTALL_LSFG_VK")" \
    firewall "Firewall: only the home network gets in (ufw)" "$(onoff "$CONFIGURE_FIREWALL")" \
    2>"$tmp" >/dev/tty </dev/tty || status=$?
  answer="$(cat "$tmp")"
  rm -f "$tmp"
  ((status == 0)) || die "Cancelled; nothing was changed."
  INSTALL_MOONSHINE=0 INSTALL_LSFG_VK=0 CONFIGURE_FIREWALL=0
  grep -qx moonshine <<<"$answer" && INSTALL_MOONSHINE=1
  grep -qx lsfg <<<"$answer" && INSTALL_LSFG_VK=1
  grep -qx firewall <<<"$answer" && CONFIGURE_FIREWALL=1
  return 0
}

backup_system_path() {
  local path="$1" seen
  run_sudo test -e "$path" || return 0
  for seen in "${SYSTEM_BACKUPS[@]}"; do
    [[ "$seen" == "$path" ]] && return 0
  done
  run_sudo install -d -m 0755 "$(dirname "$SYSTEM_BACKUP_ROOT$path")"
  run_sudo cp -a "$path" "$SYSTEM_BACKUP_ROOT$path"
  SYSTEM_BACKUPS+=("$path")
  log "Backed up $path -> $SYSTEM_BACKUP_ROOT$path"
}

pacman_install() {
  local args=(-S --needed)
  [[ "$ASSUME_YES" == "1" ]] && args+=(--noconfirm)
  run_sudo pacman "${args[@]}" "$@"
}

multilib_enabled() {
  grep -q '^\[multilib\]' /etc/pacman.conf
}

# lsfg-vk's 32-bit layer comes from multilib (on already, with Steam).
enable_multilib() {
  multilib_enabled && return 0
  backup_system_path /etc/pacman.conf
  if grep -q '^#\[multilib\]' /etc/pacman.conf; then
    run_sudo sed -i '/^#\[multilib\]$/{s/^#//;n;s/^#[[:space:]]*Include/Include/}' /etc/pacman.conf
  else
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | run_sudo tee -a /etc/pacman.conf >/dev/null
  fi
  multilib_enabled || die "Could not enable the multilib repository in /etc/pacman.conf."
  record_change "Enabled the multilib repository in /etc/pacman.conf."
}

# Arch only supports installing packages on an up-to-date system.
upgrade_system() {
  log "Updating the system (pacman -Syu)."
  local args=(-Syu)
  [[ "$ASSUME_YES" == "1" ]] && args+=(--noconfirm)
  run_sudo pacman "${args[@]}"
}

ensure_paru() {
  have_command paru && return 0
  log "Installing paru ($PARU_PACKAGE) from the AUR."
  pacman_install base-devel git
  local build_dir
  build_dir="$(mktemp -d)"
  local makepkg_args=(-si --needed)
  [[ "$ASSUME_YES" == "1" ]] && makepkg_args+=(--noconfirm)
  if ! git clone --depth 1 "https://aur.archlinux.org/$PARU_PACKAGE.git" "$build_dir/$PARU_PACKAGE" ||
    ! (cd "$build_dir/$PARU_PACKAGE" && makepkg "${makepkg_args[@]}"); then
    rm -rf -- "$build_dir"
    die "Could not build and install $PARU_PACKAGE from the AUR."
  fi
  rm -rf -- "$build_dir"
  have_command paru || die "$PARU_PACKAGE was installed, but 'paru' is not in PATH."
  record_change "Installed paru ($PARU_PACKAGE) from the AUR."
}

aur_install() {
  ensure_paru
  local args=(-S --needed --removemake)
  if [[ "$ASSUME_YES" == "1" ]]; then
    args+=(--noconfirm)
    [[ "$PARU_REVIEW" == "1" ]] || args+=(--skipreview)
  fi
  paru "${args[@]}" "$@"
}

# The 64-bit Vulkan driver for the GPU (Steam's step in
# arch-umbriel-setup.sh installs it too, with its 32-bit half).
vulkan_driver_packages() {
  case "$VULKAN_DRIVER_PACKAGES" in
    none) return 0 ;;
    auto) ;;
    *)
      # shellcheck disable=SC2086 # A space-separated list, split on purpose.
      printf '%s\n' $VULKAN_DRIVER_PACKAGES
      return 0
      ;;
  esac
  local gpus
  gpus="$(lspci 2>/dev/null | grep -E 'VGA compatible|3D controller|Display controller' || true)"
  # Case-sensitive on purpose: "ATI" would also match "CorporATIon".
  grep -qE 'Advanced Micro Devices|\[AMD/ATI\]|\[AMD\]' <<<"$gpus" && printf '%s\n' vulkan-radeon
  grep -q 'Intel Corporation' <<<"$gpus" && printf '%s\n' vulkan-intel
  grep -q 'NVIDIA' <<<"$gpus" && printf '%s\n' nvidia-utils
  return 0
}

add_user_to_group() {
  local group="$1"
  getent group "$group" >/dev/null || { warn "There's no $group group; $USER was not added to it."; return 1; }
  id -nG "$USER" | tr ' ' '\n' | grep -qx -- "$group" && return 0
  run_sudo usermod -aG "$group" "$USER" || { warn "Could not add $USER to the $group group."; return 1; }
  record_change "Added $USER to the $group group (applies at the next login)."
}

# Sunshine (which older versions of arch-umbriel-setup.sh installed) listens
# on Moonshine's ports, so its user service is stopped and disabled. Its
# package is left for the user to remove; the summary says how.
disable_old_sunshine() {
  local unit runtime_dir
  runtime_dir="/run/user/$(id -u)"
  for unit in app-dev.lizardbyte.app.Sunshine.service sunshine.service; do
    env XDG_RUNTIME_DIR="$runtime_dir" systemctl --user is-enabled --quiet "$unit" 2>/dev/null || continue
    if env XDG_RUNTIME_DIR="$runtime_dir" systemctl --user disable --now "$unit"; then
      record_change "Disabled Sunshine's user service ($unit): Moonshine uses the same ports."
    else
      warn "Could not disable Sunshine's user service ($unit); it would take Moonshine's ports."
    fi
  done
  SUNSHINE_PACKAGES_LEFT="$(pacman -Qq sunshine sunshine-bin sunshine-git 2>/dev/null | tr '\n' ' ' || true)"
  SUNSHINE_PACKAGES_LEFT="${SUNSHINE_PACKAGES_LEFT% }"
}

# The pre_command Moonshine's TIPS.md gives: if Steam runs, shut it down and
# wait up to 30 s for it to exit. One line, so it's added after a header.
MOONSHINE_STEAM_PRE_COMMAND='pre_command = [["/usr/bin/bash", "-c", "if pgrep -x steam >/dev/null; then /usr/bin/steam -shutdown &>/dev/null; for i in $(seq 1 30); do ! pgrep -x steam >/dev/null && break; sleep 1; done; fi"]]'

# Prints the config with the pre_command added to every Steam entry that
# needs it: an [[application]] that runs Steam (steam_integration = true or
# a steam:// command) and a [[application_scanner]] of type "steam", unless
# it has a profile or a pre_command already. Tables are read whole, up to
# the next header, before they're printed.
add_steam_pre_command() {
  awk -v line="$MOONSHINE_STEAM_PRE_COMMAND" '
    function flush() {
      if (header != "" && body !~ /(^|\n)[ \t]*(profile|pre_command)[ \t]*=/ &&
          ((header ~ /^[ \t]*\[\[[ \t]*application[ \t]*\]\]/ &&
            body ~ /(steam_integration[ \t]*=[ \t]*true|steam:\/\/)/) ||
           (header ~ /^[ \t]*\[\[[ \t]*application_scanner[ \t]*\]\]/ &&
            body ~ /(^|\n)[ \t]*type[ \t]*=[ \t]*"steam"/))) {
        print header
        print "# Shuts a desktop Steam down first (added by arch-umbriel-postinstall.sh)."
        print line
        printf "%s", body
      } else {
        if (header != "") print header
        printf "%s", body
      }
      header = ""; body = ""
    }
    /^[ \t]*\[\[?[ \t]*[A-Za-z0-9_."-]+[ \t]*\]\]?[ \t]*(#.*)?$/ { flush(); header = $0; next }
    { body = body $0 "\n" }
    END { flush() }
  ' "$1"
}

# Adds that pre_command to Moonshine's config, which Moonshine writes on its
# first start, and restarts Moonshine to load it.
configure_moonshine_steam() {
  local config="$HOME/.config/moonshine/config.toml" new
  [[ "$MOONSHINE_CLOSE_DESKTOP_STEAM" == "1" ]] || return 0
  if [[ ! -f "$config" ]]; then
    warn "Moonshine has no config yet (it makes one on its first start); re-run this script once it has started, so a desktop Steam gets closed before streaming Steam."
    return 0
  fi
  new="$(add_steam_pre_command "$config")" || { warn "Could not read $config."; return 1; }
  [[ "$new" == "$(<"$config")" ]] && return 0
  cp -p -- "$config" "$config.bak-$TIMESTAMP" || { warn "Could not back up $config; it was not changed."; return 1; }
  printf '%s\n' "$new" >"$config" || { warn "Could not write $config (the backup is $config.bak-$TIMESTAMP)."; return 1; }
  record_change "Moonshine closes a desktop Steam before a stream starts Steam ($config; backup: $config.bak-$TIMESTAMP)."
  if ((MOONSHINE_STARTED)); then
    run_sudo systemctl restart "moonshine@$USER.service" || warn "Could not restart moonshine@$USER.service; the change applies at its next start."
  fi
}

install_moonshine() {
  local -a drivers=()
  mapfile -t drivers < <(vulkan_driver_packages)
  if ((${#drivers[@]})); then
    log "Installing the Vulkan driver Moonshine encodes with: ${drivers[*]}."
    pacman_install "${drivers[@]}" || { warn "Could not install ${drivers[*]}."; return 1; }
  elif [[ "$VULKAN_DRIVER_PACKAGES" == "auto" ]]; then
    warn "Could not tell which GPU this is (no lspci output); make sure its Vulkan driver is installed, or set VULKAN_DRIVER_PACKAGES."
  fi

  log "Installing Moonshine ($MOONSHINE_PACKAGE) from the AUR."
  aur_install "$MOONSHINE_PACKAGE" || { warn "Could not install $MOONSHINE_PACKAGE from the AUR."; return 1; }
  record_change "Installed Moonshine ($MOONSHINE_PACKAGE)."
  MOONSHINE_INSTALLED=1
  disable_old_sunshine

  # moonshine (the package's group): keeping the PC awake while streaming
  # and the sandbox's input devices; input: virtual gamepads.
  add_user_to_group moonshine || true
  add_user_to_group input || true

  if [[ "$ENABLE_MOONSHINE_AUTOSTART" != "1" ]]; then
    log "Moonshine autostart is disabled."
    configure_moonshine_steam || true
    return 0
  fi
  run_sudo loginctl enable-linger "$USER" || { warn "Could not enable lingering for $USER; Moonshine was not set to start at boot."; return 1; }
  run_sudo systemctl enable "moonshine@$USER.service" || { warn "Could not enable moonshine@$USER.service."; return 1; }
  record_change "Enabled moonshine@$USER.service and lingering for $USER, so Moonshine starts at boot."

  # The package's kernel modules (uinput, uhid, cuse) otherwise load at the
  # next boot, and its udev rules apply to devices added from now on.
  run_sudo systemctl restart systemd-modules-load.service || true
  run_sudo udevadm control --reload || true
  run_sudo udevadm trigger || true
  if run_sudo systemctl restart "moonshine@$USER.service" && sleep 3 &&
    systemctl is-active --quiet "moonshine@$USER.service"; then
    MOONSHINE_STARTED=1
    log "Moonshine is running."
  else
    warn "Moonshine did not start now; it starts at the next boot (check: journalctl -u moonshine@$USER)."
  fi
  configure_moonshine_steam || true
}

install_lsfg_vk() {
  local packages=()
  read -r -a packages <<<"$LSFG_VK_PACKAGES"
  # lsfg-vk always builds its 32-bit layer too, but the PKGBUILD lists the
  # 32-bit libraries only as lib32-lsfg-vk's runtime dependencies, so the
  # build fails without them (Steam usually brings them in first).
  pacman_install --asdeps lib32-gcc-libs lib32-vulkan-icd-loader || { warn "Could not install the 32-bit libraries lsfg-vk builds against (is multilib enabled?)."; return 1; }
  log "Installing lsfg-vk (${packages[*]}) from the AUR."
  aur_install "${packages[@]}" || { warn "Could not install ${packages[*]} from the AUR."; return 1; }
  if [[ "$INSTALL_VULKAN_TOOLS" == "1" ]]; then
    pacman_install vulkan-tools || warn "Could not install vulkan-tools."
  fi
  LSFG_VK_INSTALLED=1
  record_change "Installed lsfg-vk (${packages[*]}) from the AUR."
}

# The home network: the IPv4 networks on the interface with the default
# route (the kernel's own routes for its addresses), plus IPv6 link-local.
lan_subnets() {
  if [[ "$FIREWALL_LAN_SUBNETS" != "auto" ]]; then
    tr ' ' '\n' <<<"$FIREWALL_LAN_SUBNETS" | grep -v '^$'
    return 0
  fi
  local iface
  iface="$(ip -4 route show default 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit }}')"
  [[ -n "$iface" ]] || return 0
  ip -4 route show dev "$iface" proto kernel scope link 2>/dev/null | awk '$1 ~ /\// {print $1}'
  printf '%s\n' fe80::/10
}

# "port/proto|what": what the home network may reach, by installed app.
firewall_rules() {
  # Discovery replies on the desktop: Avahi (mDNS), Luciole's WS-Discovery
  # client finding Windows/Samba hosts.
  printf '%s\n' "5353/udp|mDNS (Avahi)" "3702/udp|WS-Discovery (Luciole's network view)"
  if have_command moonshine; then
    printf '%s\n' "47984/tcp|Moonshine pairing" "47989/tcp|Moonshine pairing and app list" \
      "48010/tcp|Moonshine stream start" "47998:48001/udp|Moonshine video, input, audio, mic" \
      "47990/tcp|Moonshine control panel and browser stream" "47990/udp|Moonshine browser stream"
  fi
  if have_command localsend || have_command localsend_app; then
    printf '%s\n' "53317/tcp|LocalSend transfers" "53317/udp|LocalSend discovery"
  fi
  if have_command steam; then
    printf '%s\n' "27031:27036/udp|Steam Remote Play and discovery" "27036:27037/tcp|Steam Remote Play and LAN transfers"
  fi
  # So turning the firewall on doesn't lock out SSH from the home network.
  if systemctl is-enabled --quiet sshd.service 2>/dev/null || systemctl is-active --quiet sshd.service 2>/dev/null; then
    local port
    port="$(run_sudo sshd -T 2>/dev/null | awk '$1 == "port" {print $2; exit}' || true)"
    printf '%s\n' "${port:-22}/tcp|SSH"
  fi
}

configure_firewall() {
  local -a subnets=() rules=()
  mapfile -t subnets < <(lan_subnets)
  ((${#subnets[@]})) || { warn "Could not find the home network (no default route); set FIREWALL_LAN_SUBNETS, e.g. \"192.168.1.0/24\". The firewall was not set up."; return 1; }
  mapfile -t rules < <(firewall_rules)

  printf '\n  Incoming connections allowed only from: %s\n' "${subnets[*]}"
  local rule
  for rule in "${rules[@]}"; do
    printf '    %-16s %s\n' "${rule%%|*}" "${rule#*|}"
  done
  printf '  Everything else coming in is blocked; outgoing traffic is not limited.\n\n'
  if [[ "$ASSUME_YES" != "1" ]]; then
    local answer
    printf 'Turn the firewall on with these rules? [Y/n] ' >/dev/tty
    IFS= read -r answer </dev/tty || true
    [[ "$answer" =~ ^([yY]|[yY][eE][sS]|)$ ]] || { log "Firewall left as it is."; return 0; }
  fi

  pacman_install ufw || { warn "Could not install ufw."; return 1; }
  run_sudo ufw default deny incoming >/dev/null || { warn "Could not set ufw's default policies."; return 1; }
  run_sudo ufw default allow outgoing >/dev/null || { warn "Could not set ufw's default policies."; return 1; }

  local subnet port proto failed=0
  for rule in "${rules[@]}"; do
    port="${rule%%|*}"
    proto="${port#*/}"
    port="${port%/*}"
    for subnet in "${subnets[@]}"; do
      # ufw skips a rule it already has, so re-runs converge.
      if run_sudo ufw allow from "$subnet" to any port "$port" proto "$proto" comment "$FIREWALL_RULE_TAG: ${rule#*|}" >/dev/null; then
        FIREWALL_ALLOWED+=("$port/$proto from $subnet (${rule#*|})")
      else
        warn "Could not add the ufw rule for $port/$proto from $subnet."
        failed=1
      fi
    done
  done
  ((failed == 0)) || { warn "Not all firewall rules were added, so the firewall was not turned on."; return 1; }

  run_sudo systemctl enable ufw.service || { warn "Could not enable ufw.service."; return 1; }
  run_sudo ufw --force enable >/dev/null || { warn "Could not turn ufw on."; return 1; }
  FIREWALL_ENABLED=1
  record_change "Turned on the ufw firewall: incoming only from ${subnets[*]}, to ${#rules[@]} service port(s)."
}

print_summary() {
  section "Summary"
  local item
  if ((${#CHANGES[@]})); then
    printf '\n  Changes:\n'
    for item in "${CHANGES[@]}"; do printf '  - %s\n' "$item"; done
  else
    printf '\n  Nothing needed changing.\n'
  fi
  if ((${#WARNINGS[@]})); then
    printf '\n  %sWarnings:%s\n' "$COLOR_YELLOW" "$COLOR_RESET"
    for item in "${WARNINGS[@]}"; do printf '  - %s\n' "$item"; done
  fi

  ((MOONSHINE_INSTALLED || LSFG_VK_INSTALLED || FIREWALL_ENABLED)) || { printf '\n  Log: %s\n\n' "$LOG_FILE"; return 0; }
  printf '\n  %sNext steps:%s\n' "$COLOR_GREEN" "$COLOR_RESET"

  if ((MOONSHINE_INSTALLED)); then
    printf '\n  Moonshine:\n'
    if ((MOONSHINE_STARTED)); then
      printf '  - Running, and starts at boot. Log out and in once for the new groups.\n'
    elif [[ "$ENABLE_MOONSHINE_AUTOSTART" == "1" ]]; then
      printf '  - Reboot: it starts at boot. Logs: journalctl -u moonshine@%s\n' "$USER"
    else
      printf '  - Start it with: sudo loginctl enable-linger %s; sudo systemctl enable --now moonshine@%s\n' "$USER" "$USER"
    fi
    printf '  - In Moonlight (6.0 or newer), add this PC and type the PIN it shows on\n'
    printf '    the Clients page at http://localhost:47990. Steam games are listed by\n'
    printf '    themselves; other apps are added there too.\n'
    printf '  - The control panel has no password: keep it to your home network.\n'
    if [[ "$MOONSHINE_CLOSE_DESKTOP_STEAM" == "1" ]]; then
      printf '  - Streaming Steam (or a Steam game) closes Steam on the desktop first:\n'
      printf '    Steam runs once per user. Save your game before you connect.\n'
    fi
    if [[ -n "$SUNSHINE_PACKAGES_LEFT" ]]; then
      printf '  - Sunshine is still installed, with its service off. Remove it with:\n'
      printf '      paru -Rns %s\n' "$SUNSHINE_PACKAGES_LEFT"
    fi
  fi

  if ((LSFG_VK_INSTALLED)); then
    printf '\n  lsfg-vk:\n'
    printf '  1. Buy and install Lossless Scaling on Steam, and switch it to the\n'
    printf '     "lsfg-vk" beta branch (right-click > Properties > Betas). If your\n'
    printf '     Steam library is in an unusual place, set "dll" under [global] in\n'
    printf '     ~/.config/lsfg-vk/conf.toml.\n'
    printf '  2. Run lsfg-vk-ui to create a profile, or launch a game with\n'
    printf '     LSFGVK_PROFILE=<name>.\n'
    printf '  3. Check the layer loads with vkcube (DISABLE_LSFGVK=1 vkcube to\n'
    printf '     compare). Pacing mode needs Vsync on. Docs: https://lsfg-vk.dev/docs/getting-started/\n'
  fi

  if ((FIREWALL_ENABLED)); then
    printf '\n  Firewall (ufw):\n'
    printf '  - See the rules with: sudo ufw status numbered\n'
    printf '  - Allow something else from the home network, e.g.:\n'
    printf '      sudo ufw allow from <network> to any port <port> proto tcp\n'
    printf '  - Turn it off with: sudo ufw disable\n'
    printf '  - Apps installed later get rules when this script runs again.\n'
  fi
  printf '\n  Log: %s\n\n' "$LOG_FILE"
}

main() {
  parse_args "$@"
  exec > >(tee -a "$LOG_FILE") 2>&1
  require_arch
  choose_steps
  ((INSTALL_MOONSHINE || INSTALL_LSFG_VK || CONFIGURE_FIREWALL)) || die "Nothing to do: every step is turned off."
  run_sudo -v
  # Keeps sudo's timestamp fresh for long AUR builds; stops with the script.
  (
    while kill -0 "$$" 2>/dev/null; do
      sudo -n -v 2>/dev/null || exit 0
      sleep 60
    done
  ) </dev/null >/dev/null 2>&1 &

  section "System update"
  [[ "$INSTALL_LSFG_VK" != "1" ]] || enable_multilib
  upgrade_system

  # Each step warns and returns 1 instead of stopping the others.
  if [[ "$INSTALL_MOONSHINE" == "1" ]]; then
    section "Moonshine"
    install_moonshine || warn "Moonshine was not set up (see above); re-run the script once it's fixed."
  fi
  if [[ "$INSTALL_LSFG_VK" == "1" ]]; then
    section "lsfg-vk"
    install_lsfg_vk || warn "lsfg-vk was not installed (see above); re-run the script once it's fixed."
  fi
  # Last, so the rules cover what the steps above installed.
  if [[ "$CONFIGURE_FIREWALL" == "1" ]]; then
    section "Firewall"
    configure_firewall || warn "The firewall was not set up (see above); re-run the script once it's fixed."
  fi

  print_summary
}

main "$@"
