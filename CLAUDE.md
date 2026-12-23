# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Personal Umbriel + Luciole + Noctalia desktop setup for Arch Linux and Fedora 45 or newer: one Bash installer per distro (`arch-umbriel-setup.sh`, `fedora-umbriel-setup.sh`), the dotfiles both deploy (`umbriel/`, `luciole/`, `alacritty/`, `noctalia/`, `wallpapers/`), and `steam-sunshine-sync.sh`, which is run separately once Steam is logged in with games installed. README.md is the user documentation; keep it in step with behavior changes.

The project was linux-niri (installer `fedora-niri-setup.sh`) while the desktop was Niri + Nautilus; it was renamed with the move to Umbriel + Luciole. `niri/` is kept for reference only: nothing deploys it. Paths on the machine moved from `fedora-niri-setup` to `fedora-umbriel-setup` too; `configure_user_environment` removes the old `environment.d` file, and `configure_noctalia_settings` strips a wallpaper block under either marker name. Keep both of those, and keep the rEFInd marker text (`fedora-refind-setup`), so older installs converge.

Monitors are generic: no deployed file names an output (`cfg/display.toml` is only comments, workspaces have no `home_output`, there's no `xwayland_primary_output`, `SUNSHINE_CAPTURE_OUTPUT` defaults to empty, which leaves `output_name` in sunshine.conf alone). A machine's monitors go in `~/.config/umbriel/cfg/machine.toml`, which `config.toml` loads through `[include.optional]` and `deploy_umbriel_config` carries over when it replaces `~/.config/umbriel`. `umbriel/machine.example.toml` is the author's desk (DP-1 a 3840x2160 OLED at 165 Hz, scale 1.5, so 2560x1440 logical; DP-2 a 3440x1440 ultrawide at x=2560; DP-3 a 1080p Sunshine output at x=6000 holding Stream via `workspaces = ["Stream"]`). Keep `machine.toml` free of keys the repo's files set: the docs don't say whether optional includes apply before or after required ones, and a second `[[workspace]] name = "Stream"` would be a duplicate-declaration error, which is why Stream is homed from the output side. Still machine-specific: Noctalia's widget positions (DP-1, 2560 wide), the keyboard layout `se`, and (Fedora) GRUB/rEFInd resolutions (4K).

**Two installers, shared helpers.** `arch-umbriel-setup.sh` was made from `fedora-umbriel-setup.sh`: the distro-neutral functions (logging, progress bar, menu, backups, config deployment, Noctalia/GTK/environment settings, greeter config, Sunshine capture settings, summary) are copies, with `fedora-umbriel-setup` paths renamed `arch-umbriel-setup`. Each script stays one self-contained file, so it also works downloaded on its own (it then clones the repo for the configs); the README installs with `git clone`. A fix to a shared helper goes into both scripts.

## Commands

There's no build. Check scripts with:

```bash
bash -n arch-umbriel-setup.sh fedora-umbriel-setup.sh steam-sunshine-sync.sh
shellcheck -S warning arch-umbriel-setup.sh fedora-umbriel-setup.sh steam-sunshine-sync.sh
umbriel config validate -c umbriel/config.toml   # needs umbriel; --json for diagnostics
luciole config validate luciole/config.toml      # needs luciole
./fedora-umbriel-setup.sh --help             # options: --configs-only, --no-menu, --no-progress
./steam-sunshine-sync.sh --dry-run --verbose
```

Each installer only runs on its distro as a normal (non-root) user with sudo, so it can't run end to end on other machines. To exercise parts of it elsewhere, source it without its last line (`main "$@"`) and stub the system-facing helpers:

```bash
head -n -1 fedora-umbriel-setup.sh > /tmp/lib.sh
# in a test script: source /tmp/lib.sh; then override
#   require_fedora() { DNF_BIN=dnf; }   run_sudo() { "$@"; }  (or make it fail loudly)
# and point HOME (before sourcing: defaults derive from it), USER_BACKUP_ROOT, SYSTEM_BACKUP_ROOT,
# CONFIG_SOURCE_DIR (e.g. the repo), LOG_FILE at a temp dir,
# then call single functions or `main --configs-only`.
```

Neither validator needs a running compositor, so the configs can be checked in a Fedora 45 container: add Terra (see `enable_terra_repo`), `dnf install umbriel luciole`, copy the folders in and run the two commands above. `umbriel msg --help` lists every keybind action, and `umbriel config schema --json` every config key. The same container, with a `tester` user with passwordless sudo and a `systemctl` shim for `daemon-reload`, can run the full installer with `--no-menu` and the boot, firmware and large-download features turned off (`INSTALL_REFIND=0 CONFIGURE_PLYMOUTH=0 INSTALL_LSFG_VK=0 INSTALL_STEAM=0 ...`).

The Arch installer runs end to end in an `archlinux` container the same way: a `tester` user with passwordless sudo (makepkg and paru refuse root), `base-devel`, and a `systemctl` shim that drops `--now` and exits 0 for `daemon-reload`/`--user` (no systemd runs in the container). Snapshots and the Limine steps then just warn (no Btrfs, no `limine.conf`); test those functions with fake files (`/etc/mkinitcpio.conf`, `/boot/limine.conf`) by sourcing the script, and for real in a VM installed with archinstall (Limine, Btrfs). The `archlinux` image has no `[multilib]` section at all, unlike a real install, where it's commented out.

The whiptail menu and the progress bar need a terminal: run under `TERM=xterm-256color script -qec "bash test.sh" typescript`, since a `dumb` TERM makes whiptail exit immediately.

## Fedora installer architecture (`fedora-umbriel-setup.sh`)

**Fedora 45 minimum**: `require_fedora` refuses older releases unless `SKIP_FEDORA_VERSION_CHECK=1`. Noctalia comes from Fedora's own repos (from 45 on); Umbriel, xdg-desktop-portal-umbriel, Luciole and Noctalia Greeter come from Terra. `enable_terra_repo` bootstraps Terra (`--repofrompath`, as Terra's docs do) and limits it with `dnf config-manager setopt terra.includepkgs=...` to `TERRA_PACKAGES`, so it can't replace Fedora or RPM Fusion packages. Add a package there before installing it from Terra. `install_noctalia_packages` swaps the COPR's `noctalia-git` (installed by older versions) for `noctalia`, since they conflict.

