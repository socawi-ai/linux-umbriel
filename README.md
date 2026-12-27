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

Choose a full install or a config update. A full install lets you choose
an application profile, adjust the checklist and confirm. If needed, the
installer installs `libnewt` for the menus first. A copy of the installation
log is saved in your home folder.

### Installation profiles

| Profile | Applications selected by default |
| --- | --- |
| `minimal` | Umbriel, Noctalia, Luciole and the core desktop packages. Only Zen Browser starts checked in the app list. |
| `full` | Everything in Minimal plus Firefox, desktop utilities, Bluetooth, power tools, video thumbnails, Git LFS, GitHub CLI and all optional apps, including Blender. |

Both profiles preselect Zen Browser (`zen-browser-bin` from the AUR) as the
default for web links and HTML files. Deselect Zen or use `INSTALL_ZEN=0`
to keep your browser defaults. Minimal has no other browser by default.
Config-only updates leave browser associations and installed packages alone.
The Super+B shortcut launches `zen-browser` and requires Zen to be installed.

After either choice, use Space to toggle optional apps and Enter to review
the selection. Both profiles keep login, boot splash, watchdog changes and snapshots
selected by default. Adjust these independently in the checklist. Profiles
apply to the full setup only. Switching profiles leaves previously installed
software in place. The post-install streaming and firewall menu is separate.

Existing commands using `desktop`, `gaming` or `personal` through `--profile`
or `SETUP_PROFILE` keep their previous app selections. These names are hidden
from the menu.

### Preview before installing

```bash
./arch-umbriel-setup.sh --dry-run --profile full
INSTALL_BLENDER=1 ./arch-umbriel-setup.sh --dry-run --profile minimal
./arch-umbriel-setup.sh --dry-run --configs-only
```

`--dry-run` skips menus and prints the plan to the terminal. It works outside
Arch and requires no sudo. It creates no setup log, downloads or backups.
The default profile is `full`.

The preview lists requested packages, services, boot changes and configuration
destinations. It uses the current machine for GPU and filesystem detection.
It does not resolve dependencies, check installed versions, validate boot
entries or stage files for a content comparison. A standalone preview
reports where it would fetch the configuration repository.

### Run a full install

Choose a profile directly and review its checklist:

```bash
./arch-umbriel-setup.sh --profile full
```

With `--no-menu`, the default is `full`. The command-line profile
overrides `SETUP_PROFILE`. Explicit feature settings override profile
defaults, and the interactive checklist has the final say. For example,
to add Blender to Minimal without the menu, run

```bash
SETUP_PROFILE=minimal INSTALL_BLENDER=1 ./arch-umbriel-setup.sh --no-menu
```

Use environment variables for one-off changes. For example, to skip Godot
and add two official packages with the rest of the defaults:

```bash
INSTALL_GODOT=0 EXTRA_PACMAN_PACKAGES="ripgrep jq" ./arch-umbriel-setup.sh --no-menu
```

`EXTRA_AUR_PACKAGES` accepts a space-separated list too. These options work
with a standalone download and require no rebuild.

**If a required boot rebuild fails, do not reboot.** Setup stops and prints
the log path and the rebuild command. Fix the reported problem and run that
command successfully before resuming setup. A rerun alone can skip the
rebuild if the configuration files already match.

## Verify an installation

Run verification as the desktop user. It skips menus, logging, sudo, downloads
and installation. Choose the same profile and feature overrides you used for
setup. The installer does not save previous checklist choices.

```bash
./arch-umbriel-setup.sh --verify
./arch-umbriel-setup.sh --verify --profile full
INSTALL_BLENDER=1 ./arch-umbriel-setup.sh --verify --profile minimal
./arch-umbriel-setup.sh --verify --configs-only
```

Verification uses the Full profile by default. It checks the local pacman database,
selected applications, Steam's Vulkan driver packages, service enablement
and failure state, PipeWire, login configuration and readable Limine and
snapshot settings. These checks cannot prove that the machine will boot
or that a snapshot can be restored.

Both modes check the installed configuration files, required Umbriel includes
and wallpapers. TOML syntax checks use Python's `tomllib` when available.
The verifier runs installed application validators and checks wallpaper
contents against the installed checksum cache. Without that cache, it checks
file presence against a local archive when available.

