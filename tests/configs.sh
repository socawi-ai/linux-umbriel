#!/usr/bin/env bash
# Run the real config-only flow with a disposable checkout, home and archive.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf -- "${tmp:?}"' EXIT
export HOME="$tmp/home with spaces" TMPDIR="$tmp/work" CONFIG_SOURCE_DIR="$tmp/repo"
export WALLPAPER_PARENT_DIR="$HOME/Pictures" NOCTALIA_WALLPAPER_MONITORS=DP-1
export SYSTEM_BACKUP_ROOT="$tmp/system/run" NOCTALIA_WALLPAPER_FILE=first.jpg
mkdir -p "$HOME/.config/umbriel/cfg" "$TMPDIR" "$CONFIG_SOURCE_DIR/wallpapers" "$tmp/images"
cp -a alacritty umbriel noctalia luciole "$CONFIG_SOURCE_DIR/"
echo '# local' >"$HOME/.config/umbriel/cfg/machine.toml"
echo '# display' >"$HOME/.config/umbriel/outputs.toml"
echo 'first' >"$tmp/images/first.jpg"
echo 'second' >"$tmp/images/second.jpg"
archive="$CONFIG_SOURCE_DIR/wallpapers/wallpapers.tar.xz"
tar -cJf "$archive" -C "$tmp/images" .
fail() { echo "FAIL: $*" >&2; cat "$tmp/log" >&2; exit 1; }

# A fresh Bash process keeps errexit and the installer EXIT trap active even
# for cases where the caller expects a failure.
deploy() {
  USER_BACKUP_ROOT="$tmp/backups/$1" LOG_FILE="$tmp/$1.log" SCENARIO="$1" bash -c '
    source <(head -n -1 arch-umbriel-setup.sh)
    require_arch() { :; }
    sudo() { touch "$HOME/sudo"; exit 1; }
    hide_qt_tool_launchers() { :; }
    enable_noctalia_plugins() { :; }
    odyssey_connector() { echo DP-3; }
    detect_connected_outputs() { :; }
    noctalia() { [[ "$1 $2" == "config validate" && "$3" == "$TMPDIR/"* ]] && grep -q "wallpaper.default" "$3"; }
    luciole() { [[ "$1 $2" == "config validate" && "$3" == "$TMPDIR/"* ]]; }
    umbriel() {
      [[ "$4" == "$TMPDIR/"* && ( -f "${4%/*}/cfg/machine.toml" || -f "${4%/*}/outputs.toml" ) && "$SCENARIO" != reject ]]
    }
    mv() {
      if [[ "$SCENARIO" == rollback && "${!#}" == "$HOME/.config/luciole/config.toml" && "$*" == */new\ * ]]; then
        return 1
      fi
      command mv "$@"
    }
    main --configs-only --no-menu --no-progress
  ' >"$tmp/log" 2>&1
}

pictures="$WALLPAPER_PARENT_DIR/wallpapers"
terminal="$HOME/.config/alacritty/alacritty.toml"
deploy first || fail first
[[ "$(<"$pictures/first.jpg")" == first ]] || fail "first install"
echo 'personal' >"$pictures/mine.jpg"
original="$(stat -c '%i %y' "$terminal" "$pictures/first.jpg" "$HOME/.local/state/noctalia/settings.toml")"
deploy unchanged || fail unchanged
grep -q 'Unchanged: 5' "$tmp/log" || fail "unexpected changes"
if grep -q 'Extracting' "$tmp/log"; then fail "extracted unchanged archive"; fi
[[ ! -e "$tmp/backups" && "$original" == "$(stat -c '%i %y' "$terminal" "$pictures/first.jpg" "$HOME/.local/state/noctalia/settings.toml")" ]] || fail "rewrote unchanged files"

