"""Analyse performance samples collected by Measure-AgentPerformance.ps1 or measure_agent_performance.sh.

Sample CSV schema (one row per interval):
    timestamp, cpu_percent, private_mb, io_bytes_per_sec, system_cpu_percent

The first three columns describe the agent processes only (0 in a baseline run
without the agent). `system_cpu_percent` is whole-machine CPU and captures
indirect overhead, such as another antivirus scanning what the agent writes.
All CPU values are normalised to the whole machine (0-100), so machines with
different core counts can be compared.

Latency CSV schema (DET-09):
    action_time, alert_time      (ISO 8601)

Examples:
    python -m edrtest.perf_analysis summary agent.csv --baseline baseline.csv
    python -m edrtest.perf_analysis summary soak.csv --trend --growth-max 10
    python -m edrtest.perf_analysis latency latency.csv --p95-max 60
"""
from __future__ import annotations

import argparse
import csv
import math
import statistics
import sys
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

METRICS = ("cpu_percent", "private_mb", "io_bytes_per_sec")
OPTIONAL = ("system_cpu_percent",)


@dataclass
class Check:
    name: str
    value: float
    limit: float
    passed: bool


def load_samples(path: str | Path) -> list[dict[str, float]]:
    rows: list[dict[str, float]] = []
    with open(path, newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        missing = [m for m in METRICS if m not in (reader.fieldnames or [])]
        if missing:
            raise ValueError(f"{path}: missing columns {missing}")
        for line_no, row in enumerate(reader, start=2):
            try:
                sample = {m: float(row[m]) for m in METRICS}
                for m in OPTIONAL:
                    if row.get(m) not in (None, ""):
                        sample[m] = float(row[m])
                rows.append(sample)
            except (TypeError, ValueError) as exc:
                raise ValueError(f"{path}:{line_no}: non-numeric value") from exc
    if not rows:
        raise ValueError(f"{path}: no samples")
    return rows


def percentile(values: list[float], pct: float) -> float:
    """Nearest-rank percentile, pct in (0, 100]."""
    if not values:
        raise ValueError("no values")
    ordered = sorted(values)
    rank = max(1, math.ceil(pct / 100 * len(ordered)))
    return ordered[rank - 1]


def summarize(samples: list[dict[str, float]]) -> dict[str, dict[str, float]]:
    out: dict[str, dict[str, float]] = {}
    present = [m for m in METRICS + OPTIONAL if all(m in s for s in samples)]
    for metric in present:
        values = [s[metric] for s in samples]
        out[metric] = {
            "mean": statistics.fmean(values),
            "p95": percentile(values, 95),
            "max": max(values),
        }
    return out


def growth_percent(values: list[float], window_fraction: float = 0.1) -> float:
    """Compare the mean of the first and last window; positive means growth."""
    if len(values) < 2:
        return 0.0
    window = max(1, int(len(values) * window_fraction))
    start = statistics.fmean(values[:window])
    end = statistics.fmean(values[-window:])
    if start == 0:
        return 0.0 if end == 0 else math.inf
    return (end - start) / start * 100


def evaluate(
    summary: dict[str, dict[str, float]],
    cpu_max: float,
    mem_max: float,
    baseline: dict[str, dict[str, float]] | None = None,
    system_delta_max: float = 3.0,
) -> list[Check]:
    """Agent-only checks, plus whole-machine CPU delta when a baseline run is given."""
    cpu = summary["cpu_percent"]["mean"]
    mem = summary["private_mb"]["mean"]
    checks = [
        Check("agent_cpu_mean_percent", round(cpu, 3), cpu_max, cpu <= cpu_max),
        Check("agent_private_mem_mean_mb", round(mem, 1), mem_max, mem <= mem_max),
    ]
    if baseline is not None and "system_cpu_percent" in summary and "system_cpu_percent" in baseline:
        delta = summary["system_cpu_percent"]["mean"] - baseline["system_cpu_percent"]["mean"]
        checks.append(Check("system_cpu_delta_vs_baseline", round(delta, 3), system_delta_max, delta <= system_delta_max))
    return checks


def latency_seconds(path: str | Path) -> list[float]:
    values: list[float] = []
    with open(path, newline="", encoding="utf-8-sig") as handle:
        for row in csv.DictReader(handle):
            start = datetime.fromisoformat(row["action_time"])
            end = datetime.fromisoformat(row["alert_time"])
            delta = (end - start).total_seconds()
            if delta < 0:
                raise ValueError(f"alert before action: {row}")
            values.append(delta)
    if not values:
        raise ValueError(f"{path}: no rows")
    return values


def _print_checks(checks: list[Check]) -> bool:
    print("| Check | Value | Limit | Result |\n|---|---|---|---|")
    for c in checks:
        print(f"| {c.name} | {c.value} | {c.limit} | {'PASS' if c.passed else 'FAIL'} |")
    return all(c.passed for c in checks)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    s = sub.add_parser("summary", help="overhead and trend checks for sample CSVs")
    s.add_argument("samples")
    s.add_argument("--baseline")
    s.add_argument("--cpu-max", type=float, default=2.0)
    s.add_argument("--mem-max", type=float, default=150.0)
    s.add_argument("--system-delta-max", type=float, default=3.0)
    s.add_argument("--trend", action="store_true", help="also check memory growth (soak tests)")
    s.add_argument("--growth-max", type=float, default=10.0)

    lat = sub.add_parser("latency", help="detection latency statistics")
    lat.add_argument("csv")
    lat.add_argument("--p95-max", type=float, default=60.0)

    args = parser.parse_args(argv)

    if args.command == "latency":
        values = latency_seconds(args.csv)
        print(f"n={len(values)} p50={percentile(values, 50):.1f}s p95={percentile(values, 95):.1f}s max={max(values):.1f}s")
        p95 = percentile(values, 95)
        return 0 if _print_checks([Check("latency_p95_s", round(p95, 1), args.p95_max, p95 <= args.p95_max)]) else 1

    samples = load_samples(args.samples)
    summary = summarize(samples)
    baseline = summarize(load_samples(args.baseline)) if args.baseline else None

    print("| Metric | Mean | p95 | Max |\n|---|---|---|---|")
    for metric, stats in summary.items():
        print(f"| {metric} | {stats['mean']:.2f} | {stats['p95']:.2f} | {stats['max']:.2f} |")
    print()

    checks = evaluate(summary, args.cpu_max, args.mem_max, baseline, args.system_delta_max)
    if args.trend:
        growth = growth_percent([s["private_mb"] for s in samples])
        checks.append(Check("memory_growth_percent", round(growth, 2), args.growth_max, growth <= args.growth_max))
    return 0 if _print_checks(checks) else 1


if __name__ == "__main__":
    sys.exit(main())
