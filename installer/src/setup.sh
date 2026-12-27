# shellcheck shell=bash
set -Eeuo pipefail

CONFIG_REPO_URL="${CONFIG_REPO_URL:-https://github.com/socawi-ai/linux-umbriel}"
# A local checkout to deploy instead of cloning CONFIG_REPO_URL. Run from a
# clone of this repo, that clone is used as it is (update it with git pull);
# the script on its own clones the repo to CONFIG_REPO_DIR.
CONFIG_SOURCE_DIR_WAS_SET=0
if [[ -n "${CONFIG_SOURCE_DIR:-}" ]]; then
  CONFIG_SOURCE_DIR_WAS_SET=1
else
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
  if [[ -n "$SCRIPT_DIR" && ( -d "$SCRIPT_DIR/configs/umbriel" || -f "$SCRIPT_DIR/umbriel/config.toml" ) ]]; then
    CONFIG_SOURCE_DIR="$SCRIPT_DIR"
    CONFIG_SOURCE_DIR_WAS_SET=1
  fi
fi
CONFIG_REPO_BRANCH="${CONFIG_REPO_BRANCH:-main}"
CONFIG_REPO_DIR="${CONFIG_REPO_DIR:-$HOME/.cache/arch-umbriel-setup/linux-umbriel}"
CONFIG_SOURCE_DIR="${CONFIG_SOURCE_DIR:-$CONFIG_REPO_DIR}"
# Keep the checkout root for the post-install command. Older checkouts and
# explicit paths to configs/ already contain the application folders.
resolve_config_files() {
  CONFIG_FILES_DIR="$CONFIG_SOURCE_DIR"
  if [[ -d "$CONFIG_SOURCE_DIR/configs" ]]; then
    CONFIG_FILES_DIR="$CONFIG_SOURCE_DIR/configs"
  fi
}
resolve_config_files

ASSUME_YES="${ASSUME_YES:-1}"
# More packages from the official repos, space-separated.
EXTRA_PACMAN_PACKAGES="${EXTRA_PACMAN_PACKAGES:-}"
# More packages from the AUR (installed with paru), space-separated.
EXTRA_AUR_PACKAGES="${EXTRA_AUR_PACKAGES:-}"

# Everything the desktop needs is in Arch's official repos: the Umbriel
# compositor, its portal (screen sharing, screenshots, global shortcuts; it
# also makes Luciole the file chooser), Luciole, Noctalia and its greeter.
UMBRIEL_PACKAGES="${UMBRIEL_PACKAGES:-umbriel xdg-desktop-portal-umbriel}"
LUCIOLE_PACKAGE="${LUCIOLE_PACKAGE:-luciole}"
NOCTALIA_PACKAGE="${NOCTALIA_PACKAGE:-noctalia}"
NOCTALIA_GREETER_PACKAGE="${NOCTALIA_GREETER_PACKAGE:-noctalia-greeter}"
# The session the login screen starts (/usr/share/wayland-sessions/umbriel.desktop).
DESKTOP_SESSION_NAME="${DESKTOP_SESSION_NAME:-umbriel}"
configure_browser() {
  [[ "$INSTALL_ZEN" == 1 ]] || return 0
  if ! have_command zen-browser || [[ ! -f /usr/share/applications/zen.desktop ]]; then
    warn "Zen Browser unavailable. Keeping the current default browser."
    return 0
  fi
  if xdg-settings set default-web-browser zen.desktop &&
     xdg-mime default zen.desktop text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https; then
    record_change "Set Zen Browser as the default browser."
  else
    warn "Could not set all browser defaults. Select Zen Browser in your desktop settings."
  fi
}

# Folders open in this app, and other apps' "show in folder" uses it.
FILE_MANAGER_DESKTOP_ID="${FILE_MANAGER_DESKTOP_ID:-dev.noctalia.luciole.desktop}"
ENABLE_GREETD="${ENABLE_GREETD:-1}"
ENABLE_GREETER_PASSWORDLESS_SYNC="${ENABLE_GREETER_PASSWORDLESS_SYNC:-1}"

# AUR packages are installed with paru, which is bootstrapped from the AUR
# itself (PARU_PACKAGE, built with makepkg) when it's missing. paru-bin is
# prebuilt; "paru" compiles it (Rust, several minutes).
PARU_PACKAGE="${PARU_PACKAGE:-paru-bin}"
# AUR packages are built from scripts their maintainers publish, and an
# unattended run doesn't stop to show them. PARU_REVIEW=1 shows each one's
# build files for review first (needs ASSUME_YES=0, as it asks).
PARU_REVIEW="${PARU_REVIEW:-0}"

# Blank INSTALL_* switches take their defaults from the selected profile.
# Steam is in the multilib repo, which is enabled in /etc/pacman.conf.
INSTALL_STEAM="${INSTALL_STEAM:-}"
# Steam needs a 32-bit Vulkan driver. "auto" picks it from the GPUs lspci
# lists (vulkan-radeon, vulkan-intel, nvidia-utils, with their lib32-
# packages); or name the packages, e.g. "vulkan-radeon lib32-vulkan-radeon".
VULKAN_DRIVER_PACKAGES="${VULKAN_DRIVER_PACKAGES:-auto}"
# The ArtCraft launcher, which installs and updates the Craft apps, from
# ArtCraft's own signed pacman repository (their Arch instructions): their
# signing key is added to pacman's keyring, checked against the fingerprint
# below first, and an [artcraft] section is included from pacman.conf. The
# launcher then updates with pacman -Syu, and the Craft apps install by
# name (sudo pacman -S pdfcraft).
INSTALL_ARTCRAFT_LAUNCHER="${INSTALL_ARTCRAFT_LAUNCHER:-}"
ARTCRAFT_LAUNCHER_PACKAGE="${ARTCRAFT_LAUNCHER_PACKAGE:-ai.storyteller.artcraft-launcher}"
ARTCRAFT_KEY_URL="${ARTCRAFT_KEY_URL:-https://getartcraft.com/keys/artcraft.asc}"
ARTCRAFT_KEY_FINGERPRINT="${ARTCRAFT_KEY_FINGERPRINT:-2B76741B414AAD6CD33E631213A005C0B9D7C3ED}"
ARTCRAFT_REPO_SERVER="${ARTCRAFT_REPO_SERVER:-https://getartcraft.com/arch/\$arch}"
ARTCRAFT_REPO_CONF="/etc/pacman.d/artcraft.conf"
# The AUR package installs the theme as /usr/share/icons/mcmojave-cursors.
MCMOJAVE_CURSOR_THEME="${MCMOJAVE_CURSOR_THEME:-mcmojave-cursors}"
INSTALL_LACT="${INSTALL_LACT:-}"
# Feral's GameMode: raises CPU/GPU performance while a game runs (Steam
# launch option: gamemoderun %command%). Your user joins the gamemode group.
INSTALL_GAMEMODE="${INSTALL_GAMEMODE:-}"
# MangoHud's FPS and load overlay (mangohud %command%), and GOverlay to
# configure it.
INSTALL_MANGOHUD="${INSTALL_MANGOHUD:-}"
ENABLE_LACT_SERVICE="${ENABLE_LACT_SERVICE:-1}"
DISABLE_CONFLICTING_DISPLAY_MANAGERS="${DISABLE_CONFLICTING_DISPLAY_MANAGERS:-1}"

# The boot loader is Limine, set up by the Arch install (e.g. archinstall);
# this script doesn't install or replace it. It only adds kernel options
# (Plymouth's, nowatchdog): to /etc/kernel/cmdline when limine-entry-tool
# manages the boot entries, else straight into limine.conf.
#
# Plymouth boot splash: the plymouth hook in mkinitcpio.conf, and the
# "quiet splash" kernel options.
CONFIGURE_PLYMOUTH="${CONFIGURE_PLYMOUTH:-1}"
PLYMOUTH_THEME="${PLYMOUTH_THEME:-spinner}"
# Where limine.conf is, if it isn't found in the usual places (the ESP
# mounted at /boot, /efi or /boot/efi).
LIMINE_CONF_PATH="${LIMINE_CONF_PATH:-}"

# Set up last, after the desktop. A failure in one of these is reported as a
# warning and the rest still run; re-run the script once it's fixed.
#   ENABLE_SNAPSHOTS -- Btrfs snapshots of / with snapper, taken before and
#                       after every pacman transaction (snap-pac), listed in
#                       Limine's boot menu (limine-snapper-sync). Needs / on
#                       Btrfs and Limine.
#
# Moonshine streaming, lsfg-vk and the firewall are set up by
# arch-umbriel-postinstall.sh, run after this script and a reboot.
ENABLE_SNAPSHOTS="${ENABLE_SNAPSHOTS:-1}"

# Snapshots: how many snapper keeps (snap-pac's pre/post pairs count as
# two). The snapshots get their own top-level Btrfs subvolume, mounted at
# /.snapshots (archinstall's @.snapshots, created if missing), so rolling
# back / doesn't take them with it.
SNAPPER_NUMBER_LIMIT="${SNAPPER_NUMBER_LIMIT:-20}"
SNAPPER_NUMBER_LIMIT_IMPORTANT="${SNAPPER_NUMBER_LIMIT_IMPORTANT:-10}"
SNAPSHOTS_SUBVOLUME="${SNAPSHOTS_SUBVOLUME:-@.snapshots}"
# limine-entry-tool, which keeps Limine's kernel entries up to date for
# limine-snapper-sync, with mkinitcpio (the AUR's limine-mkinitcpio-hook).
LIMINE_ENTRY_TOOL_PACKAGE="${LIMINE_ENTRY_TOOL_PACKAGE:-limine-mkinitcpio-hook}"
LIMINE_SNAPPER_SYNC_PACKAGE="${LIMINE_SNAPPER_SYNC_PACKAGE:-limine-snapper-sync}"

# What the script does:
#   full    -- the whole setup: packages, apps, boot, configs, greeter, ...
#   configs -- only fetch this repo and put its configs and wallpapers in
#              place (Umbriel, Luciole, Alacritty, Noctalia), replacing the
#              local ones.
#              No sudo, no packages. Same as --configs-only.
# The setup menu asks, unless SETUP_MODE or --configs-only already says.
SETUP_MODE="${SETUP_MODE:-}"
DRY_RUN=0
VERIFY_ONLY=0

# Choose a starting set of applications for full installs. With no menu or
# explicit choice, full preselects every optional application.
SETUP_PROFILE="${SETUP_PROFILE:-}"
# Interactive installs can override profile and environment defaults.
SETUP_MENU="${SETUP_MENU:-1}"

# While installing, pin a progress bar (step, percentage, elapsed time) to
# the bottom of the terminal, with the live setup log (every command's
# output, as in the log file) scrolling above it. Needs a terminal.
# PROGRESS_UI=0 or --no-progress leaves out the bar.
PROGRESS_UI="${PROGRESS_UI:-1}"

# "tag|variable|label" -- the menu's optional features, in menu order. The
# core (Umbriel, Luciole, Noctalia, base packages, this repo's configs) is
# always set up.
SETUP_FEATURES=(
  "zen|INSTALL_ZEN|Zen Browser (AUR, set as default browser)"
  "steam|INSTALL_STEAM|Steam (multilib) and its Vulkan driver"
  "gamescope|INSTALL_GAMESCOPE|gamescope (Valve's game compositor)"
  "lact|INSTALL_LACT|LACT (GPU control, lactd service)"
  "gamemode|INSTALL_GAMEMODE|GameMode (game performance mode)"
  "mangohud|INSTALL_MANGOHUD|MangoHud overlay and GOverlay"
  "heroic|INSTALL_HEROIC|Heroic Games Launcher (AUR)"
  "controllers|INSTALL_GAME_DEVICES_UDEV|Game controller udev rules (AUR)"
  "boxflat|INSTALL_BOXFLAT|Boxflat, Moza Racing gear settings (AUR)"
  "vscode|INSTALL_VSCODE|Visual Studio Code (AUR)"
  "godot|INSTALL_GODOT|Godot game engine"
  "blender|INSTALL_BLENDER|Blender 3D creation suite"
  "protonmail|INSTALL_PROTON_MAIL|Proton Mail (AUR)"
  "protonpass|INSTALL_PROTON_PASS|Proton Pass (AUR)"
  "anycubic|INSTALL_ANYCUBIC_SLICER|Anycubic Slicer Next (AUR)"
  "artcraft|INSTALL_ARTCRAFT_LAUNCHER|ArtCraft launcher (ArtCraft's pacman repo)"
  "localsend|INSTALL_LOCALSEND|LocalSend (AUR)"
  "protonupqt|INSTALL_PROTONUP_QT|ProtonUp-Qt (AUR)"
  "cursors|INSTALL_MCMOJAVE_CURSORS|McMojave cursors (AUR)"
  "greeter|ENABLE_GREETD|Noctalia Greeter (greetd, appearance sync)"
  "plymouth|CONFIGURE_PLYMOUTH|Boot splash (Plymouth)"
  "watchdog|DISABLE_HARDWARE_WATCHDOG|Silence the watchdog shutdown warning"
  "snapshots|ENABLE_SNAPSHOTS|Btrfs snapshots in Limine's boot menu"
)

# Hardware-specific quirk, not a universal need: many boards' watchdog chips
# can't be cleanly disarmed on shutdown, so the kernel logs "watchdog did not
# stop!" every time -- harmless but noisy. Set DISABLE_HARDWARE_WATCHDOG=0 if
# your hardware doesn't hit this.
#
# nowatchdog (kernel cmdline) only disables the kernel's own lockup NMI
# detector -- it does NOT reliably stop a hardware watchdog timer chip from
# arming in the first place. Blacklisting the actual driver module is what
# stops the shutdown warning; nowatchdog is added too as a harmless
# companion setting. The modules listed below cover the large majority of
# desktop Intel/AMD chipsets -- check `dmesg | grep -i watchdog` on your
# machine if yours isn't one of these and add it to the list.
DISABLE_HARDWARE_WATCHDOG="${DISABLE_HARDWARE_WATCHDOG:-1}"
WATCHDOG_MODULES_TO_BLACKLIST="${WATCHDOG_MODULES_TO_BLACKLIST:-iTCO_wdt iTCO_vendor_support sp5100_tco}"
NOCTALIA_CONFIG_FILE="${NOCTALIA_CONFIG_FILE:-settings.toml}"
NOCTALIA_CONFIG_RELATIVE_DIR="${NOCTALIA_CONFIG_RELATIVE_DIR:-.local/state/noctalia}"
NOCTALIA_WALLPAPER_FILE="${NOCTALIA_WALLPAPER_FILE:-vpoem3.jpg}"
NOCTALIA_WALLPAPER_MONITORS="${NOCTALIA_WALLPAPER_MONITORS:-}"
# The user greetd runs the greeter as. Arch's greetd package creates
# "greeter", and Arch's Noctalia Greeter package expects it.
GREETD_USER="${GREETD_USER:-greeter}"
# The user the noctalia-greeter package's tmpfiles.d entry gives its state
# folder to; another GREETD_USER gets an override.
PACKAGED_GREETER_USER="greeter"
NOCTALIA_GREETER_SESSION_BIN="${NOCTALIA_GREETER_SESSION_BIN:-}"

