#!/usr/bin/env bash
# First-line troubleshooting for a Linux agent: service, manager address, DNS, TCP 1514/1515,
# local firewall, clock sync, registration, recent log errors. Prints PASS/WARN/FAIL with a fix.
# Exit code = number of FAIL results.
#
# Usage: sudo ./check_agent_connectivity.sh [manager]
set -uo pipefail

OSSEC=/var/ossec
MANAGER=${1:-}
FAILS=0

report() { # status check detail fix
  printf '%-5s %-22s %s\n' "$1" "$2" "$3"
  [[ "$1" != PASS && -n "${4:-}" ]] && printf '      fix: %s\n' "$4"
  [[ "$1" == FAIL ]] && FAILS=$((FAILS + 1))
  return 0
}

# Service
if systemctl is-active --quiet wazuh-agent 2>/dev/null; then report PASS service "active"
else report FAIL service "$(systemctl is-active wazuh-agent 2>&1 | head -1)" "systemctl start wazuh-agent; journalctl -u wazuh-agent -n 50"; fi
if systemctl is-enabled --quiet wazuh-agent 2>/dev/null; then report PASS "start at boot" "enabled"
else report WARN "start at boot" "disabled" "systemctl enable wazuh-agent"; fi

# Manager address
if [[ -z "$MANAGER" && -r $OSSEC/etc/ossec.conf ]]; then
  MANAGER=$(grep -oPm1 '(?<=<address>)[^<]+' $OSSEC/etc/ossec.conf || true)
fi
if [[ -z "$MANAGER" ]]; then
  report FAIL "manager address" "not found" "set <client><server><address> in ossec.conf"
else
  report PASS "manager address" "$MANAGER"
  # DNS
  if [[ "$MANAGER" =~ ^[0-9.]+$ ]]; then IP=$MANAGER; report PASS dns "IP used"
  else
    IP=$(getent ahostsv4 "$MANAGER" | awk 'NR==1{print $1}')
    if [[ -n "$IP" ]]; then report PASS dns "$MANAGER -> $IP"
    else report FAIL dns "cannot resolve $MANAGER" "check /etc/resolv.conf and the DNS record"; fi
  fi
  # Ports
  if [[ -n "${IP:-}" ]]; then
    for port in 1514 1515; do
      if timeout 5 bash -c "</dev/tcp/$IP/$port" 2>/dev/null; then report PASS "tcp $port" "open"
      elif [[ $port == 1515 ]]; then report WARN "tcp $port" "closed" "only needed for enrollment"
      else report FAIL "tcp $port" "closed" "check local and network firewall, manager listening (ss -ltnp)"; fi
    done
  fi
fi

# Local firewall rules mentioning agent ports with DROP/REJECT
FW_RULES=$({ iptables -S OUTPUT 2>/dev/null; nft list ruleset 2>/dev/null; } | grep -E '151[45]')
if grep -qiE 'drop|reject' <<<"$FW_RULES"; then
  report FAIL "local firewall" "rule blocks 1514/1515" "remove the rule; record who added it"
else report PASS "local firewall" "no blocking rule found"; fi

# Clock
if command -v timedatectl >/dev/null; then
  if [[ $(timedatectl show -p NTPSynchronized --value 2>/dev/null) == yes ]]; then report PASS "clock" "NTP synchronized"
  else report WARN "clock" "not NTP synchronized" "timedatectl set-ntp true; check the NTP source"; fi
fi

# Registration
if [[ -s $OSSEC/etc/client.keys ]]; then report PASS registration "client.keys present (not read)"
else report FAIL registration "client.keys missing or empty" "enrollment failed: TCP 1515, duplicate name, enrollment password"; fi

# Recent log errors
if [[ -r $OSSEC/logs/ossec.log ]]; then
  errs=$(tail -n 300 $OSSEC/logs/ossec.log | grep -cE 'ERROR|CRITICAL' || true)
  if [[ "$errs" -gt 0 ]]; then
    report WARN "agent log" "$errs error lines; last: $(tail -n 300 $OSSEC/logs/ossec.log | grep -E 'ERROR|CRITICAL' | tail -1)" "match it in support/TROUBLESHOOTING.md"
  else report PASS "agent log" "no errors in last 300 lines"; fi
fi

exit "$FAILS"
