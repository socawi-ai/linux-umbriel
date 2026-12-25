# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Personal Umbriel + Luciole + Noctalia desktop setup for Arch Linux: one Bash installer (`arch-umbriel-setup.sh`), the dotfiles it deploys (`umbriel/`, `luciole/`, `alacritty/`, `noctalia/`, `wallpapers/`), and `arch-umbriel-postinstall.sh`, run after it and a reboot for the machine- and network-specific parts (Moonshine, lsfg-vk, the ufw firewall). README.md is the user documentation; keep it in step with behavior changes.

The project was linux-niri (Niri + Nautilus on Fedora), then had a Fedora installer next to the Arch one; both are gone. The Arch installer still converges a home folder carried over from the Fedora version: `configure_user_environment` removes `10-fedora-umbriel-setup.conf`, and `configure_noctalia_settings` strips the `fedora-umbriel-setup` wallpaper block.

Monitors are generic: no deployed file names an output (`cfg/display.toml` is only comments, there's no `xwayland_primary_output`). A machine's monitors go in `~/.config/umbriel/cfg/machine.toml`, or in `~/.config/umbriel/outputs.toml`, which Noctalia's Umbriel Displays plugin writes; `config.toml` loads both through `[include.optional]` and `deploy_umbriel_config` carries both over when it replaces `~/.config/umbriel`. `umbriel/machine.example.toml` is the author's desk (DP-1 a 3840x2160 OLED at 165 Hz, scale 1.5, so 2560x1440 logical; DP-2 a 3440x1440 ultrawide at x=2560). Keep `machine.toml` free of keys the repo's files set: the docs don't say whether optional includes apply before or after required ones. Still machine-specific: Noctalia's desktop widget positions (DP-1, 2560 wide), its lock screen widgets (DP-1, 3440x1440) and the keyboard layout `se`.

The script stays one self-contained file, so it also works downloaded on its own (it then clones the repo for the configs); the README installs with `git clone`.

## Commands

There's no build. Check scripts with:

```bash
bash -n arch-umbriel-setup.sh arch-umbriel-postinstall.sh
shellcheck -S warning arch-umbriel-setup.sh arch-umbriel-postinstall.sh
umbriel config validate -c umbriel/config.toml   # needs umbriel; --json for diagnostics
luciole config validate luciole/config.toml      # needs luciole
./arch-umbriel-setup.sh --help                   # options: --configs-only, --no-menu, --no-progress
```

The installer only runs on Arch as a normal (non-root) user with sudo. To exercise parts of it, source it without its last line (`main "$@"`) and stub the system-facing helpers:

```bash
head -n -1 arch-umbriel-setup.sh > /tmp/lib.sh
# in a test script: source /tmp/lib.sh; trap - ERR; set +e; then override
#   run_sudo() { "$@"; }  (or make it fail loudly)
# and point HOME (before sourcing: defaults derive from it), USER_BACKUP_ROOT, SYSTEM_BACKUP_ROOT,
# CONFIG_SOURCE_DIR (e.g. the repo), LOG_FILE at a temp dir,
# then call single functions or `main --configs-only`.
```

It runs end to end in an `archlinux` container: a `tester` user with passwordless sudo (makepkg and paru refuse root), `base-devel`, and a `systemctl` shim that drops `--now` and exits 0 for `daemon-reload`/`--user` (no systemd runs in the container). Snapshots and the Limine steps then just warn (no Btrfs, no `limine.conf`); test those functions with fake files (`/etc/mkinitcpio.conf`, `/boot/limine.conf`) by sourcing the script, and for real in a VM installed with archinstall (Limine, Btrfs). The `archlinux` image has no `[multilib]` section at all, unlike a real install, where it's commented out. Neither validator needs a running compositor, so the configs can be checked there too. `umbriel msg --help` lists every keybind action, and `umbriel config schema --json` every config key.

The whiptail menu and the progress bar need a terminal: run under `TERM=xterm-256color script -qec "bash test.sh" typescript`, since a `dumb` TERM makes whiptail exit immediately.

## Installer architecture (`arch-umbriel-setup.sh`)

**Configuration**: every setting is an environment variable with a default at the top of the script, documented in comments there. The script sets up the desktop for the user running it. Files in `$HOME` are written directly; use `run_sudo` for system changes. The script refuses to run as root, and `require_arch` refuses anything but Arch.

**Menu and modes**:
- `SETUP_MODE` is `full` (everything) or `configs` (`--configs-only`: only fetch the repo and deploy configs, with no sudo and no packages). Without whiptail, the mode is asked with a plain prompt (`choose_mode_plain`); libnewt is only installed, with sudo, once a full install is chosen.
- Optional features are the `SETUP_FEATURES` entries (`"tag|VARIABLE|label"`). The whiptail checklist sets each `VARIABLE` to 1 or 0, and the step function checks it. To add a feature, add its variable, a `SETUP_FEATURES` entry and a function that checks the variable.
- `main` runs the steps in `section`s. `TOTAL_SECTIONS` must equal the number of `section` calls in each mode (10 full, 3 configs), so update it when adding or removing sections.

**Error model**: `set -Eeuo pipefail` with an ERR trap that calls `die`.
- Core steps stop the script on failure.
- Snapshots (`install_extras` → `install_snapshots`) instead `warn` and `return 1`, as does each step of the post-install script. They're called as `install_x || warn …`, so errexit is off inside them, and every command that matters must be checked explicitly (`cmd || { warn "…"; return 1; }`).
- `pacman_install` fails on error, `pacman_install_optional` warns, and `pacman_install_best_effort` retries packages one at a time; `aur_install` / `aur_install_optional` likewise through paru.

**Re-runs must be safe**. Everything is meant to converge when the script runs again.
- Replaced files are first copied to timestamped backup roots (`backup_user_path`, `backup_system_path`, or via `write_user_file` / `write_system_file`). `prune_backup_runs` keeps the newest `BACKUP_RUNS_TO_KEEP` runs, user and system, in both modes.
- Generated sections inside user-editable files are delimited by `BEGIN`/`END` marker comments and rewritten in place: the Noctalia wallpaper block in `settings.toml`, the snapshot settings in `/etc/default/limine` (`upsert_marked_system_block`).
- `backup_system_path` checks paths through sudo, because the ESP is root-only.

**Output**:
- `log`, `warn` and `record_change` feed the final summary; `print_next_steps` lists manual follow-ups.
- All output (the script's lines and every command's) goes to the terminal and, through `tee`, to the log file.
- With a terminal, a progress bar is pinned to the bottom two rows (`start_progress`/`stop_progress`), as apt does: they're left out of the terminal's scroll region (DECSTBM), so the log scrolls live above them. `section`, `log` and `warn` redraw it (`progress_update`), straight to `/dev/tty` and in one write each, so it doesn't interleave with the log. An `EXIT` trap and `die` always reset the scroll region; a `WINCH` trap lays it out again after a resize (bash runs it once the current command finishes). Test it by rendering a `script` typescript with a terminal emulator library such as `pyte`.
- sudo's timestamp is kept fresh by a background loop and `GIT_TERMINAL_PROMPT=0` is exported, so a long unattended run doesn't stop at a prompt. Interactive helpers (`ask_yes_no`, `ask_value`) only prompt when `ASSUME_YES` isn't 1.

**Where the configs come from**: run from a clone of this repo (the README's install, detected by `umbriel/config.toml` next to the script), the installer deploys that clone's working tree as it is, without fetching; the user updates it with `git pull`. Run on its own, it clones `CONFIG_REPO_URL` at `CONFIG_REPO_BRANCH` (default `main`) into `~/.cache/arch-umbriel-setup/linux-umbriel`. `CONFIG_SOURCE_DIR` overrides both. The header sets `CONFIG_SOURCE_DIR_WAS_SET=1` for the first and last case, and `clone_or_update_config_repo` then skips the clone. Deployment replaces whole directories:

| Repo | Deployed to |
| --- | --- |
| `umbriel/` | `~/.config/umbriel` (keeping `cfg/machine.toml`, `outputs.toml`, `noctalia-shaders.toml` and `noctalia-shaders/`) |
| `luciole/config.toml` | `~/.config/luciole/config.toml` (only this file: Luciole's GUI saves to `settings.toml` beside it, which is kept) |
| `alacritty/` | `~/.config/alacritty` |
| `noctalia/settings.toml` | `~/.local/state/noctalia/settings.toml` (only this file: the rest of the folder is Noctalia's, e.g. downloaded plugins; then the wallpaper block is regenerated) |
| `wallpapers/wallpapers.tar.xz` | the XDG Pictures folder, under `wallpapers/` |

`verify_config_source` requires all of them to exist. `validate_user_configs` then runs both apps' validators and warns on problems.

**Packages**: pacman (`--needed`, `--noconfirm` with `ASSUME_YES=1`) and the AUR through paru (`--removemake` always, so build-only dependencies don't stay installed; `--skipreview` unless `PARU_REVIEW=1`). `ensure_paru` builds `PARU_PACKAGE` (`paru-bin`) from its AUR git repo with `makepkg -si`. Packages `aur_install` built are collected in `AUR_PACKAGES_BUILT`, and `clean_aur_build_cache` deletes their folders in paru's clone cache at the end (a `lib32-` split package lives in its base's folder). The desktop, Steam, gamescope, LACT, GameMode, MangoHud, Godot and the base tools are in the official repos (the `lib32-` GameMode and MangoHud libraries only when multilib is on, i.e. with Steam; `install_gamemode` adds the user to the `gamemode` group); Heroic, game-devices-udev, VS Code, Proton Mail, Proton Pass, Anycubic Slicer Next, LocalSend, ProtonUp-Qt, McMojave cursors and the Limine snapshot tools (lsfg-vk and Moonshine, in the post-install script) come from the AUR. There's no Flatpak. The base list leaves out what Arch's `base` already has (curl, tar, xz, dbus) and what apps pull in themselves (gtk3/4, qt6-declarative); `pacman-contrib` is there for `paccache.timer`.
- **Order**: `enable_multilib` (when Steam is on) before `upgrade_system` (`pacman -Syu`: Arch doesn't support installing on an outdated system), so one sync covers both.
- **Steam**: `vulkan_driver_packages` picks the 32-bit Vulkan driver from `lspci` (matched case-sensitively: "ATI" is in "CorporATIon") and installs it before Steam, since unattended pacman would pick the first provider. NVIDIA's kernel module is left to the user (warned about).
- **Services**: Arch doesn't enable services on install, so what's needed (`avahi-daemon`, `bluetooth`, `power-profiles-daemon`, `greetd`, `lactd`, `paccache.timer`, the snapshot units) is enabled explicitly.
- **Desktop defaults a bare Arch install lacks** are explicit: bluez, power-profiles-daemon, upower, ffmpeg in `install_base_packages`; for Luciole's Network view, gvfs-smb (SMB shares), gvfs-dnssd + Avahi (DNS-SD discovery, WebDAV) and glib-networking (davs://), while Windows/Samba hosts are found by Luciole's own WS-Discovery client (no wsdd); `configure_mdns_lookup` adds `mdns_minimal` to nsswitch's hosts line; `configure_greetd_keyring` adds `pam_gnome_keyring` to `/etc/pam.d/greetd`. NetworkManager is not installed: the Arch install chose the network stack.
- **Minimal base**: Arch's `base` has no `diffutils`, so no `cmp`/`diff` before `base-devel` is in; `files_identical` compares with `sha256sum`.

**Desktop integration**: the greeter starts `DESKTOP_SESSION_NAME` (`umbriel`, from `/usr/share/wayland-sessions/umbriel.desktop`, which runs `start-umbriel`). `XDG_CURRENT_DESKTOP` is left to Umbriel, since xdg-desktop-portal picks `umbriel-portals.conf` by it, and that file already makes Luciole the file chooser; don't set it in `environment.d`. `configure_file_manager` makes Luciole the `inode/directory` default (`xdg-mime`) and copies its `org.freedesktop.FileManager1` D-Bus service into the user's services, so another installed file manager doesn't win.

**Login screen**: greetd runs `noctalia-greeter-session` as `GREETD_USER` (`greeter`, the user Arch's greetd package creates and Arch's noctalia-greeter tmpfiles entry, `PACKAGED_GREETER_USER`, resets `/var/lib/noctalia-greeter` to); a different user gets an `/etc/tmpfiles.d` override. The greeter's settings (default session, keyboard layout) go in root-owned `/var/lib/noctalia-greeter/greeter.toml`; the greeter writes what it remembers to `sync.toml` beside it and logs to the journal.

**Qt tool launchers**: ProtonUp-Qt (AUR) depends on `qt6-tools`, whose Assistant, Designer, Linguist and D-Bus Viewer launchers would show up in app launchers. `hide_qt_tool_launchers` (both modes) writes `Hidden=true` entries of the same names to `~/.local/share/applications/`, only where the system file exists and the user has none.

**Cursor theme**: `use_installed_cursor_theme` switches `GTK_CURSOR_THEME` to `FALLBACK_CURSOR_THEME` (Adwaita) when it isn't installed, so nothing names a theme that doesn't exist. The repo's `umbriel/cfg/input.toml` names `REPO_CURSOR_THEME` (`McMojave-cursors`); when the theme in use differs (the fallback, a user choice, or the AUR package's `mcmojave-cursors`), the deployed copy's theme line is changed to it.

**Boot (Limine, installed by the user's Arch install, never by the script)**: Plymouth and kernel options (`nowatchdog`) are set early. `add_kernel_options` adds options to `/etc/kernel/cmdline` when limine-entry-tool manages the entries (`ensure_kernel_cmdline_file` seeds it from `/proc/cmdline`, refusing when booted from a snapshot), else to every `cmdline:`/`kernel_cmdline:` line of `limine.conf` (`find_limine_conf`, via sudo since the ESP is root-only). `add_mkinitcpio_hook` edits the `HOOKS=` line in whichever of `mkinitcpio.conf` and `mkinitcpio.conf.d/*.conf` sets it last. `apply_boot_changes` then runs `limine-update` or `mkinitcpio -P` once.
- **Kernel options when limine-entry-tool takes over** (`install_snapshots`): `/etc/kernel/cmdline` is seeded from `/proc/cmdline`, which lacks options the boot steps just put into `limine.conf`, so `add_kernel_options` remembers them (`KERNEL_OPTIONS_WANTED`) and they're re-added. A `KERNEL_CMDLINE[default]` setting in `/etc/default/limine` makes the tool ignore `/etc/kernel/cmdline`; `add_kernel_options` warns then.
- **Snapshots** (`install_snapshots`): needs `/` on a Btrfs subvolume and `limine.conf` at the ESP root (the only place limine-entry-tool writes). A config in an `EFI/<dir>/` folder (archinstall: `EFI/BOOT`, `EFI/arch-limine`) is moved there when it's the ESP's only `limine.conf` (`limine_conf_movable`, checked before anything is installed; `move_limine_conf_to_esp_root`, done after the AUR packages install): copied, checksummed, then renamed to `limine.conf.pre-umbriel` so Limine, which reads the config next to its EFI app first, falls through to the root. The ESP is root-only, so its mount point comes from `run_sudo findmnt`. `setup_snapper_root` keeps the snapshots in their own top-level subvolume at `/.snapshots` (archinstall's `@.snapshots`: unmounted while `snapper create-config` runs, as the Arch wiki does; else `move_snapshots_to_own_subvolume` creates `SNAPSHOTS_SUBVOLUME` and an fstab line). limine-entry-tool doesn't recognize archinstall's flat kernel entries (no `comment: machine-id=`), so it adds its own beside them; `remove_superseded_limine_entries` then drops a top-level entry that isn't the tool's and boots `boot():/vmlinuz-<id>` for an id the tool lists as `kernel-id=<id>` (awk, two passes over the file; other kernels and systems are kept). The tool puts the kernels in a folder (`/+Arch Linux` → `//linux`), and Limine's default, entry 1, is then the folder, which disables autoboot; `set_limine_default_entry` adds `remember_last_entry: yes` and `default_entry: <folder>/<first kernel>` (read from the tool's OS entry, escaped as Limine entry paths need) before the first entry, unless limine.conf already sets them. `install_extras` sets snapshots up last, since snap-pac snapshots every later transaction. snap-pac takes the snapshots; limine-mkinitcpio-hook + limine-snapper-sync list them in Limine, booted read-only with the `btrfs-overlayfs` hook (`sd-btrfs-overlayfs` with a systemd initramfs).

## Umbriel config

- `umbriel/config.toml` includes `umbriel/cfg/*.toml`, plus `noctalia-shaders.toml` (written by the Umbriel Shaders plugin, pointing at shader files in `noctalia-shaders/`), `cfg/machine.toml` and `outputs.toml` when they exist. Included files merge: tables by key, rule lists collect, later scalars win.
- Umbriel's online docs follow its unreleased main branch, so check new actions and keys against the version Arch ships (`umbriel msg --help`, `umbriel config validate`, or the release tag's `src/config/`): an unknown action makes Umbriel start with its default config. 1.1.0 lacks `window-switcher-*`, so Alt+Tab is `window-focus-last` for now.
- Defining `[keybinds]` replaces Umbriel's built-in binds, and a user config replaces the packaged `/usr/share/umbriel/config.toml` entirely, so useful defaults from it (Noctalia's window and layer rules, the hot corner) are copied into `cfg/`.
- In `rules.toml`, rules combine in order and later values win, so the general appearance rule (opacity, blur, rounded corners) is first and app-specific rules override it. Patterns are regexes; they're TOML literal strings ('...') so `\d` needs no escaping.
- Workspaces are Umbriel's dynamic ones, with no named workspaces and no `default_workspace` rules; `workspaces.toml` only sets `back_and_forth`. `Mod+1..9` switch by position (`workspace-switch --index N`). Noctalia's bar labels them by number (its default `label_source = "id"`).

## Noctalia plugins

Umbriel has no plugin system; the Umbriel integrations are Noctalia plugins. The repo's `noctalia/settings.toml` lists them in `[plugins] enabled` (`noctalia/umbriel-companion`, `barrulus/umbriel-shaders` from the official source; `samxu29/umbriel-scratchpad`, `soul/umbriel-keybinds`, `prponkshe/umbriel-displays` from the community source), with default settings. Noctalia's docs don't say a listed plugin is downloaded at startup, only on `noctalia msg plugins enable <id>` (download if needed, then enable), so `enable_noctalia_plugins` runs that for each id `noctalia_plugin_ids` reads from the repo's file, when `noctalia msg plugins list` answers; otherwise the ids go to `NOCTALIA_PLUGINS_PENDING` and `print_next_steps` prints the command. Enabling doesn't place a plugin's bar widget: that's a `[widget.<name>] type = "<author>/<plugin>:<entry>"` table plus the name in a `[bar.default]` lane (entry ids from each plugin's `plugin.toml` `[[widget]] id`). Placed: `umbriel_scratchpad` in `start`, `umbriel_companion` and `umbriel_shaders` in `center`, `umbriel_displays` in `end`; Keybinds has no bar widget placed. Downloads live in `~/.local/state/noctalia/plugins/` (git sources) and `~/.local/share/noctalia/plugins/` (local), which is why only `settings.toml` is deployed into the state folder.

## Post-install script (`arch-umbriel-postinstall.sh`)

What depends on the machine and its network, kept out of the installer: run after it and a reboot, safe to re-run. Self-contained like the installer, with copies of the few helpers it needs (`log`/`warn`/`record_change`, `pacman_install`, `ensure_paru`/`aur_install`, `backup_system_path` into the same `/var/backups/arch-umbriel-setup/<time>` root, `vulkan_driver_packages`), the same `NEWT_COLORS`, but no progress bar or user backups. A whiptail checklist (skipped with `--no-menu` or no terminal) sets `INSTALL_MOONSHINE`, `INSTALL_LSFG_VK`, `CONFIGURE_FIREWALL`. `main` runs `pacman -Syu` first (after `enable_multilib` when lsfg-vk is on), then each step as `step || warn`, firewall last so its rules cover what the steps installed. Test it like the installer: source it without its last line and stub `run_sudo`, `aur_install`, `pacman_install`, `systemctl`, `lspci`.

- **Moonshine** replaced Sunshine (and the old `steam-sunshine-sync.sh`): it streams to Moonlight 6+ from a headless session per stream (its own compositor, ferriscope), not from the Umbriel desktop, so no output or capture setting applies, and it scans Steam (and Heroic, desktop entries) itself. `install_moonshine` installs the 64-bit Vulkan driver for the GPU (the package depends only on mesa), `MOONSHINE_PACKAGE` (`moonshine-bin`, prebuilt, maintained by Moonshine's author; it releases about weekly, so check the PKGBUILD when something changes), adds the user to `moonshine` (a sysusers group from the package) and `input`, and with `ENABLE_MOONSHINE_AUTOSTART` runs `loginctl enable-linger`, enables the system unit `moonshine@$USER` (it runs as the user and needs `/run/user/<uid>`), loads the package's kernel modules now (`systemd-modules-load`, `udevadm trigger`) and starts it; if it isn't active after 3 s, the summary says to reboot (`Restart=always`). Nothing writes `~/.config/moonshine/config.toml`: Moonshine makes it on first start. `disable_old_sunshine` turns off a Sunshine user service left by older installer runs (same ports) and leaves its package, which the summary names. The control panel (47990) has no authentication.
- **lsfg-vk** always builds its 32-bit layer, but its PKGBUILD lists `lib32-gcc-libs` and `lib32-vulkan-icd-loader` only as runtime dependencies, so `install_lsfg_vk` installs them first (`--asdeps`).
- **Firewall** (ufw): `lan_subnets` is `FIREWALL_LAN_SUBNETS`, or with `auto` the kernel's link routes (`proto kernel scope link`) on the default route's interface plus `fe80::/10`. `firewall_rules` lists `port/proto|label` for what's installed (always mDNS 5353/udp and WS-Discovery 3702/udp; Moonshine's ports when `moonshine` is on PATH; LocalSend 53317; Steam Remote Play 27031-27036/udp, 27036-27037/tcp; SSH on `sshd -T`'s port when sshd is enabled or running, so enabling doesn't lock it out). `configure_firewall` prints them (and asks when `ASSUME_YES` isn't 1), sets deny-incoming/allow-outgoing, adds `ufw allow from <subnet> to any port <p> proto <proto> comment "umbriel: <label>"` per subnet (ufw skips existing rules, so re-runs converge; rules for apps removed later stay), and only enables `ufw.service` and `ufw --force enable` when every rule was added. Luciole's WS-Discovery replies may come to an ephemeral port that 3702 doesn't cover; untested on real hardware.
