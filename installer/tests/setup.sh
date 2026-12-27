#!/usr/bin/env bash
# Exercise installer helpers without touching the host's boot files or backups.
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=/dev/null
source <(sed '/^main "\$@"$/d' arch-umbriel-setup.sh)
trap - ERR
# These settings are read by the sourced installer functions.
export LIMINE_ENTRY_TOOL BACKUP_RUNS_TO_KEEP SETUP_MODE
export INSTALL_STEAM ENABLE_GREETER_PASSWORDLESS_SYNC

fail() { echo "FAIL: $*" >&2; exit 1; }

available=""
called=""
result=0
have_command() { [[ "$1" == "$available" ]]; }
run_sudo() { called="$*"; return "$result"; }

apply_boot_changes
[[ -z "$called" ]] || fail "unnecessary rebuild"

for tool in limine-update mkinitcpio; do
  INITRAMFS_STALE=1
  LIMINE_ENTRY_TOOL=0
  KERNEL_ENTRIES_STALE=0
  expected="mkinitcpio -P"
  if [[ "$tool" == limine-update ]]; then
    LIMINE_ENTRY_TOOL=1
    KERNEL_ENTRIES_STALE=1
    expected=limine-update
  fi
  for scenario in missing failed; do
    available="$tool"
    result=1
    if [[ "$scenario" == missing ]]; then
      available=""
      # mkinitcpio alone cannot regenerate pending Limine entries.
      if [[ "$tool" == limine-update ]]; then available=mkinitcpio; fi
      result=0
    fi
    # Match the optional snapshot step's || context, which disables errexit.
    if output=$( { apply_boot_changes || warn "optional"; print_summary; } 2>&1); then
      fail "$scenario $tool did not stop setup"
    fi
    [[ "$output" == *"Do not reboot"* && "$output" == *"sudo $expected"* &&
       "$output" != *"Setup complete"* ]] || fail "$scenario $tool: $output"
  done
  result=0
  called=""
  available="$tool"
  apply_boot_changes
  [[ "$called" == "$expected" ]] || fail "wrong rebuild command: $called"
  ((INITRAMFS_STALE == 0 && KERNEL_ENTRIES_STALE == 0)) || fail "stale flags"
done

# Only create empty directories so cleanup never needs recursive removal.
tmp=$(mktemp -d)
trap 'rmdir "$tmp"/{user,system}/* "$tmp"/{user,system} "$tmp" 2>/dev/null || true' EXIT
USER_BACKUP_ROOT="$tmp/user/20260102-000000"
SYSTEM_BACKUP_ROOT="$tmp/system/20260102-000000"
BACKUP_RUNS_TO_KEEP=1
mkdir -p "$tmp"/{user,system}/2026010{1,2}-000000
run_sudo() { fail "unexpected sudo: $*"; }
SETUP_MODE=configs
prune_backup_runs
[[ -d "$USER_BACKUP_ROOT" && ! -d "$tmp/user/20260101-000000" &&
   -d "$tmp/system/20260101-000000" ]] || fail "config-only retention"

run_sudo() {
  case "$1" in
    test|find) "$@" ;;
    rm) [[ "$4" == "$tmp/system/20260101-000000" ]] && rmdir "$4" ;;
    *) fail "unexpected command: $*" ;;
  esac
}
SETUP_MODE=full
prune_backup_runs
[[ -d "$SYSTEM_BACKUP_ROOT" && ! -d "$tmp/system/20260101-000000" ]] || fail "system retention"
(
  HOME="$tmp/steam-home"
  INSTALL_STEAM=1
  vulkan_driver_packages() { echo lib32-vulkan-radeon; }
  pacman_install_optional() { return 0; }
  record_change() { :; }
  log() { :; }
  install_steam
  registry="$HOME/.steam/registry.vdf"
  [[ "$(grep -c '"language" "swedish"' "$registry")" == 2 ]] || fail "Steam language"
  echo custom >"$registry"
  install_steam
  [[ "$(<"$registry")" == custom ]] || fail "Steam registry overwritten"
)
(
  called=""
  run_sudo() { called="$*"; return "$result"; }
  result=0
  record_change() { :; }
  ENABLE_GREETER_PASSWORDLESS_SYNC=0
  configure_greeter_sync
  [[ -z "$called" ]] || fail "greeter sync opt-out"
  ENABLE_GREETER_PASSWORDLESS_SYNC=1
  configure_greeter_sync
  [[ "$called" == "noctalia-greeter passwordless-sync enable $(id -un)" ]] || fail "greeter sync account"
  result=1
  warn() { warned=1; }
  warned=0
  configure_greeter_sync
  [[ "$warned" == 1 ]] || fail "greeter sync failure"
)
echo "Setup tests passed"
