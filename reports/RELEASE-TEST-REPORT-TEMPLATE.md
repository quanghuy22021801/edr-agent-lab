# Release test report: <agent version>

Generate the numbers with `python -m edrtest.report test-cases --release <version> --out reports/release-<version>.md`, then complete the sections below by hand.

| Field | Value |
|---|---|
| Product / build | Agent <version> (Windows MSI, DEB, RPM) |
| Server | Manager <version> |
| Test window | <start> – <end> |
| Tester | Quang Huy |
| Test plan | TP-EDR-001 |

## 1. Summary

Two or three sentences: what was tested, overall result, recommendation.

## 2. Results by suite

_Inserted from the generated report._

## 3. Exit criteria

_Inserted from the generated report, plus any criterion waived and who approved it._

## 4. Open defects

| ID | Title | Severity | Priority | Workaround |
|---|---|---|---|---|

## 5. Performance summary

| Metric | Windows 11 | Ubuntu 22.04 | Limit |
|---|---|---|---|
| Idle agent CPU (mean) | | | ≤ 2 % |
| Idle private memory | | | ≤ 150 MB |
| CPU under load (mean) | | | ≤ 10 % |
| Boot time delta | | | ≤ 10 % |
| 72 h memory growth | | | ≤ 10 % |
| Detection latency p95 | | | ≤ 60 s |

## 6. Compatibility

Summary of [compatibility-matrix.csv](../environment/compatibility-matrix.csv).

## 7. Risks and limitations

What was not tested and why; known product limitations.

## 8. Recommendation

Release / release with known issues / do not release, with reasons.
