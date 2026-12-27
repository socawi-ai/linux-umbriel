#!/usr/bin/env bash
# Run the standalone verifier against a temporary desktop and query-only tools.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp:?}"' EXIT
home="$tmp/test home"
wall="$home/Pictures/wallpapers"
cache="$home/.cache/arch-umbriel-setup"
mkdir -p "$tmp/bin" "$home/.config" "$home/.local/state/noctalia" "$wall" "$cache"
cp arch-umbriel-setup.sh "$tmp/setup"
cp -R configs/{alacritty,umbriel,luciole} "$home/.config/"
cp configs/noctalia/settings.toml "$home/.local/state/noctalia/"
echo default >"$wall/vpoem3.jpg"
echo other >"$wall/other.jpg"
(cd "$wall" && sha256sum ./*.jpg) >"$cache/wallpapers.sha256"
echo '/Arch Linux' >"$tmp/limine.conf"
# shellcheck source=/dev/null
source installer/packages/base.sh
printf '%s\n' "${BASE_PACKAGES[@]}" umbriel xdg-desktop-portal-umbriel luciole noctalia \
  steam gamescope lact gamemode lib32-gamemode mangohud goverlay lib32-mangohud \
  zen-browser-bin heroic-games-launcher-bin game-devices-udev protonup-qt test-driver \
  boxflat-git visual-studio-code-bin godot blender mcmojave-cursors proton-mail-bin proton-pass-bin \
  anycubicslicernext-bin ai.storyteller.artcraft-launcher localsend-bin >"$tmp/packages"
cat >"$tmp/bin/query" <<'SH'
#!/usr/bin/env bash
cmd="${0##*/}"
case "$cmd $*" in
  'pacman -Qq') cat "$FIXTURE/packages" ;;
  'systemctl is-enabled '*)
    if [[ "$2" == "${DISABLED_UNIT:-}" ]]; then echo disabled; exit 1; fi
    echo enabled ;;
  'systemctl is-failed --quiet '*) [[ "$3" == "${FAILED_UNIT:-}" ]] ;;
  'systemctl --user is-active pipewire.service') echo active ;;
  'findmnt -no FSTYPE /') echo ext4 ;;
  'findmnt -no FSROOT /') echo / ;;
  'umbriel config validate -c '*|'luciole config validate '*|'noctalia config validate '*)
    [[ -s "${!#}" && "$cmd" != "${REJECT:-}" ]] ;;
  *) echo "$cmd $*" >>"$FIXTURE/forbidden"; exit 99 ;;
esac
SH
chmod +x "$tmp/bin/query"
for cmd in pacman systemctl findmnt umbriel luciole noctalia sudo git whiptail tee mktemp curl install paru; do
  ln -s query "$tmp/bin/$cmd"
done
fail() { echo "FAIL: $*" >&2; cat "$tmp/out" >&2; exit 1; }
verify() {
  env -i HOME="$home" USER=tester TMPDIR="$home" PATH="$tmp/bin:$PATH" FIXTURE="$tmp" \
    ENABLE_GREETD=0 ENABLE_SNAPSHOTS=0 CONFIGURE_PLYMOUTH=0 VULKAN_DRIVER_PACKAGES=test-driver \
    LIMINE_CONF_PATH="$tmp/limine.conf" WALLPAPER_PARENT_DIR="$home/Pictures" \
    "${overrides[@]}" "$tmp/setup" --verify "$@" >"$tmp/out" 2>&1
}
fingerprint() { find "$home" -printf '%p %s %T@\n' | sort; }
overrides=()
before="$(fingerprint)"
verify --profile full || fail "healthy desktop"
grep -q 'Warnings: 0   Failed: 0' "$tmp/out" || fail "unexpected warnings"
grep -q '2/2 match' "$tmp/out" || fail "wallpaper count"
grep -q 'Vulkan drivers' "$tmp/out" || fail "driver check"
[[ "$before" == "$(fingerprint)" ]] || fail "modified home"

overrides=(INSTALL_GODOT=1 GODOT_PACKAGE=custom-engine DISABLED_UNIT=bluetooth.service FAILED_UNIT=avahi-daemon.service REJECT=luciole)
echo damage >"$wall/other.jpg"
before="$(fingerprint)"
if verify --profile full; then fail "failures accepted"; fi
for expected in custom-engine bluetooth.service avahi-daemon.service luciole other.jpg 'Failed: 5'; do
  grep -q "$expected" "$tmp/out" || fail "missing diagnostic for $expected"
done
[[ "$before" == "$(fingerprint)" ]] || fail "changed damaged installation"
echo other >"$wall/other.jpg"
overrides=(ENABLE_SNAPSHOTS=1)
verify --profile minimal || fail "unsupported snapshots should warn"
grep -q 'Warnings: 1   Failed: 0' "$tmp/out" || fail "warning status"
overrides=()
verify --configs-only || fail "config-only scope"
if grep -q 'Base packages' "$tmp/out"; then fail "unexpected package checks"; fi
if verify --dry-run; then fail "ambiguous mode"; fi
if python3 -IB -c 'import tomllib' 2>/dev/null; then
  mv "$home/.config/umbriel/cfg/input.toml" "$tmp/input.toml"
  echo 'broken = [' >>"$home/.config/alacritty/alacritty.toml"
  if verify --configs-only; then fail "invalid configs accepted"; fi
  grep -q 'input.toml' "$tmp/out" || fail "required include"
  grep -q 'Failed: 2' "$tmp/out" || fail "invalid TOML count"
fi
[[ ! -e "$tmp/forbidden" ]] || fail "unexpected command"
# Check the login wiring against alternate paths, never the host's /etc.
(
  # shellcheck source=/dev/null
  source <(head -n -1 "$tmp/setup")
  trap - ERR
  export NOCTALIA_GREETER_SESSION_BIN="$tmp/bin/query" GREETD_USER=greeter
  printf 'command = "%s"\nuser = "greeter"\n' "$NOCTALIA_GREETER_SESSION_BIN" >"$tmp/greetd"
  printf 'auth optional pam_gnome_keyring.so\nsession optional pam_gnome_keyring.so auto_start\n' >"$tmp/pam"
  echo session >"$tmp/session"
  verify_login "$tmp/greetd" "$tmp/pam" "$tmp/session"
  ((VERIFY_PASSED == 2)) || fail "healthy login"
  echo 'command = "other"' >"$tmp/greetd"
  verify_login "$tmp/greetd" "$tmp/pam" "$tmp/session"
  ((VERIFY_FAILED == 1)) || fail "wrong login command"
) >/dev/null
echo "Verification tests passed"