XKB_LAYOUT="${XKB_LAYOUT:-se}"
GTK_COLOR_SCHEME="${GTK_COLOR_SCHEME:-prefer-dark}"
GTK_THEME_NAME="${GTK_THEME_NAME:-Adwaita-dark}"
GTK_APPLICATION_PREFER_DARK="${GTK_APPLICATION_PREFER_DARK:-1}"
GTK_CURSOR_THEME="${GTK_CURSOR_THEME:-$MCMOJAVE_CURSOR_THEME}"
# Used instead when GTK_CURSOR_THEME isn't installed (e.g. the McMojave
# cursors were left out), here and in the deployed Umbriel config.
FALLBACK_CURSOR_THEME="${FALLBACK_CURSOR_THEME:-Adwaita}"
# The cursor theme umbriel/cfg/input.toml names; the deployed copy is
# changed to GTK_CURSOR_THEME when they differ.
REPO_CURSOR_THEME="${REPO_CURSOR_THEME:-McMojave-cursors}"
XCURSOR_SIZE="${XCURSOR_SIZE:-24}"
WALLPAPER_PARENT_DIR="${WALLPAPER_PARENT_DIR:-}"
WALLPAPER_SUBDIR="${WALLPAPER_SUBDIR:-wallpapers}"
# The repo now ships wallpapers as a single archive (smaller Git history than
# committing every image loose) rather than as loose files in wallpapers/.
WALLPAPER_ARCHIVE_NAME="${WALLPAPER_ARCHIVE_NAME:-wallpapers.tar.xz}"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
LOG_FILE="${LOG_FILE:-$HOME/arch-umbriel-setup-$TIMESTAMP.log}"
# Each run's backups go in a folder named after its start time; only the
# newest runs' folders are kept.
BACKUP_RUNS_TO_KEEP="${BACKUP_RUNS_TO_KEEP:-5}"
USER_BACKUP_ROOT="${USER_BACKUP_ROOT:-$HOME/.local/share/arch-umbriel-setup/backups/$TIMESTAMP}"
SYSTEM_BACKUP_ROOT="${SYSTEM_BACKUP_ROOT:-/var/backups/arch-umbriel-setup/$TIMESTAMP}"

STEP_COUNT=0
STEP_TITLE=""
# The pinned progress bar: whether it's shown, and the terminal size it
# was laid out for.
PROGRESS_ACTIVE=0
PROGRESS_ROWS=0
PROGRESS_COLS=0

# Found by the boot steps: limine.conf, and whether limine-entry-tool (which
# reads /etc/kernel/cmdline) manages its entries.
LIMINE_CONF=""
LIMINE_ENTRY_TOOL=0
# Set when mkinitcpio.conf changed, so the initramfs is rebuilt once.
INITRAMFS_STALE=0
# Set when /etc/kernel/cmdline changed, so limine-update rewrites the entries.
KERNEL_ENTRIES_STALE=0
# Every kernel option the boot steps asked for, so they can be carried over
# to /etc/kernel/cmdline when limine-entry-tool takes over the entries.
declare -a KERNEL_OPTIONS_WANTED=()
declare -a AUR_PACKAGES_BUILT=()
# Noctalia plugins that couldn't be enabled now (Noctalia wasn't running).
declare -a NOCTALIA_PLUGINS_PENDING=()

# Set by the snapshot step, for the summary.
SNAPSHOTS_ENABLED=0

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  COLOR_BOLD=$'\033[1m'
  COLOR_DIM=$'\033[2m'
else
  COLOR_BOLD=""
  COLOR_DIM=""
fi

TOTAL_SECTIONS=10

declare -a CHANGES=()
declare -a WARNINGS=()
declare -a USER_BACKUPS=()

trap 'die "Setup failed on or near line $LINENO. Review $LOG_FILE, fix the reported problem, then re-run the script."' ERR

print_banner() {
  printf '\n'
  printf '%s  ╭──────────────────────────────────────────────────────╮%s\n' "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  │                                                      │%s\n' "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  │  %sArch Umbriel Setup%s                                  │%s\n' "$COLOR_BLUE" "$COLOR_BOLD" "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  │  %sUmbriel + Noctalia installer for Arch Linux%s         │%s\n' "$COLOR_BLUE" "$COLOR_DIM" "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  │                                                      │%s\n' "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  ╰──────────────────────────────────────────────────────╯%s\n' "$COLOR_BLUE" "$COLOR_RESET"
  printf '\n'
}

section() {
  STEP_COUNT=$((STEP_COUNT + 1))
  STEP_TITLE="$*"
  progress_update ""
  printf '\n%s  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "$COLOR_BLUE" "$COLOR_RESET"
  printf '%s  [ %02d / %02d ]  %s%s\n' "$COLOR_BLUE" "$STEP_COUNT" "$TOTAL_SECTIONS" "$*" "$COLOR_RESET"
  printf '%s  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "$COLOR_BLUE" "$COLOR_RESET"
}

package_installed() {
  pacman -Q "$1" >/dev/null 2>&1
}

ask_yes_no() {
  local prompt="$1"
  local default="${2:-n}"
  local suffix
  local answer

  if [[ "$ASSUME_YES" == "1" ]]; then
    [[ "$default" =~ ^[yY]$ ]]
    return $?
  fi

  [[ -r /dev/tty && -w /dev/tty ]] || die "A decision is required, but no interactive terminal is available. Re-run from a terminal or set ASSUME_YES=1."
  case "$default" in
    y|Y) suffix="[Y/n]" ;;
    *) suffix="[y/N]" ;;
  esac

  while true; do
    printf '%s %s ' "$prompt" "$suffix" >/dev/tty
    IFS= read -r answer </dev/tty
    answer="${answer:-$default}"
    case "$answer" in
      y|Y|yes|YES) return 0 ;;
      n|N|no|NO) return 1 ;;
      *) printf 'Please answer yes or no.\n' >/dev/tty ;;
    esac
  done
}

ask_value() {
  local prompt="$1"
  local default="${2:-}"
  local answer

  if [[ "$ASSUME_YES" == "1" ]]; then
    printf '%s\n' "$default"
    return 0
  fi

  [[ -r /dev/tty && -w /dev/tty ]] || die "A value is required, but no interactive terminal is available. Re-run from a terminal or set ASSUME_YES=1."
  if [[ -n "$default" ]]; then
    printf '%s [%s]: ' "$prompt" "$default" >/dev/tty
  else
    printf '%s: ' "$prompt" >/dev/tty
  fi
  IFS= read -r answer </dev/tty
  printf '%s\n' "${answer:-$default}"
}

log_setup_paths() {
  log "User: $(id -un) ($HOME)"
  log "Config repo: $CONFIG_REPO_URL"
  log "Config source: $CONFIG_SOURCE_DIR"
}

usage() {
  cat <<EOF
Usage: arch-umbriel-setup.sh [options]

Sets up an Umbriel + Luciole + Noctalia desktop on Arch Linux, or only
updates this repo's configs on it. Run from a terminal, a menu asks which,
and for a full install which optional features to set up.

Options:
  --verify        Check the installed profile without changing it. Combine with
                  --configs-only to check just deployed files and wallpapers.
  --dry-run       Preview selected packages and changes without menus, sudo,
                  downloads, logging or installation. Works outside Arch.
  --configs-only  Only fetch this repo and put its configs and wallpapers
                  in place; no sudo, no packages (same as SETUP_MODE=configs)
  --profile NAME  Start with minimal or full (default).
                  Overrides SETUP_PROFILE. INSTALL_* switches take precedence.
  --no-menu       Skip setup menus and use the selected defaults (SETUP_MENU=0)
  --no-progress   Don't pin a progress bar under the live setup log
                  (same as PROGRESS_UI=0; --verbose is an old name for it)
  -h, --help      Show this help and exit

See the installer/src/setup.sh and installer/packages/apps.sh sections of this script for environment variables.
EOF
}

# Everything from here on also goes to the log file. Started after the
# options are read, so --help doesn't leave a log behind.
start_logging() {
  exec > >(tee -a "$LOG_FILE") 2>&1
}

# The progress bar: the bottom two terminal rows are kept out of the
# scroll region (as apt does), and the bar is drawn there, while the setup
# log (the script's output, which also goes to the log file) scrolls live
# above it. Drawn straight to /dev/tty, each update in one write, so it
# doesn't interleave with the log's output.
start_progress() {
  [[ "$PROGRESS_UI" == "1" && "${TERM:-dumb}" != "dumb" ]] || return 0
  have_terminal || return 0
  progress_read_size || return 0

  PROGRESS_ACTIVE=1
  # A git password prompt would only stall an unattended run; fail instead.
  export GIT_TERMINAL_PROMPT=0
  # Ctrl+C, die or a normal exit: always give the terminal back.
  trap 'stop_progress' EXIT
  trap 'progress_resize' WINCH
  # Two newlines first, so the cursor isn't left on the rows the bar takes.
  # Setting the scroll region moves the cursor, hence the save/restore.
  printf '\n\n\0337\033[1;%dr\0338\033[2A' "$((PROGRESS_ROWS - 2))" >/dev/tty 2>/dev/null || {
    PROGRESS_ACTIVE=0
    return 0
  }
  progress_update ""
}

# Sets PROGRESS_ROWS and PROGRESS_COLS; fails on a terminal too small for
# the bar to leave room for the log.
progress_read_size() {
  local size
  size="$(stty size 2>/dev/null </dev/tty || true)"
  [[ "$size" =~ ^([0-9]+)\ ([0-9]+)$ ]] || return 1
  ((BASH_REMATCH[1] >= 10 && BASH_REMATCH[2] >= 40)) || return 1
  PROGRESS_ROWS="${BASH_REMATCH[1]}"
  PROGRESS_COLS="${BASH_REMATCH[2]}"
}

# The terminal was resized: lay out the scroll region and bar again. (Bash
# runs this once the current command finishes.)
progress_resize() {
  [[ "$PROGRESS_ACTIVE" == "1" ]] || return 0
  if ! progress_read_size; then
    stop_progress
    return 0
  fi
  printf '\0337\033[1;%dr\0338' "$((PROGRESS_ROWS - 2))" >/dev/tty 2>/dev/null || true
  progress_update ""
}

# Redraws the bar: the current section, its share of the whole run, and
# the time so far. (The argument, the latest step, is already in the log
# above it.)
progress_update() {
  [[ "$PROGRESS_ACTIVE" == "1" ]] || return 0

  local percent=0 cols="$PROGRESS_COLS" title elapsed bar_width filled
  ((TOTAL_SECTIONS > 0)) && percent=$(((STEP_COUNT > 0 ? STEP_COUNT - 1 : 0) * 100 / TOTAL_SECTIONS))
  ((percent <= 100)) || percent=100
  printf -v elapsed '%dm%02ds' "$((SECONDS / 60))" "$((SECONDS % 60))"
  printf -v title '[%d/%d] %s' "$STEP_COUNT" "$TOTAL_SECTIONS" "$STEP_TITLE"

  # " title  [bar] 100%  12m34s ": the bar gets what the text leaves, at
  # least 10 cells; a long title is cut instead.
  local fixed=$((1 + 2 + 2 + 5 + 2 + ${#elapsed} + 1))
  bar_width=$((cols - fixed - ${#title}))
  if ((bar_width < 10)); then
    bar_width=10
    local room=$((cols - fixed - bar_width))
    ((room > 3)) && title="${title:0:room-3}..." || title=""
  fi
  ((bar_width <= 60)) || bar_width=60
  filled=$((bar_width * percent / 100))

  local done_part rest_part rule
  printf -v done_part '%*s' "$filled" ''
  printf -v rest_part '%*s' "$((bar_width - filled))" ''
  printf -v rule '%*s' "$cols" ''
  done_part="${done_part// /█}"
  rest_part="${rest_part// /░}"
  rule="${rule// /─}"

  local frame
  printf -v frame '\0337\033[%d;1H\033[2K%s%s%s\033[%d;1H\033[2K %s%s%s  %s%s%s%s %3d%%  %s%s\0338' \
    "$((PROGRESS_ROWS - 1))" "$COLOR_DIM" "$rule" "$COLOR_RESET" \
    "$PROGRESS_ROWS" "$COLOR_BOLD" "$title" "$COLOR_RESET" \
    "$COLOR_GREEN" "$done_part" "$COLOR_DIM" "$rest_part" "$percent" "$elapsed" "$COLOR_RESET"
  printf '%s' "$frame" >/dev/tty 2>/dev/null || PROGRESS_ACTIVE=0
}

# Removes the bar and gives the whole terminal back to normal output.
stop_progress() {
  [[ "$PROGRESS_ACTIVE" == "1" ]] || return 0
  PROGRESS_ACTIVE=0
  trap - WINCH
  # Resetting the scroll region moves the cursor; then clear from it down,
  # which takes the bar's rows with it.
  printf '\0337\033[r\0338\033[J' >/dev/tty 2>/dev/null || true
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --verify) VERIFY_ONLY=1 ;;
      --dry-run) DRY_RUN=1 ;;
      --configs-only) SETUP_MODE=configs ;;
      --profile)
        [[ -n "${2:-}" ]] || die "--profile requires a name (see --help)."
        SETUP_PROFILE="$2"
        shift
        ;;
      --profile=*)
        SETUP_PROFILE="${1#*=}"
        [[ -n "$SETUP_PROFILE" ]] || die "--profile requires a name (see --help)."
        ;;
      --no-progress|--verbose) PROGRESS_UI=0 ;;
      --no-menu) SETUP_MENU=0 ;;
      -h|--help) usage; exit 0 ;;
      *) die "Unknown argument: $1 (see --help)." ;;
    esac
    shift
  done

  if ((DRY_RUN && VERIFY_ONLY)); then die "Choose either --verify or --dry-run."; fi
  case "$SETUP_PROFILE" in
    ""|full|minimal|desktop|gaming|personal) ;;
    *) die "Unknown profile '$SETUP_PROFILE'. Choose minimal or full." ;;
  esac
  case "$SETUP_MODE" in
    ""|full|configs) ;;
    *) die "SETUP_MODE must be full or configs, not '$SETUP_MODE'." ;;
  esac
}

# Runs whiptail on the terminal; its answer (what it prints on stderr) is
# printed on stdout. Fails when the user cancels or presses Esc.
whiptail_tty() {
  local answer status=0
  answer="$(mktemp)"
  whiptail "$@" 2>"$answer" >/dev/tty </dev/tty || status=$?
  cat "$answer"
  rm -f "$answer"
  return "$status"
}

# Config updates skip all profile, feature and package work.
setup_menu() {
  local interactive=0
  if [[ "$SETUP_MENU" == 1 ]] && have_terminal; then
    interactive=1
    if [[ -z "$SETUP_MODE" ]]; then
      if have_command whiptail; then
        choose_mode
      else
        choose_mode_plain
      fi
    fi
  else
    log "Setup menu skipped. Using defaults and environment variables."
  fi

  SETUP_MODE="${SETUP_MODE:-full}"
  if [[ "$SETUP_MODE" == configs ]]; then
    TOTAL_SECTIONS=3
    return 0
  fi

  if ((interactive)); then
    if ! have_command whiptail; then
      log "Installing whiptail (libnewt) for the setup menu."
      run_sudo pacman -S --needed --noconfirm libnewt || true
    fi
    if ! have_command whiptail; then
      warn "whiptail is unavailable. Using profile and environment defaults."
      interactive=0
    elif [[ -z "$SETUP_PROFILE" ]]; then
      choose_profile
    fi
  fi
  apply_profile
  if ((interactive)); then choose_features; fi
}

choose_profile() {
  local menu_height menu_width menu_list_height
  menu_size 2
  if ! SETUP_PROFILE="$(whiptail_tty --title "Arch Umbriel Setup" \
      --ok-button "Next" --cancel-button "Quit" --menu \
      "Choose an application profile. Review optional features next." \
      "$menu_height" "$menu_width" "$menu_list_height" \
      full "Desktop, Zen, Firefox and all optional apps" \
      minimal "Core desktop and Zen Browser")"; then
    log "Profile selection cancelled."
    exit 0
  fi
}

# The menu's size, fitted to the terminal (whiptail can't draw a box taller
# or wider than it). Sets menu_height, menu_width and menu_list_height for
# a list of $1 items.
menu_size() {
  local items="$1" rows=24 cols=80 size
  size="$(stty size 2>/dev/null </dev/tty || true)"
  # Some consoles report 0 0; keep the 24x80 fallback then.
  if [[ "$size" =~ ^([0-9]+)\ ([0-9]+)$ ]] && ((BASH_REMATCH[1] >= 15 && BASH_REMATCH[2] >= 50)); then
    rows="${BASH_REMATCH[1]}"
    cols="${BASH_REMATCH[2]}"
  fi
  menu_width=$((cols - 4 < 78 ? cols - 4 : 78))
  menu_height=$((rows - 2 < items + 9 ? rows - 2 : items + 9))
  menu_list_height=$((menu_height - 9 < 4 ? 4 : menu_height - 9))
}

