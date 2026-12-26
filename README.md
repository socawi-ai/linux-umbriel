# Linux Umbriel Setup

A personal desktop setup for Arch Linux: the
[Umbriel](https://docs.noctalia.dev/umbriel/) compositor, the
[Noctalia](https://noctalia.dev) shell and the
[Luciole](https://docs.noctalia.dev/luciole/) file manager, installed and
configured by one script.

**This is in testing.** Read the script before running it, and only run it on
a system you are prepared to repair. The configs are tuned for one machine
(see [Adapting it to your machine](#adapting-it-to-your-machine)).

## Requirements

- **Arch Linux**, with Limine as the boot loader (the installer doesn't
  install one). For snapshots, `/` on Btrfs.
- A normal user with sudo. Run the installer as that user, not with `sudo`.

## Install

```bash
sudo pacman -S --needed git
git clone https://github.com/socawi-ai/linux-umbriel.git
cd linux-umbriel
./arch-umbriel-setup.sh
```

A menu asks for a full install or a config update. Then you tick the
optional features and confirm. Nothing changes before you confirm. While it
runs, the log scrolls in the terminal with a progress bar at the bottom. A
copy of the log is saved in your home folder.

Unattended, with the defaults: `ASSUME_YES=1 ./arch-umbriel-setup.sh --no-menu`.
Every setting is an environment variable at the top of the script.

## Update

```bash
cd linux-umbriel
git pull
./arch-umbriel-setup.sh --configs-only
```

`--configs-only` copies only the configs and wallpapers, with no packages and
no sudo. Run without it to update everything. The installer uses the configs
in the folder you run it from, so your own edits there are deployed too.

| From the repo | To |
| --- | --- |
| `umbriel/` | `~/.config/umbriel` |
| `luciole/config.toml` | `~/.config/luciole/config.toml` |
| `alacritty/` | `~/.config/alacritty` |
| `noctalia/settings.toml` | `~/.local/state/noctalia/settings.toml` |
| `wallpapers/wallpapers.tar.xz` | `~/Pictures/wallpapers` |

## What it installs

Always: Umbriel and its portal, Noctalia, Luciole (also the file chooser and
"show in folder" app), Alacritty with Fish, Firefox, PipeWire, GNOME Keyring
(unlocked at login), ddcutil (monitor brightness over DDC/CI), and this repo's
configs and wallpapers.

Optional, ticked by default:

- Steam, gamescope, LACT, GameMode, MangoHud, Heroic Games Launcher (AUR),
  game controller udev rules (AUR), Boxflat for Moza Racing gear (AUR)
- Godot
- VS Code, Proton Mail, Proton Pass, Anycubic Slicer Next, LocalSend,
  ProtonUp-Qt (AUR)
- ArtCraft launcher, from ArtCraft's own signed pacman repository: the script
  adds their signing key (after checking its fingerprint) and an `[artcraft]`
  section to pacman, so the launcher updates with the system, and Craft apps
  install from the launcher or with pacman (`sudo pacman -S pdfcraft`). If the
  repository can't be reached during the install, it's taken out again.
- McMojave cursors
- Login screen (greetd + Noctalia Greeter)
- Plymouth boot splash, watchdog warning fix
- Btrfs snapshots in the boot menu

Game streaming, frame generation and the firewall come afterwards, from
[the post-install script](#after-the-first-reboot).

### Notes

- Packages come from pacman and the AUR, through
  [paru](https://github.com/Morganamilo/paru). There's no Flatpak. To read
  each AUR build script before it's installed, run with
  `ASSUME_YES=0 PARU_REVIEW=1`.
- The system is updated first (`pacman -Syu`). Steam's Vulkan driver is
  picked from your GPU. For NVIDIA, install the kernel module yourself.
- It adds what a desktop expects: Bluetooth, power profiles, battery info,
  video thumbnails, and `.local` names on your network. Luciole's Network
  view finds Windows and Samba PCs, and NAS boxes or Macs that announce
  themselves over mDNS (gvfs-smb, gvfs-dnssd, Avahi).
  Networking is left to your Arch install.
- ProtonUp-Qt needs Qt's developer tools; their launchers (Qt Designer,
  Linguist, Assistant, D-Bus Viewer) are hidden. Delete their files in
  `~/.local/share/applications/` to show them again.
- Build leftovers are removed, and pacman's cache keeps only the newest 3
  versions of each package (`paccache.timer`).
- **Snapshots:** snapper takes a snapshot before and after every pacman
  transaction, and each one is listed in Limine's boot menu. A snapshot
  boots read-only; keep it with `limine-snapper-restore`.
  - The snapshot tools need `limine.conf` at the root of the EFI partition.
    If archinstall put it in `EFI/BOOT/` or `EFI/arch-limine/`, the
    installer moves it there and keeps the old file as
    `limine.conf.pre-umbriel`.
  - The kernel entries your Arch install wrote are replaced by the snapshot
    tool's own (with the Snapshots submenu inside); `limine.conf` is backed
    up first. Snapshots are set up last, so the install's own package
    installs aren't snapshotted.
  - Limine boots the last entry you booted (`remember_last_entry`), and
    the kernel by default, instead of waiting in the menu.

### Noctalia plugins

`noctalia/settings.toml` enables these Umbriel plugins:
[Umbriel Companion](https://github.com/noctalia-dev/official-plugins/tree/main/umbriel-companion),
Umbriel Shaders, Umbriel Scratchpad, Umbriel Keybinds and Umbriel Displays.
Noctalia downloads a plugin when it's enabled, which needs Noctalia running:
run from your desktop, the installer does it; after a fresh install, it
prints the command to run once you're logged in. The bar shows Umbriel
Scratchpad on the left, Umbriel Companion and Umbriel Shaders in the
middle, and Umbriel Displays on the right. Shaders you pick are saved to
`~/.config/umbriel/noctalia-shaders.toml` and the `noctalia-shaders/` folder
beside it; the config already loads them, and the installer keeps them. To
change the list of plugins, edit
`[plugins]` in `noctalia/settings.toml`. Settings you change in Noctalia
are saved to `~/.local/state/noctalia/settings.toml`; copy that file into
the repo to keep them, since the next config update overwrites it.

## Keybinds

`Mod` is the Super key. `Mod+Shift+Escape` shows them all.

| Keys | Action |
| --- | --- |
| `Mod+Return` / `Mod+Ctrl+Return` | Alacritty / Noctalia launcher |
| `Mod+E` / `Mod+B` / `Mod+S` | Luciole / Firefox / Steam |
| `Mod+G` / `Mod+P` | Godot / Proton Mail |
| `Mod+Q` | Close the window |
| `Mod+Arrows` | Move focus |
| `Mod+Ctrl+Arrows` | Move the column or window |
| `Mod+Shift+Arrows` | Focus another monitor |
| `Mod+1` … `9` / `Mod+Ctrl+1` … `9` | Switch to / move the column to a workspace |
| `Mod+Tab` | Previous workspace |
| `Alt+Tab` / `Alt+Shift+Tab` | Last window / previous window |
| `Mod+Space` / `Mod+Shift+Space` / `Mod+Ctrl+Space` | Show or hide the scratchpad / send a window to it / put it back |
| `Mod+R` / `Mod+Minus` / `Mod+Period` | Cycle / shrink / grow the column width |
| `Mod+F` / `Mod+T` / `Mod+W` | Fullscreen / floating / tabbed column |
| `Mod+O` | Overview |
| `Ctrl+Shift+1` / `2` / `3` | Screenshot a region / the monitor / the window |
| `Mod+Alt+L` / `Mod+Shift+Q` | Lock / session menu |
| `Mod+Escape` | Take the keyboard back from a fullscreen app |
| `Ctrl+Alt+Delete` | Quit Umbriel (asks first) |

## Adapting it to your machine

- **Monitors:** the repo names no monitor, so Umbriel turns on every monitor
  in its preferred mode at scale 1, left to right. That mode is often 60 Hz,
  so set refresh rate, scale, position and VRR in a file of your own (the
  installer keeps it):
  ```bash
  cp ~/.config/umbriel/machine.example.toml ~/.config/umbriel/cfg/machine.toml
  ```
  The example is the author's desk: a 4K OLED at 165 Hz (DP-1) and an
  ultrawide (DP-2) to its right.
  `umbriel outputs` lists your monitors.

  Or use the Umbriel Displays widget in the bar. It saves to
  `~/.config/umbriel/outputs.toml`, which the installer also keeps. Set each
  monitor in one of the two files, not both.
- **Lock screen:** the clock and login box in `noctalia/settings.toml` are
  placed for a 3440x1440 monitor on DP-1. Move them in Noctalia's settings if
  yours differs.
- **Keyboard:** Swedish (`se`). Change `umbriel/cfg/input.toml` and the
  installer's `XKB_LAYOUT`.

## After the first reboot

```bash
cd linux-umbriel
./arch-umbriel-postinstall.sh
```

A checklist picks the steps, all ticked by default. The script is safe to run
again, for example after installing an app the firewall should let in.

- **Moonshine game streaming** (AUR). It installs your GPU's Vulkan driver
  too and starts Moonshine at boot.
- **lsfg-vk frame generation** (AUR). It's only useful if you own Lossless
  Scaling on Steam.
- **Firewall** (ufw). Incoming connections are allowed only from your home
  network, and only to what your installed apps need:
  - Moonshine
  - LocalSend
  - Steam Remote Play
  - mDNS and WS-Discovery, for finding devices and shares
  - SSH, if it's running

  Outgoing traffic isn't limited. It shows the rules and the networks it
  found before turning anything on. If it picks the wrong network, set it
  yourself: `FIREWALL_LAN_SUBNETS="192.168.1.0/24" ./arch-umbriel-postinstall.sh`.

### Game streaming (Moonshine)

[Moonshine](https://github.com/hgaiser/moonshine) streams to
[Moonlight](https://moonlight-stream.org/) 6.0 or newer. Each stream runs in
its own headless session (a game or Steam Big Picture), not on your desktop,
and your Steam games show up by themselves. It needs a GPU with Vulkan video
encoding (AMD RDNA2 or newer, NVIDIA RTX, Intel Arc).

The script makes Moonshine start at boot (`moonshine@$USER`, with lingering)
and adds you to the `moonshine` and `input` groups. Log out and back in once
afterwards. To pair, add the PC in Moonlight and type the PIN it shows on the
Clients page at http://localhost:47990. Settings are in
`~/.config/moonshine/config.toml`.

Steam runs only once per user, so a stream can't start Steam while it's open
on your desktop. The script adds a `pre_command` to Moonshine's config (from
Moonshine's own tips) that shuts the desktop Steam down first, both for the
Steam Big Picture entry and for your Steam games. Save your game before you
connect. Entries with a `profile` (their own Steam) or a `pre_command` of
their own are left as they are, and the old config is kept beside it as
`config.toml.bak-<time>`. Moonshine makes its config on its first start, so
if it didn't start during the run, run the script again later. To skip this,
run it with `MOONSHINE_CLOSE_DESKTOP_STEAM=0`.

The control panel has no password, and anyone who can open it can run
commands as you. The firewall keeps it to your home network; to play away
from home, use a VPN. If an older version of the installer set up Sunshine,
its service is turned off, because it uses the same ports. The summary says
how to remove it.

## Backups

Every file the installer replaces is backed up first, in a folder named after
the run's start time:

- `~/.local/share/arch-umbriel-setup/backups/` for your files
- `/var/backups/arch-umbriel-setup/` for system files

Only the newest 5 runs are kept.

## License

[AGPL-3.0](LICENSE). You may use, change and share it. If you share a changed
version, or run one as a network service, you must publish its source under
the same license. Third-party files keep their own licenses.