**Exit status** is 1 for failed checks and 0 if there are no failures.
Review warnings even on success. A missing validator, unavailable desktop
session or restricted EFI directory can leave a check incomplete. Verification
reports problems without repairing them. Use `--dry-run` separately to
preview an install.

## Update

```bash
cd linux-umbriel
git pull
./arch-umbriel-setup.sh --configs-only
```

`--configs-only` copies only the configs and wallpapers, with no packages and
no sudo. Run without it to update everything. The installer uses the
[configs](configs/) folder beside the script, including your local edits.
Installed paths stay the same.

For a separate checkout, set `CONFIG_SOURCE_DIR` to its root or directly to
its `configs/` folder. The current installer also accepts older checkouts
with the application folders at the root.

If you saved a standalone installer before the folders moved, download the
latest [setup script](arch-umbriel-setup.sh) before running it again. Older
copies need an explicit path to the new configs for local updates.

```bash
CONFIG_SOURCE_DIR="$PWD/configs" bash /path/to/old-setup.sh --configs-only
```

| From the repo | To |
| --- | --- |
| `configs/umbriel/` | `~/.config/umbriel` |
| `configs/luciole/config.toml` | `~/.config/luciole/config.toml` |
| `configs/alacritty/` | `~/.config/alacritty` |
| `configs/noctalia/settings.toml` | `~/.local/state/noctalia/settings.toml` |
| `configs/wallpapers/wallpapers.tar.xz` | `~/Pictures/wallpapers` |

### How updates work

Both installation modes prepare the five groups above in a temporary
directory. The installer generates the cursor and wallpaper settings and
checks the configured wallpaper before replacing files. It checks TOML
syntax and required Umbriel includes when Python's `tomllib` is available.
It also runs the Umbriel, Luciole and Noctalia validators when installed.
A failed check stops deployment.

Only files whose contents changed are replaced and backed up. New files
need no backup. Local monitor settings, shader files and unrelated files
stay in place. Files removed from the repo also stay on disk. Managed
destinations must be regular files under your home directory. A symlink
at a managed file path stops the update.

The first run extracts the wallpaper archive and caches SHA-256 checksums
in `~/.cache/arch-umbriel-setup/wallpapers.sha256`. Later runs skip
extraction when the archive and installed images still match. If an image
is missing or damaged, the installer extracts the archive again and
repairs only the affected files.