choose_mode() {
  local menu_height menu_width menu_list_height
  menu_size 2

  if ! SETUP_MODE="$(whiptail_tty --title "Arch Umbriel Setup" \
      --ok-button "Next" --cancel-button "Quit" --menu \
      "What do you want to do?" \
      "$menu_height" "$menu_width" "$menu_list_height" \
      full "Full install (packages, apps, boot, configs, ...)" \
      configs "Update configs only (Umbriel, Luciole, Alacritty, Noctalia, wallpapers)")"; then
    log "Setup cancelled from the menu; nothing was changed."
    exit 0
  fi
}

# choose_mode without whiptail: a numbered prompt on the terminal.
choose_mode_plain() {
  local answer
  while true; do
    printf '\nWhat do you want to do?\n  1) Full install (packages, apps, boot, configs, ...)\n  2) Update configs only (Umbriel, Luciole, Alacritty, Noctalia, wallpapers)\n  q) Quit\nChoice [1]: ' >/dev/tty
    IFS= read -r answer </dev/tty || answer=q
    case "${answer:-1}" in
      1) SETUP_MODE=full; return 0 ;;
      2) SETUP_MODE=configs; return 0 ;;
      q|Q)
        log "Setup cancelled from the menu; nothing was changed."
        exit 0
        ;;
      *) printf 'Please answer 1, 2 or q.\n' >/dev/tty ;;
    esac
  done
}

# The feature checklist, then a confirmation. Sets each feature's variable
# to 1 or 0.
choose_features() {
  local entry tag var label selection chosen skipped
  local -a items=()

  # The checklist scrolls when the features don't all fit.
  local menu_height menu_width menu_list_height
  menu_size "${#SETUP_FEATURES[@]}"
  local height="$menu_height" width="$menu_width" list_height="$menu_list_height"

  while true; do
    items=()
    for entry in "${SETUP_FEATURES[@]}"; do
      IFS='|' read -r tag var label <<<"$entry"
      items+=("$tag" "$label" "$([[ "${!var}" == "1" ]] && printf on || printf off)")
    done

    if ! selection="$(whiptail_tty --title "Arch Umbriel Setup / $SETUP_PROFILE" --separate-output \
        --ok-button "Next" --cancel-button "Quit" --checklist \
        "Umbriel, Luciole, Noctalia, the base packages and this repo's configs are always set up. Choose the rest (Space toggles, Enter continues):" \
        "$height" "$width" "$list_height" "${items[@]}")"; then
      log "Setup cancelled from the menu; nothing was changed."
      exit 0
    fi

    chosen=""
    skipped=""
    for entry in "${SETUP_FEATURES[@]}"; do
      IFS='|' read -r tag var label <<<"$entry"
      if grep -qxF -- "$tag" <<<"$selection"; then
        printf -v "$var" '%s' 1
        chosen+="${chosen:+, }$label"
      else
        printf -v "$var" '%s' 0
        skipped+="${skipped:+, }$label"
      fi
    done

    # Comma-separated, so it fits without scrolling: with --scrolltext the
    # focus starts on the text, and Enter wouldn't press "Install".
    if whiptail_tty --title "Arch Umbriel Setup" --yes-button "Install" --no-button "Back" --yesno \
        "Profile: $SETUP_PROFILE (Umbriel, Luciole, Noctalia, base packages and configs).

Install: ${chosen:-nothing optional}.

Skip: ${skipped:-nothing}." "$height" "$width" >/dev/null; then
      break
    fi
  done

  local summary=""
  for entry in "${SETUP_FEATURES[@]}"; do
    IFS='|' read -r tag var label <<<"$entry"
    [[ "${!var}" == "1" ]] && summary+="${summary:+, }$tag"
  done
  log "Chosen in the setup menu: ${summary:-only the core}."
}

prepare_runtime() {
  log "Log file: $LOG_FILE"
  log "User backups: $USER_BACKUP_ROOT"

  # Updating configs only touches the user's own files.
  [[ "$SETUP_MODE" == "full" ]] || return 0
  run_sudo install -d -m 0755 "$SYSTEM_BACKUP_ROOT"
  run_sudo -v
  log "System backups: $SYSTEM_BACKUP_ROOT"

  keep_sudo_alive
}

backup_user_path() {
  local path="$1"
  [[ -e "$path" ]] || return 0
  if already_backed_up "$path" "${USER_BACKUPS[@]}"; then
    return 0
  fi

  local dest="$USER_BACKUP_ROOT$path"
  mkdir -p "$(dirname "$dest")"
  cp -a "$path" "$dest"
  USER_BACKUPS+=("$path")
  log "Backed up user path $path -> $dest"
}

