# Linux Umbriel Setup

A personal desktop setup for Arch Linux and Fedora: the
[Umbriel](https://docs.noctalia.dev/umbriel/) compositor, the
[Noctalia](https://noctalia.dev) shell and the
[Luciole](https://docs.noctalia.dev/luciole/) file manager. There's one
installer per distro, `arch-umbriel-setup.sh` and `fedora-umbriel-setup.sh`,
and both deploy the same configs. A third script, `steam-sunshine-sync.sh`,
adds your Steam games to Sunshine once Steam is set up.

**This is in testing.** Read the script before running it, and only run it
on a system you are prepared to repair. It's tuned for one machine (see
[Adapting it to your machine](#adapting-it-to-your-machine)).

This project was called linux-niri, with `fedora-niri-setup.sh` as the
installer, until the desktop moved from Niri + Nautilus to Umbriel +
Luciole. See [Upgrading from linux-niri](#upgrading-from-linux-niri).

## Requirements

- Arch Linux, or Fedora 45 or newer. The Fedora installer stops on older
  releases (`SKIP_FEDORA_VERSION_CHECK=1` runs it anyway, untested).
- On Arch: Limine as the boot loader, set up by your Arch install; the
  installer doesn't install a boot loader. For snapshots, `/` on Btrfs (see
  [Arch Linux](#arch-linux)).
- A normal user account with sudo. Run the scripts as that user, not with
  `sudo`: they ask for sudo when needed, and set up the desktop for the user
  running them.
- On Fedora, for the rEFInd boot menu: UEFI with Secure Boot off, and
  `/boot` on its own ext4 partition (see [rEFInd boot menu](#refind-boot-menu)).

It works the same over SSH or a bare TTY as in a desktop terminal.

## Install

On Arch Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/socawi-ai/linux-umbriel/main/arch-umbriel-setup.sh -o arch-umbriel-setup.sh
chmod +x arch-umbriel-setup.sh
./arch-umbriel-setup.sh
```

On Fedora:

```bash
curl -fsSL https://raw.githubusercontent.com/socawi-ai/linux-umbriel/main/fedora-umbriel-setup.sh -o fedora-umbriel-setup.sh
chmod +x fedora-umbriel-setup.sh
./fedora-umbriel-setup.sh
```

A menu asks for a full install or a config update. For a full install you
then tick the optional features, and a confirmation screen shows what will
and won't be installed before anything changes. Quit leaves the machine
untouched.

Unattended, with the defaults:

```bash
ASSUME_YES=1 ./arch-umbriel-setup.sh --no-menu     # or ./fedora-umbriel-setup.sh
```

Every feature has an environment variable, listed at the top of the script.
The variables set what's pre-ticked in the menu, and are used as they are
with `--no-menu` (or `SETUP_MENU=0`), or when there's no terminal.

While it installs, the setup log scrolls live in the terminal: every
step and every command's output (pacman or dnf, git, builds). A progress bar pinned
to the bottom shows the current step, how far along the run is, and the
time so far. The same output goes to a log file in your home folder. The
summary prints at the end. `--no-progress` (or `PROGRESS_UI=0`) leaves out
the bar.

## What it installs

Always:

- **Umbriel**, Noctalia's Wayland compositor, with its portal
  (xdg-desktop-portal-umbriel: screen sharing, screenshots, global shortcuts)
- **Noctalia v5**, the shell: bar, launcher, notifications, lock screen, OSDs
- **Luciole**, set as the app for folders, the file manager other apps use
  for "show in folder", and the file chooser
- Alacritty, Fish, Firefox
- PipeWire, pavucontrol, desktop portals, GTK/Qt Wayland support, GNOME
  Keyring (unlocked at login)
- ddcutil, so the brightness keys set the monitors' brightness over DDC/CI
  (turn DDC/CI on in the monitor's on-screen menu)
- This repo's configs and wallpapers

Optional, ticked by default (Fedora; [Arch's list](#arch-linux) differs a
little):

| Feature | What it is |
| --- | --- |
| Steam, gamescope | Steam from RPM Fusion; Valve's game compositor |
| LACT | GPU control for AMD/Nvidia/Intel, with the `lactd` service |
| VS Code | From Microsoft's repository |
| Flatpak apps | Flathub, with Proton Mail, LocalSend and ProtonUp-Qt |
| Cursors | McMojave cursors (left out, the desktop uses Adwaita's) |
| Login screen | greetd with Noctalia Greeter, starting Umbriel with the `se` keyboard layout |
| Plymouth | Spinner boot splash and a GRUB menu at the ultrawide's resolution |
| Watchdog fix | Blacklists hardware-watchdog modules, silencing a common "watchdog did not stop" shutdown warning |
| rEFInd | A themed boot menu that boots the kernels directly ([details](#refind-boot-menu)) |
| lsfg-vk | Frame generation for Vulkan games, built from source ([details](#lsfg-vk)) |
| Sunshine | Game streaming host ([details](#sunshine)) |

rEFInd, lsfg-vk and Sunshine are set up last. If one of them fails, the
installer warns and finishes the rest; fix the problem and run it again. The
summary lists the manual steps each one leaves.

### Where the packages come from (Fedora)

- Umbriel, its portal, Luciole and Noctalia Greeter: the
  [Terra](https://terra.fyralabs.com) repository, which the installer adds.
  Terra also packages much that Fedora and RPM Fusion ship, so the installer
  limits it to these packages (dnf's `includepkgs`, set with
  `dnf config-manager setopt`).
- Noctalia: Fedora's own repositories.
- Steam: RPM Fusion. LACT and Sunshine: their COPRs. VS Code: Microsoft's
  repository.

## Update configs only

Pick "Update configs only" in the menu, or run:

```bash
./arch-umbriel-setup.sh --configs-only     # or ./fedora-umbriel-setup.sh
```

It fetches this repo and replaces your local configs with the repo's (the
old ones are backed up first):

| From the repo | To |
| --- | --- |
| `umbriel/` | `~/.config/umbriel` |
| `luciole/config.toml` | `~/.config/luciole/config.toml` |
| `alacritty/` | `~/.config/alacritty` |
| `noctalia/` | `~/.local/state/noctalia` |
| `wallpapers/wallpapers.tar.xz` | `wallpapers/` in your Pictures folder |

It then checks the Umbriel and Luciole configs with their own validators and
re-applies the Noctalia wallpaper settings. Nothing else: no packages, no
system changes, no sudo. Settings you change in Luciole's own settings
window are kept: Luciole saves them separately, in
`~/.config/luciole/settings.toml`.

The configs come from GitHub (`main`), not from a local checkout. To deploy
uncommitted changes, point `CONFIG_SOURCE_DIR` at your checkout.

## The desktop

### Umbriel config

The config is in `umbriel/`. `umbriel/config.toml` includes one file per
part from `umbriel/cfg/`:

| File | Contents |
| --- | --- |
| `general.toml` | Autostart (Noctalia), environment variables |
| `display.toml` | Monitors: modes, positions, scale |
| `input.toml` | Keyboard layout, touchpad, focus follows mouse, cursor |
| `layout.toml` | Scrolling layout, gaps, column widths, borders, blur, hot corner |
| `workspaces.toml` | Named workspaces: Web and Dev on DP-1, Stream on DP-2 |
| `keybinds.toml` | Every keybind |
| `rules.toml` | Window rules (workspaces, floating, opacity) and Noctalia's blur |

Most changes apply when a file is saved. Check edits with
`umbriel config validate`. `umbriel msg --help` lists every action a
keybind can run.

### Keybinds

`Mod` is the Super key. `Mod+Shift+Escape` shows them all.

| Keys | Action |
| --- | --- |
| `Mod+Return` | Alacritty |
| `Mod+Ctrl+Return` | Noctalia launcher |
| `Mod+E` | Luciole |
| `Mod+B` / `Mod+S` / `Mod+G` / `Mod+P` | Firefox / Steam / Godot / Proton Mail |
| `Mod+Q` | Close the window |
| `Mod+Arrows` or `Mod+H/J/K/L` | Move focus |
| `Mod+Ctrl+Arrows` or `Mod+Ctrl+H/J/K/L` | Move the column or window |
| `Mod+Shift+Arrows` | Focus another monitor |
| `Mod+1` … `Mod+9` | Switch workspace |
| `Mod+Ctrl+1` … `Mod+Ctrl+9` | Move the column to a workspace |
| `Mod+Tab` | Previous workspace |
| `Mod+R` / `Mod+Minus` / `Mod+Period` | Cycle / shrink / grow the column width |
| `Mod+F` / `Mod+T` / `Mod+W` | Fullscreen / floating / tabbed column |
| `Mod+O` | Overview (or push the pointer into the top-left corner) |
| `Ctrl+Shift+1` / `2` / `3` | Screenshot a region / the monitor / the window |
| `Mod+Alt+L` | Lock |
| `Mod+Shift+Q` | Session menu |
| `Mod+Escape` | Get the keybinds back from a fullscreen app that holds the keyboard |
| `Ctrl+Alt+Delete` | Quit Umbriel (asks first) |

### Luciole

`luciole/config.toml` sets Alacritty as Luciole's terminal. Luciole is also
the open/save dialog for other apps: Umbriel's portal prefers it, with GTK's
dialog as the fallback.

### Adapting it to your machine

The configs are tuned for one machine:

- DP-1 is a 3440x1440 monitor at 144 Hz, and DP-2 a 1920x1080 output used
  for streaming, to its right. Change `umbriel/cfg/display.toml`, and the
  workspaces' outputs in `umbriel/cfg/workspaces.toml`. `umbriel outputs`
  lists your monitors' names and modes.
- The keyboard layout is Swedish (`se`): `umbriel/cfg/input.toml`, and
  `XKB_LAYOUT` for the installer (login screen and environment).
- On Fedora, the GRUB and rEFInd resolutions assume the ultrawide:
  `GRUB_GFXMODE`, `REFIND_RESOLUTION_WIDTH` and `REFIND_RESOLUTION_HEIGHT`.
- Sunshine streams DP-2: `SUNSHINE_CAPTURE_OUTPUT`.

## Arch Linux

`arch-umbriel-setup.sh` sets up the same desktop and configs as the Fedora
installer, with Arch's tools:

- **pacman and paru.** It enables the `multilib` repository (for Steam) and
  updates the system first (`pacman -Syu`), since Arch only supports
  installing packages on an up-to-date system. Umbriel, its portal, Luciole,
  Noctalia, Noctalia Greeter, Steam, gamescope and LACT come from Arch's
  official repositories. [paru](https://github.com/Morganamilo/paru) is built
  from the AUR (`paru-bin`) and installs the rest from the AUR.
- **No Flatpak and no GNOME Software.** The apps that were Flatpaks on Fedora
  come from the AUR.
- **Steam's Vulkan driver** is picked from your GPU (`vulkan-radeon`,
  `vulkan-intel` or `nvidia-utils`, with their 32-bit packages), so pacman
  doesn't choose one for you. For NVIDIA, install the kernel module package
  yourself; `VULKAN_DRIVER_PACKAGES` overrides the choice.
- **What Fedora Workstation has by default** is installed and switched on:
  Bluetooth (`bluez`), power profiles and battery info for Noctalia
  (`power-profiles-daemon`, `upower`), video thumbnails in Luciole
  (`ffmpeg`), and `.local` names through Avahi (`nss-mdns` in
  `/etc/nsswitch.conf`). The login screen unlocks the GNOME keyring with
  your password (`pam_gnome_keyring` in `/etc/pam.d/greetd`). Networking is
  left to your Arch install.

Optional, ticked by default:

| Feature | What it is | From |
| --- | --- | --- |
| Steam | With its 32-bit Vulkan driver | multilib |
| gamescope, LACT | Valve's game compositor; GPU control with `lactd` | official |
| VS Code | Microsoft's build (`visual-studio-code-bin`) | AUR |
| Proton Mail, LocalSend, ProtonUp-Qt | `proton-mail-bin`, `localsend-bin`, `protonup-qt` | AUR |
| Cursors | McMojave cursors (`mcmojave-cursors`) | AUR |
| Login screen | greetd with Noctalia Greeter, starting Umbriel with the `se` layout | official |
| Plymouth | Spinner boot splash | official |
| Watchdog fix | Blacklists hardware-watchdog modules | |
| Snapshots | Btrfs snapshots in Limine's boot menu (below) | official, AUR |
| lsfg-vk | Frame generation for Vulkan games (`lsfg-vk`) | AUR |
| Sunshine | Game streaming host (`sunshine-bin`) | AUR |

**AUR packages** are build scripts published by their maintainers, not by
Arch. An unattended run installs them without stopping to show those
scripts. All the ones above are long-established, but if you want to read
each one first, run with `ASSUME_YES=0 PARU_REVIEW=1`.

### Limine

The installer works with the Limine your Arch install set up, and doesn't
replace it. Plymouth's `quiet splash` and `nowatchdog` are added to the
kernel options: to `/etc/kernel/cmdline` when
[limine-entry-tool](https://gitlab.com/Zesko/limine-entry-tool) manages
Limine's entries (it is with snapshots on), otherwise to every `cmdline:`
line in `limine.conf` (backed up first). Then the initramfs is rebuilt. Set
`LIMINE_CONF_PATH` if `limine.conf` isn't on the ESP at `/boot`, `/efi` or
`/boot/efi` (archinstall's `EFI/BOOT/` and `EFI/arch-limine/` are searched
too).

### Snapshots

With `/` on a Btrfs subvolume (archinstall's `@`), the installer sets up:

- **snapper** for `/`, keeping the newest 20 snapshots. The snapshots live in
  their own subvolume, `@.snapshots`, mounted at `/.snapshots`, so rolling
  back `/` doesn't take them with it. If there's a `@.snapshots` subvolume
  mounted at `/.snapshots` already, it's used; otherwise the installer
  creates it and adds it to `/etc/fstab`.
- **snap-pac**: a snapshot before and after every pacman (and paru)
  transaction.
- **limine-snapper-sync** and **limine-mkinitcpio-hook** (AUR): every
  snapshot appears under "Snapshots" in Limine's menu. A snapshot boots
  read-only, with a writable layer in memory (the `btrfs-overlayfs` hook), so
  nothing you do there sticks unless you keep it with
  `limine-snapper-restore`.

limine-entry-tool then writes Limine's kernel entries itself. Entries your
Arch install wrote into `limine.conf` before may appear twice; once the new
ones boot, remove the old ones.

limine-entry-tool only writes `limine.conf` at the root of the EFI
partition, and Limine reads a `limine.conf` next to its own EFI file first.
archinstall puts the file in `EFI/BOOT/` or `EFI/arch-limine/`, so the
installer copies it to the root, checks the copy, and renames the old one
to `limine.conf.pre-umbriel` (it's also in the backup folder). If more than
one `limine.conf` is on the EFI partition, it stops with a warning instead
and changes nothing: keep the one you boot with at the root and re-run.
archinstall's entries are named like `Arch Linux (linux)`, so they're among
the old ones that appear twice.

## Boot menu, frame generation and streaming

### rEFInd boot menu

Fedora only; on Arch, the boot menu is your Limine (see [Limine](#limine)).

rEFInd becomes the first firmware boot entry and boots the kernels in
`/boot` directly, with no GRUB in between. It's themed with
[rEFInd-nils](https://github.com/NilsPvR/rEFInd-nils). The newest kernel is
the Fedora entry, and older ones are under F2/Tab. Windows shows up too if
it's installed. Each kernel gets the theme's Fedora icon, and a
`kernel-install` hook in `/etc/kernel/install.d/` does the same for new
kernels.

rEFInd doesn't read Fedora's boot entries, so the kernel options are kept in
`/boot/refind_linux.conf`, copied from GRUB's default entry on every run. If
you change kernel options with `grubby`, re-run the installer to copy them
over.

GRUB stays installed as the fallback, and shows its menu when it's used. If
rEFInd ever fails, pick "Fedora" in the firmware boot menu (F12/F2 at POST),
which is Fedora's own shim and GRUB, left untouched. To undo, remove the
rEFInd entry with the `efibootmgr` command shown in the summary.

Requirements:

- **Secure Boot off.** This rEFInd is unsigned. Fedora's shim also can't load
  rEFInd 0.14.2, because of a misaligned section in rEFInd's binary
  ([rhboot/shim#803](https://github.com/rhboot/shim/issues/803)). With
  Secure Boot on, the installer skips rEFInd, removes any old rEFInd boot
  entries, and GRUB stays the boot menu.
- **`/boot` on its own ext4 partition**, which is Fedora's default layout.

Running it again on a machine set up by an earlier version (rEFInd through
shim) converts it. The leftover rEFInd boot entries and files are removed.

### lsfg-vk

[lsfg-vk](https://lsfg-vk.dev) brings Lossless Scaling's frame generation to
Vulkan games. It needs Lossless Scaling bought and installed on Steam,
switched to its `lsfg-vk` beta branch. On Arch it comes from the AUR
(`lsfg-vk` and `lib32-lsfg-vk`). On Fedora, the installer builds it from
source, and re-running it updates and rebuilds lsfg-vk. Fedora doesn't
search `/usr/local/lib64` for libraries, so the installer registers the
layer's library directory in `/etc/ld.so.conf.d/lsfg-vk.conf`, then runs
`vkcube` briefly to check that the Vulkan loader loads the layer.

### Sunshine

[Sunshine](https://github.com/LizardByte/Sunshine) is installed from
LizardByte's COPR (on Arch, from the AUR), set to capture DP-2 (`SUNSHINE_CAPTURE_OUTPUT`) with
wlr-screencopy (`capture = wlr`, as Umbriel's streaming guide does;
`SUNSHINE_CAPTURE_METHOD`), and started on login. Open https://localhost:47990 once afterwards to create
Sunshine's admin login.

### Add Steam games to Sunshine

`steam-sunshine-sync.sh` adds installed Steam games (native or Flatpak) to
Sunshine, with cover art. The installer doesn't run it, because it needs you
logged in to Steam with games installed. Run it then, and again whenever your
games change:

```bash
bash ~/.cache/arch-umbriel-setup/linux-umbriel/steam-sunshine-sync.sh --select     # Arch
bash ~/.cache/fedora-umbriel-setup/linux-umbriel/steam-sunshine-sync.sh --select   # Fedora
```

`--select` opens the game picker, `--help` shows the rest.

When a synced game's stream starts, Umbriel switches to the Stream workspace
(where Steam Big Picture opens, on DP-2); when it ends, Umbriel switches back
to Web and Steam quits. Change the workspaces with `STREAM_WORKSPACE` and
`NATIVE_WORKSPACE`, and keep Steam running with `QUIT_STEAM_ON_STREAM_END=0`.
If Umbriel can't be reached, the stream still starts, and the error is in
Sunshine's log (`journalctl --user -u app-dev.lizardbyte.app.Sunshine`).

Machines that synced games before the move to Umbriel need one more run of
the script, so those games get the Umbriel commands instead of niri's.

## Upgrading from linux-niri

Download the new installer with the [install](#install) command and run it.
On a machine set up by linux-niri, it:

- installs Umbriel and Luciole, and makes Umbriel the login screen's default
  session
- swaps the COPR's `noctalia-git` for Fedora's `noctalia` (they conflict)
- replaces the old `environment.d` file and Noctalia wallpaper settings with
  the new ones
- runs the login screen as Fedora's `greetd` user, and moves its settings to
  `/var/lib/noctalia-greeter/greeter.toml`. The old `greeter.conf` was never
  read by Noctalia Greeter (so the keyboard layout and default session didn't
  apply); it's removed. The `greeter` user it ran as is left; remove it with
  `sudo userdel greeter`

Then run `steam-sunshine-sync.sh` once more (see
[Add Steam games to Sunshine](#add-steam-games-to-sunshine)), so games synced
for niri switch workspaces under Umbriel.

It doesn't uninstall niri or Nautilus: niri stays in the login screen's
session list as a fallback, and `~/.config/niri` is left alone. The repo's
niri config stays in `niri/` for reference, but isn't deployed any more.

What didn't carry over from the niri config: the custom open/close animation
shaders (Umbriel has its own animations), and `Mod+Shift+Comma` and
`Mod+Ctrl+C`, which have no Umbriel equivalent.

## Repository layout

| Path | Contents |
| --- | --- |
| `arch-umbriel-setup.sh` | The Arch Linux installer |
| `fedora-umbriel-setup.sh` | The Fedora installer |
| `steam-sunshine-sync.sh` | Adds Steam games to Sunshine |
| `umbriel/` | Umbriel config |
| `luciole/` | Luciole config |
| `alacritty/` | Alacritty config |
| `noctalia/` | Noctalia shell settings |
| `wallpapers/` | Wallpapers, as one archive |
| `niri/` | The former niri config, for reference only |

## Backups and logs

The installer backs up every file it replaces, and writes a timestamped log
to your home folder.

- User files: `~/.local/share/arch-umbriel-setup/backups/` on Arch,
  `~/.local/share/fedora-umbriel-setup/backups/` on Fedora
- System files: `/var/backups/arch-umbriel-setup/` on Arch,
  `/var/backups/fedora-umbriel-setup/` on Fedora
- Machines set up before the rename from linux-niri also have older backups
  in `~/.local/share/fedora-niri-setup/backups/` and
  `/var/backups/fedora-niri-setup/`. `~/.cache/fedora-niri-setup/` (old
  downloads and builds) isn't used any more and can be deleted.
- Machines set up with the former `fedora-refind-setup.sh` also have
  `/var/backups/fedora-refind-setup/`.

## License

Licensed under the [GNU Affero General Public License v3.0](LICENSE)
(AGPL-3.0). You may use, change and share it; if you share a changed
version, or run one as a network service for others, you must make its
source available under the same license.

Third-party files keep their own licenses.
