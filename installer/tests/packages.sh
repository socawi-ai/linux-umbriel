#!/usr/bin/env bash
# Exercise the generated package lists without calling pacman, paru or sudo.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
export GODOT_PACKAGE=godot-mono VSCODE_PACKAGE=custom-code
export EXTRA_PACMAN_PACKAGES='one two' EXTRA_AUR_PACKAGES='three four'
# shellcheck source=/dev/null
source <(head -n -1 arch-umbriel-setup.sh)
trap - ERR
fail() { echo "FAIL: $*" >&2; exit 1; }

calls=()
pacman_install() { calls+=("pacman $*"); }
install_with_paru() {
  calls+=("aur $*")
  [[ "$1" != custom-code ]]
}
run_sudo() {
  [[ "$1" == systemctl && "$2" == enable ]] || fail "unexpected privileged command: $*"
}
configure_mdns_lookup() { :; }
log() { :; }

install_base_packages
[[ "${calls[*]}" == "pacman ${BASE_PACKAGES[*]} one two" ]] || fail "base packages or extras"
declare -A seen=()
for package in "${BASE_PACKAGES[@]}"; do
  [[ "$package" =~ ^[a-z0-9@_+][a-z0-9@._+-]*$ ]] || fail "invalid base package: $package"
  [[ ! -v "seen[$package]" ]] || fail "duplicate base package: $package"
  seen[$package]=1
done

# Model a menu selection made after the environment defaults were read.
for entry in "${SETUP_FEATURES[@]}"; do
  IFS='|' read -r _ switch _ <<<"$entry"
  [[ -v "$switch" ]] || fail "missing default for $switch"
  printf -v "$switch" 0
done
calls=()
install_default_apps
[[ "${calls[*]}" == 'aur three four' ]] || fail "disabled app installed"

calls=()
AUR_PACKAGES_BUILT=()
export INSTALL_GAMESCOPE=1 INSTALL_VSCODE=1 INSTALL_GODOT=1 INSTALL_BLENDER=1
export INSTALL_GAME_DEVICES_UDEV=1 INSTALL_LOCALSEND=1
export GAME_DEVICES_UDEV_PACKAGE=controller-test LOCALSEND_PACKAGE=send-test
install_default_apps 2>/dev/null
expected='pacman gamescope aur controller-test aur custom-code pacman godot-mono pacman blender aur send-test aur three four'
[[ "${calls[*]}" == "$expected" ]] || fail "unexpected order or selection: ${calls[*]}"
[[ "${AUR_PACKAGES_BUILT[*]}" == 'controller-test send-test three four' ]] || fail "cleanup tracking"
[[ "${WARNINGS[*]}" == *custom-code* && "${CHANGES[*]}" != *custom-code* ]] || fail "failed package reporting"
[[ "${CHANGES[*]}" == *'Replug controllers'* ]] || fail "missing controller reminder"
echo "Package tests passed"