safe_rm_rf() {
  local path="$1"
  [[ -n "$path" && "$path" != "/" ]] || die "Refusing to remove unsafe path: $path"

  case "$path" in
    "$HOME"/*)
      rm -rf -- "$path"
      ;;
    /tmp/*|/var/tmp/*|/private/tmp/*|/private/var/tmp/*)
      rm -rf -- "$path"
      ;;
    *)
      die "Refusing to remove $path because it is outside the expected user or temporary directories."
      ;;
  esac
}

write_user_file() {
  local path="$1"
  local mode="${2:-0644}"
  local tmp
  tmp="$(mktemp)"
  cat >"$tmp"
  backup_user_path "$path"
  chmod 0644 "$tmp"
  install -D -m "$mode" "$tmp" "$path"
  rm -f "$tmp"
}

write_system_file() {
  local path="$1"
  local mode="${2:-0644}"
  local tmp
  tmp="$(mktemp)"
  cat >"$tmp"
  backup_system_path "$path"
  run_sudo install -D -m "$mode" "$tmp" "$path"
  rm -f "$tmp"
}

toml_escape() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '%s' "$value"
}

pacman_install_optional() {
  if pacman_install "$@"; then
    return 0
  fi
  warn "Could not install optional package(s): $*."
  return 1
}

# Installs the packages together, or one at a time if that fails, so one
# missing or conflicting package doesn't stop the rest.
pacman_install_best_effort() {
  local packages=("$@")
  local package
  ((${#packages[@]})) || return 0

  if pacman_install "${packages[@]}"; then
    return 0
  fi

  warn "Installing the packages together failed; retrying one at a time."
  for package in "${packages[@]}"; do
    pacman_install_optional "$package" || true
  done
}

remove_paru_build() {
  safe_rm_rf "$1"
}

aur_install() {
  install_with_paru "$@" || return 1
  AUR_PACKAGES_BUILT+=("$@")
}

aur_install_optional() {
  if aur_install "$@"; then
    return 0
  fi
  warn "Could not install AUR package(s): $*."
  return 1
}

# Resolve the same package and service lists for preview and installation.
select_base_packages() {
  local -n selected_packages="$1" selected_services="$2"
  local package
  selected_packages=()
  selected_services=(avahi-daemon.service)
  for package in "${BASE_PACKAGES[@]}"; do
    if profile_includes_package "$package"; then selected_packages+=("$package"); fi
  done

  if [[ -n "$EXTRA_PACMAN_PACKAGES" ]]; then
    local extra_packages=()
    read -r -a extra_packages <<<"$EXTRA_PACMAN_PACKAGES"
    selected_packages+=("${extra_packages[@]}")
  fi

  if profile_includes_package bluez; then selected_services+=(bluetooth.service); fi
  if profile_includes_package power-profiles-daemon; then selected_services+=(power-profiles-daemon.service); fi
  selected_services+=(paccache.timer)
}

install_base_packages() {
  local packages=() services=()
  select_base_packages packages services
  log "Installing the base packages with pacman."
  pacman_install_best_effort "${packages[@]}"
  record_change "Installed or attempted the base packages."

  # Arch doesn't enable services on install. (bluetooth.service only starts
  # on a machine with Bluetooth.)
  local service
  for service in "${services[@]}"; do
    if run_sudo systemctl enable "$service"; then
      record_change "Enabled $service."
    else
      warn "Could not enable $service."
    fi
  done
  configure_mdns_lookup
}

# Lets programs resolve .local names (printers, other machines) through
# Avahi: nss-mdns is only used once /etc/nsswitch.conf names it, which
# Arch's doesn't.
configure_mdns_lookup() {
  local hosts_line
  hosts_line="$(grep -E '^hosts:' /etc/nsswitch.conf || true)"
  if [[ -z "$hosts_line" ]]; then
    warn "/etc/nsswitch.conf has no hosts line; .local names won't resolve."
    return 0
  fi
  [[ "$hosts_line" != *mdns* ]] || return 0

  local updated
  if [[ " $hosts_line " == *" resolve "* ]]; then
    updated="${hosts_line/ resolve / mdns_minimal [NOTFOUND=return] resolve }"
    [[ "$updated" != "$hosts_line" ]] || updated="${hosts_line% resolve} mdns_minimal [NOTFOUND=return] resolve"
  elif [[ " $hosts_line " == *" dns "* ]]; then
    updated="${hosts_line/ dns/ mdns_minimal [NOTFOUND=return] dns}"
  else
    updated="$hosts_line mdns_minimal [NOTFOUND=return]"
  fi
  backup_system_path /etc/nsswitch.conf
  run_sudo sed -i "s|^hosts:.*\$|$updated|" /etc/nsswitch.conf
  record_change "Added mdns_minimal to the hosts line in /etc/nsswitch.conf (.local names via Avahi)."
}

install_extra_aur_packages() {
  [[ -n "$EXTRA_AUR_PACKAGES" ]] || return 0
  local packages=()
  read -r -a packages <<<"$EXTRA_AUR_PACKAGES"
  if aur_install_optional "${packages[@]}"; then
    record_change "Installed the extra AUR packages: ${packages[*]}."
  fi
}

# Steam requires both architectures unless the user supplies an explicit list.
vulkan_driver_packages() {
  if [[ "$VULKAN_DRIVER_PACKAGES" != auto ]]; then
    # shellcheck disable=SC2086 # A space-separated list, split on purpose.
    printf '%s\n' $VULKAN_DRIVER_PACKAGES
    return 0
  fi
  local driver
  while IFS= read -r driver; do
    printf '%s\n' "$driver" "lib32-$driver"
  done < <(detect_vulkan_drivers)
}

install_gamemode() {
  [[ "$INSTALL_GAMEMODE" == "1" ]] || {
    log "GameMode installation is disabled."
    return 0
  }

  local packages=(gamemode)
  # The 32-bit library is for 32-bit games, which run through Steam.
  multilib_enabled && packages+=(lib32-gamemode)
  pacman_install_optional "${packages[@]}" || return 0
  record_change "Installed GameMode (${packages[*]})."

  if getent group gamemode >/dev/null && ! id -nG "$USER" | tr ' ' '\n' | grep -qx gamemode; then
    if run_sudo usermod -aG gamemode "$USER"; then
      record_change "Added $USER to the gamemode group (applies at the next login)."
    else
      warn "Could not add $USER to the gamemode group."
    fi
  fi
}

install_mangohud() {
  [[ "$INSTALL_MANGOHUD" == "1" ]] || {
    log "MangoHud installation is disabled."
    return 0
  }

  local packages=(mangohud goverlay)
  multilib_enabled && packages+=(lib32-mangohud)
  if pacman_install_optional "${packages[@]}"; then
    record_change "Installed MangoHud (${packages[*]})."
  fi
}

# Adds ArtCraft's signing key to pacman's keyring and signs it locally, once
# the downloaded key proves to be exactly the one ARTCRAFT_KEY_FINGERPRINT
# names.
import_artcraft_key() {
  local key_file fingerprints
  if run_sudo pacman-key --list-keys "$ARTCRAFT_KEY_FINGERPRINT" >/dev/null 2>&1; then
    return 0
  fi
  key_file="$(mktemp)"
  if ! curl -fsSL "$ARTCRAFT_KEY_URL" -o "$key_file"; then
    rm -f "$key_file"
    warn "Could not download ArtCraft's signing key from $ARTCRAFT_KEY_URL."
    return 1
  fi
  # The primary keys' fingerprints (fpr right after a pub line).
  fingerprints="$(gpg --batch --with-colons --show-keys "$key_file" 2>/dev/null |
    awk -F: '$1 == "pub" { want = 1; next } $1 == "fpr" && want { print $10; want = 0 }')"
  if [[ "$fingerprints" != "$ARTCRAFT_KEY_FINGERPRINT" ]]; then
    rm -f "$key_file"
    warn "ArtCraft's signing key doesn't match the expected fingerprint $ARTCRAFT_KEY_FINGERPRINT (got: ${fingerprints:-none}); not trusting it."
    return 1
  fi
  if ! run_sudo pacman-key --add "$key_file" || ! run_sudo pacman-key --lsign-key "$ARTCRAFT_KEY_FINGERPRINT"; then
    rm -f "$key_file"
    warn "Could not add ArtCraft's signing key to pacman's keyring."
    return 1
  fi
  rm -f "$key_file"
  record_change "Added ArtCraft's signing key ($ARTCRAFT_KEY_FINGERPRINT) to pacman's keyring."
}

artcraft_repo_included() {
  grep -Fxq "Include = $ARTCRAFT_REPO_CONF" /etc/pacman.conf
}

# Takes the repository out of pacman.conf again, so a repository that
# couldn't be used doesn't make every later pacman -Syu fail.
remove_artcraft_repo() {
  run_sudo sed -i "\\#^Include = $ARTCRAFT_REPO_CONF\$#d" /etc/pacman.conf || true
  run_sudo rm -f "$ARTCRAFT_REPO_CONF" || true
}

install_artcraft_launcher() {
  [[ "$INSTALL_ARTCRAFT_LAUNCHER" == "1" ]] || {
    log "ArtCraft launcher installation is disabled."
    return 0
  }

  local repo_was_there=0 args=(-Syu --needed)
  artcraft_repo_included && [[ -f "$ARTCRAFT_REPO_CONF" ]] && repo_was_there=1
  [[ "$ASSUME_YES" == "1" ]] && args+=(--noconfirm)

  log "Installing the ArtCraft launcher from ArtCraft's pacman repository."
  import_artcraft_key || return 0
  # The repository file is written here rather than downloaded, so pacman.conf
  # only ever includes what this script says.
  write_system_file "$ARTCRAFT_REPO_CONF" <<EOF
[artcraft]
SigLevel = Required DatabaseRequired
Server = $ARTCRAFT_REPO_SERVER
EOF
  if ! artcraft_repo_included; then
    backup_system_path /etc/pacman.conf
    printf '\nInclude = %s\n' "$ARTCRAFT_REPO_CONF" | run_sudo tee -a /etc/pacman.conf >/dev/null
  fi

  # The new repository syncs with a full upgrade, as Arch requires.
  if run_sudo pacman "${args[@]}" "$ARTCRAFT_LAUNCHER_PACKAGE"; then
    ((repo_was_there)) || record_change "Added ArtCraft's pacman repository ($ARTCRAFT_REPO_CONF, included from /etc/pacman.conf)."
    record_change "Installed the ArtCraft launcher ($ARTCRAFT_LAUNCHER_PACKAGE); Craft apps install with it or with pacman, e.g. sudo pacman -S pdfcraft."
  elif ((repo_was_there)); then
    warn "Could not install $ARTCRAFT_LAUNCHER_PACKAGE from ArtCraft's repository."
  else
    remove_artcraft_repo
    warn "Could not install the ArtCraft launcher from ArtCraft's repository; the repository was taken out of pacman.conf again."
  fi
}

# Seed only the two language entries Steam saves under HKCU on Linux.
seed_steam_language() {
  local registry="$HOME/.steam/registry.vdf"
  [[ ! -e "$registry" && ! -L "$registry" ]] || return 0
  if mkdir -p "$HOME/.steam" && (umask 077; set -C; cat >"$registry" <<'VDF'
"Registry"
{
    "HKCU"
    {
        "Software"
        {
            "Valve"
            {
                "Steam"
                {
                    "language" "swedish"
                }
                "Steamsteamglobal"
                {
                    "language" "swedish"
                }
            }
        }
    }
}
VDF
  ); then
    record_change "Set Swedish as Steam's initial interface language."
  else
    warn "Could not set Steam's initial language. Select Svenska in Steam settings."
  fi
}

install_steam() {
  [[ "$INSTALL_STEAM" == "1" ]] || {
    log "Steam installation is disabled."
    return 0
  }

  # Installed first: Steam needs some 32-bit Vulkan driver, and unattended
  # pacman would otherwise pick the first one it offers, whatever the GPU.
  local -a drivers=()
  mapfile -t drivers < <(vulkan_driver_packages)
  if ((${#drivers[@]})); then
    log "Installing the Vulkan driver for Steam: ${drivers[*]}."
    if pacman_install_optional "${drivers[@]}"; then
      record_change "Installed the Vulkan driver packages: ${drivers[*]}."
    fi
    if [[ " ${drivers[*]} " == *" nvidia-utils "* ]] &&
      ! package_installed nvidia && ! package_installed nvidia-dkms &&
      ! package_installed nvidia-open && ! package_installed nvidia-open-dkms; then
      warn "An NVIDIA GPU was found, but no NVIDIA kernel module package (nvidia-open, nvidia-open-dkms, ...). Install the one that fits your card and kernel; see https://wiki.archlinux.org/title/NVIDIA."
    fi
  else
    warn "Could not tell which GPU this is (no lspci output); pacman picks Steam's Vulkan driver. Set VULKAN_DRIVER_PACKAGES to choose."
  fi

  log "Installing Steam from multilib."
  if pacman_install_optional steam; then
    record_change "Installed Steam."
    seed_steam_language
  fi
}

set_systemd_user_service() {
  local service="$1"
  local user_id
  user_id="$(id -u)"
  if [[ -d "/run/user/$user_id" ]]; then
    if env XDG_RUNTIME_DIR="/run/user/$user_id" systemctl --user enable --now "$service"; then
      return 0
    fi
    warn "Could not enable and start user service $service now."
  else
    if systemctl --user enable "$service"; then
      warn "Enabled $service for user autostart, but could not start it now because /run/user/$user_id does not exist."
      return 0
    fi
    warn "Could not enable user service $service."
  fi

  return 1
}

# Shared search order for installation and unprivileged verification.
LIMINE_CANDIDATES=(
  "$LIMINE_CONF_PATH"
  /boot/limine.conf /boot/limine/limine.conf /boot/EFI/limine/limine.conf /boot/EFI/arch-limine/limine.conf /boot/EFI/BOOT/limine.conf
  /efi/limine.conf /efi/limine/limine.conf /efi/EFI/limine/limine.conf /efi/EFI/arch-limine/limine.conf /efi/EFI/BOOT/limine.conf
  /boot/efi/limine.conf /boot/efi/limine/limine.conf /boot/efi/EFI/limine/limine.conf /boot/efi/EFI/arch-limine/limine.conf /boot/efi/EFI/BOOT/limine.conf
)

# Finds limine.conf (on the ESP, which may be root-only, hence sudo) and
# whether limine-entry-tool manages its entries. Sets LIMINE_CONF and
# LIMINE_ENTRY_TOOL; fails if there's no limine.conf.
find_limine_conf() {
  if have_command limine-entry-tool || [[ -x /usr/lib/limine/limine-entry-tool ]]; then
    LIMINE_ENTRY_TOOL=1
  fi
  [[ -z "$LIMINE_CONF" ]] || return 0

  local candidate
  for candidate in "${LIMINE_CANDIDATES[@]}"; do
    [[ -n "$candidate" ]] || continue
    if run_sudo test -f "$candidate"; then
      LIMINE_CONF="$candidate"
      log "Limine config: $LIMINE_CONF$( ((LIMINE_ENTRY_TOOL)) && printf ' (entries managed by limine-entry-tool)')"
      return 0
    fi
  done
  return 1
}

# True if the space-separated options $1 contain option $2.
kernel_cmdline_has() {
  [[ " $1 " == *" $2 "* ]]
}

# limine-entry-tool takes the kernel options from /etc/kernel/cmdline. If
# there's none yet, it's started from the running kernel's options.
ensure_kernel_cmdline_file() {
  [[ -f /etc/kernel/cmdline ]] && return 0

  local current option kept=()
  current="$(</proc/cmdline)"
  if [[ "$current" == *.snapshots* ]]; then
    warn "This system was booted from a snapshot, so its kernel options can't be copied to /etc/kernel/cmdline. Boot normally and re-run the script."
    return 1
  fi
  for option in $current; do
    case "$option" in
      BOOT_IMAGE=* | initrd=*) ;;
      *) kept+=("$option") ;;
    esac
  done
  printf '%s\n' "${kept[*]}" | write_system_file /etc/kernel/cmdline 0644
  record_change "Created /etc/kernel/cmdline from the running kernel's options."
}

# Adds kernel options to the Limine boot entries: to /etc/kernel/cmdline
# when limine-entry-tool manages them (applied by apply_boot_changes), else
# to every cmdline line in limine.conf. Options already there are skipped.
add_kernel_options() {
  local -a wanted=("$@")
  local option
  for option in "${wanted[@]}"; do
    kernel_cmdline_has "${KERNEL_OPTIONS_WANTED[*]}" "$option" || KERNEL_OPTIONS_WANTED+=("$option")
  done
  if ! find_limine_conf; then
    warn "Limine's limine.conf was not found (set LIMINE_CONF_PATH), so these kernel options were not added: ${wanted[*]}. Add them to your boot loader yourself."
    return 1
  fi

  local missing=()
  if ((LIMINE_ENTRY_TOOL)); then
    # A KERNEL_CMDLINE[default] setting replaces /etc/kernel/cmdline.
    local setting
    setting="$(run_sudo grep -lE '^[[:space:]]*KERNEL_CMDLINE\[default\]\+?=' /etc/default/limine /etc/limine-entry-tool.d/*.conf 2>/dev/null | head -n 1 || true)"
    if [[ -n "$setting" ]]; then
      warn "$setting sets KERNEL_CMDLINE[default], so limine-entry-tool ignores /etc/kernel/cmdline; add these kernel options there yourself: ${wanted[*]}."
      return 1
    fi
    ensure_kernel_cmdline_file || return 1
    local current
    current="$(tr '\n' ' ' </etc/kernel/cmdline)"
    for option in "${wanted[@]}"; do
      kernel_cmdline_has "$current" "$option" || missing+=("$option")
    done
    ((${#missing[@]})) || return 0
    printf '%s %s\n' "$(sed 's/[[:space:]]*$//' <<<"$current")" "${missing[*]}" |
      write_system_file /etc/kernel/cmdline 0644
    KERNEL_ENTRIES_STALE=1
    record_change "Added kernel options to /etc/kernel/cmdline: ${missing[*]}."
    return 0
  fi

  local tmp
  tmp="$(mktemp)"
  run_sudo cat "$LIMINE_CONF" >"$tmp"
  awk -v wanted="${wanted[*]}" '
    BEGIN { n = split(wanted, opts, " ") }
    tolower($0) ~ /^[[:space:]]*(kernel_)?cmdline:/ {
      line = $0
      for (i = 1; i <= n; i++) {
        if ((" " line " ") !~ (" " opts[i] " ")) line = line " " opts[i]
      }
      print line
      next
    }
    { print }
  ' "$tmp" >"$tmp.new"
  if files_identical "$tmp" "$tmp.new"; then
    rm -f "$tmp" "$tmp.new"
    return 0
  fi
  if ! grep -qiE '^[[:space:]]*(kernel_)?cmdline:' "$tmp.new"; then
    rm -f "$tmp" "$tmp.new"
    warn "$LIMINE_CONF has no cmdline lines, so these kernel options were not added: ${wanted[*]}."
    return 1
  fi
  write_system_file "$LIMINE_CONF" 0644 <"$tmp.new"
  rm -f "$tmp" "$tmp.new"
  record_change "Added kernel options to the entries in $LIMINE_CONF: ${wanted[*]}."
}

# Prints the mkinitcpio config that sets HOOKS last: drop-ins in
# /etc/mkinitcpio.conf.d/ are read after mkinitcpio.conf.
mkinitcpio_hooks_file() {
  local file found=""
  for file in /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf; do
    [[ -f "$file" ]] && grep -qE '^HOOKS=' "$file" && found="$file"
  done
  [[ -n "$found" ]] || return 1
  printf '%s\n' "$found"
}

# Adds hook $1 to mkinitcpio's HOOKS, right after the first of the hooks
# that follow that's present (or at the end). The initramfs is rebuilt by
# apply_boot_changes.
add_mkinitcpio_hook() {
  local hook="$1"
  shift
  local file
  if ! have_command mkinitcpio; then
    warn "mkinitcpio isn't installed, so the $hook hook was not added; add it to your initramfs yourself."
    return 1
  fi
  file="$(mkinitcpio_hooks_file)" || {
    warn "No HOOKS= line was found in /etc/mkinitcpio.conf or /etc/mkinitcpio.conf.d/; add the $hook hook yourself."
    return 1
  }

  local line
  line="$(grep -E '^HOOKS=' "$file" | tail -n 1)"
  if [[ ! "$line" =~ ^HOOKS=\(([^\)]*)\)[[:space:]]*$ ]]; then
    warn "Could not read the HOOKS line in $file; add the $hook hook yourself."
    return 1
  fi
  local -a hooks=() updated=()
  read -r -a hooks <<<"${BASH_REMATCH[1]}"

  local existing anchor="" candidate
  for existing in "${hooks[@]}"; do
    [[ "$existing" == "$hook" ]] && return 0
  done
  for candidate in "$@"; do
    for existing in "${hooks[@]}"; do
      [[ "$existing" == "$candidate" ]] && { anchor="$candidate"; break 2; }
    done
  done

  local inserted=0
  for existing in "${hooks[@]}"; do
    updated+=("$existing")
    if [[ "$existing" == "$anchor" ]] && ((!inserted)); then
      updated+=("$hook")
      inserted=1
    fi
  done
  ((inserted)) || updated+=("$hook")

  backup_system_path "$file"
  run_sudo sed -i -E "s|^HOOKS=\\([^)]*\\)[[:space:]]*\$|HOOKS=(${updated[*]})|" "$file"
  INITRAMFS_STALE=1
  record_change "Added the $hook hook to HOOKS in $file."
}

# True if the initramfs is systemd-based (the "systemd" hook): some hooks
# have an sd- variant for it.
uses_systemd_initramfs() {
  local file
  file="$(mkinitcpio_hooks_file)" || return 1
  grep -E '^HOOKS=' "$file" | tail -n 1 | grep -qE '[( ]systemd[ )]'
}

configure_plymouth() {
  [[ "$CONFIGURE_PLYMOUTH" == "1" ]] || {
    log "Plymouth setup is disabled."
    return 0
  }

  log "Installing and configuring the Plymouth boot splash."
  pacman_install_optional plymouth || return 0

  add_mkinitcpio_hook plymouth systemd udev base || true
  if [[ "$(plymouth-set-default-theme 2>/dev/null)" == "$PLYMOUTH_THEME" ]]; then
    log "The Plymouth theme is already $PLYMOUTH_THEME."
  elif run_sudo plymouth-set-default-theme "$PLYMOUTH_THEME"; then
    # The theme is copied into the initramfs.
    INITRAMFS_STALE=1
    record_change "Set the Plymouth theme to $PLYMOUTH_THEME."
  else
    warn "Could not set the Plymouth theme to $PLYMOUTH_THEME."
  fi
  add_kernel_options quiet splash || true
}

# Rebuilds the initramfs (and with limine-entry-tool, Limine's entries)
# once, after the boot steps changed mkinitcpio's config or the kernel
# options.
apply_boot_changes() {
  ((INITRAMFS_STALE || KERNEL_ENTRIES_STALE)) || return 0

  # Snapshot setup runs under ||, so errexit alone cannot stop it from
  # removing old boot entries after an unsuccessful rebuild.
  local -a rebuild
  if ((KERNEL_ENTRIES_STALE)) || { ((LIMINE_ENTRY_TOOL)) && have_command limine-update; }; then
    rebuild=(limine-update)
  else
    rebuild=(mkinitcpio -P)
  fi

  have_command "${rebuild[0]}" ||
    die "Boot rebuild required but ${rebuild[0]} is missing. Do not reboot. Restore the tool and run sudo ${rebuild[*]} successfully before continuing. Log: $LOG_FILE"
  log "Rebuilding boot files (${rebuild[*]})."
  run_sudo "${rebuild[@]}" ||
    die "Boot rebuild failed. Do not reboot. Review $LOG_FILE, fix the error and run sudo ${rebuild[*]} successfully before continuing. System backups: $SYSTEM_BACKUP_ROOT"
  record_change "Rebuilt boot files (${rebuild[*]})."
  INITRAMFS_STALE=0
  KERNEL_ENTRIES_STALE=0
}

disable_hardware_watchdog() {
  [[ "$DISABLE_HARDWARE_WATCHDOG" == "1" ]] || {
    log "Hardware watchdog disabling is disabled."
    return 0
  }

  if [[ -n "$WATCHDOG_MODULES_TO_BLACKLIST" ]]; then
    local module blacklist_lines=""
    for module in $WATCHDOG_MODULES_TO_BLACKLIST; do
      blacklist_lines+="blacklist $module"$'\n'
    done
    local blacklist_file=/etc/modprobe.d/watchdog-blacklist.conf tmp
    tmp="$(mktemp)"
    printf '%s' "$blacklist_lines" >"$tmp"
    if run_sudo test -f "$blacklist_file" && files_identical "$tmp" "$blacklist_file"; then
      log "Hardware watchdog modules are already blacklisted: $WATCHDOG_MODULES_TO_BLACKLIST."
    else
      write_system_file "$blacklist_file" 0644 <"$tmp"
      # The initramfs carries a copy of modprobe.d.
      INITRAMFS_STALE=1
      log "Blacklisted hardware watchdog modules: $WATCHDOG_MODULES_TO_BLACKLIST."
      record_change "Blacklisted hardware watchdog modules ($WATCHDOG_MODULES_TO_BLACKLIST) in /etc/modprobe.d/watchdog-blacklist.conf. Takes effect on next boot — blacklisting doesn't unload an already-loaded module."
    fi
    rm -f "$tmp"
  fi

  add_kernel_options nowatchdog || true
}

clone_or_update_git_repo() {
  local repo_url="$1"
  local repo_dir="$2"
  local branch="${3:-}"

  mkdir -p "$(dirname "$repo_dir")"

  if [[ -d "$repo_dir/.git" ]]; then
    local current_url
    current_url="$(git -C "$repo_dir" config --get remote.origin.url || true)"
    if [[ "$current_url" != "$repo_url" ]]; then
      warn "$repo_dir has origin $current_url, not $repo_url. Backing it up and cloning fresh."
      backup_user_path "$repo_dir"
      safe_rm_rf "$repo_dir"
      if [[ -n "$branch" ]]; then
        git clone --branch "$branch" "$repo_url" "$repo_dir"
      else
        git clone "$repo_url" "$repo_dir"
      fi
    else
      log "Updating repository at $repo_dir."
      git -C "$repo_dir" fetch --prune
      if [[ -n "$branch" ]]; then
        git -C "$repo_dir" checkout -f "$branch"
        git -C "$repo_dir" reset --hard "origin/$branch"
      else
        git -C "$repo_dir" pull --ff-only
      fi
    fi
  elif [[ -e "$repo_dir" ]]; then
    warn "$repo_dir exists but is not a git repository. Backing it up and cloning fresh."
    backup_user_path "$repo_dir"
    safe_rm_rf "$repo_dir"
    if [[ -n "$branch" ]]; then
      git clone --branch "$branch" "$repo_url" "$repo_dir"
    else
      git clone "$repo_url" "$repo_dir"
    fi
  else
    log "Cloning $repo_url to $repo_dir."
    if [[ -n "$branch" ]]; then
      git clone --branch "$branch" "$repo_url" "$repo_dir"
    else
      git clone "$repo_url" "$repo_dir"
    fi
  fi
}

# Folders open in Luciole, and apps that ask the desktop to show a file
# (org.freedesktop.FileManager1, e.g. a browser's "Show in folder") get
# Luciole too. Luciole is already the file chooser under Umbriel:
# xdg-desktop-portal-umbriel's umbriel-portals.conf prefers it.
configure_file_manager() {
  local service_src="/usr/share/dbus-1/services/dev.noctalia.luciole.FileManager1.service"
  local service_dest="$HOME/.local/share/dbus-1/services/org.freedesktop.FileManager1.service"

  if have_command xdg-mime; then
    if xdg-mime default "$FILE_MANAGER_DESKTOP_ID" inode/directory; then
      record_change "Set $FILE_MANAGER_DESKTOP_ID as the app for folders."
    else
      warn "Could not set $FILE_MANAGER_DESKTOP_ID as the app for folders."
    fi
  else
    warn "xdg-mime was not found; folders may not open in Luciole."
  fi

  # A user service file of the same bus name wins over the system ones, such
  # as Nautilus' if it's still installed.
  if [[ -f "$service_src" ]]; then
    write_user_file "$service_dest" 0644 <"$service_src"
    record_change "Made Luciole the file manager other apps use to show files ($service_dest)."
  else
    warn "Luciole's FileManager1 D-Bus service ($service_src) was not found; other apps' \"show in folder\" may not open Luciole."
  fi
}

install_lact() {
  [[ "$INSTALL_LACT" == "1" ]] || {
    log "LACT installation is disabled."
    return 0
  }

  pacman_install_optional lact || return 0
  record_change "Installed LACT for AMD/Nvidia/Intel GPU control."

  [[ "$ENABLE_LACT_SERVICE" == "1" ]] || {
    log "LACT service (lactd) autostart is disabled."
    return 0
  }

  if run_sudo systemctl enable --now lactd.service; then
    record_change "Enabled and started the lactd service."
  else
    warn "Could not enable and start lactd.service."
  fi
}

# Ordinary apps share one optional transaction each. A failed package warns
# through the existing helper and leaves the next app free to install.
install_optional_app() {
  local manager="$1" enabled="$2" package="$3" label="$4" note="${5:-}"
  if [[ "$enabled" != 1 ]]; then
    log "$label installation is disabled."
    return 0
  fi

  case "$manager" in
    pacman)
      log "Installing $label ($package)."
      pacman_install_optional "$package" || return 0
      ;;
    aur)
      log "Installing $label ($package) from the AUR."
      aur_install_optional "$package" || return 0
      ;;
    *) die "Unknown package manager for $label: $manager" ;;
  esac
  record_change "Installed $label ($package).${note:+ $note}"
}

install_desktop_packages() {
  local packages=()
  read -r -a packages <<<"$UMBRIEL_PACKAGES"
  packages+=("$LUCIOLE_PACKAGE")

  log "Installing Umbriel, its portal and Luciole."
  pacman_install "${packages[@]}"

  have_command umbriel || die "Umbriel was not installed ('umbriel' isn't in PATH)."
  have_command luciole || die "Luciole was not installed ('luciole' isn't in PATH)."
  if [[ ! -f "/usr/share/wayland-sessions/$DESKTOP_SESSION_NAME.desktop" ]]; then
    warn "No $DESKTOP_SESSION_NAME.desktop in /usr/share/wayland-sessions, so the login screen may not offer Umbriel."
  fi

  record_change "Installed Umbriel, xdg-desktop-portal-umbriel and Luciole."
}

install_noctalia_packages() {
  # The greeter is only needed for the login screen (ENABLE_GREETD).
  if [[ "$ENABLE_GREETD" != "1" ]]; then
    log "Installing Noctalia (login screen disabled, so not Noctalia Greeter)."
    pacman_install "$NOCTALIA_PACKAGE"
    have_command noctalia || die "Noctalia was installed, but 'noctalia' was not found in PATH."
    record_change "Installed Noctalia."
    return 0
  fi

  log "Installing Noctalia and Noctalia Greeter."
  pacman_install "$NOCTALIA_PACKAGE" "$NOCTALIA_GREETER_PACKAGE" greetd

  have_command noctalia || die "Noctalia was installed, but 'noctalia' was not found in PATH."

  if [[ -z "$NOCTALIA_GREETER_SESSION_BIN" ]]; then
    NOCTALIA_GREETER_SESSION_BIN="$(command -v noctalia-greeter-session || true)"
  fi

  [[ -n "$NOCTALIA_GREETER_SESSION_BIN" && -x "$NOCTALIA_GREETER_SESSION_BIN" ]] || die "Noctalia Greeter was installed, but noctalia-greeter-session was not found or is not executable."

  record_change "Installed Noctalia and Noctalia Greeter."
}

clone_or_update_config_repo() {
  if [[ "$CONFIG_SOURCE_DIR_WAS_SET" == "1" ]]; then
    log "Using the configs in $CONFIG_SOURCE_DIR (no download)."
    return 0
  fi

  clone_or_update_git_repo "$CONFIG_REPO_URL" "$CONFIG_REPO_DIR" "$CONFIG_REPO_BRANCH"
  CONFIG_SOURCE_DIR="$CONFIG_REPO_DIR"
  resolve_config_files
  record_change "Cloned or updated config repository $CONFIG_REPO_URL branch $CONFIG_REPO_BRANCH."
}

verify_config_source() {
  [[ -d "$CONFIG_FILES_DIR" ]] || die "Config source directory does not exist: $CONFIG_FILES_DIR"

  local missing=()
  [[ -f "$CONFIG_FILES_DIR/alacritty/alacritty.toml" ]] || missing+=("alacritty/alacritty.toml")
  [[ -f "$CONFIG_FILES_DIR/umbriel/config.toml" ]] || missing+=("umbriel/config.toml")
  [[ -f "$CONFIG_FILES_DIR/luciole/config.toml" ]] || missing+=("luciole/config.toml")
  [[ -f "$CONFIG_FILES_DIR/noctalia/$NOCTALIA_CONFIG_FILE" ]] || missing+=("noctalia/$NOCTALIA_CONFIG_FILE")
  [[ -d "$CONFIG_FILES_DIR/wallpapers" ]] || missing+=("wallpapers/")

  if ((${#missing[@]})); then
    die "Config source $CONFIG_FILES_DIR is missing required content: ${missing[*]}"
  fi

  log "Verified config source contains alacritty/, umbriel/, luciole/, noctalia/$NOCTALIA_CONFIG_FILE, and wallpapers/."
}

# Build the complete update before touching live files. Each replacement is
# prepared beside its destination so the final rename stays on one filesystem.
CONFIG_STAGE=""
declare -a CONFIG_SOURCES=() CONFIG_TARGETS=() CONFIG_SLOTS=()
CONFIG_UPDATED=0
CONFIG_COMMITTED=0

cleanup_config_update() {
  local i slot target
  for ((i=${#CONFIG_SLOTS[@]}-1; i>=0; i--)); do
    slot="${CONFIG_SLOTS[i]}"
    target="${CONFIG_TARGETS[i]}"
    # A missing new file after preparation means the rename happened.
    if ((!CONFIG_COMMITTED)) && [[ -f "$slot/ready" && ! -e "$slot/new" ]]; then
      if [[ -e "$slot/previous" ]]; then
        mv -fT -- "$slot/previous" "$target" || {
          warn "Could not restore $target. Previous file retained in $slot."
          continue
        }
      else
        rm -f -- "$target" || warn "Could not remove newly installed $target."
      fi
      log "Rolled back $target."
    fi
    rm -rf -- "${slot:?}" || warn "Could not clean up $slot."
  done
  rm -rf -- "${CONFIG_STAGE:?}" || warn "Could not clean up $CONFIG_STAGE."
}

plan_config_tree() {
  local name="$1" source="$2" dest="$3" file target before="${#CONFIG_TARGETS[@]}"
  local list="$CONFIG_STAGE/files" staged_hash installed_hash
  find "$source" -type f -print0 | sort -z >"$list"
  while IFS= read -r -d '' file; do
    target="$dest/${file#"$source"/}"
    [[ "$(realpath -m -- "$target")" == "$HOME/"* && ! -L "$target" ]] ||
      die "Refusing to replace a symlink or file outside your home: $target"
    if [[ -e "$target" ]]; then
      [[ -f "$target" ]] || die "Expected a regular file at $target."
      staged_hash="$(sha256sum <"$file")"
      installed_hash="$(sha256sum <"$target")"
      if [[ "$staged_hash" == "$installed_hash" ]]; then
        continue
      fi
    fi
    CONFIG_SOURCES+=("$file")
    CONFIG_TARGETS+=("$target")
  done <"$list"
  if ((${#CONFIG_TARGETS[@]} == before)); then
    log "$name unchanged."
  else
    CONFIG_UPDATED=$((CONFIG_UPDATED + 1))
    log "$name ready to update ($((${#CONFIG_TARGETS[@]} - before)) file(s))."
  fi
}

apply_config_update() {
  local i target slot backups=0
  for i in "${!CONFIG_TARGETS[@]}"; do
    target="${CONFIG_TARGETS[i]}"
    mkdir -p -- "${target%/*}"
    slot="$(mktemp -d -- "${target%/*}/.umbriel-update.XXXXXXXX")"
    CONFIG_SLOTS+=("$slot")
    cp -a -- "${CONFIG_SOURCES[i]}" "$slot/new"
    if [[ -e "$target" ]]; then
      [[ ! -e "$USER_BACKUP_ROOT$target" ]] || die "Backup already exists for $target in this run."
      backup_user_path "$target"
      backups=$((backups + 1))
      # Keep the original available for immediate rollback, even across mounts.
      ln -- "$target" "$slot/previous" 2>/dev/null || cp -a -- "$target" "$slot/previous"
    fi
    touch "$slot/ready"
  done

  for i in "${!CONFIG_TARGETS[@]}"; do
    mv -fT -- "${CONFIG_SLOTS[i]}/new" "${CONFIG_TARGETS[i]}" ||
      die "Could not activate ${CONFIG_TARGETS[i]}. Rolling back configuration updates."
    record_change "Updated ${CONFIG_TARGETS[i]}."
  done
  CONFIG_COMMITTED=1
  log "Configuration groups updated: $CONFIG_UPDATED. Unchanged: $((5 - CONFIG_UPDATED)). Files backed up: $backups."
}

install_user_configs() {
  local wallpaper_dir noctalia_dir cache unsupported
  wallpaper_dir="$(localized_pictures_dir)/$WALLPAPER_SUBDIR"
  noctalia_dir="$HOME/$NOCTALIA_CONFIG_RELATIVE_DIR"
  cache="$HOME/.cache/arch-umbriel-setup/wallpapers.sha256"
  CONFIG_SOURCES=() CONFIG_TARGETS=() CONFIG_SLOTS=()
  CONFIG_UPDATED=0 CONFIG_COMMITTED=0
  CONFIG_STAGE="$(mktemp -d)"
  trap 'cleanup_config_update; stop_progress' EXIT

  [[ "$NOCTALIA_CONFIG_FILE" != */* ]] || die "Expected a Noctalia settings filename."
  cp -a -- "$CONFIG_FILES_DIR"/{alacritty,umbriel} "$CONFIG_STAGE/"
  # Never edit through a repository link while preparing machine overrides.
  unsupported="$(find "$CONFIG_STAGE" ! -type d ! -type f -print -quit)"
  [[ -z "$unsupported" ]] || die "Expected a regular config file or directory: $unsupported"
  mkdir "$CONFIG_STAGE"/{luciole,noctalia}
  install -m 0644 "$CONFIG_FILES_DIR/luciole/config.toml" "$CONFIG_STAGE/luciole/config.toml"
  install -m 0644 "$CONFIG_FILES_DIR/noctalia/$NOCTALIA_CONFIG_FILE" "$CONFIG_STAGE/noctalia/$NOCTALIA_CONFIG_FILE"
  use_installed_cursor_theme "$CONFIG_STAGE/umbriel"
  configure_noctalia_settings "$CONFIG_STAGE/noctalia/$NOCTALIA_CONFIG_FILE" "$wallpaper_dir"
  stage_wallpapers "$wallpaper_dir" "$cache"
  stage_machine_settings "$CONFIG_STAGE/umbriel"
  validate_user_configs "$CONFIG_STAGE"

  plan_config_tree Alacritty "$CONFIG_STAGE/alacritty" "$HOME/.config/alacritty"
  plan_config_tree Umbriel "$CONFIG_STAGE/umbriel" "$HOME/.config/umbriel"
  plan_config_tree Luciole "$CONFIG_STAGE/luciole" "$HOME/.config/luciole"
  plan_config_tree Noctalia "$CONFIG_STAGE/noctalia" "$noctalia_dir"
  if [[ -d "$CONFIG_STAGE/wallpapers" ]]; then
    plan_config_tree Wallpapers "$CONFIG_STAGE/wallpapers" "$wallpaper_dir"
  else
    log "Wallpapers unchanged (verified cached checksums)."
  fi

  apply_config_update
  if [[ -f "$CONFIG_STAGE/checksums" ]]; then
    # The cache is disposable. A failed write just causes extraction next time.
    mkdir -p "${cache%/*}" && mv -fT "$CONFIG_STAGE/checksums" "$cache" ||
      warn "Could not cache wallpaper checksums."
  fi
  cleanup_config_update
  trap 'stop_progress' EXIT
  enable_noctalia_plugins
  hide_qt_tool_launchers
}

