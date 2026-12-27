#!/usr/bin/env bash
# Ubuntu privacy/hardening tweaks. Idempotent; requires sudo.
#
# Security updates are deliberately left enabled: apt-daily timers and
# unattended-upgrades are part of the security baseline.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

ok()   { echo -e "${GREEN}[ OK ]${NC} $*"; }
skip() { echo -e "${YELLOW}[SKIP]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
fail() { echo -e "${RED}[FAIL]${NC} $*" >&2; }

sudo -v || { fail "sudo is required"; exit 1; }

# write_root_file <path> <content>
# Returns 0 when the file changed, 1 when it was already current.
write_root_file() {
  local dest="$1" content="$2"
  if [[ -f "$dest" ]] && [[ "$(sudo cat "$dest" 2>/dev/null)" == "$content" ]]; then
    return 1
  fi
  printf '%s\n' "$content" | sudo tee "$dest" >/dev/null
}

unit_exists() {
  systemctl list-unit-files "$1" &>/dev/null
}

pkg_installed() {
  local status
  status=$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null) || return 1
  [[ "$status" == ii\ * ]]
}

purge_pkg() {
  local pkg="$1"
  if ! pkg_installed "$pkg"; then
    skip "$pkg not installed"
    return 0
  fi
  sudo apt-get purge -y -qq "$pkg"
  if pkg_installed "$pkg"; then
    warn "$pkg is still installed"
  else
    ok "$pkg purged"
  fi
}

restart_and_check() {
  local unit="$1" label="$2"
  if sudo systemctl restart "$unit" && systemctl is-active --quiet "$unit"; then
    ok "$label"
  else
    warn "$label (configuration written, but $unit is not active)"
  fi
}

# disable_unit <unit> <label>: disable+stop a unit if present, then verify.
disable_unit() {
  local unit="$1" label="$2"
  if ! unit_exists "$unit"; then
    skip "$label not installed"
    return 0
  fi
  if ! sudo systemctl disable --now "$unit" 2>/dev/null; then
    warn "$label could not be disabled"
    return 0
  fi
  if systemctl is-active --quiet "$unit"; then
    warn "$label is still active"
  else
    ok "$label disabled"
  fi
}

# ── NetworkManager: MAC randomization + no connectivity phone-home ────────
if command -v NetworkManager &>/dev/null; then
  sudo install -d -m 755 /etc/NetworkManager/conf.d
  nm_changed=0
  nm_mac='[device]
wifi.scan-rand-mac-address=yes
[connection]
wifi.cloned-mac-address=random
ethernet.cloned-mac-address=random'
  if write_root_file /etc/NetworkManager/conf.d/00-macrandomize.conf "$nm_mac"; then
    nm_changed=1
  fi
  nm_connectivity='[connectivity]
enabled=false'
  if write_root_file /etc/NetworkManager/conf.d/20-connectivity-ubuntu.conf "$nm_connectivity"; then
    nm_changed=1
  fi
  if (( nm_changed )); then
    restart_and_check NetworkManager.service \
      "NetworkManager: MAC randomization + connectivity check disabled"
  else
    skip "NetworkManager: already configured"
  fi
else
  skip "NetworkManager not installed"
fi

# A shared hostname is not a privacy control; leave the host's name alone.

# ── Login umask ───────────────────────────────────────────────────────────
if grep -qE '^UMASK[[:space:]]+077([[:space:]]|$)' /etc/login.defs; then
  skip "login umask already 077"
elif grep -qE '^UMASK[[:space:]]+022([[:space:]]|$)' /etc/login.defs; then
  sudo sed -i -E 's/^UMASK[[:space:]]+022([[:space:]]|$)/UMASK 077\1/' /etc/login.defs
  if grep -qE '^UMASK[[:space:]]+077([[:space:]]|$)' /etc/login.defs; then
    ok "login umask: 022 → 077"
  else
    warn "login umask: sed ran but 077 is not active"
  fi
