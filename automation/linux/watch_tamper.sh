#!/usr/bin/env bash
# Live timeline for the tamper and outage tests (session 7). Read-only; run as root on the manager.
# Prints, with the UTC time of arrival:
#   STATUS  every change of an agent's state (Active, Disconnected)
#   ALERT   agent start, stop, silence and queue alerts, tamper rules, and the Run key rule 100220
#
# Usage: ./watch_tamper.sh [output file]      stop with Ctrl+C
set -uo pipefail

OUT=${1:-/tmp/buoi-7/timeline.txt}
OSSEC=/var/ossec
mkdir -p "$(dirname "$OUT")"
trap 'kill 0' EXIT

{
  tail -n 0 -F "$OSSEC/logs/alerts/alerts.json" 2>/dev/null | jq --unbuffered -r '
    select((.rule.groups | index("edr_tamper"))
           or (.rule.id | IN("202","203","204","205","503","504","506","100220")))
    | "\(now | strftime("%H:%M:%S")) ALERT  \(.agent.id) \(.rule.id) level \(.rule.level)  \(.rule.description)"' &

  declare -A last
  while :; do
    while read -r id state; do
      if [ "${last[$id]:-}" != "$state" ]; then
        echo "$(date -u +%T) STATUS $id $state"
        last[$id]=$state
      fi
    done < <("$OSSEC/bin/agent_control" -l | sed -nE 's/^ *ID: ([0-9]+), .*, (Active|Disconnected|Pending|Never connected)$/\1 \2/p')
    sleep 2
  done
} | tee -a "$OUT"
