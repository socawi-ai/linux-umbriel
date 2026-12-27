#!/usr/bin/env bash
# Run generated installers in an isolated home and fail on any side effects.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp:?}"' EXIT
mkdir "$tmp"/{home,bin,standalone}
cp arch-umbriel-setup.sh "$tmp/standalone/"
cat >"$tmp/bin/blocked" <<'BLOCK'
#!/usr/bin/env bash
echo "$0 $*" >>"$HOME/forbidden"
exit 99
BLOCK
chmod +x "$tmp/bin/blocked"
for cmd in sudo pacman paru git curl systemctl whiptail mktemp tar install cp mv rm mkdir tee makepkg noctalia; do
  ln -s blocked "$tmp/bin/$cmd"
done
cat >"$tmp/bin/findmnt" <<'MOUNT'
#!/usr/bin/env bash
if [[ "$2" == FSTYPE ]]; then echo btrfs; else echo /@; fi
MOUNT
chmod +x "$tmp/bin/findmnt"
fail() { echo "FAIL: $*" >&2; exit 1; }
preview() {
  local script="$1"
  shift
  env -i HOME="$tmp/home" USER=tester PATH="$tmp/bin:$PATH" \
    TMPDIR="$tmp/home" LOG_FILE="$tmp/home/run.log" WALLPAPER_PARENT_DIR="$tmp/home/My Pictures" \
    VULKAN_DRIVER_PACKAGES='test-driver lib32-test-driver' "$@" "$script" --dry-run
}

setup=./arch-umbriel-setup.sh
for profile in minimal full; do
  result="$(preview "$setup" SETUP_PROFILE="$profile")"
  [[ "$result" == *"Installation profile: $profile"* && "$result" == *'Preview complete'* ]] || fail "$profile preview"
  [[ "$result" == *snap-pac* && "$result" == *'greetd.service'* ]] || fail "system settings"
  [[ "$result" == *"passwordless greeter appearance sync"* ]] || fail "greeter sync"
  case "$profile" in
    minimal) [[ "$result" == *zen-browser-bin* && "$result" != *firefox* && "$result" != *blender* && "$result" != *bluetooth.service* ]] || fail minimal ;;
    full) [[ "$result" == *zen-browser-bin* && "$result" == *firefox* && "$result" == *lib32-test-driver* && "$result" == *blender* && "$result" == *boxflat-git* && "$result" == *artcraft-launcher* ]] || fail full ;;
  esac
done
result="$(preview "$tmp/standalone/arch-umbriel-setup.sh" INSTALL_GODOT=1 GODOT_PACKAGE=my-godot INSTALL_STEAM=0 \
  SETUP_PROFILE=minimal INSTALL_BLENDER=1 EXTRA_PACMAN_PACKAGES='pkg-one pkg-two' EXTRA_AUR_PACKAGES=custom-aur ENABLE_SNAPSHOTS=0 ENABLE_GREETD=0)"
[[ "$result" == *my-godot* && "$result" == *blender* && "$result" == *custom-aur* && "$result" == *pkg-one* && "$result" == *pkg-two* ]] || fail "overrides"
[[ "$result" == *'Would fetch'* && "$result" != *snap-pac* && "$result" != *greetd.service* && "$result" != *"passwordless greeter"* ]] || fail "standalone"
result="$(env -i HOME="$tmp/home" USER=tester PATH="$tmp/bin:$PATH" SETUP_PROFILE=minimal INSTALL_BLENDER=0 \
  INSTALL_STEAM=0 "$setup" --profile full --dry-run --no-menu)"
[[ "$result" == *heroic-games* && "$result" != *blender* && "$result" != *'pacman    steam'* ]] || fail "flag precedence"
result="$(env -i HOME="$tmp/home" USER=tester PATH="$tmp/bin:$PATH" WALLPAPER_PARENT_DIR="$tmp/home/My Pictures" \
  "$setup" --dry-run --configs-only)"
[[ "$result" == *'My Pictures/wallpapers'* && "$result" == *'noctalia/settings.toml'* &&
   "$result" != *pacman* && "$result" != *'System backups'* ]] || fail "config-only scope"
[[ "$result" == *"Local source  $PWD/configs"* ]] || fail "checkout discovery"
# A standalone installer can use a checkout or a flat configuration directory.
for source_dir in "$PWD" "$PWD/configs"; do
  result="$(preview "$tmp/standalone/arch-umbriel-setup.sh" CONFIG_SOURCE_DIR="$source_dir")"
  [[ "$result" == *"Local source  $PWD/configs"* ]] || fail "explicit source $source_dir"
done
mkdir -p "$tmp/legacy/wallpapers"
cp -R configs/{alacritty,umbriel,noctalia,luciole} "$tmp/legacy/"
cp "$setup" "$tmp/legacy/setup"
result="$(preview "$tmp/legacy/setup")"
[[ "$result" == *"Local source  $tmp/legacy"* ]] || fail "legacy checkout discovery"
if preview "$setup" CONFIG_SOURCE_DIR="$tmp/missing" >/dev/null 2>&1; then fail "missing source accepted"; fi
[[ -z "$(find "$tmp/home" -mindepth 1 -print -quit)" ]] || fail "unexpected writes or blocked commands"
echo "Dry-run tests passed"
