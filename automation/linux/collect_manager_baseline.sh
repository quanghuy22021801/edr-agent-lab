#!/usr/bin/env bash
# Buoi 1 - chay tren WAZUH-SIEM. Chi DOC thong tin, khong thay doi gi.
# Ghi toan bo ket qua ra mot file txt de dua vao evidence/BASELINE/.
#
# Usage: sudo ./collect_manager_baseline.sh [thu-muc-ra]
set -uo pipefail

OSSEC=/var/ossec
OUTDIR=${1:-$HOME/edrlab-evidence}
mkdir -p "$OUTDIR"
OUT="$OUTDIR/BASELINE-$(hostname)-$(date +%Y%m%d-%H%M)-manager.txt"

section() { printf '\n===== %s =====\n' "$1"; }
run() { printf '$ %s\n' "$*"; "$@" 2>&1; }

{
  section "Thoi gian / may"
  run date -Is
  run hostname
  run hostname -I
  section "He dieu hanh"
  run cat /etc/os-release
  section "Phien ban Wazuh  (-> <VER>)"
  run "$OSSEC/bin/wazuh-control" info
  section "Trang thai cac daemon"
  run "$OSSEC/bin/wazuh-control" status
  section "Dich vu systemd"
  for s in wazuh-manager wazuh-indexer wazuh-dashboard filebeat; do
    printf '%-16s %s\n' "$s" "$(systemctl is-active "$s" 2>&1)"
  done
  section "Danh sach agent  (-> <WIN_ID>, <UBU_ID>)"
  run "$OSSEC/bin/manage_agents" -l
  section "Trang thai ket noi agent"
  run "$OSSEC/bin/agent_control" -l
  section "Group hien co"
  run "$OSSEC/bin/agent_groups" -l
  section "Cong dang nghe (1514 agent, 1515 enrollment, 55000 API, 443 dashboard, 9200 indexer)"
  ss -ltnp 2>&1 | grep -E ':(1514|1515|55000|443|9200)\b' || echo "KHONG thay cong nao trong danh sach"
  section "Firewall tren server"
  (command -v ufw >/dev/null && run ufw status) || echo "ufw khong co"
  section "Dung luong dia va RAM"
  run df -h /
  run free -m
  section "50 dong cuoi ossec.log (loc ERROR/WARNING)"
  tail -n 500 "$OSSEC/logs/ossec.log" | grep -Ei 'error|warning' | tail -n 50 || echo "khong co loi"
} > "$OUT"

echo "Da ghi: $OUT"
echo "Dong phien ban:"; grep -m1 WAZUH_VERSION "$OUT" || true
