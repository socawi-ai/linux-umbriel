#!/usr/bin/env bash
# No package installs, network access, service changes or privileged commands.
set -euo pipefail
cd "$(dirname "$0")/../.."
unset SSH_TTY SSH_CONNECTION SSH_CLIENT
# shellcheck source=/dev/null
source <(sed '/^main "\$@"$/d' arch-umbriel-postinstall.sh)
export SETUP_MENU ASSUME_YES INSTALL_MOONSHINE ENABLE_MOONSHINE_AUTOSTART
export ALLOW_MOONSHINE_BROWSER FIREWALL_LAN_SUBNETS CONFIGURE_FIREWALL
export MOONSHINE_INSTALLED MOONSHINE_CLOSE_DESKTOP_STEAM SSH_CONNECTION
fail() { echo "FAIL: $*" >&2; exit 1; }
have_terminal() { return 1; }
have_command() { [[ "$1" == moonshine ]]; }
systemctl() { [[ "$*" == "is-active --quiet moonshine@$USER.service" || "$*" == "is-enabled --quiet ufw.service" ]]; }
pacman_install() { [[ "$*" == ufw ]]; }
disable_old_sunshine() { :; }
sleep() { :; }
run_sudo() {
  case "$*" in
    "systemctl enable ufw.service") ;;
    "loginctl enable-linger "*|"systemctl enable moonshine@"*|"systemctl restart moonshine@"*)
      ((FIREWALL_ENABLED)) || fail "premature activation"
      activated=1 ;;
    "systemctl restart systemd-modules-load.service"|udevadm*) ;;
    *) fail "unexpected privileged command: $*" ;;
  esac
}

SETUP_MENU=0 ASSUME_YES=1 INSTALL_MOONSHINE=1 ENABLE_MOONSHINE_AUTOSTART=1
CONFIGURE_FIREWALL=1 ALLOW_MOONSHINE_BROWSER=0 MOONSHINE_CLOSE_DESKTOP_STEAM=0
FIREWALL_LAN_SUBNETS=auto
if firewall_preflight 2>/dev/null; then fail "unattended auto-trust"; fi
FIREWALL_LAN_SUBNETS=192.0.2.0/24
if SSH_CONNECTION=example firewall_preflight 2>/dev/null; then fail "SSH"; fi
firewall_preflight
for invalid in 0.0.0.0/0 ::/0 fe80::/10 bad; do
  if FIREWALL_LAN_SUBNETS="$invalid" trusted_networks 2>/dev/null; then fail "$invalid"; fi
done
[[ "$(FIREWALL_LAN_SUBNETS='192.0.2.1/32 fd42::/64' trusted_networks)" == $'192.0.2.1\nfd42::/64' ]] || fail "normalization"
[[ "$(firewall_rules)" != *47990* ]] || fail "panel open by default"
[[ "$(ALLOW_MOONSHINE_BROWSER=1 firewall_rules)" == *47990/udp* ]] || fail "browser opt-in"
[[ "$(INSTALL_MOONSHINE=0 firewall_rules)" != *Moonshine* ]] || fail "deselected streaming"

# Model ufw show added, including a user rule identical to a wanted rule.
user_rule="ufw allow from 192.0.2.0/24 to any port 5353 proto udp comment 'my discovery'"
old_rule="ufw allow from fe80::/10 to any port 47990 proto tcp comment 'umbriel: Moonshine control panel and browser stream'"
state="$user_rule"$'\n'"$old_rule"
mode=ok activated=0 edits=0
ufw_command() {
  case "$*" in
    "show added") printf '%s\n' "$state" ;;
    "default deny incoming"|"default allow outgoing"|"--force enable") return 0 ;;
    "status verbose")
      if [[ "$mode" == inactive ]]; then echo "Status: inactive"; return; fi
      printf 'Status: active\nDefault: deny (incoming), allow (outgoing), disabled (routed)\n' ;;
    delete*)
      [[ "ufw ${*:2}" == "${old_rule%% comment *}" ]] || fail "removed user rule"
      state="$user_rule"
      ((edits+=1)) ;;
    allow*)
      [[ "$mode" != failed ]] || return 1
      [[ "$mode" != missing ]] || return 0
      state+=$'\n'"ufw ${*:1:9} comment '${!#}'"
      ((edits+=1)) ;;
    *) fail "unexpected UFW command: $*" ;;
  esac
}
MOONSHINE_INSTALLED=1
for mode in failed inactive missing; do
  state="$user_rule"
  if finish_postinstall >/dev/null 2>&1; then fail "$mode reported success"; fi
  ((activated == 0)) || fail "$mode started streaming"
done
mode=ok
if (confirm_firewall() { return 1; }; finish_postinstall) >/dev/null 2>&1; then fail "declined"; fi
if (CONFIGURE_FIREWALL=0; finish_postinstall) >/dev/null 2>&1; then fail "skipped firewall"; fi
mode=ok
state="$user_rule"$'\n'"$old_rule"
finish_postinstall >/dev/null
[[ "$state" == *"$user_rule"* && "$state" != *47990* && "$activated" == 1 ]] || fail "reconciliation"
before=$edits
finish_postinstall >/dev/null
((before == edits)) || fail "repeat edits"
echo "Post-install tests passed"
