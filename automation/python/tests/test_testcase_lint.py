import csv
from pathlib import Path

from edrtest import testcase_lint as tl

REPO = Path(__file__).resolve().parents[3]


def row(**overrides):
    base = {
        "id": "DET-01", "title": "t", "requirement": "REQ-DET-01", "priority": "P1",
        "technique": "EP", "os_scope": "Windows", "preconditions": "S1",
        "steps": "1) do it", "expected_result": "ok", "automation": "Manual",
        "status": "Not Run", "evidence": "", "linked_bug": "",
    }
    base.update(overrides)
    return base


def write(path, rows):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=tl.COLUMNS)
        w.writeheader()
        w.writerows(rows)


def test_repository_test_cases_are_valid():
    count, errors = tl.lint_directory(REPO / "test-cases", REPO / "test-plan" / "TEST-PLAN.md")
    assert errors == []
    assert count >= 70


def test_valid_file_passes(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row()])
    assert tl.lint_directory(tmp_path) == (1, [])


def test_fail_without_bug_or_evidence(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row(status="Fail")])
    _, errors = tl.lint_directory(tmp_path)
    assert any("needs evidence" in e for e in errors)
    assert any("linked_bug" in e for e in errors)


def test_fail_with_bug_and_evidence_passes(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row(status="Fail", evidence="evidence/DET-01/", linked_bug="#3")])
    assert tl.lint_directory(tmp_path)[1] == []


def test_duplicate_and_wrong_prefix(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row(), row(), row(id="SP-01")])
    _, errors = tl.lint_directory(tmp_path)
    assert any("duplicate id" in e for e in errors)
    assert any("must be DET-NN" in e for e in errors)


def test_unknown_requirement_against_plan(tmp_path):
    plan = tmp_path / "plan.md"
    plan.write_text("| REQ-DET-01 | x |\n", encoding="utf-8")
    write(tmp_path / "TC-DET-x.csv", [row(requirement="REQ-DET-99")])
    _, errors = tl.lint_directory(tmp_path, plan)
    assert any("REQ-DET-99 not defined" in e for e in errors)


def test_invalid_enums_and_unnumbered_steps(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row(priority="P0", status="Done", os_scope="mac", automation="auto", steps="do it")])
    _, errors = tl.lint_directory(tmp_path)
    for fragment in ("priority", "status", "os_scope", "automation", "numbered"):
        assert any(fragment in e for e in errors), fragment


def test_not_run_must_be_clean(tmp_path):
    write(tmp_path / "TC-DET-x.csv", [row(evidence="evidence/x")])
    _, errors = tl.lint_directory(tmp_path)
    assert any("Not Run must not" in e for e in errors)


def test_bad_header(tmp_path):
    (tmp_path / "TC-DET-x.csv").write_text("id,title\nDET-01,t\n", encoding="utf-8")
    _, errors = tl.lint_directory(tmp_path)
    assert any("header" in e for e in errors)
