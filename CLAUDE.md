# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Personal Umbriel + Luciole + Noctalia desktop setup for Fedora 45 or newer: one Bash installer (`fedora-umbriel-setup.sh`), the dotfiles it deploys (`umbriel/`, `luciole/`, `alacritty/`, `noctalia/`, `wallpapers/`), and `steam-sunshine-sync.sh`, which is run separately once Steam is logged in with games installed. README.md is the user documentation; keep it in step with behavior changes.

The project was linux-niri (installer `fedora-niri-setup.sh`) while the desktop was Niri + Nautilus; it was renamed with the move to Umbriel + Luciole. `niri/` is kept for reference only: nothing deploys it. Paths on the machine moved from `fedora-niri-setup` to `fedora-umbriel-setup` too; `configure_user_environment` removes the old `environment.d` file, and `configure_noctalia_settings` strips a wallpaper block under either marker name. Keep both of those, and keep the rEFInd marker text (`fedora-refind-setup`), so older installs converge.

It's tuned for one machine: DP-1 is the main 3440x1440 monitor, DP-2 a 1920x1080 output used for Sunshine streaming, the keyboard layout is `se`, and GRUB/rEFInd resolutions assume the ultrawide.

## Commands

There's no build. Check scripts with:

```bash
bash -n fedora-umbriel-setup.sh steam-sunshine-sync.sh
shellcheck -S warning fedora-umbriel-setup.sh steam-sunshine-sync.sh
umbriel config validate -c umbriel/config.toml   # needs umbriel; --json for diagnostics
luciole config validate luciole/config.toml      # needs luciole
./fedora-umbriel-setup.sh --help             # options: --configs-only, --no-menu, --verbose
./steam-sunshine-sync.sh --dry-run --verbose
```

The installer only runs on Fedora as a normal (non-root) user with sudo, so it can't run end to end on other machines. To exercise parts of it elsewhere, source it without its last line (`main "$@"`) and stub the system-facing helpers:

```bash
head -n -1 fedora-umbriel-setup.sh > /tmp/lib.sh
# in a test script: source /tmp/lib.sh; then override
#   require_fedora() { DNF_BIN=dnf; }   run_sudo() { "$@"; }  (or make it fail loudly)
# and point HOME (before sourcing: defaults derive from it), USER_BACKUP_ROOT, SYSTEM_BACKUP_ROOT,
# CONFIG_SOURCE_DIR (e.g. the repo), LOG_FILE at a temp dir,
# then call single functions or `main --configs-only`.
```

Neither validator needs a running compositor, so the configs can be checked in a Fedora 45 container: add Terra (see `enable_terra_repo`), `dnf install umbriel luciole`, copy the folders in and run the two commands above. `umbriel msg --help` lists every keybind action, and `umbriel config schema --json` every config key. The same container, with a `tester` user with passwordless sudo and a `systemctl` shim for `daemon-reload`, can run the full installer with `--no-menu` and the boot, firmware and large-download features turned off (`INSTALL_REFIND=0 CONFIGURE_PLYMOUTH=0 INSTALL_LSFG_VK=0 INSTALL_STEAM=0 ...`).

The whiptail menu and progress gauge need a terminal: run under `TERM=xterm-256color script -qec "bash test.sh" typescript`, since a `dumb` TERM makes whiptail exit immediately.

## Installer architecture (`fedora-umbriel-setup.sh`)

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
- With a terminal and `ASSUME_YES=1`, a whiptail progress gauge replaces the scrolling output (`start_progress`/`stop_progress`). `section`, `log` and `warn` update it, and all command output goes only to the log file.
- Nothing may prompt on the terminal while the gauge is shown. For that reason, sudo's timestamp is kept fresh by a background loop, `GIT_TERMINAL_PROMPT=0` is exported, and interactive helpers (`ask_yes_no`, `ask_value`, prompting commands) only prompt when `ASSUME_YES` isn't 1, in which case the gauge is off.
- The gauge's `NEWT_COLORS` theme is shared with `steam-sunshine-sync.sh`.

**Configs are deployed from GitHub, not the working tree**: the installer clones `CONFIG_REPO_URL` at `CONFIG_REPO_BRANCH` (default `main`) into `~/.cache/fedora-umbriel-setup/linux-umbriel`. Set `CONFIG_SOURCE_DIR` to a local checkout to deploy uncommitted changes. Deployment replaces whole directories:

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

