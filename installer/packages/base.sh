# shellcheck shell=bash
# Official packages installed together, in order, before the optional apps.
# shellcheck disable=SC2034 # Consumed by install_base_packages in installer/src/setup.sh.
BASE_PACKAGES=(
  base-devel
  git
  git-lfs
  github-cli
  pciutils
  greetd
  alacritty
  ttf-jetbrains-mono
  fish
  firefox
  xdg-user-dirs
  xdg-utils
  file-roller
  loupe
  gnome-text-editor
  gnome-calculator
  gnome-disk-utility
  gnome-system-monitor
  xdg-desktop-portal
  # The fallback portal for what xdg-desktop-portal-umbriel doesn't do
  # (settings such as dark mode, and the file chooser without Luciole).
  xdg-desktop-portal-gtk
  dconf
  libsecret
  # Includes pam_gnome_keyring.so, which unlocks the login keyring with
  # the login password.
  gnome-keyring
  avahi
  nss-mdns
  gvfs
  gvfs-smb
  # Luciole's Network view: servers announced over mDNS/DNS-SD (NAS
  # boxes, Macs) through Avahi, and WebDAV; glib-networking adds TLS for
  # davs://. Windows/Samba hosts it finds itself (WS-Discovery).
  gvfs-dnssd
  glib-networking
  gvfs-mtp
  gvfs-afc
  qt6-wayland
  pipewire
  wireplumber
  pipewire-pulse
  pipewire-alsa
  pipewire-jack
  pavucontrol
  # The cursor theme used when the McMojave cursors aren't installed.
  adwaita-cursors
  # Noctalia's brightness control for external monitors (DDC/CI).
  ddcutil
  # Noctalia's power profile and battery controls, and Bluetooth: Fedora
  # Workstation ships them, a bare Arch install doesn't.
  power-profiles-daemon
  upower
  bluez
  bluez-utils
  # Luciole's video thumbnails.
  ffmpeg
  libnewt
  # paccache.timer: keeps the newest 3 versions of each package in pacman's
  # cache instead of every one ever downloaded.
  pacman-contrib
)