If a file replacement fails, the installer tries to restore the previous
files and remove files it just added. This covers the five groups above.
It cannot undo package installs, plugin downloads or a power loss.
See [Backups](#backups) for recovery copies.

## What it installs

Every full install includes Umbriel and its portal, Noctalia, Luciole
(also the file chooser and "show in folder" app), Alacritty with Fish,
PipeWire, GNOME Keyring, ddcutil and this repo's configs and wallpapers.

The Full profile preselects the following optional apps and tools.

- Steam, gamescope, LACT, GameMode, MangoHud, Heroic Games Launcher (AUR),
  game controller udev rules (AUR), Boxflat for Moza Racing gear (AUR)
- Godot and Blender
- VS Code, Proton Mail, Proton Pass, Anycubic Slicer Next, LocalSend,
  ProtonUp-Qt (AUR)
- ArtCraft launcher, from ArtCraft's own signed pacman repository: the script
  adds their signing key (after checking its fingerprint) and an `[artcraft]`
  section to pacman, so the launcher updates with the system, and Craft apps
  install from the launcher or with pacman (`sudo pacman -S pdfcraft`). If the
  repository can't be reached during the install, it's taken out again.
- McMojave cursors

Both profiles preselect these system options.

- Login screen (greetd + Noctalia Greeter) with passwordless appearance sync
- Plymouth boot splash, watchdog warning fix
- Btrfs snapshots in the boot menu

Game streaming, frame generation and the firewall come afterwards, from
[the post-install script](#after-the-first-reboot).

### Greeter appearance sync

Full setup with the login screen selected runs
`sudo noctalia-greeter passwordless-sync enable "$(id -un)"`. The shipped
Noctalia settings already enable Auto-Sync. The permission covers appearance
changes from your active local session. Login still requires authentication.

Set `ENABLE_GREETER_PASSWORDLESS_SYNC=0` to skip this step and leave existing
permissions unchanged. To revoke the permission, run
`sudo noctalia-greeter passwordless-sync disable "$(id -un)"` and use the
opt-out on future full installs. Config-only updates leave permissions alone.

### Notes

- Packages come from pacman and the AUR, through
  [paru](https://github.com/Morganamilo/paru). There's no Flatpak. To read
  each AUR build script before it's installed, run with
  `ASSUME_YES=0 PARU_REVIEW=1`.
- The system is updated first (`pacman -Syu`). Steam's Vulkan driver is
  picked from your GPU. For NVIDIA, install the kernel module yourself.
- When installing Steam, setup defaults the interface to Swedish (Svenska)
  if `~/.steam/registry.vdf` is absent. Existing Steam settings are preserved.
  You can change the language in Steam under Settings → Interface.
- The Full profile includes Bluetooth, power profiles, battery
  info and video thumbnails. Both profiles support `.local` names. Luciole's Network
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

`configs/noctalia/settings.toml` enables these Umbriel plugins:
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
`[plugins]` in `configs/noctalia/settings.toml`. Settings you change in Noctalia
are saved to `~/.local/state/noctalia/settings.toml`; copy that file into
the repo to keep them, since the next config update overwrites it.

## Keybinds

`Mod` is the Super key. `Mod+Shift+Escape` shows them all.

| Keys | Action |
| --- | --- |
| `Mod+Return` / `Mod+Ctrl+Return` | Alacritty / Noctalia launcher |
| `Mod+E` / `Mod+B` / `Mod+S` | Luciole / Zen Browser / Steam |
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

- **Monitors** use their preferred mode at scale 1 by default. When setup
  detects a connected Samsung Odyssey G73SH and neither `cfg/machine.toml`
  nor `outputs.toml` exists, it creates `~/.config/umbriel/outputs.toml`
  for the detected connector at 3840×2160, 164.989 Hz, 150% scaling,
  position (0, 0), HDR off and SDR white 1000. If you move the monitor to
  another port, update the connector in that file.
  To configure monitors manually on a machine without `outputs.toml`, run
  ```bash
  cp ~/.config/umbriel/machine.example.toml ~/.config/umbriel/cfg/machine.toml
  ```
  The example is the author's desk: a 4K OLED at 165 Hz (DP-1) and an
  ultrawide (DP-2) to its right.
  `umbriel outputs` lists your monitors.

  Or use the Umbriel Displays widget in the bar. It saves to
  `~/.config/umbriel/outputs.toml`, which the installer also keeps. Set each
  monitor in one of the two files, not both.
- **XWayland games** can use the native resolution even with desktop scaling
  enabled. For example, a 4K monitor at 150% scaling keeps a 2560x1440
  desktop while games can use 3840x2160. Some X11 apps may appear smaller.
  To restore scaled X11 output, set `xwayland_native_resolution = false`
  in `~/.config/umbriel/cfg/general.toml`.
- **Lock screen:** the clock and login box in `configs/noctalia/settings.toml` are
  centered on DP-1 for a 2560x1440 logical desktop (3840x2160 at 150%
  scaling). Move them in Noctalia’s settings if
  yours differs.
- **Keyboard:** Swedish (`se`). Change `configs/umbriel/cfg/input.toml` and the
  installer's `XKB_LAYOUT`.

## After the first reboot

```bash
cd linux-umbriel
./arch-umbriel-postinstall.sh
```

Moonshine, lsfg-vk and UFW are selected by default. Browser access is off.
Moonshine installs with the GPU's Vulkan driver. Frame generation with
lsfg-vk is useful if you own Lossless Scaling on Steam.

### Firewall and trusted networks

Run setup at the local console. It refuses to change UFW over SSH. After
package installation, review the detected IPv4 networks, services and rule
changes. Confirm only networks you trust. Pressing Enter declines.
The rules match source addresses across interfaces. A different Wi-Fi
network can reuse the same addresses.

UFW defaults to denying incoming and allowing outgoing traffic. The script
adds rules for discovery, selected Moonshine streaming, installed LocalSend
and Steam, and SSH when enabled or active. Reruns remove obsolete rules
with the installer's `umbriel: ` comment prefix, including old browser and
IPv6 link-local rules. Deselecting Moonshine removes its managed rules.
Other rules remain and may allow additional traffic. Check them with
`sudo ufw status verbose`.

For unattended setup, explicitly supply trusted networks. Replace the
example with your own network. Multiple networks are separated by spaces.

```bash
FIREWALL_LAN_SUBNETS="192.168.1.0/24" ./arch-umbriel-postinstall.sh --no-menu
```

The installer verifies UFW is active, enabled at boot and has the expected
defaults and saved rules before enabling or starting Moonshine. Declining
or failing firewall setup returns an error. Previously running services
remain untouched and partial firewall changes may remain. To install
without starting Moonshine or managing UFW, set both
`ENABLE_MOONSHINE_AUTOSTART=0` and `CONFIGURE_FIREWALL=0`.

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

[Moonshine's control panel](https://github.com/hgaiser/moonshine#control-panel)
defaults to localhost. It has no password and anyone with access can run
commands as you. Regular Moonlight streaming needs no remote panel access.
The optional browser checkbox (`ALLOW_MOONSHINE_BROWSER=1`) opens TCP and
UDP port 47990 through UFW for the trusted networks. Browser access shares
the panel port and also requires Moonshine's own UI allowlist. The installer
leaves that allowlist unchanged. Use a VPN for streaming away from home.

Before starting Moonshine, the script tries to disable the older Sunshine
user service because it uses the same ports.

## Backups

Every file the installer replaces is backed up first, in a folder named after
the run's start time:

- `~/.local/share/arch-umbriel-setup/backups/` for your files
- `/var/backups/arch-umbriel-setup/` for system files

The installer keeps the newest 5 backup folders in each location. Unchanged
config-only runs create no backup folder. Config-only updates prune user
backups only.

## Developing the installers

The two executable scripts at the repository root are ready to use. Each
also runs on its own without the source directories. The [installer](installer/)
folder contains the source, package lists, shared helpers, tests and build
tool. Changes under `configs/` require no rebuild.

Edit `installer/src/setup.sh` or `installer/src/postinstall.sh` for installer-specific behavior.
The setup preview lives in `installer/src/preview.sh` and verification in `installer/src/verify.sh`.
Shared functions live in `installer/lib/`. For persistent changes to the setup packages:

- Edit [installer/packages/base.sh](installer/packages/base.sh) for the base pacman list.
- Edit [installer/packages/profiles.sh](installer/packages/profiles.sh) for application presets and Minimal exclusions.
- Edit [installer/packages/apps.sh](installer/packages/apps.sh) for package names and
  installation order. Ordinary apps share a row for installation and preview. Features
  with extra steps, such as selecting Steam drivers, keep their own functions
  in `installer/src/setup.sh`. The menu entries live in `SETUP_FEATURES` there.

Rebuild after editing `installer/src/`, `installer/lib/` or `installer/packages/` and include the generated
scripts with the source changes. The build uses `cmp` from `diffutils`.

```bash
./installer/tools/build.sh
./installer/tools/build.sh --check
bash installer/tests/build.sh
bash installer/tests/packages.sh
bash installer/tests/profiles.sh
bash installer/tests/dry-run.sh
bash installer/tests/verify.sh
bash installer/tests/setup.sh
bash installer/tests/configs.sh
bash installer/tests/postinstall.sh
```

`--check` reports stale or missing installers without replacing them.

The [Installer tests workflow](.github/workflows/tests.yml) runs on pushes and
pull requests. You can also start it manually from the Actions tab. It checks
Bash syntax, runs ShellCheck at warning level and executes every script in
`installer/tests/*.sh`. See [AGENTS.md](AGENTS.md) for the local checks.

## License

[AGPL-3.0](LICENSE). You may use, change and share it. If you share a changed
version, or run one as a network service, you must publish its source under
the same license. Third-party files keep their own licenses.
