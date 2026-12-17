#!/usr/bin/env bash
# Cuts the agent's path to the server, generates numbered syslog markers, restores the path
# and saves what to count on the server (OFF-09, OFF-03..05 with a large event count).
# Prerequisite: the agent collects the system log that `logger` writes to
# (/var/log/syslog on Ubuntu, journald on newer setups). Run as root on a lab VM.
#
# Usage: sudo ./test_offline_resilience.sh <manager_ip> [events] [offline_seconds] [backfill_seconds]
#   sudo ./test_offline_resilience.sh 10.10.10.10 100 600 300
set -euo pipefail

MANAGER=${1:?manager IP}
EVENTS=${2:-100}
OFFLINE=${3:-600}
BACKFILL=${4:-300}
OUT_DIR=${OUT_DIR:-$(dirname "$0")/results}
AGENT_LOG=/var/ossec/logs/ossec.log
RUN_ID="R$(date +%Y%m%d%H%M%S)"
RULE=(OUTPUT -p tcp -d "$MANAGER" --dport 1514 -j DROP -m comment --comment EDRTest)
mkdir -p "$OUT_DIR"

cleanup() { iptables -D "${RULE[@]}" 2>/dev/null || true; }
trap cleanup EXIT

log_lines_before=$(wc -l < "$AGENT_LOG" 2>/dev/null || echo 0)

iptables -I "${RULE[@]}"
offline_at=$(date -Iseconds)
echo "Offline at $offline_at (run $RUN_ID). Generating $EVENTS events..."
for i in $(seq 1 "$EVENTS"); do
  logger -t EDRTEST "EDRTEST-OFF $RUN_ID $i/$EVENTS"
done
generated_at=$(date -Iseconds)
sleep "$OFFLINE"

cleanup
online_at=$(date -Iseconds)
echo "Online at $online_at. Waiting ${BACKFILL}s for back-fill..."
sleep "$BACKFILL"

buffer_warnings=$(tail -n +"$((log_lines_before + 1))" "$AGENT_LOG" 2>/dev/null | grep -ci buffer || true)

cat > "$OUT_DIR/offline-$RUN_ID.json" <<EOF
{
  "run_id": "$RUN_ID",
  "host": "$(hostname)",
  "events": $EVENTS,
  "offline_at": "$offline_at",
  "generated_at": "$generated_at",
  "online_at": "$online_at",
  "buffer_warnings": $buffer_warnings,
  "server_query": "full_log:*$RUN_ID*"
}
EOF
cat "$OUT_DIR/offline-$RUN_ID.json"
echo "Count distinct sequence numbers for $RUN_ID on the server and record delivered/expected."
