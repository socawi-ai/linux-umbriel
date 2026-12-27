# shellcheck shell=bash
# The whiptail theme: white dialog, black text, green buttons, red for whatever has focus -- readable in any
# terminal palette. Left alone if NEWT_COLORS is already set.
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

# shellcheck disable=SC2034 # Both installers use COLOR_BLUE in section().
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  COLOR_RESET=$'\033[0m'
  COLOR_BLUE=$'\033[1;34m'
  COLOR_GREEN=$'\033[1;32m'
  COLOR_YELLOW=$'\033[1;33m'
  COLOR_RED=$'\033[1;31m'
else
  COLOR_RESET=""
  COLOR_BLUE=""
  COLOR_GREEN=""
  COLOR_YELLOW=""
  COLOR_RED=""
fi

have_command() {
  command -v "$1" >/dev/null 2>&1
}

run_sudo() {
  sudo "$@"
}

require_arch() {
  [[ "$EUID" -ne 0 ]] || die "Run this script as your normal user, not directly as root (makepkg and paru refuse to run as root)."
  [[ -f /etc/arch-release ]] || die "This script is intended for Arch Linux."
  have_command pacman || die "pacman was not found."
}

# Whether /dev/tty can be opened: the menu draws there directly, since this
# script's own output is piped into the log.
have_terminal() {
  { : </dev/tty >/dev/tty; } 2>/dev/null
}

record_change() {
  CHANGES+=("$*")
}

log() {
  printf '  %s✓%s  %s\n' "$COLOR_GREEN" "$COLOR_RESET" "$*"
  progress_update "$*"
}

warn() {
  WARNINGS+=("$*")
  printf '  %s⚠%s  %s\n' "$COLOR_YELLOW" "$COLOR_RESET" "$*" >&2
  progress_update "Warning: $*"
}

die() {
  stop_progress
  printf '\n  %s✗  ERROR:%s %s\n\n' "$COLOR_RED" "$COLOR_RESET" "$*" >&2
  exit 1
}

keep_sudo_alive() {
  # Keeps sudo's timestamp fresh for the whole run, so a long step (like the
  # AUR build) doesn't stop an unattended run at a password prompt.
  # Stops when this script does.
  (
    while kill -0 "$$" 2>/dev/null; do
      sudo -n -v 2>/dev/null || exit 0
      sleep 60
    done
  ) </dev/null >/dev/null 2>&1 &
}
