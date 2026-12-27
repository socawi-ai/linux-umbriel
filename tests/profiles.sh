#!/usr/bin/env bash
# Test the embedded profiles without running the installer or changing services.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=/dev/null
source <(head -n -1 arch-umbriel-setup.sh)
trap - ERR
fail() { echo "FAIL: $*" >&2; exit 1; }
log() { :; }
have_terminal() { return 0; }
have_command() { [[ "$1" == whiptail ]]; }
configure_mdns_lookup() { :; }
pacman_install() { packages_seen=" $* "; }
run_sudo() {
  [[ "$1 $2" == 'systemctl enable' ]] || fail "unexpected privileged command: $*"
  services_seen+=" $3"
}

export SETUP_PROFILE="" SETUP_MODE="" SETUP_MENU=1 EXTRA_PACMAN_PACKAGES=custom
for entry in "${SETUP_FEATURES[@]}"; do
  IFS='|' read -r _ switch _ <<<"$entry"
  if [[ "$switch" == INSTALL_* ]]; then
    printf -v "$switch" '%s' ''
  else
    printf -v "$switch" 1
  fi
done

for profile in personal minimal desktop gaming; do
  (
    parse_args --no-menu --profile "$profile"
    setup_menu
    [[ "$SETUP_PROFILE" == "$profile" ]] || fail "wrong profile"
    selected=()
    for entry in "${SETUP_FEATURES[@]}"; do
      IFS='|' read -r tag switch _ <<<"$entry"
      [[ "${!switch}" =~ ^[01]$ ]] || fail "unset $switch"
      if [[ "$switch" != INSTALL_* ]]; then
        [[ "${!switch}" == 1 ]] || fail "$profile changed $switch"
      elif [[ "${!switch}" == 1 ]]; then
        selected+=("$tag")
      fi
    done
    case "$profile" in
      personal) [[ "${#selected[@]}" == 18 ]] || fail "original defaults changed" ;;
      desktop) [[ "${selected[*]}" == zen ]] || fail "desktop apps" ;;
      gaming) [[ "${selected[*]}" == 'zen steam gamescope lact gamemode mangohud heroic controllers protonupqt' ]] || fail "gaming apps" ;;
      *) [[ "${#selected[@]}" == 0 ]] || fail "$profile apps" ;;
    esac
    services_seen="" packages_seen=""
    install_base_packages
    [[ "$packages_seen" == *' alacritty '* && "$packages_seen" == *' custom '* ]] || fail "core or extras missing"
    if [[ "$profile" == minimal ]]; then
      [[ "$packages_seen" != *' firefox '* && "$packages_seen" != *' bluez '* && "$packages_seen" != *' ffmpeg '* ]] || fail "desktop packages in minimal"
      [[ "$services_seen" == ' avahi-daemon.service paccache.timer' ]] || fail "minimal services"
    else
      [[ "$packages_seen" == " ${BASE_PACKAGES[*]} custom " && "$services_seen" == *bluetooth.service* ]] || fail "desktop defaults"
    fi
  )
done

(
  parse_args --no-menu
  setup_menu
  [[ "$SETUP_PROFILE" == personal && "$INSTALL_BOXFLAT" == 1 ]] || fail "fallback"
)
(
  SETUP_PROFILE=desktop
  INSTALL_STEAM=0 INSTALL_GODOT=1 ENABLE_SNAPSHOTS=0
  parse_args --no-menu --profile=gaming
  setup_menu
  [[ "$SETUP_PROFILE" == gaming && "$INSTALL_GAMESCOPE" == 1 && "$INSTALL_STEAM" == 0 && "$INSTALL_GODOT" == 1 && "$ENABLE_SNAPSHOTS" == 0 ]] || fail "precedence"
)
(
  SETUP_PROFILE=minimal
  have_terminal() { return 1; }
  setup_menu
  [[ "$INSTALL_STEAM" == 0 ]] || fail "noninteractive environment profile"
)
(
  parse_args --configs-only
  setup_menu
  [[ -z "$SETUP_PROFILE" && -z "$INSTALL_STEAM" ]] || fail "config update applied profile"
)
(
  whiptail_tty() {
    case " $* " in
      *' --menu '*) echo gaming ;;
      *' --checklist '*)
        [[ "$INSTALL_STEAM" == 1 && "$INSTALL_GODOT" == 0 ]] || return 1
        printf '%s\n' godot greeter ;;
      *' --yesno '*) return 0 ;;
      *) return 1 ;;
    esac
  }
  SETUP_MODE=full
  setup_menu
  [[ "$INSTALL_GODOT" == 1 && "$INSTALL_STEAM" == 0 && "$ENABLE_GREETD" == 1 ]] || fail "checklist overrides"
  echo reviewed
) | grep -Fxq reviewed || fail "interactive profile selection"

for invalid in --profile --profile= --profile=unknown; do
  if (parse_args "$invalid") 2>/dev/null; then fail "accepted $invalid"; fi
done
echo "Profile tests passed"
