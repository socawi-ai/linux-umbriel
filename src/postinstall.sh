# shellcheck shell=bash
# Post-install setup for a machine arch-umbriel-setup.sh has set up: what
# depends on the machine and its network rather than on the desktop, run
# once the desktop is installed and the PC has rebooted. Safe to re-run.
#
#   Moonshine -- game streaming server for Moonlight clients (AUR), with
#                the Vulkan driver it encodes with, started at boot.
#   lsfg-vk   -- frame generation for Lossless Scaling owners (AUR).
#   Firewall  -- ufw: add rules for confirmed networks
#                for selected services (streaming, LocalSend,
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

# Allow browser traffic through UFW only. Never expand Moonshine's UI allowlist.
ALLOW_MOONSHINE_BROWSER="${ALLOW_MOONSHINE_BROWSER:-0}"
# Space-separated trusted networks. Auto-detection requires local confirmation.
FIREWALL_LAN_SUBNETS="${FIREWALL_LAN_SUBNETS:-auto}"
# Comment on every rule this script adds, to tell them apart in ufw status.
FIREWALL_RULE_TAG="${FIREWALL_RULE_TAG:-umbriel}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
LOG_FILE="${LOG_FILE:-$HOME/arch-umbriel-postinstall-$TIMESTAMP.log}"
# The same backup folder as arch-umbriel-setup.sh's system backups.
SYSTEM_BACKUP_ROOT="${SYSTEM_BACKUP_ROOT:-/var/backups/arch-umbriel-setup/$TIMESTAMP}"

declare -a CHANGES=()
declare -a WARNINGS=()
MOONSHINE_INSTALLED=0
MOONSHINE_STARTED=0
LSFG_VK_INSTALLED=0
FIREWALL_ENABLED=0
SUNSHINE_PACKAGES_LEFT=""

trap 'die "Failed on or near line $LINENO. Review $LOG_FILE, fix the reported problem, then re-run the script."' ERR

section() {
  printf '\n%s  ━━ %s ━━%s\n' "$COLOR_BLUE" "$*" "$COLOR_RESET"
}

# Shared logging also drives the setup progress bar. This installer is text only.
progress_update() { :; }
stop_progress() { :; }

usage() {
  cat <<EOF
Usage: $(basename "$0") [--no-menu]

Sets up Moonshine game streaming, lsfg-vk frame generation and a ufw
firewall with rules for confirmed networks. Run it after
arch-umbriel-setup.sh and a reboot. Settings are environment variables
(see the top of the script), e.g.:

  FIREWALL_LAN_SUBNETS="192.168.1.0/24" $(basename "$0") --no-menu
  CONFIGURE_FIREWALL=0 ENABLE_MOONSHINE_AUTOSTART=0 $(basename "$0")

Without a menu, set trusted networks explicitly. Moonshine startup requires
verified UFW. ALLOW_MOONSHINE_BROWSER=1 also allows port 47990 through UFW.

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

# The checklist selects packages, firewall setup and browser access.
onoff() {
  if [[ "$1" == "1" ]]; then printf ON; else printf OFF; fi
}

choose_steps() {
  [[ "$SETUP_MENU" == "1" ]] && have_terminal && have_command whiptail || return 0
  local answer status=0 tmp
  tmp="$(mktemp)"
  whiptail --title "Arch Umbriel post-install" --separate-output --checklist \
    "Space toggles, Enter starts. Run again any time to change things." 14 72 4 \
    moonshine "Moonshine game streaming (AUR)" "$(onoff "$INSTALL_MOONSHINE")" \
    browser "Allow Moonshine browser and panel port through UFW" "$(onoff "$ALLOW_MOONSHINE_BROWSER")" \
    lsfg "lsfg-vk frame generation (AUR)" "$(onoff "$INSTALL_LSFG_VK")" \
    firewall "Firewall: review trusted networks (UFW)" "$(onoff "$CONFIGURE_FIREWALL")" \
    2>"$tmp" >/dev/tty </dev/tty || status=$?
  answer="$(cat "$tmp")"
  rm -f "$tmp"
  ((status == 0)) || die "Cancelled; nothing was changed."
  INSTALL_MOONSHINE=0 ALLOW_MOONSHINE_BROWSER=0 INSTALL_LSFG_VK=0 CONFIGURE_FIREWALL=0
  grep -qx moonshine <<<"$answer" && INSTALL_MOONSHINE=1
  grep -qx browser <<<"$answer" && ALLOW_MOONSHINE_BROWSER=1
  grep -qx lsfg <<<"$answer" && INSTALL_LSFG_VK=1
  grep -qx firewall <<<"$answer" && CONFIGURE_FIREWALL=1
  return 0
}

remove_paru_build() {
  rm -rf -- "${1:?}"
}

aur_install() {
  install_with_paru "$@"
}

# Moonshine only needs native drivers.
vulkan_driver_packages() {
  case "$VULKAN_DRIVER_PACKAGES" in
    none) return 0 ;;
    auto) detect_vulkan_drivers ;;
    *)
      # shellcheck disable=SC2086 # A space-separated list, split on purpose.
      printf '%s\n' $VULKAN_DRIVER_PACKAGES
      ;;
  esac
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
    if ! run_sudo systemctl restart "moonshine@$USER.service" || ! systemctl is-active --quiet "moonshine@$USER.service"; then
      MOONSHINE_STARTED=0
      warn "Could not verify Moonshine after applying Steam settings."
      return 1
    fi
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

  # moonshine (the package's group): keeping the PC awake while streaming
  # and the sandbox's input devices; input: virtual gamepads.
  add_user_to_group moonshine || true
  add_user_to_group input || true
}

