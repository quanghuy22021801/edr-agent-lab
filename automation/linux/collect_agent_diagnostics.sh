#!/usr/bin/env bash
# Collects agent logs, config (keys excluded), service state, journal, OS info, firewall
# rules and recent core dumps into one tarball with a SHA-256 manifest, for defect reports.
#
# Usage: sudo ./collect_agent_diagnostics.sh [case_id] [hours]
set -euo pipefail

CASE=${1:-adhoc}
HOURS=${2:-24}
OSSEC=/var/ossec
OUT_DIR=${OUT_DIR:-$(dirname "$0")/results}
STAMP=$(date +%Y%m%d-%H%M%S)
WORK=$(mktemp -d)
NAME="diag-$CASE-$(hostname)-$STAMP"
mkdir -p "$OUT_DIR" "$WORK/$NAME"
D="$WORK/$NAME"

cp /etc/os-release "$D/os-release.txt"
uname -a > "$D/uname.txt"
cat "$OSSEC/etc/ossec.conf" > "$D/ossec.conf" 2>/dev/null || true
cp "$OSSEC/logs/ossec.log" "$D/" 2>/dev/null || true
cp "$OSSEC/logs/active-responses.log" "$D/" 2>/dev/null || true
cat "$OSSEC/VERSION" > "$D/VERSION" 2>/dev/null || "$OSSEC/bin/wazuh-control" info > "$D/VERSION" 2>/dev/null || true
systemctl status wazuh-agent --no-pager > "$D/service-status.txt" 2>&1 || true
systemctl show wazuh-agent -p Restart -p RestartUSec -p NRestarts > "$D/service-restart-policy.txt" 2>&1 || true
journalctl -u wazuh-agent --since "-${HOURS}h" --no-pager > "$D/journal-agent.txt" 2>&1 || true
ps -o pid,ppid,user,etimes,pcpu,rss,cmd -C wazuh-agentd,wazuh-logcollector,wazuh-syscheckd,wazuh-modulesd,wazuh-execd > "$D/processes.txt" 2>&1 || true
ls -l "$OSSEC/etc" > "$D/etc-permissions.txt" 2>&1 || true
{ iptables -S 2>/dev/null; nft list ruleset 2>/dev/null; } > "$D/firewall.txt" || true
coredumpctl list --since "-${HOURS}h" > "$D/coredumps.txt" 2>&1 || true

(cd "$D" && sha256sum ./* > SHA256SUMS.txt)
tar -C "$WORK" -czf "$OUT_DIR/$NAME.tar.gz" "$NAME"
rm -rf "$WORK"
echo "Diagnostics saved: $OUT_DIR/$NAME.tar.gz"
