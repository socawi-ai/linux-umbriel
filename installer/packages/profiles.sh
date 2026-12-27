# shellcheck shell=bash
# Profiles set application defaults once, before the optional checklist.
# Boot, snapshots and login have their own defaults in installer/src/setup.sh.
apply_profile() {
  local entry tag var enabled
  SETUP_PROFILE="${SETUP_PROFILE:-full}"
  for entry in "${SETUP_FEATURES[@]}"; do
    IFS='|' read -r tag var _ <<<"$entry"
    [[ "$var" == INSTALL_* && -z "${!var:-}" ]] || continue
    enabled=0
    case "$SETUP_PROFILE" in
      full) enabled=1 ;;
      minimal|desktop) [[ "$tag" != zen ]] || enabled=1 ;;
      personal) [[ "$tag" == blender ]] || enabled=1 ;;
      gaming)
        case "$tag" in
          zen|steam|gamescope|lact|gamemode|mangohud|heroic|controllers|protonupqt) enabled=1 ;;
        esac
        ;;
    esac
    printf -v "$var" '%s' "$enabled"
  done
  log "Installation profile: $SETUP_PROFILE"
}

# Keep the original order of base packages and leave user extras alone.
profile_includes_package() {
  [[ "${SETUP_PROFILE:-full}" == minimal ]] || return 0
  case "$1" in
    git-lfs|github-cli|firefox|file-roller|loupe|gnome-text-editor|gnome-calculator|gnome-disk-utility|gnome-system-monitor) return 1 ;;
    bluez|bluez-utils|ffmpeg|pavucontrol|power-profiles-daemon|upower) return 1 ;;
  esac
  return 0
}

# Steam enables multilib before package installation. Also account for an
# existing multilib repository when checking the other gaming packages.
selected_multilib() {
  [[ "$INSTALL_STEAM" == 1 ]] || multilib_enabled 2>/dev/null
}