**Cursor theme**: `use_installed_cursor_theme` switches `GTK_CURSOR_THEME` to `FALLBACK_CURSOR_THEME` (Adwaita) when it isn't installed, including the theme line in the deployed Umbriel config, so nothing names a theme that doesn't exist.

**Boot**: Plymouth and GRUB look are set early, and kernel options (Plymouth, `nowatchdog`) are set with `grubby`.
- When rEFInd is enabled, it's the first firmware entry and boots the kernels in `/boot` directly (firmware → rEFInd → kernel). It's installed without shim and needs Secure Boot off: rEFInd 0.14.2 can't be loaded by Fedora's shim 16 (rhboot/shim#803).
- With Secure Boot on, `install_refind` skips rEFInd and removes its firmware entries. It also needs `/boot` on its own ext4 partition.
- rEFInd doesn't read BLS entries, so `write_refind_linux_conf` copies GRUB's default options (`grubby --info=DEFAULT`) into `/boot/refind_linux.conf` on every run.
- A `kernel-install` hook (`REFIND_ICON_HOOK`) gives each `/boot/vmlinuz-*` a `.png` icon of the same name.
- GRUB and Fedora's own firmware entry are never removed. GRUB is the fallback, so it always gets a visible menu.
- `run_refind_install` deletes every other firmware entry labeled rEFInd, plus the shim-era files in `EFI/refind`, so earlier shim-based installs converge.

## Umbriel config

- `umbriel/config.toml` only includes `umbriel/cfg/*.toml`, split like the old `niri/cfg/`. Included files merge: tables by key, rule lists collect, later scalars win.
- Defining `[keybinds]` replaces Umbriel's built-in binds, and a user config replaces the packaged `/usr/share/umbriel/config.toml` entirely, so useful defaults from it (Noctalia's window and layer rules, the hot corner) are copied into `cfg/`.
- In `rules.toml`, rules combine in order and later values win, so the general appearance rule (opacity, blur, rounded corners) is first and app-specific rules override it. Patterns are regexes; they're TOML literal strings ('...') so `\d` needs no escaping.
- Named workspaces (`workspaces.toml`): Web and Dev on DP-1, Stream on DP-2. `Mod+1..9` switch by position (`workspace-switch --index N`), like niri's `focus-workspace N`.
- Names shared across files must stay in sync:
  - Steam Big Picture opens on Stream (`rules.toml`).
  - `steam-sunshine-sync.sh` switches to `STREAM_WORKSPACE=Stream` when a stream starts and to `NATIVE_WORKSPACE=Web` when it ends (the old `NIRI_*` names still work).
  - The installer sets Sunshine's capture output to `SUNSHINE_CAPTURE_OUTPUT=DP-2`.

## steam-sunshine-sync.sh

Standalone and safe to re-run.
- Finds Steam libraries (native or Flatpak) via `libraryfolders.vdf` and games via `appmanifest_*.acf`.
- Lets the user pick games in a whiptail/dialog checklist (with a plain fallback) and saves the selection under `~/.config/steam-sunshine-sync/`.
- Rewrites only its own slice of Sunshine's `apps.json`: entries whose `detached` command contains `steam://rungameid/`. Hand-added apps are never touched.
- Entries get Umbriel workspace switching (`prep-cmd`), optional Steam quit on stream end, and cover art from Steam's CDN.
- `umbriel_workspace_command` builds the switch command. Sunshine runs `prep-cmd` without a shell and splits it like one, so the command is `sh -c "..."` with no quotes inside, which is why workspace names are limited to `[A-Za-z0-9._-]`. Sunshine is a systemd user service and may lack `UMBRIEL_SOCKET`, so the command falls back to the newest `$XDG_RUNTIME_DIR/umbriel-*.sock`. It ends in `|| true`, because a failing `do` command makes Sunshine refuse the stream.
- The installer sets Sunshine's `output_name` and `capture` (`SUNSHINE_CAPTURE_METHOD=wlr`, from Umbriel's streaming guide) in `sunshine.conf`, keeping its other settings.
- Installs its own dependencies (`jq`, whiptail) via dnf.