# ProtonUp-Qt needs qt6-tools, which adds launchers for Qt's developer tools
# (Assistant, Designer, Linguist, D-Bus Viewer). A hidden entry of the same
# name in the user's applications folder keeps them out of app launchers;
# the tools stay installed. An existing file there is the user's and is
# left alone.
hide_qt_tool_launchers() {
  local name file
  for name in assistant designer linguist qdbusviewer; do
    [[ -f "/usr/share/applications/$name.desktop" ]] || continue
    file="$HOME/.local/share/applications/$name.desktop"
    [[ -e "$file" ]] && continue
    printf '[Desktop Entry]\nType=Application\nName=%s\nHidden=true\n' "$name" | write_user_file "$file" 0644
    record_change "Hid the $name launcher (from qt6-tools, which ProtonUp-Qt needs)."
  done
}

# The plugin ids in the [plugins] table's enabled list of a Noctalia
# settings file, one per line.
noctalia_plugin_ids() {
  awk '
    /^[[:space:]]*\[/ { in_plugins = ($0 ~ /^[[:space:]]*\[plugins\][[:space:]]*$/); grab = 0 }
    in_plugins && /^[[:space:]]*enabled[[:space:]]*=/ { grab = 1 }
    grab { print; if (/\]/) grab = 0 }
  ' "$1" | grep -o '"[^"]*"' | tr -d '"'
}

