# shellcheck shell=bash
# Read-only checks report independently. Never use installation helpers that
# acquire sudo, write logs, download files or start services.
VERIFY_PASSED=0
VERIFY_WARNINGS=0
VERIFY_FAILED=0
VERIFY_PACKAGES=""

verify_result() {
  local marker
  case "$1" in
    pass) marker='✓'; ((VERIFY_PASSED+=1)) ;;
    warn) marker='⚠'; ((VERIFY_WARNINGS+=1)) ;;
    fail) marker='✗'; ((VERIFY_FAILED+=1)) ;;
  esac
  printf '  %s  %-23s %s\n' "$marker" "$2" "$3"
}

verify_packages() {
  local label="$1" package missing=()
  shift
  [[ -n "$VERIFY_PACKAGES" ]] || return 0
  for package in "$@"; do
    if ! grep -Fxq -- "$package" <<<"$VERIFY_PACKAGES"; then missing+=("$package"); fi
  done
  if ((${#missing[@]})); then
    verify_result fail "$label" "Missing packages: ${missing[*]}"
  else
    verify_result pass "$label" "$#/$# installed"
  fi
}

verify_service() {
  local unit="$1" state
  state="$(systemctl is-enabled "$unit" 2>/dev/null || true)"
  case "$state" in
    enabled)
      if systemctl is-failed --quiet "$unit" 2>/dev/null; then
        verify_result fail "$unit" "Enabled but failed. Inspect journalctl -u $unit."
      else
        verify_result pass "$unit" enabled
      fi
      ;;
    "") verify_result warn "$unit" "Cannot query systemd. Check systemctl status $unit." ;;
    *) verify_result fail "$unit" "$state. Check systemctl status $unit." ;;
  esac
}

# These callbacks follow the same feature switches and ordering as setup.
verify_optional_app() {
  if [[ "$2" == 1 ]]; then verify_packages "$4" "$3"; fi
}