else
  skip "login umask is not 022; leaving /etc/login.defs unchanged"
fi

if [[ -d /etc/apt/sources.list.d ]]; then
  sudo chmod 755 /etc/apt/sources.list.d
  if [[ "$(stat -c '%a' /etc/apt/sources.list.d)" == 755 ]]; then
    ok "/etc/apt/sources.list.d permissions"
  else
    warn "/etc/apt/sources.list.d permissions could not be set"
  fi
fi

# ── systemd-resolved: DNSSEC + no LLMNR ──────────────────────────────────
if [[ -f /etc/systemd/resolved.conf ]] && unit_exists systemd-resolved.service; then
  sudo install -d -m 755 /etc/systemd/resolved.conf.d
  resolved_conf='[Resolve]
DNSSEC=allow-downgrade
LLMNR=no'
  if write_root_file /etc/systemd/resolved.conf.d/99-privacy.conf "$resolved_conf"; then
    restart_and_check systemd-resolved.service "resolved: DNSSEC=allow-downgrade, LLMNR=no"
  else
    skip "resolved: already configured"
  fi
else
  skip "systemd-resolved not installed"
fi

# ── Telemetry & phoning home ─────────────────────────────────────────────
disable_unit kerneloops.service "kerneloops"

purge_pkg apport
purge_pkg ubuntu-report
purge_pkg whoopsie
purge_pkg zeitgeist-core
purge_pkg zeitgeist-datahub
purge_pkg ubuntu-advantage-tools
purge_pkg network-manager-config-connectivity-ubuntu

if [[ -f /etc/default/motd-news ]]; then
  if grep -q '^ENABLED=0' /etc/default/motd-news; then
    skip "motd-news already disabled"
  else
    sudo sed -i 's/^ENABLED=1/ENABLED=0/' /etc/default/motd-news
    if grep -q '^ENABLED=0' /etc/default/motd-news; then
      ok "motd-news disabled"
    else
      warn "motd-news could not be disabled"
    fi
  fi
else
  skip "/etc/default/motd-news not found"
fi

# ── GNOME location tracking ──────────────────────────────────────────────
if unit_exists geoclue.service; then
  sudo systemctl disable --now geoclue.service 2>/dev/null || :
  sudo systemctl mask geoclue.service 2>/dev/null || :
  if systemctl is-active --quiet geoclue.service; then
    warn "geoclue is still active"
  else
    ok "geoclue disabled + masked"
  fi
else
  skip "geoclue not installed"
fi

# ── NTP ──────────────────────────────────────────────────────────────────
if [[ -f /etc/systemd/timesyncd.conf ]] && unit_exists systemd-timesyncd.service; then
  sudo install -d -m 755 /etc/systemd/timesyncd.conf.d
  ntp_conf='[Time]
NTP=0.europe.pool.ntp.org
FallbackNTP=3.europe.pool.ntp.org'
  if write_root_file /etc/systemd/timesyncd.conf.d/99-privacy.conf "$ntp_conf"; then
    restart_and_check systemd-timesyncd.service "timesyncd: NTP configured"
  else
    skip "timesyncd: NTP already configured"
  fi
else
  skip "systemd-timesyncd not installed"
fi

# ── Sysctl hardening ─────────────────────────────────────────────────────
sysctl_conf='net.ipv4.conf.all.accept_redirects=0
net.ipv4.conf.default.accept_redirects=0
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0
net.ipv4.conf.all.rp_filter=1
net.ipv4.conf.default.rp_filter=1
net.ipv4.conf.all.log_martians=1
net.ipv4.conf.default.log_martians=1
net.ipv4.conf.all.accept_source_route=0
net.ipv4.conf.default.accept_source_route=0
net.ipv6.conf.all.accept_redirects=0
net.ipv6.conf.default.accept_redirects=0
net.ipv6.conf.all.accept_source_route=0
net.ipv6.conf.default.accept_source_route=0
net.ipv6.conf.all.use_tempaddr=2
net.ipv6.conf.default.use_tempaddr=2
net.ipv4.tcp_syncookies=1
kernel.kptr_restrict=2
kernel.dmesg_restrict=1
fs.suid_dumpable=0'
if write_root_file /etc/sysctl.d/99-privacy.conf "$sysctl_conf"; then
  if sudo sysctl -p /etc/sysctl.d/99-privacy.conf >/dev/null; then
    ok "sysctl hardening applied"
  else
    warn "sysctl settings written but some could not be applied"
  fi