# The repo's settings.toml lists the plugins to enable, but Noctalia isn't
# documented to download a listed plugin by itself, so each one is enabled
# through Noctalia (which downloads it if needed). That needs Noctalia
# running, as when the script is run from the desktop; otherwise the
# command is listed in the next steps.
enable_noctalia_plugins() {
  local settings="$CONFIG_FILES_DIR/noctalia/$NOCTALIA_CONFIG_FILE" id
  local -a ids=()
  mapfile -t ids < <(noctalia_plugin_ids "$settings")
  ((${#ids[@]})) || return 0

  if ! have_command noctalia || ! timeout 10 noctalia msg plugins list >/dev/null 2>&1; then
    NOCTALIA_PLUGINS_PENDING=("${ids[@]}")
    log "Noctalia isn't running, so its plugins are enabled after you log in (see the next steps)."
    return 0
  fi

  for id in "${ids[@]}"; do
    if timeout 120 noctalia msg plugins enable "$id" >/dev/null 2>&1; then
      record_change "Enabled the Noctalia plugin $id."
    else
      warn "Could not enable the Noctalia plugin $id (run: noctalia msg plugins enable $id)."
    fi
  done
}

# Use the connector reported by DRM before the first Umbriel session.
odyssey_connector() {
  local connector
  for connector in /sys/class/drm/card*-*; do
    [[ -r "$connector/status" && -r "$connector/edid" ]] || continue
    [[ "$(<"$connector/status")" == connected ]] || continue
    grep -aFq 'Odyssey G73SH' "$connector/edid" || continue
    printf '%s\n' "${connector#*/card*-}"
    return 0
  done
  return 1
}

# Validate with this machine's optional inputs. The planner only installs
# regular files, so these temporary links never replace local settings.
stage_machine_settings() {
  local dir="$1" path
  mkdir -p "$dir/cfg"
  for path in cfg/machine.toml outputs.toml noctalia-shaders.toml noctalia-shaders; do
    [[ -e "$HOME/.config/umbriel/$path" ]] || continue
    rm -rf -- "${dir:?}/$path"
    ln -s "$HOME/.config/umbriel/$path" "$dir/$path"
  done

  local output
  for path in cfg/machine.toml outputs.toml; do
    [[ ! -e "$dir/$path" && ! -L "$dir/$path" && ! -L "$HOME/.config/umbriel/$path" ]] || return 0
  done
  output="$(odyssey_connector)" || return 0
  cat >"$dir/outputs.toml" <<EOF
[output."$output"]
mode = "3840x2160@164.989"
position = [0, 0]
scale = 1.5
hdr = "off"
sdr_white = 1000
EOF
}

cursor_theme_installed() {
  local dir
  for dir in "$HOME/.local/share/icons" "$HOME/.icons" /usr/local/share/icons /usr/share/icons; do
    [[ -d "$dir/$1/cursors" ]] && return 0
  done
  return 1
}

# Switches to FALLBACK_CURSOR_THEME when GTK_CURSOR_THEME isn't installed,
# so the desktop doesn't name a theme that doesn't exist, then makes the
# deployed Umbriel config name the theme in use: here, and in the
# environment and GTK settings written after this.
use_installed_cursor_theme() {
  if ! cursor_theme_installed "$GTK_CURSOR_THEME"; then
    warn "Cursor theme $GTK_CURSOR_THEME is not installed; using $FALLBACK_CURSOR_THEME instead. Re-run with the McMojave cursors selected to get it back."
    GTK_CURSOR_THEME="$FALLBACK_CURSOR_THEME"
  fi
  [[ "$GTK_CURSOR_THEME" != "$REPO_CURSOR_THEME" ]] || return 0

  local file
  while IFS= read -r file; do
    sed -i "s|^theme = \"$REPO_CURSOR_THEME\"\$|theme = \"$GTK_CURSOR_THEME\"|" "$file"
  done < <(grep -rlFx "theme = \"$REPO_CURSOR_THEME\"" "$1" 2>/dev/null || true)
}

validate_user_configs() {
  local dir="$1" app output
  local -a args
  # A minimal configs-only host may lack Python or the desktop applications.
  if have_command python3 && python3 -I -c 'import tomllib' 2>/dev/null; then
    python3 -I - "$dir" <<'PY' || die "Invalid staged TOML. No configurations were deployed."
import pathlib, sys, tomllib
root = pathlib.Path(sys.argv[1])
for path in root.rglob("*.toml"):
    if path.is_relative_to(root / "wallpapers"):
        continue
    with path.open("rb") as stream:
        try:
            data = tomllib.load(stream)
            if path == root / "umbriel/config.toml":
                for name in data.get("include", {}).get("files", []):
                    if not (path.parent / name).is_file():
                        sys.exit(f"Missing required Umbriel include: {name}")
        except tomllib.TOMLDecodeError as error:
            sys.exit(f"{path.relative_to(root)}: {error}")
PY
  else
    warn "Python tomllib unavailable. Only installed application validators will run."
  fi
  for app in umbriel luciole noctalia; do
    have_command "$app" || continue
    case "$app" in
      umbriel) args=(-c "$dir/umbriel/config.toml") ;;
      luciole) args=("$dir/luciole/config.toml") ;;
      noctalia) args=("$dir/noctalia/$NOCTALIA_CONFIG_FILE") ;;
    esac
    if ! output="$("$app" config validate "${args[@]}" 2>&1)"; then
      die "$app rejected the staged configuration. No configurations were deployed. $output"
    fi
    log "$app config is valid."
  done
}

localized_pictures_dir() {
  if [[ -n "$WALLPAPER_PARENT_DIR" ]]; then
    printf '%s\n' "$WALLPAPER_PARENT_DIR"
    return 0
  fi

  local xdg_pictures=""
  if have_command xdg-user-dir; then
    xdg_pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
  fi

  if [[ -n "$xdg_pictures" && "$xdg_pictures" != "$HOME" ]]; then
    printf '%s\n' "$xdg_pictures"
    return 0
  fi

  local user_locale="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}"
  case "$user_locale" in
    sv_SE*|sv_*)
      printf '%s\n' "$HOME/Bilder"
      ;;
    *)
      printf '%s\n' "$HOME/Pictures"
      ;;
  esac
}

stage_wallpapers() {
  local dest="$1" cache="$2" source="$CONFIG_FILES_DIR/wallpapers"
  local archive="$source/$WALLPAPER_ARCHIVE_NAME" dir="$CONFIG_STAGE/wallpapers" digest unsupported
  if [[ -f "$archive" ]]; then
    digest="$(sha256sum <"$archive")"
    if [[ -f "$cache" && -f "$dest/$NOCTALIA_WALLPAPER_FILE" ]] &&
      [[ "$(head -n 1 "$cache")" == "# $digest" ]] &&
      (cd "$dest" && sha256sum --check --strict --status "$cache") 2>/dev/null; then
      return 0
    fi

    log "Extracting $WALLPAPER_ARCHIVE_NAME for comparison."
    mkdir "$dir"
    tar -xf "$archive" -C "$dir"
    # The comment identifies the archive. Relative paths let sha256sum verify
    # every deployed image, even if the configured Pictures directory moves.
    (
      cd "$dir"
      printf '# %s\n' "$digest"
      find . -type f -print0 | sort -z | xargs -0 -r sha256sum --
    ) >"$CONFIG_STAGE/checksums"
  else
    cp -a -- "$source" "$dir"
  fi
  unsupported="$(find "$dir" ! -type d ! -type f -print -quit)"
  [[ -z "$unsupported" ]] || die "Expected a regular wallpaper file or directory: $unsupported"
  [[ -f "$dir/$NOCTALIA_WALLPAPER_FILE" ]] || die "Missing configured wallpaper: $NOCTALIA_WALLPAPER_FILE"
}

detect_connected_outputs() {
  local status_file
  local output

  for status_file in /sys/class/drm/card*-*/status; do
    [[ -r "$status_file" ]] || continue
    [[ "$(cat "$status_file")" == "connected" ]] || continue
    output="$(basename "$(dirname "$status_file")")"
    output="${output#card*-}"
    [[ -n "$output" ]] || continue
    printf '%s\n' "$output"
  done
}

noctalia_wallpaper_outputs() {
  local output
  local configured_outputs=()
  local detected_outputs=()
  local seen_outputs=()
  local seen

  if [[ -n "$NOCTALIA_WALLPAPER_MONITORS" ]]; then
    read -r -a configured_outputs <<<"$NOCTALIA_WALLPAPER_MONITORS"
  fi
  mapfile -t detected_outputs < <(detect_connected_outputs)

  for output in "${configured_outputs[@]}" "${detected_outputs[@]}"; do
    [[ -n "$output" ]] || continue
    for seen in "${seen_outputs[@]}"; do
      [[ "$seen" == "$output" ]] && continue 2
    done
    seen_outputs+=("$output")
    printf '%s\n' "$output"
  done
}

configure_noctalia_settings() {
  local config_file="$1" wallpaper_dir="$2" wallpaper_path
  local marker_begin="# BEGIN arch-umbriel-setup generated wallpaper settings"
  local marker_end="# END arch-umbriel-setup generated wallpaper settings"
  # The same block, written by the Fedora version (e.g. in a home folder
  # carried over from it).
  local old_marker_begin="# BEGIN fedora-umbriel-setup generated wallpaper settings"
  local old_marker_end="# END fedora-umbriel-setup generated wallpaper settings"
  local tmp
  local output
  local found_output=0

  wallpaper_path="$(toml_escape "$wallpaper_dir/$NOCTALIA_WALLPAPER_FILE")"
  wallpaper_dir="$(toml_escape "$wallpaper_dir")"

  # Copies everything except the previous generated block, and drops blank
  # lines at the end (printed only once something follows them), so the
  # blank line added before the block below doesn't pile up on every re-run.
  tmp="$config_file.new"
  awk -v marker_begin="$marker_begin" -v marker_end="$marker_end" \
    -v old_marker_begin="$old_marker_begin" -v old_marker_end="$old_marker_end" '
    $0 == marker_begin || $0 == old_marker_begin { skipping = 1; next }
    $0 == marker_end || $0 == old_marker_end { skipping = 0; next }
    skipping { next }
    /^[[:space:]]*$/ { blank++; next }
    { while (blank > 0) { print ""; blank-- } print }
  ' "$config_file" >"$tmp"

  [[ ! -s "$tmp" ]] || printf '\n' >>"$tmp"

  cat >>"$tmp" <<EOF
$marker_begin
[wallpaper]
directory = "$wallpaper_dir"

    [wallpaper.default]
    path = "$wallpaper_path"

    [wallpaper.last]
    path = "$wallpaper_path"
EOF

  while IFS= read -r output; do
    [[ -n "$output" ]] || continue
    found_output=1
    cat >>"$tmp" <<EOF

    [wallpaper.monitors."$(toml_escape "$output")"]
    path = "$wallpaper_path"
EOF
  done < <(noctalia_wallpaper_outputs)

  printf '%s\n' "$marker_end" >>"$tmp"

  if [[ "$found_output" == "0" ]]; then
    warn "No configured or connected monitor names were found; Noctalia wallpaper config will use default and last only."
  fi

  chmod 0644 "$tmp"
  mv -fT "$tmp" "$config_file"
}

configure_user_environment() {
  # XDG_CURRENT_DESKTOP and XDG_SESSION_DESKTOP are left to the compositor:
  # Umbriel sets them, and xdg-desktop-portal picks its portals by them.
  # Written by the Fedora version, e.g. in a home folder carried over:
  # removed so the same variables aren't set by two files.
  local old_environment_file="$HOME/.config/environment.d/10-fedora-umbriel-setup.conf"
  if [[ -f "$old_environment_file" ]]; then
    backup_user_path "$old_environment_file"
    rm -f -- "$old_environment_file"
    record_change "Removed $old_environment_file, replaced by 10-arch-umbriel-setup.conf."
  fi

  write_user_file "$HOME/.config/environment.d/10-arch-umbriel-setup.conf" 0644 <<EOF
MOZ_ENABLE_WAYLAND=1
QT_QPA_PLATFORM=wayland;xcb
QT_WAYLAND_DISABLE_WINDOWDECORATION=1
XKB_DEFAULT_LAYOUT=$XKB_LAYOUT
XCURSOR_THEME=$GTK_CURSOR_THEME
XCURSOR_SIZE=$XCURSOR_SIZE
EOF

  write_user_file "$HOME/.icons/default/index.theme" 0644 <<EOF
[Icon Theme]
Inherits=$GTK_CURSOR_THEME
EOF

  record_change "Configured basic user environment, cursor defaults, and Wayland app settings."
}