echo damage >"$pictures/second.jpg"
deploy repair || fail repair
[[ "$(<"$pictures/second.jpg")" == second && "$(<"$tmp/backups/repair$pictures/second.jpg")" == damage ]] || fail "repair"
[[ "$(find "$tmp/backups/repair" -type f | wc -l)" == 1 ]] || fail "redundant backups"
echo updated >"$tmp/images/first.jpg"
tar -cJf "$archive" -C "$tmp/images" .
deploy archive || fail archive
[[ "$(<"$pictures/first.jpg")" == updated && "$(<"$pictures/mine.jpg")" == personal ]] || fail "changed archive"

echo '# changed' >>"$CONFIG_SOURCE_DIR/alacritty/alacritty.toml"
echo '# new' >"$CONFIG_SOURCE_DIR/umbriel/new.toml"
echo '# changed' >>"$CONFIG_SOURCE_DIR/luciole/config.toml"
if deploy reject; then fail "validator ignored"; fi
grep -q 'umbriel rejected' "$tmp/log" || fail "wrong validation error"
[[ ! -e "$tmp/backups/reject" ]] || fail "backups before validation"
if deploy rollback; then fail "activation failure ignored"; fi
grep -q 'Rolled back' "$tmp/log" || fail "rollback missing"
cmp alacritty/alacritty.toml "$terminal" || fail "original not restored"
[[ ! -e "$HOME/.config/umbriel/new.toml" ]] || fail "new file not removed"
[[ -z "$(find "$HOME" -name '.umbriel-update.*')" && -z "$(ls -A "$TMPDIR")" ]] || fail "temporary files leaked"

deploy retry || fail retry
cmp "$CONFIG_SOURCE_DIR/alacritty/alacritty.toml" "$terminal" || fail retry
[[ "$(<"$HOME/.config/umbriel/cfg/machine.toml")" == '# local' && "$(<"$HOME/.config/umbriel/outputs.toml")" == '# display' ]] || fail "lost local settings"
if python3 -I -c 'import tomllib' 2>/dev/null; then
  echo 'bad = [' >>"$CONFIG_SOURCE_DIR/alacritty/alacritty.toml"
  if deploy syntax; then fail "malformed TOML accepted"; fi
  grep -q 'Invalid staged TOML' "$tmp/log" || fail "wrong TOML error"
  cp "$terminal" "$CONFIG_SOURCE_DIR/alacritty/alacritty.toml"
  mv "$CONFIG_SOURCE_DIR/umbriel/cfg/input.toml" "$tmp/input.toml"
  if deploy incomplete; then fail "missing include accepted"; fi
  grep -q 'Missing required Umbriel include' "$tmp/log" || fail "wrong include error"
  mv "$tmp/input.toml" "$CONFIG_SOURCE_DIR/umbriel/cfg/input.toml"
fi
mv "$archive" "$tmp/saved.tar.xz"
cp "$tmp/images/"*.jpg "$CONFIG_SOURCE_DIR/wallpapers/"
echo loose >"$CONFIG_SOURCE_DIR/wallpapers/first.jpg"
deploy loose || fail "loose wallpapers"
[[ "$(<"$pictures/first.jpg")" == loose ]] || fail "loose image missing"
mv "$tmp/saved.tar.xz" "$archive"
deploy restored || fail "restore archive"
display="$HOME/.config/umbriel/outputs.toml"
mv "$display" "$tmp/old-display"
deploy manual || fail "manual monitor settings"
[[ ! -e "$display" ]] || fail "overrode manual monitor settings"
mv "$HOME/.config/umbriel/cfg/machine.toml" "$tmp/manual"
deploy samsung || fail "Samsung defaults"
grep -Fxq '[output."DP-3"]' "$display" && grep -Fxq 'scale = 1.5' "$display" || fail "wrong Samsung defaults"
echo '# customized' >"$display"
deploy custom || fail "custom display"
[[ "$(<"$display")" == '# customized' ]] || fail "reset display"
echo broken >"$archive"
if deploy corrupt; then fail "corrupt archive accepted"; fi
[[ "$(<"$pictures/first.jpg")" == updated && ! -e "$HOME/sudo" ]] || fail "corrupt archive or sudo"
echo "Configuration tests passed"
