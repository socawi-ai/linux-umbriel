#!/usr/bin/env bash
# Check the committed standalones and exercise the builder in a throwaway tree.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
./installer/tools/build.sh --check
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp:?}"' EXIT
mkdir "$tmp/installer"
cp -R installer/{src,lib,packages,tools} "$tmp/installer/"
cp arch-umbriel-*.sh "$tmp/"
root="$PWD"
cd "$tmp"
fail() { echo "FAIL: $*" >&2; exit 1; }

printf '\nBASE_PACKAGES+=(test-package)\n' >>installer/packages/base.sh
if ./installer/tools/build.sh --check 2>changes; then fail "stale package list accepted"; fi
grep -Fq arch-umbriel-setup.sh changes || fail "setup missing from stale outputs"
./installer/tools/build.sh
grep -Fq 'BASE_PACKAGES+=(test-package)' arch-umbriel-setup.sh || fail "missing package list"
cmp arch-umbriel-postinstall.sh "$root/arch-umbriel-postinstall.sh" || fail "package list leaked into post-install"
cp "$root/installer/packages/base.sh" installer/packages/
./installer/tools/build.sh

printf '\n# Test shared change\n' >>installer/lib/common.sh
if ./installer/tools/build.sh --check 2>changes; then fail "stale outputs accepted"; fi
for f in arch-umbriel-*.sh; do
  grep -Fq "$f" changes || fail "$f stale check"
  cmp "$f" "$root/$f" || fail "check rewrote $f"
done
./installer/tools/build.sh
./installer/tools/build.sh --check
mkdir standalone
cp arch-umbriel-*.sh standalone/
printf '\nbroken() {\n' >>installer/src/postinstall.sh
printf '\n# Another shared change\n' >>installer/lib/common.sh
if ./installer/tools/build.sh >build.log 2>&1; then fail "invalid source accepted"; fi
for f in arch-umbriel-*.sh; do
  cmp "$f" "standalone/$f" || fail "failed build replaced $f"
done

cd standalone
for name in setup postinstall; do
  (
    file="arch-umbriel-$name.sh"
    "./$file" --help | grep -F "Usage:" >/dev/null
    # shellcheck source=/dev/null
    source <(head -n -1 "$file")
    trap - ERR
    lspci() {
      printf '%s\n' 'VGA compatible controller: Advanced Micro Devices' \
        '3D controller: NVIDIA' 'Display controller: Intel Corporation'
    }
    export VULKAN_DRIVER_PACKAGES=auto
    drivers="$(vulkan_driver_packages)"
    if [[ "$name" == setup ]]; then
      if SETUP_PROFILE=minimal profile_includes_package firefox; then fail "unexpected Firefox in standalone Minimal"; fi
      if SETUP_PROFILE=minimal profile_includes_package bluez; then fail "unexpected Bluetooth in standalone Minimal"; fi
      [[ "$drivers" == $'vulkan-radeon\nlib32-vulkan-radeon\nvulkan-intel\nlib32-vulkan-intel\nnvidia-utils\nlib32-nvidia-utils' ]] || fail "Steam drivers"
    else
      [[ "$drivers" == $'vulkan-radeon\nvulkan-intel\nnvidia-utils' ]] || fail "Moonshine drivers"
      [[ -z "$(VULKAN_DRIVER_PACKAGES=none vulkan_driver_packages)" ]] || fail "disabled drivers"
    fi
    [[ "$(VULKAN_DRIVER_PACKAGES='one two' vulkan_driver_packages)" == $'one\ntwo' ]] || fail "custom drivers"

    # No actual package manager, privilege escalation or system files.
    run_sudo() { echo "$*"; }
    paru() { echo "$*"; }
    export ASSUME_YES=1 PARU_REVIEW=0
    [[ "$(pacman_install foo)" == 'pacman -S --needed --noconfirm foo' ]] || fail "pacman flags"
    aur_install foo >args
    [[ "$(<args)" == '-S --needed --removemake --noconfirm --skipreview foo' ]] || fail "paru flags"
    if [[ "$name" == setup ]]; then
      [[ "${AUR_PACKAGES_BUILT[*]}" == foo ]] || fail "AUR cleanup tracking"
    fi
    [[ "$(ASSUME_YES=0 aur_install foo)" == '-S --needed --removemake foo' ]] || fail "interactive paru"
    grep() { [[ "$*" == '-q ^\[multilib\] /etc/pacman.conf' ]]; }
    FUNCNEST=20 multilib_enabled || fail "multilib check"
  )
done
echo "Build tests passed"
