# Linux Umbriel Setup

A personal desktop setup for Arch Linux and Fedora: the
[Umbriel](https://docs.noctalia.dev/umbriel/) compositor, the
[Noctalia](https://noctalia.dev) shell and the
[Luciole](https://docs.noctalia.dev/luciole/) file manager. There's one
installer per distro, and both set up the same desktop with the same configs.

**This is in testing.** Read the script before running it, and only run it on
a system you are prepared to repair. The configs are tuned for one machine
(see [Adapting it to your machine](#adapting-it-to-your-machine)).

## Requirements

- **Arch Linux**, with Limine as the boot loader (the installer doesn't
  install one). For snapshots, `/` on Btrfs.
- **Fedora 45** or newer.
- A normal user with sudo. Run the installer as that user, not with `sudo`.

## Install

Arch Linux:

```bash
sudo pacman -S --needed git
git clone https://github.com/socawi-ai/linux-umbriel.git
cd linux-umbriel
./arch-umbriel-setup.sh
```

Fedora:

```bash
sudo dnf install -y git
git clone https://github.com/socawi-ai/linux-umbriel.git
cd linux-umbriel
./fedora-umbriel-setup.sh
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
./arch-umbriel-setup.sh --configs-only     # or ./fedora-umbriel-setup.sh
```

`--configs-only` copies only the configs and wallpapers, with no packages and
no sudo. Run without it to update everything. The installer uses the configs
in the folder you run it from, so your own edits there are deployed too.

| From the repo | To |
| --- | --- |
| `umbriel/` | `~/.config/umbriel` |
| `luciole/config.toml` | `~/.config/luciole/config.toml` |
| `alacritty/` | `~/.config/alacritty` |
| `noctalia/` | `~/.local/state/noctalia` |
| `wallpapers/wallpapers.tar.xz` | `~/Pictures/wallpapers` |

## What it installs

Always: Umbriel and its portal, Noctalia, Luciole (also the file chooser and
"show in folder" app), Alacritty with Fish, Firefox, PipeWire, GNOME Keyring
(unlocked at login), ddcutil (monitor brightness over DDC/CI), and this repo's
configs and wallpapers.

Optional, ticked by default:

| Feature | Arch | Fedora |
| --- | --- | --- |
| Steam, gamescope, LACT | ✓ | ✓ |
| VS Code | ✓ (AUR) | ✓ (Microsoft's repo) |
| Proton Mail, LocalSend, ProtonUp-Qt | ✓ (AUR) | ✓ (Flatpak) |
| McMojave cursors | ✓ | ✓ |
| Login screen (greetd + Noctalia Greeter) | ✓ | ✓ |
| Plymouth boot splash, watchdog warning fix | ✓ | ✓ |
| lsfg-vk frame generation | ✓ | ✓ |
| Sunshine game streaming | ✓ | ✓ |
| Btrfs snapshots in the boot menu | ✓ | – |
| Themed rEFInd boot menu | – | ✓ |

### Arch notes

- Packages come from pacman and the AUR, through
  [paru](https://github.com/Morganamilo/paru). There's no Flatpak. To read
  each AUR build script before it's installed, run with
  `ASSUME_YES=0 PARU_REVIEW=1`.
- The system is updated first (`pacman -Syu`). Steam's Vulkan driver is
  picked from your GPU. For NVIDIA, install the kernel module yourself.
- It adds what Fedora has by default: Bluetooth, power profiles, battery
  info, video thumbnails, and `.local` names on your network.
  Networking is left to your Arch install.
- Build leftovers are removed, and pacman's cache keeps only the newest 3
  versions of each package (`paccache.timer`).
- **Snapshots:** snapper takes a snapshot before and after every pacman
  transaction, and each one is listed in Limine's boot menu. A snapshot
  boots read-only; keep it with `limine-snapper-restore`.
  - The snapshot tools need `limine.conf` at the root of the EFI partition.
    If archinstall put it in `EFI/BOOT/` or `EFI/arch-limine/`, the
    installer moves it there and keeps the old file as
    `limine.conf.pre-umbriel`.
  - Your old boot entries stay in the menu next to the new ones. Once the
    new ones boot, you can delete the old ones from `/boot/limine.conf`.

### Fedora notes

- Umbriel, Luciole and Noctalia Greeter come from the
  [Terra](https://terra.fyralabs.com) repository, limited to those packages.
  Steam comes from RPM Fusion, and LACT and Sunshine from their COPRs.
- **rEFInd** boots the kernels directly, with GRUB kept as the fallback. It
  needs Secure Boot off and `/boot` on its own ext4 partition; otherwise
  it's skipped.

## Keybinds

`Mod` is the Super key. `Mod+Shift+Escape` shows them all.

| Keys | Action |
| --- | --- |
| `Mod+Return` / `Mod+Ctrl+Return` | Alacritty / Noctalia launcher |
| `Mod+E` / `Mod+B` / `Mod+S` | Luciole / Firefox / Steam |
| `Mod+G` / `Mod+P` | Godot / Proton Mail |
| `Mod+Q` | Close the window |
| `Mod+Arrows` or `Mod+H/J/K/L` | Move focus |
| `Mod+Ctrl+Arrows` or `Mod+Ctrl+H/J/K/L` | Move the column or window |
| `Mod+Shift+Arrows` | Focus another monitor |
| `Mod+1` … `9` / `Mod+Ctrl+1` … `9` | Switch to / move the column to a workspace |
| `Mod+Tab` | Previous workspace |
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
  installers keep it):
  ```bash
  cp ~/.config/umbriel/machine.example.toml ~/.config/umbriel/cfg/machine.toml
  ```
  The example is the author's desk: a 4K OLED at 165 Hz (DP-1), an ultrawide
  (DP-2) and a 1080p streaming output (DP-3) that holds the Stream workspace.
  `umbriel outputs` lists your monitors.
- **Keyboard:** Swedish (`se`). Change `umbriel/cfg/input.toml` and the
  installer's `XKB_LAYOUT`.
- **Sunshine** streams what it picks itself unless you name a monitor:
  `SUNSHINE_CAPTURE_OUTPUT=DP-3 ./arch-umbriel-setup.sh`. On Fedora, the GRUB
  and rEFInd resolutions assume a 4K monitor (`GRUB_GFXMODE`,
  `REFIND_RESOLUTION_WIDTH`/`HEIGHT`).

## Sunshine and Steam games

After installing, open https://localhost:47990 once to create Sunshine's
admin login. Then, logged in to Steam with games installed, add them to
Sunshine:

```bash
./steam-sunshine-sync.sh --select
```

Run it again whenever your games change. When a game's stream starts, Umbriel
switches to the Stream workspace (on its own output, if `machine.toml`
puts it on one). When the stream ends, it switches
back and Steam quits. `--help` lists the options.

## Upgrading from linux-niri

This project used to be linux-niri, with Niri and Nautilus. Clone the repo and
run the Fedora installer. It installs Umbriel and Luciole, makes Umbriel the
default session, and moves the login screen's settings. Niri, Nautilus and
`~/.config/niri` are left alone. The old niri config stays in `niri/` for
reference. Then run `./steam-sunshine-sync.sh` once more, so your synced games
use Umbriel's workspaces.

## Backups

Every file the installer replaces is backed up first, in a folder named after
the run's start time:

- `~/.local/share/<installer>/backups/` for your files
- `/var/backups/<installer>/` for system files

`<installer>` is `arch-umbriel-setup` or `fedora-umbriel-setup`. Arch keeps
the newest 5 runs.

## License

[AGPL-3.0](LICENSE). You may use, change and share it. If you share a changed
version, or run one as a network service, you must publish its source under
the same license. Third-party files keep their own licenses.
