# shellcheck shell=bash
INSTALL_ZEN="${INSTALL_ZEN:-}"
# Optional application defaults. The menu can change the switches before
# install_default_apps runs. Package names remain environment overrides.
# Micro-compositor Valve ships on the Steam Deck; lets Proton games run at a
# fixed resolution/scale and get their own fullscreen surface instead of
# fighting the compositor's window management. Launch a game via Steam's per-game
# launch options with: gamescope -- %command%
INSTALL_GAMESCOPE="${INSTALL_GAMESCOPE:-}"
# Microsoft's build, with the official extension marketplace (AUR).
INSTALL_VSCODE="${INSTALL_VSCODE:-}"
VSCODE_PACKAGE="${VSCODE_PACKAGE:-visual-studio-code-bin}"
# The Godot game engine, opened with Mod+G (official repos).
INSTALL_GODOT="${INSTALL_GODOT:-}"
GODOT_PACKAGE="${GODOT_PACKAGE:-godot}"
INSTALL_BLENDER="${INSTALL_BLENDER:-}"
BLENDER_PACKAGE="${BLENDER_PACKAGE:-blender}"
INSTALL_PROTON_MAIL="${INSTALL_PROTON_MAIL:-}"
PROTON_MAIL_PACKAGE="${PROTON_MAIL_PACKAGE:-proton-mail-bin}"
# Proton's official build, repackaged (AUR).
INSTALL_PROTON_PASS="${INSTALL_PROTON_PASS:-}"
PROTON_PASS_PACKAGE="${PROTON_PASS_PACKAGE:-proton-pass-bin}"
# Anycubic Slicer Next, for Anycubic 3D printers (AUR, prebuilt).
INSTALL_ANYCUBIC_SLICER="${INSTALL_ANYCUBIC_SLICER:-}"
ANYCUBIC_SLICER_PACKAGE="${ANYCUBIC_SLICER_PACKAGE:-anycubicslicernext-bin}"
INSTALL_LOCALSEND="${INSTALL_LOCALSEND:-}"
LOCALSEND_PACKAGE="${LOCALSEND_PACKAGE:-localsend-bin}"
INSTALL_PROTONUP_QT="${INSTALL_PROTONUP_QT:-}"
PROTONUP_QT_PACKAGE="${PROTONUP_QT_PACKAGE:-protonup-qt}"
INSTALL_MCMOJAVE_CURSORS="${INSTALL_MCMOJAVE_CURSORS:-}"
MCMOJAVE_CURSORS_PACKAGE="${MCMOJAVE_CURSORS_PACKAGE:-mcmojave-cursors}"
# Heroic Games Launcher: Epic, GOG and Amazon games (AUR).
INSTALL_HEROIC="${INSTALL_HEROIC:-}"
HEROIC_PACKAGE="${HEROIC_PACKAGE:-heroic-games-launcher-bin}"
# udev rules so game controllers other than Valve's work without root (AUR).
INSTALL_GAME_DEVICES_UDEV="${INSTALL_GAME_DEVICES_UDEV:-}"
GAME_DEVICES_UDEV_PACKAGE="${GAME_DEVICES_UDEV_PACKAGE:-game-devices-udev}"
# Boxflat: settings for Moza Racing wheels, pedals and other sim racing
# gear (AUR, built from git by its author; it has no release package). Its
# udev rules come with it.
INSTALL_BOXFLAT="${INSTALL_BOXFLAT:-}"
BOXFLAT_PACKAGE="${BOXFLAT_PACKAGE:-boxflat-git}"

# In installation order. Ordinary rows specify manager, switch, package,
# display name and an optional reminder. Custom steps own their switches.
install_default_apps() {
  visit_default_apps install
}

# Use the same ordered rows for the read-only preview and the installer.
visit_default_apps() {
  local action="$1"
  "${action}_optional_app" aur "$INSTALL_ZEN" zen-browser-bin "Zen Browser (default browser)"
  "${action}_steam"
  "${action}_optional_app" pacman "$INSTALL_GAMESCOPE" gamescope "gamescope"
  "${action}_lact"
  "${action}_gamemode"
  "${action}_mangohud"
  "${action}_optional_app" aur "$INSTALL_HEROIC" "$HEROIC_PACKAGE" "Heroic Games Launcher"
  "${action}_optional_app" aur "$INSTALL_GAME_DEVICES_UDEV" "$GAME_DEVICES_UDEV_PACKAGE" \
    "Game controller udev rules" "Replug controllers to apply them."
  "${action}_optional_app" aur "$INSTALL_BOXFLAT" "$BOXFLAT_PACKAGE" \
    "Boxflat" "Replug Moza devices to apply its udev rules."
  "${action}_optional_app" aur "$INSTALL_VSCODE" "$VSCODE_PACKAGE" "Visual Studio Code"
  "${action}_optional_app" pacman "$INSTALL_GODOT" "$GODOT_PACKAGE" "Godot"
  "${action}_optional_app" pacman "$INSTALL_BLENDER" "$BLENDER_PACKAGE" "Blender"
  "${action}_optional_app" aur "$INSTALL_MCMOJAVE_CURSORS" "$MCMOJAVE_CURSORS_PACKAGE" "McMojave cursor theme"
  "${action}_optional_app" aur "$INSTALL_PROTON_MAIL" "$PROTON_MAIL_PACKAGE" "Proton Mail"
  "${action}_optional_app" aur "$INSTALL_PROTON_PASS" "$PROTON_PASS_PACKAGE" "Proton Pass"
  "${action}_optional_app" aur "$INSTALL_ANYCUBIC_SLICER" "$ANYCUBIC_SLICER_PACKAGE" "Anycubic Slicer Next"
  "${action}_artcraft_launcher"
  "${action}_optional_app" aur "$INSTALL_LOCALSEND" "$LOCALSEND_PACKAGE" "LocalSend"
  "${action}_optional_app" aur "$INSTALL_PROTONUP_QT" "$PROTONUP_QT_PACKAGE" "ProtonUp-Qt"
  "${action}_extra_aur_packages"
}