verify_steam() {
  [[ "$INSTALL_STEAM" == 1 ]] || return 0
  verify_packages Steam steam
  local drivers=()
  mapfile -t drivers < <(vulkan_driver_packages)
  if ((${#drivers[@]})); then
    verify_packages "Vulkan drivers" "${drivers[@]}"
    if [[ " ${drivers[*]} " == *' nvidia-utils '* && ! -d /sys/module/nvidia ]]; then
      verify_result warn NVIDIA "Kernel module not loaded. Check the driver for the running kernel."
    fi
  else
    verify_result warn Vulkan "No GPU detected. Check lspci or set VULKAN_DRIVER_PACKAGES."
  fi
}

verify_lact() {
  [[ "$INSTALL_LACT" == 1 ]] || return 0
  verify_packages LACT lact
  if [[ "$ENABLE_LACT_SERVICE" == 1 ]]; then verify_service lactd.service; fi
}

verify_gamemode() {
  [[ "$INSTALL_GAMEMODE" == 1 ]] || return 0
  local packages=(gamemode)
  if selected_multilib; then packages+=(lib32-gamemode); fi
  verify_packages GameMode "${packages[@]}"
}

verify_mangohud() {
  [[ "$INSTALL_MANGOHUD" == 1 ]] || return 0
  local packages=(mangohud goverlay)
  if selected_multilib; then packages+=(lib32-mangohud); fi
  verify_packages MangoHud "${packages[@]}"
}

verify_artcraft_launcher() {
  if [[ "$INSTALL_ARTCRAFT_LAUNCHER" == 1 ]]; then verify_packages ArtCraft "$ARTCRAFT_LAUNCHER_PACKAGE"; fi
}

verify_extra_aur_packages() {
  local packages=()
  read -r -a packages <<<"$EXTRA_AUR_PACKAGES"
  if ((${#packages[@]})); then verify_packages "Extra AUR packages" "${packages[@]}"; fi
}

verify_system() {
  local base=() services=() desktop=() service state
  select_base_packages base services
  read -r -a desktop <<<"$UMBRIEL_PACKAGES"
  if ! VERIFY_PACKAGES="$(pacman -Qq 2>/dev/null)" || [[ -z "$VERIFY_PACKAGES" ]]; then
    VERIFY_PACKAGES=""
    verify_result fail Packages "Cannot read the local pacman database. Run full verification on Arch Linux."
  fi
  verify_packages "Base packages" "${base[@]}"
  verify_packages Desktop "${desktop[@]}" "$LUCIOLE_PACKAGE" "$NOCTALIA_PACKAGE"
  if [[ "$CONFIGURE_PLYMOUTH" == 1 ]]; then verify_packages Plymouth plymouth; fi
  visit_default_apps verify

  printf '\nServices and login\n'
  for service in "${services[@]}"; do verify_service "$service"; done
  state="$(systemctl --user is-active pipewire.service 2>/dev/null || true)"
  if [[ "$state" == active ]]; then
    verify_result pass PipeWire running
  else
    verify_result warn PipeWire "${state:-User session unavailable}. Check systemctl --user status pipewire.service after login."
  fi
  if [[ "$ENABLE_GREETD" == 1 ]]; then
    verify_packages "Login screen" "$NOCTALIA_GREETER_PACKAGE" greetd
    verify_service greetd.service
    if [[ "$ENABLE_GREETER_PASSWORDLESS_SYNC" == 1 ]]; then
      if state="$(noctalia-greeter passwordless-sync status "$(id -un)" 2>&1)"; then
        if [[ "$state" == *"not enabled"* ]]; then
          verify_result warn "Greeter sync" "$state"
        else
          verify_result pass "Greeter sync" "$state"
        fi
      else
        verify_result warn "Greeter sync" "Cannot confirm passwordless sync. $state"
      fi
    fi
    verify_login /etc/greetd/config.toml /etc/pam.d/greetd "/usr/share/wayland-sessions/$DESKTOP_SESSION_NAME.desktop"
  fi
}

verify_login() {
  local config="$1" pam="$2" session="$3" binary="$NOCTALIA_GREETER_SESSION_BIN"
  if [[ -z "$binary" ]]; then binary="$(command -v noctalia-greeter-session || true)"; fi
  if [[ ! -x "$binary" || ! -s "$session" ]]; then
    verify_result fail "Login session" "Check noctalia-greeter-session and $session."
  elif [[ -e "$config" && ! -r "$config" ]]; then
    verify_result warn greetd "Cannot read $config as this user."
  elif grep -Fxq "command = \"$(toml_escape "$binary")\"" "$config" 2>/dev/null &&
       grep -Fxq "user = \"$(toml_escape "$GREETD_USER")\"" "$config"; then
    verify_result pass "Login session" "$DESKTOP_SESSION_NAME and Noctalia Greeter configured"
  else
    verify_result fail "Login session" "Check the greeter command and user in $config."
  fi
  if grep -Eq '^auth[[:space:]].*pam_gnome_keyring' "$pam" 2>/dev/null &&
     grep -Eq '^session[[:space:]].*pam_gnome_keyring' "$pam"; then
    verify_result pass "Login keyring" "PAM entries present"
  else
    verify_result warn "Login keyring" "Check auth and session entries in $pam."
  fi
}

verify_boot() {
  local file found="" fs root
  printf '\nBoot and snapshots\n'
  for file in "${LIMINE_CANDIDATES[@]}"; do
    if [[ -f "$file" && -r "$file" && -s "$file" ]]; then found="$file"; break; fi
  done
  if [[ -n "$found" ]]; then
    verify_result pass Limine "Readable configuration at $found"
  elif [[ -n "$LIMINE_CONF_PATH" && -x "${LIMINE_CONF_PATH%/*}" && ! -s "$LIMINE_CONF_PATH" ]]; then
    verify_result fail Limine "Missing or empty configuration at $LIMINE_CONF_PATH. Check the EFI mount."
  else
    verify_result warn Limine "No readable limine.conf. Check EFI mount permissions and LIMINE_CONF_PATH."
  fi
  [[ "$ENABLE_SNAPSHOTS" == 1 ]] || return 0
  fs="$(findmnt -no FSTYPE / 2>/dev/null || true)"
  root="$(findmnt -no FSROOT / 2>/dev/null || true)"
  if [[ "$fs" != btrfs || -z "$root" || "$root" == / || "$root" == *.snapshots* ]]; then
    verify_result warn Snapshots "Skipped. Requires a normal Btrfs root subvolume (found ${fs:-unknown} $root)."
    return 0
  fi
  verify_packages Snapshots snapper snap-pac btrfs-progs inotify-tools libnotify "$LIMINE_ENTRY_TOOL_PACKAGE" "$LIMINE_SNAPPER_SYNC_PACKAGE"
  verify_service limine-snapper-sync.service
  verify_service snapper-cleanup.timer
  if [[ -d /.snapshots && -s /etc/snapper/configs/root ]] &&
    grep -Fxq "ROOT_SUBVOLUME_PATH=\"$root\"" /etc/default/limine 2>/dev/null; then
    verify_result pass "Snapshot integration" "Snapper root and Limine settings present"
  else
    verify_result warn "Snapshot integration" "Check /.snapshots, /etc/snapper/configs/root and /etc/default/limine, which can require root access."
  fi
}

# Check the deployed files, including required Umbriel includes, without
# staging a replacement or treating unrelated user TOML files as managed.
verify_toml() {
  python3 -IB - "$1" "$2" <<'PY'
import pathlib, sys, tomllib
app, filename = sys.argv[1:]
path = pathlib.Path(filename)

def read(file):
    with file.open("rb") as stream:
        return tomllib.load(stream)

try:
    data = read(path)
    if app == "umbriel":
        includes = data.get("include", {})
        for name in includes.get("files", []):
            read(path.parent / name)
        for name in includes.get("optional", {}).get("files", []):
            if (path.parent / name).exists():
                read(path.parent / name)
    if app == "noctalia":
        wallpaper = data.get("wallpaper", {}).get("default", {}).get("path")
        if wallpaper and not pathlib.Path(wallpaper).is_file():
            sys.exit(f"Missing wallpaper {wallpaper}")
except (OSError, ValueError, TypeError, AttributeError) as error:
    sys.exit(str(error))
PY
}

verify_config_file() {
  local app="$1" path="$2" output checked="File present" args=()
  if [[ ! -f "$path" || ! -r "$path" || ! -s "$path" ]]; then
    verify_result fail "$app" "Missing, empty or unreadable file: $path"
    return 0
  fi
  if have_command python3 && python3 -IB -c 'import tomllib' 2>/dev/null; then
    if ! output="$(verify_toml "$app" "$path" 2>&1)"; then
      verify_result fail "$app" "$path — $output"
      return 0
    fi
    checked="TOML valid"
  fi
  if [[ "$app" == alacritty ]]; then
    if [[ "$checked" == "File present" ]]; then
      verify_result warn "$app" "File present. Python tomllib unavailable for syntax checks."
    else
      verify_result pass "$app" "$checked"
    fi
  elif ! have_command "$app"; then
    verify_result warn "$app" "$checked. Application validator unavailable."
  else
    if [[ "$app" == umbriel ]]; then args+=(-c); fi
    if output="$(timeout 20 "$app" config validate "${args[@]}" "$path" 2>&1)"; then
      verify_result pass "$app" "Configuration valid"
    else
      verify_result fail "$app" "$path — ${output:-validator failed or timed out}"
    fi
  fi
}

verify_wallpapers() {
  local dir cache="$HOME/.cache/arch-umbriel-setup/wallpapers.sha256"
  local archive="$CONFIG_SOURCE_DIR/wallpapers/$WALLPAPER_ARCHIVE_NAME"
  local count output name missing=()
  dir="$(localized_pictures_dir)/$WALLPAPER_SUBDIR"
  if [[ ! -d "$dir" || ! -r "$dir" || ! -x "$dir" ]]; then
    verify_result fail Wallpapers "Missing or inaccessible directory: $dir"
    return 0
  fi
  if [[ ! -s "$dir/$NOCTALIA_WALLPAPER_FILE" ]]; then
    verify_result fail "Default wallpaper" "Missing $dir/$NOCTALIA_WALLPAPER_FILE"
  fi
  if [[ -f "$cache" && -r "$cache" ]]; then
    if output="$(cd "$dir" && sha256sum --strict --quiet --check "$cache" 2>&1)"; then
      count="$(grep -c '^[^#]' "$cache" || true)"
      verify_result pass Wallpapers "$count/$count match the installed checksums"
    else
      verify_result fail Wallpapers "Check $dir and its checksum cache. $output"
    fi
  elif [[ -r "$archive" ]]; then
    if ! output="$(tar -tf "$archive" 2>&1)"; then
      verify_result warn Wallpapers "Cannot list $archive. Only the default was checked."
      return 0
    fi
    count=0
    while IFS= read -r name; do
      [[ -n "$name" && "$name" != */ ]] || continue
      ((count+=1))
      [[ -s "$dir/$name" ]] || missing+=("$name")
    done <<<"$output"
    if ((${#missing[@]})); then
      verify_result fail Wallpapers "Missing or empty: ${missing[*]}"
    elif ((count)); then
      verify_result pass Wallpapers "$count/$count archive files present (contents unchecked)"
    else
      verify_result warn Wallpapers "Empty archive. Only the default was checked."
    fi
  else
    verify_result warn Wallpapers "No checksum cache or local archive. Only the default was checked."
  fi
}

verify_setup() {
  printf 'Arch Umbriel — installation verification (read-only)\n'
  if [[ "$SETUP_MODE" != configs ]]; then
    apply_profile
    verify_system
    verify_boot
  fi
  printf '\nInstalled configurations\n'
  verify_config_file alacritty "$HOME/.config/alacritty/alacritty.toml"
  verify_config_file umbriel "$HOME/.config/umbriel/config.toml"
  verify_config_file luciole "$HOME/.config/luciole/config.toml"
  verify_config_file noctalia "$HOME/$NOCTALIA_CONFIG_RELATIVE_DIR/$NOCTALIA_CONFIG_FILE"
  verify_wallpapers
  printf '\nPassed: %d   Warnings: %d   Failed: %d\n' "$VERIFY_PASSED" "$VERIFY_WARNINGS" "$VERIFY_FAILED"
  if ((VERIFY_FAILED)); then
    printf 'Review missing packages against your profile. Back up local edits before using --configs-only to restore managed files.\n'
  fi
}
