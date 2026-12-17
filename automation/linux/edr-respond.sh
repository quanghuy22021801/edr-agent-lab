#!/usr/bin/env bash
# Trigger a response action on one agent through the Wazuh API, and log who asked for it and why.
# Runs on WAZUH-SIEM (or any host that reaches the API on 55000).
#
# Usage:
#   export WAZUH_API_USER=wazuh WAZUH_API_PASS='...'      # or you will be prompted
#   ./edr-respond.sh <agent_id> <action> [target] [manager_ip] --reason "INC-01 approved by <name>"
# Actions (Windows, edr-response.ps1): kill-process, quarantine-file, restore-file,
#   remove-run-key, isolate, unisolate
# Example:
#   ./edr-respond.sh 001 isolate x 192.168.10.10 --reason "INC-01 LSASS dump, approved by owner"
#   ./edr-respond.sh 001 quarantine-file 'C:\Users\Public\invoice.ps1' --reason "INC-01"   (quote Windows paths)
set -euo pipefail

API=${WAZUH_API:-https://127.0.0.1:55000}
LOG=${RESPONSE_LOG:-$HOME/edr-response-requests.log}

usage() { sed -n '2,13p' "$0"; exit 2; }
[[ $# -ge 2 ]] || usage

AGENT=$1; ACTION=$2; shift 2
ARGS=("$ACTION"); REASON=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --reason) REASON=${2:-}; shift 2 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[[ -n $REASON ]] || { echo "A --reason is required: every response action needs a recorded justification." >&2; exit 2; }
[[ $AGENT =~ ^[0-9]{3,}$ ]] || { echo "agent_id must be numeric, e.g. 001" >&2; exit 2; }

USER_=${WAZUH_API_USER:-}; PASS_=${WAZUH_API_PASS:-}
[[ -n $USER_ ]] || read -rp "API user: " USER_
[[ -n $PASS_ ]] || { read -rsp "API password: " PASS_; echo; }

TOKEN=$(curl -sk -u "$USER_:$PASS_" -X POST "$API/security/user/authenticate?raw=true")
[[ $TOKEN == ey* ]] || { echo "Authentication failed: $TOKEN" >&2; exit 1; }

# Build {"command":"!edr-response.cmd","arguments":[...]} without needing jq on the host
json_args=""
for a in "${ARGS[@]}"; do
  a=${a//\\/\\\\}; a=${a//\"/\\\"}      # escape \ then " for JSON (Windows paths)
  json_args+="\"$a\","
done
json_args="[${json_args%,}]"
BODY="{\"command\":\"!edr-response.cmd\",\"arguments\":$json_args}"

RESP=$(curl -sk -X PUT "$API/active-response?agents_list=$AGENT" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "$BODY")

printf '%s\tuser=%s\tagent=%s\targs=%s\treason=%s\tapi=%s\n' \
  "$(date -Is)" "$USER_" "$AGENT" "$json_args" "$REASON" "$(tr -d '\n' <<<"$RESP")" >> "$LOG"
echo "$RESP"
grep -q '"total_affected_items": *1' <<<"$RESP" && echo "Sent. Check the result on the endpoint's active-responses.log and on the dashboard." \
  || { echo "The API did not confirm the action; see the response above." >&2; exit 1; }
