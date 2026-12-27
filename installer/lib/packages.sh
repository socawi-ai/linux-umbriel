# shellcheck shell=bash
pacman_install() {
  local args=(-S --needed)
  [[ "$ASSUME_YES" == "1" ]] && args+=(--noconfirm)
  run_sudo pacman "${args[@]}" "$@"
}

multilib_enabled() {
  grep -q '^\[multilib\]' /etc/pacman.conf
}

# Steam comes from multilib, which Arch ships
# commented out in /etc/pacman.conf. The next pacman -Syu syncs it.
enable_multilib() {
  if multilib_enabled; then
    log "The multilib repository is already enabled."
    return 0
  fi

  backup_system_path /etc/pacman.conf
  if grep -q '^#\[multilib\]' /etc/pacman.conf; then
    # Uncomments the header and the Include line under it.
    run_sudo sed -i '/^#\[multilib\]$/{s/^#//;n;s/^#[[:space:]]*Include/Include/}' /etc/pacman.conf
  else
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | run_sudo tee -a /etc/pacman.conf >/dev/null
  fi
  multilib_enabled || die "Could not enable the multilib repository in /etc/pacman.conf."
  record_change "Enabled the multilib repository in /etc/pacman.conf."
}

# Arch only supports installing packages on an up-to-date system: a package
# built against newer libraries than the installed ones can break both.
upgrade_system() {
  log "Updating the system (pacman -Syu)."
  local args=(-Syu)
  [[ "$ASSUME_YES" == "1" ]] && args+=(--noconfirm)
  run_sudo pacman "${args[@]}"
}

# paru installs the AUR packages. It's in the AUR itself, so the first time
# it's built from its AUR repo with makepkg.
ensure_paru() {
  have_command paru && return 0

  log "Installing paru ($PARU_PACKAGE) from the AUR."
  pacman_install base-devel git
  local build_dir
  build_dir="$(mktemp -d)"
  if ! git clone --depth 1 "https://aur.archlinux.org/$PARU_PACKAGE.git" "$build_dir/$PARU_PACKAGE"; then
    remove_paru_build "$build_dir"
    die "Could not download $PARU_PACKAGE from the AUR."
  fi
  local makepkg_args=(-si --needed)
  [[ "$ASSUME_YES" == "1" ]] && makepkg_args+=(--noconfirm)
  if ! (cd "$build_dir/$PARU_PACKAGE" && makepkg "${makepkg_args[@]}"); then
    remove_paru_build "$build_dir"
    die "Could not build and install $PARU_PACKAGE."
  fi
  remove_paru_build "$build_dir"

  have_command paru || die "$PARU_PACKAGE was installed, but 'paru' is not in PATH."
  record_change "Installed paru ($PARU_PACKAGE) from the AUR."
}

# Installs AUR (or repo) packages with paru. Unattended, it doesn't stop to
# show the build files; PARU_REVIEW=1 shows them (and asks).
install_with_paru() {
  ensure_paru
  # --removemake: build-only packages (cmake, ...) are removed
  # again afterwards; paru keeps them by default.
  local args=(-S --needed --removemake)
  if [[ "$ASSUME_YES" == "1" ]]; then
    args+=(--noconfirm)
    [[ "$PARU_REVIEW" == "1" ]] || args+=(--skipreview)
  fi
  paru "${args[@]}" "$@"
}