start_moonshine() {
  if [[ "$ENABLE_MOONSHINE_AUTOSTART" != "1" ]]; then
    log "Moonshine autostart is disabled."
    configure_moonshine_steam || true
    return 0
  fi
  ((FIREWALL_ENABLED)) || { warn "Skipping Moonshine startup without verified UFW."; return 1; }
  disable_old_sunshine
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
    warn "Moonshine failed to start. Check journalctl -u moonshine@$USER."
    return 1
  fi
  configure_moonshine_steam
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

# Only the connected IPv4 routes are candidates. A default route is not trust.
lan_subnets() {
  local iface
  if [[ "$FIREWALL_LAN_SUBNETS" != auto ]]; then
    printf '%s\n' "$FIREWALL_LAN_SUBNETS"
    return
  fi
  iface="$(ip -4 route show default | awk '{for (i=1; i<NF; i++) if ($i=="dev") {print $(i+1); exit}}')" || return 1
  [[ -n "$iface" ]] || return 1
  printf '  Detected interface: %s\n' "$iface" >&2
  ip -4 route show dev "$iface" proto kernel scope link | awk '$1 ~ /\// {print $1}'
}

# Python comes with Arch's ufw package. Normalize host prefixes as UFW does.
trusted_networks() {
  local candidates
  candidates="$(lan_subnets)" || return 1
  python3 -I - "$candidates" <<'PY'
import ipaddress, sys
for value in dict.fromkeys(sys.argv[1].split()):
    try:
        net = ipaddress.ip_network(value)
    except ValueError:
        sys.exit(f"Invalid network {value}")
    if not net.prefixlen or net.is_multicast or net.is_link_local or "%" in value:
        sys.exit(f"Refusing unrestricted, multicast or link-local network {value}")
    print(net.network_address if net.num_addresses == 1 else net)
PY
}

# "port/proto|what": services selected for this run.
firewall_rules() {
  printf '%s\n' "5353/udp|mDNS (Avahi)" "3702/udp|WS-Discovery (Luciole)"
  if [[ "$INSTALL_MOONSHINE" == 1 ]] && have_command moonshine; then
    printf '%s\n' "47984/tcp|Moonshine pairing" "47989/tcp|Moonshine pairing and app list" \
      "48010/tcp|Moonshine stream start" "47998:48001/udp|Moonshine video, input, audio, mic"
    if [[ "$ALLOW_MOONSHINE_BROWSER" == 1 ]]; then
      printf '%s\n' "47990/tcp|Moonshine control panel and browser stream" "47990/udp|Moonshine browser stream"
    fi
  fi
  if have_command localsend || have_command localsend_app; then
    printf '%s\n' "53317/tcp|LocalSend transfers" "53317/udp|LocalSend discovery"
  fi
  if have_command steam; then
    printf '%s\n' "27031:27036/udp|Steam Remote Play and discovery" "27036:27037/tcp|Steam Remote Play and LAN transfers"
  fi
  if systemctl is-enabled --quiet sshd.service 2>/dev/null || systemctl is-active --quiet sshd.service 2>/dev/null; then
    local ports port
    ports="$(run_sudo sshd -T | awk '$1 == "port" {print $2}')" || return 1
    [[ -n "$ports" ]] || return 1
    for port in $ports; do printf '%s/tcp|SSH\n' "$port"; done
  fi
}

firewall_preflight() {
  if [[ -n "${SSH_CONNECTION:-}${SSH_CLIENT:-}${SSH_TTY:-}" ]]; then
    warn "Run firewall setup at the local console. Changing UFW over SSH could disconnect you."
    return 1
  fi
  if [[ "$SETUP_MENU" != 1 ]] || ! have_terminal; then
    if [[ "$FIREWALL_LAN_SUBNETS" == auto || "$ASSUME_YES" != 1 ]]; then
      warn "Unattended firewall setup requires explicit FIREWALL_LAN_SUBNETS and ASSUME_YES=1."
      return 1
    fi
  fi
  [[ "$FIREWALL_RULE_TAG" =~ ^[a-zA-Z0-9._-]+$ ]] || { warn "Invalid UFW rule tag."; return 1; }
}

ufw_command() {
  run_sudo env LC_ALL=C ufw "$@"
}

# Match only our exact comment namespace and the simple allow rules we create.
# Never evaluate UFW output as shell code or delete by changing rule numbers.
managed_rules() {
  local line key
  local pattern='^allow from [0-9a-fA-F.:/]+ to any port [0-9]+(:[0-9]+)? proto (tcp|udp)$'
  while IFS= read -r line; do
    [[ "$line" == "ufw allow "*" comment '$FIREWALL_RULE_TAG: "* ]] || continue
    key="${line#ufw }"
    key="${key%% comment *}"
    [[ "$key" =~ $pattern ]] || { warn "Unrecognized managed rule: $line" >&2; return 1; }
    printf '%s\n' "$key"
  done
}

confirm_firewall() {
  local answer
  if [[ "$SETUP_MENU" == 1 ]] && have_terminal; then
    printf 'Trust these networks and apply the changes above? [y/N] ' >/dev/tty
    IFS= read -r answer </dev/tty || return 1
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]]
  else
    [[ "$FIREWALL_LAN_SUBNETS" != auto && "$ASSUME_YES" == 1 ]]
  fi
}