else
  skip "sysctl hardening already configured"
fi

# ── Crash handling: local dumps, no online reporting ──────────────────────
# Apport is purged above; install systemd-coredump so crash dumps stay on
# this machine instead of being uploaded to an online service.
if ! pkg_installed systemd-coredump; then
  if ! sudo apt-get install -y systemd-coredump; then
    warn "systemd-coredump could not be installed (is the universe repository enabled?)"
  fi
fi
# Clear stale failed units left behind by the removed Apport service.
sudo systemctl reset-failed 2>/dev/null || :
if [[ -f /etc/systemd/coredump.conf ]]; then
  sudo install -d -m 755 /etc/systemd/coredump.conf.d
  # Storage=external keeps dumps locally under /var/lib/systemd/coredump.
  coredump_conf='[Coredump]
Storage=external
ProcessSizeMax=0'
  if write_root_file /etc/systemd/coredump.conf.d/99-privacy.conf "$coredump_conf"; then
    ok "coredumps stored locally via systemd-coredump"
  else
    skip "coredumps already configured for local storage"
  fi
else
  warn "systemd-coredump installed but /etc/systemd/coredump.conf is missing"
fi

# ── Disable broadcast services ───────────────────────────────────────────
if [[ -f /etc/avahi/avahi-daemon.conf ]]; then
  if grep -qE '^disable-publishing=yes' /etc/avahi/avahi-daemon.conf; then
    skip "avahi: mDNS publishing already disabled"
  else
    if grep -qE '^#?disable-publishing=' /etc/avahi/avahi-daemon.conf; then
      sudo sed -i -E 's/^#?disable-publishing=.*/disable-publishing=yes/' /etc/avahi/avahi-daemon.conf
    elif grep -q '^\[server\]' /etc/avahi/avahi-daemon.conf; then
      sudo sed -i '/^\[server\]/a disable-publishing=yes' /etc/avahi/avahi-daemon.conf
    else
      printf '[server]\ndisable-publishing=yes\n' | sudo tee -a /etc/avahi/avahi-daemon.conf >/dev/null
    fi
    if grep -qE '^disable-publishing=yes' /etc/avahi/avahi-daemon.conf; then
      if unit_exists avahi-daemon.service; then
        restart_and_check avahi-daemon.service \
          "avahi: mDNS publishing disabled (browsing still enabled)"
      else
        ok "avahi: mDNS publishing disabled (browsing still enabled)"
      fi
    else
      warn "avahi: failed to set disable-publishing"
    fi
  fi
else
  skip "/etc/avahi/avahi-daemon.conf not found"
fi

disable_unit cups-browsed.service "cups-browsed"

# ── Bluetooth ────────────────────────────────────────────────────────────
if [[ -f /etc/bluetooth/main.conf ]]; then
  if grep -qE '^AutoEnable=false' /etc/bluetooth/main.conf; then
    skip "Bluetooth: AutoEnable already off"
  elif grep -qE '^#?AutoEnable=' /etc/bluetooth/main.conf; then
    sudo sed -i -E 's/^#?AutoEnable=.*/AutoEnable=false/' /etc/bluetooth/main.conf
    if grep -qE '^AutoEnable=false' /etc/bluetooth/main.conf; then
      ok "Bluetooth: AutoEnable off"
    else
      warn "Bluetooth: AutoEnable could not be set"
    fi
  else
    skip "Bluetooth: AutoEnable setting not found"
  fi
else
  skip "Bluetooth not installed"
fi