**Configuration**: every setting is an environment variable with a default at the top of the script, documented in comments there. The script sets up the desktop for the user running it (there's no target-user option: Fedora homes are private, so one user can't set up another's). Files in `$HOME` are written directly; use `run_sudo` for system changes. The script refuses to run as root.

**Menu and modes**:
- `SETUP_MODE` is `full` (everything) or `configs` (`--configs-only`: only fetch the repo and deploy configs, with no sudo and no packages). Without whiptail, the mode is asked with a plain prompt (`choose_mode_plain`); newt is only installed, with sudo, once a full install is chosen.
- Optional features are the `SETUP_FEATURES` entries (`"tag|VARIABLE|label"`). The whiptail checklist sets each `VARIABLE` to 1 or 0, and the step function checks it. To add a feature, add its variable, a `SETUP_FEATURES` entry and a function that checks the variable.
- `main` runs the steps in `section`s. `TOTAL_SECTIONS` must equal the number of `section` calls in each mode (10 full, 3 configs), so update it when adding or removing sections.

**Error model**: `set -Eeuo pipefail` with an ERR trap that calls `die`.
- Core steps stop the script on failure.
- rEFInd, lsfg-vk and Sunshine (`install_extras`) instead `warn` and `return 1`, so one failing doesn't stop the others. They're called as `install_x || warn …`, so errexit is off inside them, and every command that matters must be checked explicitly (`cmd || { warn "…"; return 1; }`).
- `dnf_install` fails on error, `dnf_install_optional` warns, and `dnf_install_best_effort` retries packages one at a time.

**Re-runs must be safe**. Everything is meant to converge when the script runs again.
- Replaced files are first copied to timestamped backup roots (`backup_user_path`, `backup_system_path`, or via `write_user_file` / `write_system_file`).
- Generated sections inside user-editable files are delimited by `BEGIN`/`END` marker comments and rewritten in place: the Noctalia wallpaper block in `settings.toml`, and the rEFInd block in `refind.conf`. Keep the rEFInd marker text as it is; it's named after the former `fedora-refind-setup.sh` so older installs are still recognized.
- `backup_system_path` checks paths through sudo, because the ESP is root-only.

**Output**:
- `log`, `warn` and `record_change` feed the final summary; `print_next_steps` lists manual follow-ups.
- All output (the script's lines and every command's) goes to the terminal and, through `tee`, to the log file.
- With a terminal, a progress bar is pinned to the bottom two rows (`start_progress`/`stop_progress`), as apt does: they're left out of the terminal's scroll region (DECSTBM), so the log scrolls live above them. `section`, `log` and `warn` redraw it (`progress_update`), straight to `/dev/tty` and in one write each, so it doesn't interleave with the log. An `EXIT` trap and `die` always reset the scroll region; a `WINCH` trap lays it out again after a resize (bash runs it once the current command finishes). Test it by rendering a `script` typescript with a terminal emulator library such as `pyte`.
- sudo's timestamp is kept fresh by a background loop and `GIT_TERMINAL_PROMPT=0` is exported, so a long unattended run doesn't stop at a prompt. Interactive helpers (`ask_yes_no`, `ask_value`) only prompt when `ASSUME_YES` isn't 1.
- The menu's `NEWT_COLORS` theme is shared with `steam-sunshine-sync.sh`.

**Where the configs come from**: run from a clone of this repo (the README's install, detected by `umbriel/config.toml` next to the script), the installer deploys that clone's working tree as it is, without fetching; the user updates it with `git pull`. Run on its own, it clones `CONFIG_REPO_URL` at `CONFIG_REPO_BRANCH` (default `main`) into `~/.cache/<installer>/linux-umbriel`. `CONFIG_SOURCE_DIR` overrides both. The header sets `CONFIG_SOURCE_DIR_WAS_SET=1` for the first and last case, and `clone_or_update_config_repo` then skips the clone. Deployment replaces whole directories:

| Repo | Deployed to |
| --- | --- |
| `umbriel/` | `~/.config/umbriel` |
| `luciole/config.toml` | `~/.config/luciole/config.toml` (only this file: Luciole's GUI saves to `settings.toml` beside it, which is kept) |
| `alacritty/` | `~/.config/alacritty` |
| `noctalia/` | `~/.local/state/noctalia` (then the wallpaper block is regenerated) |
| `wallpapers/wallpapers.tar.xz` | the XDG Pictures folder, under `wallpapers/` |

`verify_config_source` requires all of them to exist. `validate_user_configs` then runs both apps' validators and warns on problems.

**Desktop integration**: the greeter starts `DESKTOP_SESSION_NAME` (`umbriel`, from `/usr/share/wayland-sessions/umbriel.desktop`, which runs `start-umbriel`). `XDG_CURRENT_DESKTOP` is left to Umbriel, since xdg-desktop-portal picks `umbriel-portals.conf` by it, and that file already makes Luciole the file chooser; don't set it in `environment.d`. `configure_file_manager` makes Luciole the `inode/directory` default (`xdg-mime`) and copies its `org.freedesktop.FileManager1` D-Bus service into the user's services, so a still-installed Nautilus doesn't win.

**Login screen**: greetd runs `noctalia-greeter-session` as `GREETD_USER=greetd`, the user Fedora's greetd package creates; Noctalia Greeter's tmpfiles.d entry resets `/var/lib/noctalia-greeter` to `greetd:greetd` on boot, so a different user gets an `/etc/tmpfiles.d` override. The greeter's settings (default session, keyboard layout) go in root-owned `/var/lib/noctalia-greeter/greeter.toml`; the greeter writes what it remembers to `sync.toml` beside it and logs to the journal. `remove_old_greeter_files` removes the `greeter.conf` and log files older versions wrote.

**Cursor theme**: `use_installed_cursor_theme` switches `GTK_CURSOR_THEME` to `FALLBACK_CURSOR_THEME` (Adwaita) when it isn't installed, so nothing names a theme that doesn't exist. The repo's `umbriel/cfg/input.toml` names `REPO_CURSOR_THEME` (`McMojave-cursors`); when the theme in use differs (the fallback, a user choice, or Arch's AUR package, whose theme is `mcmojave-cursors`), the deployed copy's theme line is changed to it.

**Proton Mail bind (Arch)**: the repo's `umbriel/cfg/keybinds.toml` launches Proton Mail as Fedora's Flatpak (`spawn flatpak run me.proton.Mail`). The Arch installer's `use_native_proton_mail_bind` rewrites the deployed copy to `spawn proton-mail`, the AUR package's command. Umbriel's docs don't say whether `spawn` runs through a shell, so the bind isn't written as a shell fallback.

**Boot**: Plymouth and GRUB look are set early, and kernel options (Plymouth, `nowatchdog`) are set with `grubby`.
- When rEFInd is enabled, it's the first firmware entry and boots the kernels in `/boot` directly (firmware → rEFInd → kernel). It's installed without shim and needs Secure Boot off: rEFInd 0.14.2 can't be loaded by Fedora's shim 16 (rhboot/shim#803).
- With Secure Boot on, `install_refind` skips rEFInd and removes its firmware entries. It also needs `/boot` on its own ext4 partition.
- rEFInd doesn't read BLS entries, so `write_refind_linux_conf` copies GRUB's default options (`grubby --info=DEFAULT`) into `/boot/refind_linux.conf` on every run.
- A `kernel-install` hook (`REFIND_ICON_HOOK`) gives each `/boot/vmlinuz-*` a `.png` icon of the same name.
- GRUB and Fedora's own firmware entry are never removed. GRUB is the fallback, so it always gets a visible menu.
- `run_refind_install` deletes every other firmware entry labeled rEFInd, plus the shim-era files in `EFI/refind`, so earlier shim-based installs converge.

## Arch installer (`arch-umbriel-setup.sh`)

Same structure, menu, modes, error model, output and re-run rules as the Fedora installer above; what differs:

- **Generated from sources**: the Arch-only functions and settings were written separately and combined with the Fedora script's shared helpers; edit `arch-umbriel-setup.sh` directly now, and copy shared-helper fixes between the two scripts by hand.
- **Packages**: `pacman_install` / `_optional` / `_best_effort` (`--needed`, `--noconfirm` with `ASSUME_YES=1`), and `aur_install` / `_optional` through paru (`--removemake` always, so build-only dependencies don't stay installed; `--skipreview` unless `PARU_REVIEW=1`). Packages `aur_install` built are collected in `AUR_PACKAGES_BUILT`, and `clean_aur_build_cache` deletes their folders in paru's clone cache at the end (a `lib32-` split package lives in its base's folder). `prune_backup_runs` keeps the newest `BACKUP_RUNS_TO_KEEP` timestamped backup folders, user and system, in both modes. The base list leaves out what Arch's `base` already has (curl, tar, xz, dbus) and what apps pull in themselves (gtk3/4, qt6-declarative); `pacman-contrib` is there for `paccache.timer`. `ensure_paru` builds `PARU_PACKAGE` (`paru-bin`) from its AUR git repo with `makepkg -si`. The desktop, Steam, gamescope, LACT and the base tools are in the official repos; VS Code, Proton Mail, LocalSend, ProtonUp-Qt, McMojave cursors, lsfg-vk, Sunshine and the Limine snapshot tools come from the AUR. There's no Flatpak and no GNOME Software.
- **Order**: `enable_multilib` (when Steam or lsfg-vk is on) before `upgrade_system` (`pacman -Syu`: Arch doesn't support installing on an outdated system), so one sync covers both.
- **Steam**: `vulkan_driver_packages` picks the 32-bit Vulkan driver from `lspci` (matched case-sensitively: "ATI" is in "CorporATIon") and installs it before Steam, since unattended pacman would pick the first provider. NVIDIA's kernel module is left to the user (warned about).
- **Arch doesn't enable services on install**: enable what's needed (`avahi-daemon`, `bluetooth`, `power-profiles-daemon`, `greetd`, `lactd`, the snapshot units) explicitly.
- **Fedora Workstation defaults a bare Arch install lacks** are explicit: bluez, power-profiles-daemon, upower, ffmpeg in `install_base_packages`; `configure_mdns_lookup` adds `mdns_minimal` to nsswitch's hosts line; `configure_greetd_keyring` adds `pam_gnome_keyring` to `/etc/pam.d/greetd` (Fedora's has it, Arch's doesn't). NetworkManager is not installed: the Arch install chose the network stack.
- **Kernel options when limine-entry-tool takes over** (`install_snapshots`): `/etc/kernel/cmdline` is seeded from `/proc/cmdline`, which lacks options the boot steps just put into `limine.conf`, so `add_kernel_options` remembers them (`KERNEL_OPTIONS_WANTED`) and they're re-added. A `KERNEL_CMDLINE[default]` setting in `/etc/default/limine` makes the tool ignore `/etc/kernel/cmdline`; `add_kernel_options` warns then.
- **Minimal base**: Arch's `base` has no `diffutils`, so no `cmp`/`diff` before `base-devel` is in; `files_identical` compares with `sha256sum`.
- **Boot (Limine, installed by the user's Arch install, never by the script)**: `add_kernel_options` adds options to `/etc/kernel/cmdline` when limine-entry-tool manages the entries (`ensure_kernel_cmdline_file` seeds it from `/proc/cmdline`, refusing when booted from a snapshot), else to every `cmdline:`/`kernel_cmdline:` line of `limine.conf` (`find_limine_conf`, via sudo since the ESP is root-only). `add_mkinitcpio_hook` edits the `HOOKS=` line in whichever of `mkinitcpio.conf` and `mkinitcpio.conf.d/*.conf` sets it last. `apply_boot_changes` then runs `limine-update` or `mkinitcpio -P` once.
- **Snapshots** (`install_snapshots`, an extra like lsfg-vk and Sunshine): needs `/` on a Btrfs subvolume and `limine.conf` at the ESP root (the only place limine-entry-tool writes). A config in an `EFI/<dir>/` folder (archinstall: `EFI/BOOT`, `EFI/arch-limine`) is moved there when it's the ESP's only `limine.conf` (`limine_conf_movable`, checked before anything is installed; `move_limine_conf_to_esp_root`, done after the AUR packages install): copied, checksummed, then renamed to `limine.conf.pre-umbriel` so Limine, which reads the config next to its EFI app first, falls through to the root. The ESP is root-only, so its mount point comes from `run_sudo findmnt`. `setup_snapper_root` keeps the snapshots in their own top-level subvolume at `/.snapshots` (archinstall's `@.snapshots`: unmounted while `snapper create-config` runs, as the Arch wiki does; else `move_snapshots_to_own_subvolume` creates `SNAPSHOTS_SUBVOLUME` and an fstab line). snap-pac takes the snapshots; limine-mkinitcpio-hook + limine-snapper-sync list them in Limine, booted read-only with the `btrfs-overlayfs` hook (`sd-btrfs-overlayfs` with a systemd initramfs). Their settings are a marker block in `/etc/default/limine` (`upsert_marked_system_block`).
- **Greeter**: Arch's greetd package creates and uses the user `greeter`, and so does Arch's noctalia-greeter tmpfiles entry (`PACKAGED_GREETER_USER`) — the opposite of Fedora.
- **Migration**: a home folder carried over from the Fedora version converges: `configure_user_environment` removes `10-fedora-umbriel-setup.conf`, and `configure_noctalia_settings` strips the `fedora-umbriel-setup` wallpaper block.

## Umbriel config

- `umbriel/config.toml` only includes `umbriel/cfg/*.toml`, split like the old `niri/cfg/`. Included files merge: tables by key, rule lists collect, later scalars win.
- Defining `[keybinds]` replaces Umbriel's built-in binds, and a user config replaces the packaged `/usr/share/umbriel/config.toml` entirely, so useful defaults from it (Noctalia's window and layer rules, the hot corner) are copied into `cfg/`.
- In `rules.toml`, rules combine in order and later values win, so the general appearance rule (opacity, blur, rounded corners) is first and app-specific rules override it. Patterns are regexes; they're TOML literal strings ('...') so `\d` needs no escaping.
- Named workspaces (`workspaces.toml`): Web, Dev and Stream, with no home monitor (see above). `Mod+1..9` switch by position (`workspace-switch --index N`), like niri's `focus-workspace N`.
- Names shared across files must stay in sync:
  - Steam Big Picture opens on Stream (`rules.toml`).
  - `steam-sunshine-sync.sh` switches to `STREAM_WORKSPACE=Stream` when a stream starts and to `NATIVE_WORKSPACE=Web` when it ends (the old `NIRI_*` names still work).
  - The installer sets Sunshine's capture output when `SUNSHINE_CAPTURE_OUTPUT` names one (DP-3 on the author's desk).

## steam-sunshine-sync.sh

Standalone and safe to re-run.
- Finds Steam libraries (native or Flatpak) 