upsert_gtk_settings_file() {
  local path="$1"
  local tmp
  mkdir -p "$(dirname "$path")"
  backup_user_path "$path"
  tmp="$(mktemp)"

  if [[ -f "$path" ]]; then
    awk \
      -v gtk_theme="$GTK_THEME_NAME" \
      -v prefer_dark="$GTK_APPLICATION_PREFER_DARK" \
      -v cursor_theme="$GTK_CURSOR_THEME" '
      function emit_missing() {
        if (!seen_theme) print "gtk-theme-name=" gtk_theme
        if (!seen_dark) print "gtk-application-prefer-dark-theme=" prefer_dark
        if (!seen_cursor) print "gtk-cursor-theme-name=" cursor_theme
      }
      BEGIN { in_settings = 0; saw_settings = 0 }
      /^\[Settings\]$/ {
        in_settings = 1
        saw_settings = 1
        print
        next
      }
      /^\[/ {
        if (in_settings) {
          emit_missing()
          in_settings = 0
        }
        print
        next
      }
      in_settings && /^gtk-theme-name=/ {
        print "gtk-theme-name=" gtk_theme
        seen_theme = 1
        next
      }
      in_settings && /^gtk-application-prefer-dark-theme=/ {
        print "gtk-application-prefer-dark-theme=" prefer_dark
        seen_dark = 1
        next
      }
      in_settings && /^gtk-cursor-theme-name=/ {
        print "gtk-cursor-theme-name=" cursor_theme
        seen_cursor = 1
        next
      }
      { print }
      END {
        if (in_settings) {
          emit_missing()
        } else if (!saw_settings) {
          print ""
          print "[Settings]"
          print "gtk-theme-name=" gtk_theme
          print "gtk-application-prefer-dark-theme=" prefer_dark
          print "gtk-cursor-theme-name=" cursor_theme
        }
      }
    ' "$path" >"$tmp"
  else
    cat >"$tmp" <<EOF
[Settings]
gtk-theme-name=$GTK_THEME_NAME
gtk-application-prefer-dark-theme=$GTK_APPLICATION_PREFER_DARK
gtk-cursor-theme-name=$GTK_CURSOR_THEME
EOF
  fi

  chmod 0644 "$tmp"
  install -m 0644 "$tmp" "$path"
  rm -f "$tmp"
}

configure_gtk_dark_mode() {
  upsert_gtk_settings_file "$HOME/.config/gtk-3.0/settings.ini"
  upsert_gtk_settings_file "$HOME/.config/gtk-4.0/settings.ini"

  if [[ "$(gsettings writable org.gnome.desktop.interface color-scheme 2>/dev/null)" == "true" ]]; then
    gsettings set org.gnome.desktop.interface color-scheme "$GTK_COLOR_SCHEME" || warn "Could not set GNOME color-scheme."
  fi

  if [[ "$(gsettings writable org.gnome.desktop.interface gtk-theme 2>/dev/null)" == "true" ]]; then
    gsettings set org.gnome.desktop.interface gtk-theme "$GTK_THEME_NAME" || warn "Could not set GNOME gtk-theme."
  fi

  if [[ "$(gsettings writable org.gnome.desktop.interface cursor-theme 2>/dev/null)" == "true" ]]; then
    gsettings set org.gnome.desktop.interface cursor-theme "$GTK_CURSOR_THEME" || warn "Could not set GNOME cursor-theme."
  fi

  record_change "Configured basic GTK dark-mode and cursor preferences."
}

ensure_greeter_user() {
  if id "$GREETD_USER" >/dev/null 2>&1; then
    log "User '$GREETD_USER' already exists."
    return 0
  fi

  log "Creating system user '$GREETD_USER' for greetd."
  run_sudo useradd \
    --system \
    --no-create-home \
    --home-dir /var/lib/greetd \
    --shell /usr/sbin/nologin \
    "$GREETD_USER"
  record_change "Created system user $GREETD_USER for greetd."
}

# The greeter's state folder belongs to the greetd user. Noctalia Greeter's
# tmpfiles.d entry gives it to PACKAGED_GREETER_USER on every boot, so a
# different GREETD_USER gets a matching override.
configure_greeter_state_dir() {
  local override=/etc/tmpfiles.d/noctalia-greeter.conf

  if [[ "$GREETD_USER" != "$PACKAGED_GREETER_USER" ]]; then
    write_system_file "$override" 0644 <<EOF
# Written by arch-umbriel-setup: the greetd user here is $GREETD_USER.
d /var/lib/noctalia-greeter 0750 $GREETD_USER $GREETD_USER -
EOF
  elif run_sudo test -f "$override" && run_sudo grep -q 'arch-umbriel-setup' "$override"; then
    backup_system_path "$override"
    run_sudo rm -f -- "$override"
    record_change "Removed $override (the greetd user is $PACKAGED_GREETER_USER again)."
  fi

  run_sudo systemd-tmpfiles --create noctalia-greeter.conf ||
    run_sudo install -d -m 0750 -o "$GREETD_USER" -g "$GREETD_USER" /var/lib/noctalia-greeter
  run_sudo chown -R "$GREETD_USER:$GREETD_USER" /var/lib/noctalia-greeter
}

configure_greeter_sync() {
  [[ "$ENABLE_GREETER_PASSWORDLESS_SYNC" == 1 ]] || return 0
  local account
  account="$(id -un)"
  if run_sudo noctalia-greeter passwordless-sync enable "$account"; then
    record_change "Enabled passwordless greeter appearance sync for $account."
  else
    warn "Could not enable passwordless greeter appearance sync for $account. Sync may require authentication."
  fi
}

configure_noctalia_greeter() {
  [[ "$ENABLE_GREETD" == "1" ]] || {
    log "greetd configuration is disabled."
    return 0
  }

  package_installed greetd || die "greetd is not installed; cannot configure Noctalia Greeter."

  if [[ -z "$NOCTALIA_GREETER_SESSION_BIN" ]]; then
    NOCTALIA_GREETER_SESSION_BIN="$(command -v noctalia-greeter-session || true)"
  fi

  [[ -n "$NOCTALIA_GREETER_SESSION_BIN" && -x "$NOCTALIA_GREETER_SESSION_BIN" ]] || die "Cannot configure greetd because noctalia-greeter-session was not found."

  ensure_greeter_user

  if [[ ! -f "/usr/share/wayland-sessions/$DESKTOP_SESSION_NAME.desktop" ]]; then
    warn "No $DESKTOP_SESSION_NAME.desktop in /usr/share/wayland-sessions. Noctalia Greeter may not list Umbriel."
  fi

  run_sudo install -d -m 0755 /etc/greetd
  configure_greeter_state_dir

  local escaped_command
  local escaped_user
  escaped_command="$(toml_escape "$NOCTALIA_GREETER_SESSION_BIN")"
  escaped_user="$(toml_escape "$GREETD_USER")"

  write_system_file /etc/greetd/config.toml 0644 <<EOF
[terminal]
vt = 1

[default_session]
command = "$escaped_command"
user = "$escaped_user"
EOF

  # Owned by root, so the greeter can read it but not change it; what it
  # remembers goes to sync.toml beside it.
  write_system_file /var/lib/noctalia-greeter/greeter.toml 0644 <<EOF
# Written by arch-umbriel-setup; re-running it replaces this file (the old
# one is backed up). Keys: https://docs.noctalia.dev/greeter/configuration

[session]
default = "$(toml_escape "$DESKTOP_SESSION_NAME")"

[keyboard]
layout = "$(toml_escape "$XKB_LAYOUT")"
EOF

  if [[ "$DISABLE_CONFLICTING_DISPLAY_MANAGERS" == "1" ]]; then
    local service
    for service in gdm.service sddm.service lightdm.service lxdm.service ly.service emptty.service; do
      if systemctl is-enabled --quiet "$service" 2>/dev/null; then
        if ask_yes_no "Display manager $service is enabled and may conflict with greetd. Disable it?" y; then
          run_sudo systemctl disable "$service"
          record_change "Disabled conflicting display manager $service."
        else
          warn "$service was left enabled at your request."
        fi
      fi
    done
  fi

  run_sudo systemctl daemon-reload
  run_sudo systemctl enable greetd.service
  run_sudo systemctl set-default graphical.target
  record_change "Configured greetd to launch Noctalia Greeter with $DESKTOP_SESSION_NAME as the default session."
  configure_greeter_sync
}

# Unlocks the GNOME keyring (where apps keep passwords, via libsecret) with
# the login password. Arch's /etc/pam.d/greetd doesn't call
# pam_gnome_keyring, unlike Fedora's, so apps would ask to unlock it on
# every login.
configure_greetd_keyring() {
  [[ "$ENABLE_GREETD" == "1" ]] || return 0
  local pam_file=/etc/pam.d/greetd
  if [[ ! -f "$pam_file" ]]; then
    warn "$pam_file was not found; the keyring won't unlock at login."
    return 0
  fi
  if grep -q 'pam_gnome_keyring' "$pam_file"; then
    log "greetd already unlocks the GNOME keyring at login."
    return 0
  fi

  # After the last auth line and the last session line, as the Arch wiki
  # does it.
  local tmp
  tmp="$(mktemp)"
  awk '
    { lines[NR] = $0 }
    /^auth[[:space:]]/ { last_auth = NR }
    /^session[[:space:]]/ { last_session = NR }
    END {
      for (i = 1; i <= NR; i++) {
        print lines[i]
        if (i == last_auth) print "auth       optional     pam_gnome_keyring.so"
        if (i == last_session) print "session    optional     pam_gnome_keyring.so auto_start"
      }
    }
  ' "$pam_file" >"$tmp"
  if ! grep -q '^auth .*pam_gnome_keyring' "$tmp" || ! grep -q '^session .*pam_gnome_keyring' "$tmp"; then
    rm -f "$tmp"
    warn "Could not find the auth and session lines in $pam_file; the keyring won't unlock at login."
    return 0
  fi
  write_system_file "$pam_file" 0644 <"$tmp"
  rm -f "$tmp"
  record_change "Made greetd unlock the GNOME keyring at login ($pam_file)."
}

# True if files $1 and $2 have the same content; $2 is read with sudo (it
# may be root-only). (cmp is in diffutils, which Arch's base doesn't have.)
files_identical() {
  [[ "$(sha256sum <"$1")" == "$(run_sudo cat "$2" | sha256sum)" ]]
}

# Writes $4 (the lines) between marker comments $2 and $3 in system file
# $1, replacing the block if it's there, appending it otherwise.
upsert_marked_system_block() {
  local file="$1" begin="$2" end="$3" content="$4"
  local tmp
  tmp="$(mktemp)"
  if run_sudo test -f "$file"; then
    run_sudo cat "$file" | awk -v b="$begin" -v e="$end" '
      $0 == b { skipping = 1; next }
      $0 == e { skipping = 0; next }
      !skipping { print }
    ' >"$tmp"
  fi
  # One blank line before the block, however often it's rewritten.
  sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp"
  [[ ! -s "$tmp" ]] || printf '\n' >>"$tmp"
  printf '%s\n%s\n%s\n' "$begin" "$content" "$end" >>"$tmp"
  if run_sudo test -f "$file" && files_identical "$tmp" "$file"; then
    rm -f "$tmp"
    return 0
  fi
  write_system_file "$file" 0644 <"$tmp"
  rm -f "$tmp"
}

# A snapper config for / whose snapshots live in their own top-level
# subvolume (SNAPSHOTS_SUBVOLUME) mounted at /.snapshots, as archinstall
# lays it out. Takes the root subvolume's path ($1, e.g. /@).
setup_snapper_root() {
  local root_subvol="$1"

  if run_sudo snapper -c root get-config >/dev/null 2>&1; then
    log "snapper already has a config for /."
  elif findmnt -n /.snapshots >/dev/null 2>&1; then
    # archinstall's layout: snapper create-config insists on creating
    # /.snapshots itself, so the mounted subvolume steps aside meanwhile.
    run_sudo umount /.snapshots || { warn "Could not unmount /.snapshots."; return 1; }
    run_sudo rmdir /.snapshots || { warn "Could not remove the empty /.snapshots mount point."; return 1; }
    if ! run_sudo snapper -c root create-config /; then
      run_sudo mkdir -p /.snapshots && run_sudo mount /.snapshots || true
      warn "snapper could not create a config for /."
      return 1
    fi
    run_sudo btrfs subvolume delete /.snapshots || { warn "Could not remove the subvolume snapper created at /.snapshots."; return 1; }
    run_sudo mkdir /.snapshots && run_sudo mount /.snapshots || { warn "Could not mount /.snapshots again."; return 1; }
    record_change "Created a snapper config for /, using the existing /.snapshots subvolume."
  else
    run_sudo snapper -c root create-config / || { warn "snapper could not create a config for /."; return 1; }
    move_snapshots_to_own_subvolume "$root_subvol" || return 1
    record_change "Created a snapper config for /, with the snapshots in their own subvolume ($SNAPSHOTS_SUBVOLUME)."
  fi

  run_sudo chmod 750 /.snapshots || true
  # snap-pac's pre/post snapshots, cleaned up by count; no hourly timeline.
  if run_sudo snapper -c root set-config "TIMELINE_CREATE=no" "NUMBER_CLEANUP=yes" \
    "NUMBER_LIMIT=$SNAPPER_NUMBER_LIMIT" "NUMBER_LIMIT_IMPORTANT=$SNAPPER_NUMBER_LIMIT_IMPORTANT"; then
    record_change "Set snapper to keep $SNAPPER_NUMBER_LIMIT snapshots ($SNAPPER_NUMBER_LIMIT_IMPORTANT important ones), without timeline snapshots."
  else
    warn "Could not set snapper's cleanup limits."
  fi
}

# Replaces the /.snapshots subvolume snapper create-config nested inside the
# root subvolume with a top-level one, mounted from fstab, so a rollback
# that replaces the root subvolume doesn't take the snapshots with it.
move_snapshots_to_own_subvolume() {
  local root_subvol="$1"
  local uuid fstab_options top
  uuid="$(findmnt -no UUID /)"
  fstab_options="$(findmnt --fstab -no OPTIONS --target / 2>/dev/null | head -n 1)"
  [[ -n "$uuid" && -n "$fstab_options" ]] || {
    warn "Could not read /'s filesystem UUID or fstab options; the snapshots stay inside $root_subvol."
    return 0
  }

  top="$(mktemp -d)"
  if ! run_sudo mount -o subvolid=5 "UUID=$uuid" "$top"; then
    rmdir "$top"
    warn "Could not mount the top-level Btrfs subvolume; the snapshots stay inside $root_subvol."
    return 0
  fi
  if ! run_sudo test -d "$top/$SNAPSHOTS_SUBVOLUME"; then
    run_sudo btrfs subvolume create "$top/$SNAPSHOTS_SUBVOLUME" || {
      run_sudo umount "$top"; rmdir "$top"
      warn "Could not create the $SNAPSHOTS_SUBVOLUME subvolume; the snapshots stay inside $root_subvol."
      return 0
    }
  fi
  run_sudo umount "$top"
  rmdir "$top"

  run_sudo btrfs subvolume delete /.snapshots || { warn "Could not remove the nested /.snapshots subvolume."; return 1; }
  run_sudo mkdir /.snapshots

  local options
  options="$(sed -E 's/(^|,)subvolid=[0-9]+//; s/(^|,)subvol=[^,]*//; s/^,//' <<<"$fstab_options")"
  options="${options:+$options,}subvol=/$SNAPSHOTS_SUBVOLUME"
  backup_system_path /etc/fstab
  printf '\n# Snapper snapshots of / (added by arch-umbriel-setup)\nUUID=%s /.snapshots btrfs %s 0 0\n' "$uuid" "$options" |
    run_sudo tee -a /etc/fstab >/dev/null
  run_sudo systemctl daemon-reload || true
  run_sudo mount /.snapshots || { warn "Could not mount /.snapshots from the new fstab line; check /etc/fstab."; return 1; }
  record_change "Mounted the $SNAPSHOTS_SUBVOLUME subvolume at /.snapshots (added to /etc/fstab)."
}

# Btrfs snapshots of / in Limine's boot menu. Like the other extras, it
# warns and returns 1 instead of stopping the script.
# limine-entry-tool and limine-snapper-sync write only <ESP>/limine.conf, but
# Limine reads the limine.conf next to its EFI app first; archinstall puts it
# in EFI/BOOT or EFI/arch-limine. Such a config can be moved to the root when
# no other limine.conf on the ESP would be found ahead of it.
limine_conf_movable() {
  local esp="$1" other
  if [[ "${LIMINE_CONF,,}" != "${esp,,}"/efi/*/limine.conf ]]; then
    warn "limine-snapper-sync needs limine.conf at the root of the boot partition ($esp/limine.conf), but it's at $LIMINE_CONF; snapshots were skipped."
    return 1
  fi
  # Limine matches config names case-insensitively, as FAT does.
  while IFS= read -r other; do
    [[ "${other,,}" == "${LIMINE_CONF,,}" ]] && continue
    warn "Limine configs exist at both $LIMINE_CONF and $other. limine-snapper-sync needs a single one at $esp/limine.conf; keep the one you boot with, move it there, and re-run the script. Snapshots were skipped."
    return 1
  done < <(run_sudo find "$esp" -maxdepth 3 -type f -iname limine.conf)
  return 0
}

# Copies the config to the ESP root, checks the copy, then renames the old
# one so Limine falls through to the root. Until the rename, Limine still
# boots from the old one.
move_limine_conf_to_esp_root() {
  local esp="$1" target="$1/limine.conf" old="$LIMINE_CONF.pre-umbriel" sums
  backup_system_path "$LIMINE_CONF"
  if ! run_sudo cp "$LIMINE_CONF" "$target" ||
    ! sums="$(run_sudo sha256sum "$LIMINE_CONF" "$target")" ||
    [[ "$(awk '{print $1}' <<<"$sums" | sort -u | wc -l)" != 1 ]]; then
    run_sudo rm -f "$target"
    warn "Could not copy $LIMINE_CONF to $target; snapshots were skipped."
    return 1
  fi
  if ! run_sudo mv "$LIMINE_CONF" "$old"; then
    run_sudo rm -f "$target"
    warn "Could not rename $LIMINE_CONF; snapshots were skipped."
    return 1
  fi
  run_sudo sync
  record_change "Moved Limine's config from $LIMINE_CONF to $target, where limine-snapper-sync manages it (the old file is kept as $old)."
  LIMINE_CONF="$target"
}

# limine-entry-tool doesn't recognize the flat kernel entries archinstall
# writes (no "comment: machine-id=" line), so it adds its own next to them.
# Once it has, the old ones are removed: a top-level entry that isn't the
# tool's and boots boot():/vmlinuz-<id> for an <id> the tool lists as
# "kernel-id=<id>". Other entries (other kernels, other systems) are kept.
remove_superseded_limine_entries() {
  local current filtered removed
  current="$(mktemp)"
  filtered="$(mktemp)"
  run_sudo cat "$LIMINE_CONF" >"$current" || { rm -f "$current" "$filtered"; return 1; }
  if ! grep -q 'auto-generated by limine-entry-tool' "$current"; then
    rm -f "$current" "$filtered"
    return 0
  fi

  # Pass 1 (NR == FNR) collects the tool's kernel ids, pass 2 prints the
  # file without the entries it replaced, and names them on stderr.
  removed="$(awk '
    NR == FNR {
      if (match($0, /comment:[[:space:]]*kernel-id=[^[:space:]]+/)) {
        id = substr($0, RSTART, RLENGTH); sub(/.*kernel-id=/, "", id); ids[id] = 1
      }
      next
    }
    function flush(   i, drop) {
      drop = (n && kernel != "" && (kernel in ids) && !generated)
      if (drop) removed = removed (removed == "" ? "" : ",") title
      else for (i = 1; i <= n; i++) print buf[i]
      n = 0; kernel = ""; generated = 0; title = ""
    }
    /^[[:space:]]*\// {
      flush()
      # Only flat top-level entries ("/Name", not "/+Dir" or "//child") are candidates.
      if ($0 ~ /^\/[^\/+]/) { collecting = 1; title = substr($0, 2) } else collecting = 0
    }
    collecting {
      buf[++n] = $0
      if ($0 ~ /auto-generated/) generated = 1
      if (match($0, /^[[:space:]]*(kernel_)?path:[[:space:]]*boot\(\):\/vmlinuz-[^[:space:]]+/)) {
        kernel = substr($0, RSTART, RLENGTH); sub(/.*vmlinuz-/, "", kernel)
      }
      next
    }
    { print }
    END { flush(); if (removed != "") print removed > "/dev/stderr" }
  ' "$current" "$current" 2>&1 >"$filtered")" || { rm -f "$current" "$filtered"; return 1; }

  if [[ -n "$removed" ]]; then
    write_system_file "$LIMINE_CONF" 0644 <"$filtered"
    record_change "Removed boot entries limine-entry-tool replaced from $LIMINE_CONF: $removed."
  fi
  rm -f "$current" "$filtered"
}

# limine-entry-tool puts the kernels in a folder ("/+Arch Linux" holding
# "//linux"), so Limine's default, entry 1, is the folder, and a default
# that names a folder disables autoboot. Points default_entry at the
# folder's first kernel and turns on remember_last_entry (UEFI), unless
# limine.conf already sets them.
set_limine_default_entry() {
  local current updated default_path
  current="$(mktemp)"
  run_sudo cat "$LIMINE_CONF" >"$current" || { rm -f "$current"; return 1; }

  # The tool's OS entry and its first sub-entry, as an entry path; "\", "/"
  # and "#" in names are escaped as Limine's entry paths need.
  default_path="$(awk '
    function name(line) { sub(/^[[:space:]]*\/+\+?/, "", line); gsub(/\\/, "\\\\", line); gsub(/\//, "\\/", line); gsub(/#/, "\\#", line); return line }
    /^\// { title = name($0); in_os = 0; next }
    /auto-generated by limine-entry-tool/ && /OS entry/ && os == "" { os = title; in_os = 1; next }
    in_os && /^[[:space:]]*\/\/[^\/]/ { print os "/" name($0); exit }
  ' "$current")"

  local -a add=()
  grep -q '^remember_last_entry:' "$current" || add+=("remember_last_entry: yes")
  if [[ -n "$default_path" ]] && ! grep -q '^default_entry:' "$current"; then
    add+=("default_entry: $default_path")
  fi
  if ((${#add[@]} == 0)); then
    rm -f "$current"
    return 0
  fi

  # Global options go before the first entry.
  updated="$(mktemp)"
  awk -v lines="$(printf '%s\n' "${add[@]}")" '
    !done && /^\// { printf "%s\n", lines; done = 1 }
    { print }
    END { if (!done) printf "%s\n", lines }
  ' "$current" >"$updated"
  write_system_file "$LIMINE_CONF" 0644 <"$updated"
  record_change "Set ${add[*]} in $LIMINE_CONF, so Limine boots without waiting."
  rm -f "$current" "$updated"
}

install_snapshots() {
  if [[ "$(findmnt -no FSTYPE /)" != "btrfs" ]]; then
    warn "/ is not on Btrfs, so snapshots were skipped."
    return 1
  fi
  local root_subvol
  root_subvol="$(findmnt -no FSROOT /)"
  if [[ "$root_subvol" == "/" ]]; then
    warn "/ is the top-level Btrfs subvolume; snapshots need / on a subvolume (such as archinstall's @), so they were skipped."
    return 1
  fi
  if [[ "$root_subvol" == *.snapshots* ]]; then
    warn "This system was booted from a snapshot; boot normally and re-run the script to set up snapshots."
    return 1
  fi
  if ! find_limine_conf; then
    warn "Limine's limine.conf was not found (set LIMINE_CONF_PATH), so snapshots were skipped."
    return 1
  fi
  # With sudo: the EFI System Partition is usually mounted root-only, and
  # findmnt can't resolve a path it can't stat.
  local esp
  esp="$(run_sudo findmnt -no TARGET --target "$(dirname "$LIMINE_CONF")" || true)"
  if [[ -z "$esp" ]]; then
    warn "Could not find the partition that holds $LIMINE_CONF, so snapshots were skipped."
    return 1
  fi
  if [[ "$LIMINE_CONF" != "$esp/limine.conf" ]] && ! limine_conf_movable "$esp"; then
    return 1
  fi

  pacman_install snapper snap-pac btrfs-progs inotify-tools libnotify || { warn "Could not install snapper and snap-pac."; return 1; }
  setup_snapper_root "$root_subvol" || return 1

  aur_install "$LIMINE_ENTRY_TOOL_PACKAGE" "$LIMINE_SNAPPER_SYNC_PACKAGE" || {
    warn "Could not install $LIMINE_ENTRY_TOOL_PACKAGE and $LIMINE_SNAPPER_SYNC_PACKAGE from the AUR."
    return 1
  }
  if [[ "$LIMINE_CONF" != "$esp/limine.conf" ]]; then
    move_limine_conf_to_esp_root "$esp" || return 1
  fi
  LIMINE_ENTRY_TOOL=1
  ensure_kernel_cmdline_file || return 1
  # The boot steps may have put options into limine.conf, which the entry
  # tool now rewrites; /etc/kernel/cmdline was copied from the running
  # kernel, which doesn't have them until the next boot.
  if ((${#KERNEL_OPTIONS_WANTED[@]})); then
    add_kernel_options "${KERNEL_OPTIONS_WANTED[@]}" || true
  fi

  # Boots read-only snapshots with a writable overlay in memory.
  if uses_systemd_initramfs; then
    add_mkinitcpio_hook sd-btrfs-overlayfs filesystems || return 1
  else
    add_mkinitcpio_hook btrfs-overlayfs filesystems || return 1
  fi

  local snapshots_subvol
  snapshots_subvol="$(findmnt -no FSROOT /.snapshots 2>/dev/null || true)"
  [[ -n "$snapshots_subvol" ]] || snapshots_subvol="$root_subvol/.snapshots"
  upsert_marked_system_block /etc/default/limine \
    "# BEGIN arch-umbriel-setup snapshot settings" \
    "# END arch-umbriel-setup snapshot settings" \
    "ESP_PATH=\"$esp\"
ROOT_SUBVOLUME_PATH=\"$root_subvol\"
ROOT_SNAPSHOTS_PATH=\"$snapshots_subvol\"
TERMINAL=\"alacritty\"
TERMINAL_ARG=\"-e\""
  record_change "Configured limine-snapper-sync in /etc/default/limine (root $root_subvol, snapshots $snapshots_subvol)."

  KERNEL_ENTRIES_STALE=1
  apply_boot_changes
  remove_superseded_limine_entries || warn "Could not check $LIMINE_CONF for boot entries limine-entry-tool replaced."
  set_limine_default_entry || warn "Could not set Limine's default entry in $LIMINE_CONF; pick the kernel in the boot menu."

  if run_sudo systemctl enable --now limine-snapper-sync.service snapper-cleanup.timer; then
    record_change "Enabled limine-snapper-sync (snapshot boot entries) and snapper's cleanup timer."
  else
    warn "Could not enable limine-snapper-sync.service or snapper-cleanup.timer."
  fi
  run_sudo limine-snapper-sync || warn "limine-snapper-sync reported a problem; run it again after the first snapshot exists."

  SNAPSHOTS_ENABLED=1
  record_change "Set up Btrfs snapshots: snapper with snap-pac (a snapshot before and after every pacman transaction), listed in Limine's boot menu."
}

# The snapshot step returns 1 (after a warning) instead of stopping the
# script: by then the desktop is already set up. Called with `||`, so
# errexit is off inside it: every step that matters is checked. Last, since
# snap-pac snapshots every pacman transaction from then on, and earlier
# installs would each add a pre and a post snapshot to the boot menu.
install_extras() {
  if [[ "$ENABLE_SNAPSHOTS" == "1" ]]; then
    log "Setting up Btrfs snapshots in Limine's boot menu."
    install_snapshots || warn "Snapshots were not set up (see above); re-run the script once it's fixed."
  else
    log "Snapshot setup is disabled."
  fi
}

print_next_steps() {
  [[ "$SETUP_MODE" == "full" ]] || ((SNAPSHOTS_ENABLED || ${#NOCTALIA_PLUGINS_PENDING[@]})) || return 0

  printf '\n  %sNext steps:%s\n' "$COLOR_GREEN" "$COLOR_RESET"

  if ((${#NOCTALIA_PLUGINS_PENDING[@]})); then
    printf '\n  Noctalia plugins: once logged in, download and enable them with:\n'
    printf '     for p in %s; do noctalia msg plugins enable "$p"; done\n' "${NOCTALIA_PLUGINS_PENDING[*]}"
    printf '  Their bar widgets are already placed and appear once enabled.\n'
  fi

  if ((SNAPSHOTS_ENABLED)); then
    printf '\n  Snapshots:\n'
    printf '  - A snapshot is taken before and after every pacman/paru transaction,\n'
    printf '    and listed under "Snapshots" in Limine'\''s boot menu. Booting one\n'
    printf '    opens it read-only, with changes kept in memory until reboot.\n'
    printf '  - To make a booted snapshot permanent: limine-snapper-restore.\n'
    printf '  - limine-entry-tool now writes the kernel entries in %s, from\n' "$LIMINE_CONF"
    printf '    /etc/kernel/cmdline; the entries your Arch install wrote for the same\n'
    printf '    kernels were removed (a backup is under /var/backups/arch-umbriel-setup).\n'
  fi

  if [[ "$SETUP_MODE" == "full" ]]; then
    printf '\n  Streaming, frame generation and firewall: reboot, then run\n'
    printf '     bash %s/arch-umbriel-postinstall.sh\n' "$CONFIG_SOURCE_DIR"
    printf '  It sets up Moonshine, lsfg-vk and a ufw firewall for the home network.\n'
  fi
}

# paru keeps each AUR package's sources and built package in its clone cache;
# it downloads them again for the next update, so they're removed for the
# packages this run built. (paru then shows a full PKGBUILD for review on
# the next update instead of a diff.)
clean_aur_build_cache() {
  ((${#AUR_PACKAGES_BUILT[@]})) || return 0
  local clone_dir="${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone" name removed=()
  for name in "${AUR_PACKAGES_BUILT[@]}"; do
    # Split packages (lib32-lsfg-vk) live in their base package's folder.
    name="${name#lib32-}"
    [[ -n "$name" && "$name" != */* && -d "$clone_dir/$name" ]] || continue
    rm -rf -- "${clone_dir:?}/$name" && removed+=("$name")
  done
  ((${#removed[@]})) && record_change "Removed paru's build files for: ${removed[*]}."
  return 0
}

# Deletes all but the newest BACKUP_RUNS_TO_KEEP run folders (named
# YYYYMMDD-HHMMSS) next to this run's backup folders.
prune_backup_runs() {
  [[ "$BACKUP_RUNS_TO_KEEP" =~ ^[1-9][0-9]*$ ]] || return 0
  local parent use_sudo runs=() old
  for use_sudo in 0 1; do
    if ((use_sudo)); then
      [[ "$SETUP_MODE" == "full" ]] || continue
      parent="$(dirname "$SYSTEM_BACKUP_ROOT")"
      run_sudo test -d "$parent" || continue
      mapfile -t runs < <(run_sudo find "$parent" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}' | sort -r)
    else
      parent="$(dirname "$USER_BACKUP_ROOT")"
      [[ -d "$parent" ]] || continue
      mapfile -t runs < <(find "$parent" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}' | sort -r)
    fi
    ((${#runs[@]} > BACKUP_RUNS_TO_KEEP)) || continue
    for old in "${runs[@]:BACKUP_RUNS_TO_KEEP}"; do
      if ((use_sudo)); then run_sudo rm -rf -- "$old"; else rm -rf -- "$old"; fi
    done
    record_change "Deleted $((${#runs[@]} - BACKUP_RUNS_TO_KEEP)) old backup folder(s) in $parent (keeping the newest $BACKUP_RUNS_TO_KEEP)."
  done
}

print_summary() {
  local item

  stop_progress

  printf '\n%s  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "$COLOR_GREEN" "$COLOR_RESET"
  printf '%s  Setup complete%s\n' "$COLOR_GREEN" "$COLOR_RESET"
  printf '%s  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n' "$COLOR_GREEN" "$COLOR_RESET"
  printf '\n'
  printf '  Log:            %s\n' "$LOG_FILE"
  printf '  User backups:   %s\n' "$USER_BACKUP_ROOT"
  [[ "$SETUP_MODE" != "full" ]] || printf '  System backups: %s\n' "$SYSTEM_BACKUP_ROOT"

  if ((${#CHANGES[@]})); then
    printf '\n  %sChanges:%s\n' "$COLOR_GREEN" "$COLOR_RESET"
    for item in "${CHANGES[@]}"; do
      printf '  %s✓%s  %s\n' "$COLOR_GREEN" "$COLOR_RESET" "$item"
    done
  fi

  if ((${#WARNINGS[@]})); then
    printf '\n  %sWarnings:%s\n' "$COLOR_YELLOW" "$COLOR_RESET"
    for item in "${WARNINGS[@]}"; do
      printf '  %s⚠%s  %s\n' "$COLOR_YELLOW" "$COLOR_RESET" "$item"
    done
  fi

  print_next_steps

  printf '\n%s  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n\n' "$COLOR_GREEN" "$COLOR_RESET"
}

# Config-only updates share the full installer’s staged deployment.
update_configs() {
  section "Repo configs"
  have_command git || die "git is needed to fetch the config repo; install it, or run the full install."
  clone_or_update_config_repo
  verify_config_source
  install_user_configs
  prune_backup_runs

  section "Summary"
  print_summary
}

main() {
  parse_args "$@"
  # Both read-only modes bypass installation logging, sudo and menu setup.
  if ((VERIFY_ONLY)); then
    verify_setup
    if ((VERIFY_FAILED)); then exit 1; fi
    return 0
  fi
  if ((DRY_RUN)); then
    preview_setup
    return 0
  fi
  start_logging
  print_banner
  require_arch
  setup_menu
  section "Arch Umbriel setup"
  log "Mode: $([[ "$SETUP_MODE" == "configs" ]] && printf 'update configs only' || printf 'full install')"
  log_setup_paths
  prepare_runtime
  start_progress

  if [[ "$SETUP_MODE" == "configs" ]]; then
    update_configs
    return 0
  fi

  section "System update and base packages"
  if [[ "$INSTALL_STEAM" == "1" ]]; then
    enable_multilib
  fi
  upgrade_system
  record_change "Updated the system (pacman -Syu)."
  install_base_packages
  ensure_paru

  section "Default apps"
  install_default_apps

  section "Boot"
  configure_plymouth
  disable_hardware_watchdog
  apply_boot_changes

  section "Desktop"
  install_desktop_packages
  install_noctalia_packages

  section "Repo configs"
  clone_or_update_config_repo
  verify_config_source
  if have_command xdg-user-dirs-update; then
    xdg-user-dirs-update || warn "xdg-user-dirs-update failed."
  fi
  install_user_configs

  section "User settings"
  configure_user_environment
  configure_gtk_dark_mode
  configure_file_manager
  configure_browser

  section "Greeter"
  configure_noctalia_greeter
  configure_greetd_keyring

  section "Snapshots"
  install_extras
  clean_aur_build_cache
  prune_backup_runs

  section "Summary"
  print_summary
}
