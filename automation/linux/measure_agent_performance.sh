#!/usr/bin/env bash
# Samples agent CPU, private memory and I/O plus whole-machine CPU (PERF-06, PERF-09).
# Output schema matches edrtest.perf_analysis:
#   timestamp,cpu_percent,private_mb,io_bytes_per_sec,system_cpu_percent
# CPU is normalised by core count (100 = every core busy). Agent columns are 0 when no
# agent process runs (baseline on snapshot S0). Run as root to read /proc/<pid>/io and smaps.
#
# Usage: sudo ./measure_agent_performance.sh <duration_s> [interval_s] [label]
#   sudo ./measure_agent_performance.sh 1800 5 agent-idle
#   sudo ./measure_agent_performance.sh 259200 60 soak
# Extra evidence for PERF-06: sudo perf stat -p "$(pgrep -d, -f /var/ossec/bin/wazuh-)" -- sleep 60
set -euo pipefail

DURATION=${1:?duration in seconds}
INTERVAL=${2:-5}
LABEL=${3:-run}
OUT_DIR=${OUT_DIR:-$(dirname "$0")/results}
PATTERN=${AGENT_PATTERN:-/var/ossec/bin/wazuh-}
mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/perf-$LABEL-$(hostname)-$(date +%Y%m%d%H%M).csv"
CORES=$(nproc)
TICKS=$(getconf CLK_TCK)

agent_pids() { pgrep -f "$PATTERN" || true; }

# Sum of utime+stime (ticks) over agent processes; fields after the ")" avoid names with spaces
agent_ticks() {
  local total=0 pid rest
  for pid in $(agent_pids); do
    [[ -r /proc/$pid/stat ]] || continue
    rest=$(sed 's/.*) //' "/proc/$pid/stat")
    total=$(( total + $(awk '{print $12 + $13}' <<<"$rest") ))
  done
  echo "$total"
}

agent_private_kb() {
  local total=0 pid kb
  for pid in $(agent_pids); do
    kb=$(awk '/^Private_(Clean|Dirty):/ {s += $2} END {print s + 0}' "/proc/$pid/smaps_rollup" 2>/dev/null || echo 0)
    total=$(( total + kb ))
  done
  echo "$total"
}

agent_io_bytes() {
  local total=0 pid b
  for pid in $(agent_pids); do
    b=$(awk '/^(read|write)_bytes:/ {s += $2} END {print s + 0}' "/proc/$pid/io" 2>/dev/null || echo 0)
    total=$(( total + b ))
  done
  echo "$total"
}

# Prints "busy total" jiffies from the aggregate cpu line
system_jiffies() { awk '/^cpu / {idle = $5 + $6; t = 0; for (i = 2; i <= NF; i++) t += $i; print t - idle, t}' /proc/stat; }

echo "timestamp,cpu_percent,private_mb,io_bytes_per_sec,system_cpu_percent" > "$OUT"
end=$(( $(date +%s) + DURATION ))
prev_ticks=$(agent_ticks); prev_io=$(agent_io_bytes); read -r prev_busy prev_total < <(system_jiffies)
prev_t=$(date +%s.%N)
echo "Sampling every ${INTERVAL}s for ${DURATION}s -> $OUT"

while (( $(date +%s) < end )); do
  sleep "$INTERVAL"
  now_t=$(date +%s.%N)
  ticks=$(agent_ticks); io=$(agent_io_bytes); read -r busy total < <(system_jiffies)
  awk -v ts="$(date +%Y-%m-%dT%H:%M:%S)" -v dt="$(awk -v a="$now_t" -v b="$prev_t" 'BEGIN{print a-b}')" \
      -v dticks=$(( ticks - prev_ticks )) -v hz="$TICKS" -v cores="$CORES" \
      -v priv="$(agent_private_kb)" -v dio=$(( io - prev_io )) \
      -v dbusy=$(( busy - prev_busy )) -v dtotal=$(( total - prev_total )) \
      'BEGIN {
         cpu = (dt > 0 && dticks > 0) ? dticks / hz / (dt * cores) * 100 : 0
         iors = (dt > 0 && dio > 0) ? dio / dt : 0
         sys = (dtotal > 0) ? dbusy / dtotal * 100 : 0
         printf "%s,%.3f,%.1f,%.0f,%.3f\n", ts, cpu, priv / 1024, iors, sys
       }' >> "$OUT"
  prev_ticks=$ticks; prev_io=$io; prev_busy=$busy; prev_total=$total; prev_t=$now_t
done

echo "Done. Analyse with: python -m edrtest.perf_analysis summary \"$OUT\""
