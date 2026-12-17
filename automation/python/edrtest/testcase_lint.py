"""Validate the test-case CSV files.

    python -m edrtest.testcase_lint ../../test-cases [--plan ../../test-plan/TEST-PLAN.md]

Exit code 0 when every rule passes, 1 otherwise. Rules are documented in test-cases/README.md.
"""
from __future__ import annotations

import argparse
import csv
import re
import sys
from pathlib import Path

COLUMNS = [
    "id", "title", "requirement", "priority", "technique", "os_scope", "preconditions",
    "steps", "expected_result", "automation", "status", "evidence", "linked_bug",
]
PRIORITIES = {"P1", "P2", "P3"}
STATUSES = {"Not Run", "Pass", "Fail", "Blocked", "N/A"}
OS_SCOPES = {"Windows", "Linux", "Windows+Linux"}
REQ_RE = re.compile(r"REQ-[A-Z]+-\d{2}")
FILE_RE = re.compile(r"TC-([A-Z]+)-.+\.csv$")
BUG_RE = re.compile(r"^#\d+$")
AUTOMATION_RE = re.compile(r"^(Manual|Semi|Automated)\b")


def known_requirements(plan: Path) -> set[str]:
    return set(REQ_RE.findall(plan.read_text(encoding="utf-8")))


def lint_file(path: Path, seen: dict[str, str], requirements: set[str] | None) -> list[str]:
    errors: list[str] = []
    match = FILE_RE.search(path.name)
    if not match:
        return [f"{path.name}: file name must look like TC-<SUITE>-<name>.csv"]
    suite = match.group(1)

    with open(path, newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames != COLUMNS:
            return [f"{path.name}: header must be {','.join(COLUMNS)}"]
        for line_no, row in enumerate(reader, start=2):
            where = f"{path.name}:{line_no}"
            case_id = row["id"]
            if not re.fullmatch(rf"{suite}-\d{{2}}", case_id):
                errors.append(f"{where}: id '{case_id}' must be {suite}-NN")
            if case_id in seen:
                errors.append(f"{where}: duplicate id '{case_id}' (also in {seen[case_id]})")
            seen[case_id] = path.name

            for column in ("title", "steps", "expected_result", "preconditions", "technique"):
                if not row[column].strip():
                    errors.append(f"{where}: {column} is empty")
            if row["steps"].strip() and not row["steps"].lstrip().startswith("1)"):
                errors.append(f"{where}: steps must be numbered starting with '1)'")

            reqs = REQ_RE.findall(row["requirement"])
            if not reqs:
                errors.append(f"{where}: requirement must reference at least one REQ-*")
            elif requirements is not None:
                for req in reqs:
                    if req not in requirements:
                        errors.append(f"{where}: {req} not defined in the test plan")

            if row["priority"] not in PRIORITIES:
                errors.append(f"{where}: priority '{row['priority']}' not in {sorted(PRIORITIES)}")
            if row["os_scope"] not in OS_SCOPES:
                errors.append(f"{where}: os_scope '{row['os_scope']}' not in {sorted(OS_SCOPES)}")
            if not AUTOMATION_RE.match(row["automation"]):
                errors.append(f"{where}: automation must start with Manual, Semi or Automated")

            status = row["status"]
            if status not in STATUSES:
                errors.append(f"{where}: status '{status}' not in {sorted(STATUSES)}")
            if status in {"Pass", "Fail", "Blocked"} and not row["evidence"].strip():
                errors.append(f"{where}: status {status} needs evidence")
            if status == "Fail" and not BUG_RE.match(row["linked_bug"].strip()):
                errors.append(f"{where}: Fail needs linked_bug like #12")
            if status == "Not Run" and (row["evidence"].strip() or row["linked_bug"].strip()):
                errors.append(f"{where}: Not Run must not carry evidence or a bug")
    return errors


def lint_directory(directory: Path, plan: Path | None = None) -> tuple[int, list[str]]:
    files = sorted(directory.glob("TC-*.csv"))
    if not files:
        return 0, [f"{directory}: no TC-*.csv files"]
    requirements = known_requirements(plan) if plan else None
    seen: dict[str, str] = {}
    errors: list[str] = []
    for path in files:
        errors.extend(lint_file(path, seen, requirements))
    return len(seen), errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lint test-case CSV files")
    parser.add_argument("directory", type=Path)
    parser.add_argument("--plan", type=Path, help="test plan to check REQ-* references against")
    args = parser.parse_args(argv)
    count, errors = lint_directory(args.directory, args.plan)
    for error in errors:
        print(f"ERROR {error}")
    print(f"{count} test cases checked, {len(errors)} error(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