configure_firewall() {
  local networks rules current managed existing subnet rule port key status after
  local -A wanted=()
  local -a add=() remove=() args=()
  pacman_install ufw || { warn "Could not install ufw."; return 1; }
  networks="$(trusted_networks)" && [[ -n "$networks" ]] ||
    { warn "No valid network. Set FIREWALL_LAN_SUBNETS explicitly."; return 1; }
  if ((MOONSHINE_INSTALLED)) && ! have_command moonshine; then
    warn "Moonshine executable missing. Cannot establish streaming rules."
    return 1
  fi
  rules="$(firewall_rules)" || { warn "Could not determine SSH ports."; return 1; }
  current="$(ufw_command show added)" || return 1
  existing="$(sed 's/ comment .*//' <<<"$current")" || return 1
  managed="$(managed_rules <<<"$current")" || return 1

  printf '\n  Trusted sources: %s\n' "${networks//$'\n'/ }"
  printf '  Check existing rules separately with sudo ufw status verbose.\n'
  printf '  UFW defaults: deny incoming, allow outgoing. Other rules remain in place.\n'
  while IFS= read -r rule; do
    port="${rule%%|*}"
    printf '    %-16s %s\n' "$port" "${rule#*|}"
    while IFS= read -r subnet; do
      key="allow from $subnet to any port ${port%/*} proto ${port#*/}"
      [[ ! -v "wanted[$key]" ]] || continue
      wanted["$key"]="${rule#*|}"
      # Adding an identical rule with a comment would overwrite a user's comment.
      if ! grep -Fxq "ufw $key" <<<"$existing"; then
        add+=("$key")
      fi
    done <<<"$networks"
  done <<<"$rules"
  while IFS= read -r key; do
    [[ -z "$key" || -v "wanted[$key]" ]] || remove+=("$key")
  done <<<"$managed"
  for key in "${remove[@]}"; do printf '  Remove: %s\n' "$key"; done
  for key in "${add[@]}"; do printf '  Add: %s\n' "$key"; done
  if [[ "$ALLOW_MOONSHINE_BROWSER" == 1 && "$INSTALL_MOONSHINE" == 1 ]]; then
    warn "Browser streaming shares port 47990 with the passwordless control panel. Moonshine also checks its own UI allowlist."
  fi
  confirm_firewall || { warn "Firewall changes declined."; return 1; }
  after="$(ufw_command show added)" && [[ "$after" == "$current" ]] ||
    { warn "UFW rules changed during review. Run setup again."; return 1; }

  ufw_command default deny incoming || return 1
  ufw_command default allow outgoing || return 1
  for key in "${remove[@]}"; do
    read -r -a args <<<"$key"
    ufw_command delete "${args[@]}" || return 1
  done
  for key in "${add[@]}"; do
    read -r -a args <<<"$key"
    ufw_command "${args[@]}" comment "$FIREWALL_RULE_TAG: ${wanted[$key]}" || return 1
  done
  run_sudo systemctl enable ufw.service || return 1
  ufw_command --force enable || return 1
  systemctl is-enabled --quiet ufw.service || { warn "UFW is not enabled at boot."; return 1; }
  status="$(ufw_command status verbose)" || return 1
  grep -Fxq 'Status: active' <<<"$status" &&
    grep -Fq 'Default: deny (incoming), allow (outgoing)' <<<"$status" ||
    { warn "Could not verify UFW status and default policies."; return 1; }
  after="$(ufw_command show added | sed 's/ comment .*//')" || return 1
  for key in "${!wanted[@]}"; do
    grep -Fxq "ufw $key" <<<"$after" || { warn "Missing rule: $key"; return 1; }
  done
  for key in "${remove[@]}"; do
    if grep -Fxq "ufw $key" <<<"$after"; then warn "Rule still present: $key"; return 1; fi
  done
  FIREWALL_ENABLED=1
  record_change "Verified UFW is active and checked configured rules. Added ${#add[@]}, removed ${#remove[@]}."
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
      printf '  - Pair Moonlight on the host at http://localhost:47990. The panel has no password.\n'
      if [[ "$MOONSHINE_CLOSE_DESKTOP_STEAM" == "1" ]]; then
        printf '  - Streaming can close desktop Steam. Save your game before connecting.\n'
      fi
    else
      printf '  - Installed. Startup was skipped or could not be verified. Existing units may still be active.\n'
    fi
    if [[ -n "$SUNSHINE_PACKAGES_LEFT" ]]; then
      printf '  - Sunshine is still installed. To remove it:\n'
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
    printf '  - Keep UFW enabled while streaming.\n'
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
  if [[ "$ALLOW_MOONSHINE_BROWSER" == 1 && ( "$INSTALL_MOONSHINE" != 1 || "$CONFIGURE_FIREWALL" != 1 ) ]]; then
    die "The browser firewall option requires both Moonshine and UFW."
  fi
  if [[ "$INSTALL_MOONSHINE" == 1 && "$ENABLE_MOONSHINE_AUTOSTART" == 1 && "$CONFIGURE_FIREWALL" != 1 ]]; then
    die "Moonshine autostart requires firewall setup. For an install only, set ENABLE_MOONSHINE_AUTOSTART=0."
  fi
  if [[ "$CONFIGURE_FIREWALL" == 1 ]]; then
    firewall_preflight || die "Firewall preflight failed. No packages or services changed."
  fi
  run_sudo -v
  keep_sudo_alive

  section "System update"
  [[ "$INSTALL_LSFG_VK" != "1" ]] || enable_multilib
  upgrade_system

  # Install packages before computing the firewall rules. Defer activation.
  if [[ "$INSTALL_MOONSHINE" == "1" ]]; then
    section "Moonshine"
    install_moonshine || warn "Moonshine was not set up (see above); re-run the script once it's fixed."
  fi
  if [[ "$INSTALL_LSFG_VK" == "1" ]]; then
    section "lsfg-vk"
    install_lsfg_vk || warn "lsfg-vk was not installed (see above); re-run the script once it's fixed."
  fi
  finish_postinstall
}

finish_postinstall() {
  local failed=0
  FIREWALL_ENABLED=0
  if [[ "$CONFIGURE_FIREWALL" == 1 ]]; then
    section "Firewall"
    if ! configure_firewall; then
      warn "Firewall setup incomplete. Review UFW before streaming. Existing services may still be running."
      failed=1
    fi
  fi
  if ((MOONSHINE_INSTALLED)); then
    start_moonshine || failed=1
  elif [[ "$INSTALL_MOONSHINE" == 1 ]]; then
    failed=1
  fi
  print_summary
  return "$failed"
}
