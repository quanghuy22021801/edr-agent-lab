"""Generate a release test report (Markdown) from the test-case CSVs.

    python -m edrtest.report ../../test-cases --release 4.x-lab [--out ../../reports/release-4.x-lab.md]

Exit criteria follow the test plan: 100 % of P1 executed, >= 90 % of all cases executed,
no open failure without a linked defect.
"""
from __future__ import annotations

import argparse
import csv
import sys
from collections import Counter
from datetime import date
from pathlib import Path

EXECUTED = {"Pass", "Fail", "Blocked"}
ORDER = ["Pass", "Fail", "Blocked", "Not Run", "N/A"]


def load_cases(directory: Path) -> dict[str, list[dict[str, str]]]:
    suites: dict[str, list[dict[str, str]]] = {}
    for path in sorted(directory.glob("TC-*.csv")):
        with open(path, newline="", encoding="utf-8-sig") as handle:
            suites[path.stem] = list(csv.DictReader(handle))
    return suites


def _pct(part: int, whole: int) -> float:
    return 100.0 * part / whole if whole else 0.0


def exit_criteria(cases: list[dict[str, str]]) -> list[tuple[str, bool, str]]:
    applicable = [c for c in cases if c["status"] != "N/A"]
    p1 = [c for c in applicable if c["priority"] == "P1"]
    p1_done = sum(c["status"] in EXECUTED for c in p1)
    done = sum(c["status"] in EXECUTED for c in applicable)
    untracked = [c["id"] for c in cases if c["status"] == "Fail" and not c["linked_bug"].strip()]
    return [
        ("100 % of P1 cases executed", p1_done == len(p1), f"{p1_done}/{len(p1)}"),
        (">= 90 % of all cases executed", _pct(done, len(applicable)) >= 90, f"{_pct(done, len(applicable)):.0f} %"),
        ("Every failure has a linked defect", not untracked, ", ".join(untracked) or "none untracked"),
    ]


def render(suites: dict[str, list[dict[str, str]]], release: str, today: date | None = None) -> str:
    today = today or date.today()
    all_cases = [c for rows in suites.values() for c in rows]
    lines = [
        f"# Release test report: {release}",
        "",
        f"Generated {today.isoformat()} from test-cases/*.csv.",
        "",
        "## Summary by suite",
        "",
        "| Suite | " + " | ".join(ORDER) + " | Total | Pass rate (executed) |",
        "|---|" + "---|" * (len(ORDER) + 2),
    ]
    for name, rows in list(suites.items()) + [("**All**", all_cases)]:
        counts = Counter(r["status"] for r in rows)
        executed = sum(counts[s] for s in EXECUTED)
        pass_rate = f"{_pct(counts['Pass'], executed):.0f} %" if executed else "-"
        lines.append(
            f"| {name} | " + " | ".join(str(counts[s]) for s in ORDER)
            + f" | {len(rows)} | {pass_rate} |"
        )

    lines += ["", "## Exit criteria", "", "| Criterion | Met | Detail |", "|---|---|---|"]
    for name, met, detail in exit_criteria(all_cases):
        lines.append(f"| {name} | {'Yes' if met else 'No'} | {detail} |")

    failures = [c for c in all_cases if c["status"] in {"Fail", "Blocked"}]
    lines += ["", "## Failed and blocked cases", ""]
    if failures:
        lines += ["| ID | Title | Status | Defect | Evidence |", "|---|---|---|---|---|"]
        for c in failures:
            lines.append(f"| {c['id']} | {c['title']} | {c['status']} | {c['linked_bug'] or '-'} | {c['evidence'] or '-'} |")
    else:
        lines.append("None.")

    lines += ["", "## Recommendation", "", "_Tester to complete: release / release with known issues / do not release, with reasons._", ""]
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate a release test report")
    parser.add_argument("directory", type=Path)
    parser.add_argument("--release", required=True)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args(argv)
    text = render(load_cases(args.directory), args.release)
    if args.out:
        args.out.write_text(text, encoding="utf-8")
        print(f"written {args.out}")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
