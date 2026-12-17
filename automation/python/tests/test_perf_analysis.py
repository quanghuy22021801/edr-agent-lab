import csv

import pytest

from edrtest import perf_analysis as pa


def write_samples(path, rows, system=None):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["timestamp", "cpu_percent", "private_mb", "io_bytes_per_sec", "system_cpu_percent"])
        for i, (cpu, mem, io) in enumerate(rows):
            w.writerow([f"2026-12-15T10:{i:02d}:00", cpu, mem, io, "" if system is None else system])
    return path


def test_percentile_nearest_rank():
    values = list(range(1, 101))
    assert pa.percentile(values, 95) == 95
    assert pa.percentile(values, 50) == 50
    assert pa.percentile([7], 95) == 7


def test_percentile_empty_raises():
    with pytest.raises(ValueError):
        pa.percentile([], 95)


def test_load_samples_rejects_missing_column(tmp_path):
    p = tmp_path / "bad.csv"
    p.write_text("timestamp,cpu_percent\n2026-01-01T00:00:00,1\n", encoding="utf-8")
    with pytest.raises(ValueError, match="missing columns"):
        pa.load_samples(p)


def test_load_samples_rejects_non_numeric(tmp_path):
    p = write_samples(tmp_path / "s.csv", [(1, 100, 0), ("x", 100, 0)])
    with pytest.raises(ValueError, match="non-numeric"):
        pa.load_samples(p)


def test_agent_limits_boundary(tmp_path):
    agent = pa.summarize(pa.load_samples(write_samples(tmp_path / "a.csv", [(2.0, 150, 0)] * 10)))
    checks = {c.name: c for c in pa.evaluate(agent, cpu_max=2.0, mem_max=150.0)}
    # exactly at the limit passes (<=)
    assert checks["agent_cpu_mean_percent"].passed
    assert checks["agent_private_mem_mean_mb"].passed
    assert "system_cpu_delta_vs_baseline" not in checks


def test_agent_limits_just_above_fail(tmp_path):
    agent = pa.summarize(pa.load_samples(write_samples(tmp_path / "a.csv", [(2.01, 150.1, 0)] * 10)))
    checks = {c.name: c for c in pa.evaluate(agent, cpu_max=2.0, mem_max=150.0)}
    assert not checks["agent_cpu_mean_percent"].passed
    assert not checks["agent_private_mem_mean_mb"].passed


def test_system_delta_against_baseline(tmp_path):
    base = pa.summarize(pa.load_samples(write_samples(tmp_path / "b.csv", [(0, 0, 0)] * 10, system=5.0)))
    ok = pa.summarize(pa.load_samples(write_samples(tmp_path / "a.csv", [(1, 90, 0)] * 10, system=8.0)))
    bad = pa.summarize(pa.load_samples(write_samples(tmp_path / "c.csv", [(1, 90, 0)] * 10, system=8.5)))
    ok_checks = {c.name: c for c in pa.evaluate(ok, 2.0, 150.0, base, system_delta_max=3.0)}
    bad_checks = {c.name: c for c in pa.evaluate(bad, 2.0, 150.0, base, system_delta_max=3.0)}
    assert ok_checks["system_cpu_delta_vs_baseline"].passed
    assert not bad_checks["system_cpu_delta_vs_baseline"].passed


def test_growth_percent_detects_leak():
    flat = [100.0] * 100
    leaking = [100.0 + i for i in range(100)]
    assert pa.growth_percent(flat) == 0
    assert pa.growth_percent(leaking) > 10


def test_cli_summary_exit_codes(tmp_path, capsys):
    ok = write_samples(tmp_path / "ok.csv", [(0.5, 80, 1000)] * 20)
    bad = write_samples(tmp_path / "bad.csv", [(9.0, 400, 1000)] * 20)
    assert pa.main(["summary", str(ok)]) == 0
    assert pa.main(["summary", str(bad)]) == 1
    assert "FAIL" in capsys.readouterr().out


def test_latency(tmp_path):
    p = tmp_path / "lat.csv"
    rows = ["action_time,alert_time"] + [
        f"2026-12-15T10:00:00,2026-12-15T10:00:{s:02d}" for s in range(1, 21)
    ]
    p.write_text("\n".join(rows) + "\n", encoding="utf-8")
    values = pa.latency_seconds(p)
    assert pa.percentile(values, 95) == 19
    assert pa.main(["latency", str(p), "--p95-max", "60"]) == 0
    assert pa.main(["latency", str(p), "--p95-max", "10"]) == 1


def test_latency_alert_before_action_rejected(tmp_path):
    p = tmp_path / "lat.csv"
    p.write_text("action_time,alert_time\n2026-12-15T10:00:10,2026-12-15T10:00:00\n", encoding="utf-8")
    with pytest.raises(ValueError, match="alert before action"):
        pa.latency_seconds(p)
