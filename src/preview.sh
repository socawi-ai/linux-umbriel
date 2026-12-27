# shellcheck shell=bash
# Dry runs only inspect local state. Never invoke installation steps here.
preview_optional_app() {
  local manager="$1" enabled="$2" package="$3" label="$4"
  [[ "$enabled" == 1 ]] || return 0
  if [[ "${label,,}" == "$package" ]]; then
    printf '  %-9s %s\n' "$manager" "$package"
  else
    printf '  %-9s %-29s %s\n' "$manager" "$package" "$label"
  fi
}

preview_steam() {
  [[ "$INSTALL_STEAM" == 1 ]] || return 0
  local drivers=()
  mapfile -t drivers < <(vulkan_driver_packages)
  if ((${#drivers[@]})); then
    printf '  pacman    %s (Vulkan)\n' "${drivers[*]}"
  else
    printf '  Vulkan driver selection pending GPU detection or pacman provider selection.\n'
  fi
  printf '  pacman    steam (enable multilib before the system upgrade)\n  Set Swedish as the initial Steam language if ~/.steam/registry.vdf is absent.\n'
}

preview_lact() {
  [[ "$INSTALL_LACT" == 1 ]] || return 0
  printf '  pacman    lact\n'
  if [[ "$ENABLE_LACT_SERVICE" == 1 ]]; then printf '            Enable and start lactd.service\n'; fi
}

preview_gamemode() {
  [[ "$INSTALL_GAMEMODE" == 1 ]] || return 0
  local packages=(gamemode)
  if selected_multilib; then packages+=(lib32-gamemode); fi
  printf '  pacman    %s (join the gamemode group if needed)\n' "${packages[*]}"
}

preview_mangohud() {
  [[ "$INSTALL_MANGOHUD" == 1 ]] || return 0
  local packages=(mangohud goverlay)
  if selected_multilib; then packages+=(lib32-mangohud); fi
  printf '  pacman    %s\n' "${packages[*]}"
}

preview_artcraft_launcher() {
  [[ "$INSTALL_ARTCRAFT_LAUNCHER" == 1 ]] || return 0
  printf '  ArtCraft  %s\n' "$ARTCRAFT_LAUNCHER_PACKAGE"
  printf '            Verify and sign the repository key, add the pacman repository and sync.\n'
}

preview_extra_aur_packages() {
  if [[ -n "$EXTRA_AUR_PACKAGES" ]]; then printf '  aur       %s (extra)\n' "$EXTRA_AUR_PACKAGES"; fi
}

preview_packages() {
  local packages=() services=() package width=0 apps
  select_base_packages packages services
  printf '\nSystem upgrade (pacman -Syu) and base packages (%d)\n' "${#packages[@]}"
  for package in "${packages[@]}"; do
    if ((width + ${#package} + 1 > 76)); then printf '\n'; width=0; fi
    printf ' %s' "$package"
    width=$((width + ${#package} + 1))
  done
  printf '\n  Enable %s\n' "${services[*]}"
  printf '  Configure .local name resolution.\n'
  if ! have_command paru; then
    printf '  Build the AUR helper %s if paru is missing.\n' "$PARU_PACKAGE"
  fi
  printf '\nOptional applications\n'
  apps="$(visit_default_apps preview)"
  printf '%s\n' "${apps:-  None selected.}"

  printf '\nDesktop and login\n  pacman    %s %s %s\n' "$UMBRIEL_PACKAGES" "$LUCIOLE_PACKAGE" "$NOCTALIA_PACKAGE"
  printf '  Configure the user environment, GTK theme, cursor and Luciole file manager.\n'
  if [[ "$ENABLE_GREETD" == 1 ]]; then
    printf '  pacman    %s greetd\n' "$NOCTALIA_GREETER_PACKAGE"
    printf '  Enable greetd.service, graphical.target and keyring login via PAM.\n'
    if [[ "$ENABLE_GREETER_PASSWORDLESS_SYNC" == 1 ]]; then
      printf '  Enable passwordless greeter appearance sync for the installing user.\n'
    fi
    if [[ "$DISABLE_CONFLICTING_DISPLAY_MANAGERS" == 1 ]]; then
      printf '  Disable conflicting display managers if enabled and confirmed.\n'
    fi
  else
    printf '  Login screen configuration disabled.\n'
  fi
}

preview_boot() {
  local fs root
  printf '\nBoot and snapshots\n'
  if [[ "$CONFIGURE_PLYMOUTH" == 1 ]]; then
    printf '  pacman    plymouth (theme %s, initramfs hook, quiet splash)\n' "$PLYMOUTH_THEME"
  fi
  if [[ "$DISABLE_HARDWARE_WATCHDOG" == 1 ]]; then
    printf '  Add nowatchdog to the kernel options.\n'
    if [[ -n "$WATCHDOG_MODULES_TO_BLACKLIST" ]]; then
      printf '  Blacklist watchdog modules %s.\n' "$WATCHDOG_MODULES_TO_BLACKLIST"
    fi
  fi
  if [[ "$CONFIGURE_PLYMOUTH" == 1 || "$DISABLE_HARDWARE_WATCHDOG" == 1 ]]; then
    printf '  Rebuild initramfs and update Limine entries as needed.\n'
  fi
  if [[ "$ENABLE_SNAPSHOTS" == 1 ]]; then
    fs="$(findmnt -no FSTYPE / 2>/dev/null || true)"
    root="$(findmnt -no FSROOT / 2>/dev/null || true)"
    printf '  Snapshots selected. Requires a Btrfs root subvolume and compatible Limine setup.\n'
    if [[ -n "$fs" && ( "$fs" != btrfs || "$root" == / || "$root" == *.snapshots* ) ]]; then
      printf '  Would skip snapshots on this root (%s, %s).\n' "$fs" "$root"
    else
      printf '  If eligible, install snapper snap-pac btrfs-progs inotify-tools libnotify (pacman)\n'
      printf '  and %s %s (AUR). Configure /.snapshots, Limine boot entries and cleanup.\n' \
        "$LIMINE_ENTRY_TOOL_PACKAGE" "$LIMINE_SNAPPER_SYNC_PACKAGE"
    fi
  elif [[ "$CONFIGURE_PLYMOUTH" != 1 && "$DISABLE_HARDWARE_WATCHDOG" != 1 ]]; then
    printf '  None selected.\n'
  fi
}

preview_configs() {
  printf '\nConfiguration and wallpaper targets\n'
  if [[ "$CONFIG_SOURCE_DIR_WAS_SET" == 1 ]]; then
    verify_config_source
    printf '  Local source  %s\n' "$CONFIG_SOURCE_DIR"
  else
    printf '  Would fetch branch %s into %s. Remote content not checked.\n' "$CONFIG_REPO_BRANCH" "$CONFIG_REPO_DIR"
  fi
  printf '  %s\n' "$HOME/.config/alacritty" "$HOME/.config/umbriel" \
    "$HOME/.config/luciole/config.toml" "$HOME/$NOCTALIA_CONFIG_RELATIVE_DIR/$NOCTALIA_CONFIG_FILE" \
    "$(localized_pictures_dir)/$WALLPAPER_SUBDIR"
  printf '  Set Odyssey G73SH defaults (4K, 165 Hz, 150%%) if connected without local display settings.\n'
  printf '  Stage and validate during installation. Back up changed files and preserve local monitor and shader settings.\n'
  printf '  Enable configured Noctalia plugins when running and hide installed Qt tool launchers.\n'
  printf '  User backups    %s\n' "$USER_BACKUP_ROOT"
  if [[ "$SETUP_MODE" == full ]]; then
    printf '  System backups  %s\n  Remove build files for AUR packages installed by this run.\n' "$SYSTEM_BACKUP_ROOT"
  fi
  if [[ "$BACKUP_RUNS_TO_KEEP" =~ ^[1-9][0-9]*$ ]]; then
    printf '  Keep the latest %s backup runs per location.\n' "$BACKUP_RUNS_TO_KEEP"
  fi
}

preview_setup() {
  printf 'DRY RUN — no changes will be made.\n'
  SETUP_MODE="${SETUP_MODE:-full}"
  if [[ "$SETUP_MODE" == full ]]; then
    apply_profile
    printf 'Requested packages only. Dependencies, installed versions and repository availability are not checked.\n'
    preview_packages
    preview_boot
  else
    printf 'Configuration update only. No package or system steps.\n'
  fi
  preview_configs
  printf '\nPreview complete. No files changed or packages installed.\n'
}
