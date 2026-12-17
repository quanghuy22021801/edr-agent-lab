from datetime import date

from edrtest import report


def case(case_id, priority="P1", status="Not Run", bug=""):
    return {"id": case_id, "title": f"title {case_id}", "priority": priority,
            "status": status, "linked_bug": bug, "evidence": "evidence/x" if status != "Not Run" else ""}


def test_exit_criteria_all_met():
    cases = [case("A-01", status="Pass"), case("A-02", "P2", "Pass"), case("A-03", "P3", "N/A")]
    results = report.exit_criteria(cases)
    assert all(met for _, met, _ in results)


def test_exit_criteria_p1_not_executed():
    cases = [case("A-01", status="Pass"), case("A-02", status="Not Run")]
    p1 = report.exit_criteria(cases)[0]
    assert p1[1] is False and p1[2] == "1/2"


def test_exit_criteria_untracked_failure():
    results = report.exit_criteria([case("A-01", status="Fail")])
    assert results[2][1] is False and "A-01" in results[2][2]


def test_render_contains_sections_and_failures():
    suites = {"TC-A": [case("A-01", status="Fail", bug="#7"), case("A-02", status="Pass")]}
    text = report.render(suites, "1.0", today=date(2026, 12, 15))
    assert "# Release test report: 1.0" in text
    assert "2026-12-15" in text
    assert "| A-01 | title A-01 | Fail | #7 |" in text
    assert "50 %" in text


def test_render_on_repository_cases():
    from pathlib import Path
    repo = Path(__file__).resolve().parents[3]
    text = report.render(report.load_cases(repo / "test-cases"), "lab")
    assert "TC-DET-detection-response" in text
