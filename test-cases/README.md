# Test cases

90 cases in seven suites, stored as CSV so they diff cleanly in Git, open in Excel or Google Sheets, and are checked automatically in CI.

| Suite | File | Cases |
|---|---|---|
| Detection & response | [TC-DET-detection-response.csv](TC-DET-detection-response.csv) | 19 |
| Self-protection | [TC-SP-self-protection.csv](TC-SP-self-protection.csv) | 12 |
| Performance & stability | [TC-PERF-performance-stability.csv](TC-PERF-performance-stability.csv) | 11 |
| Offline resilience | [TC-OFF-offline-resilience.csv](TC-OFF-offline-resilience.csv) | 10 |
| Install lifecycle | [TC-INST-install-lifecycle.csv](TC-INST-install-lifecycle.csv) | 13 |
| Compatibility | [TC-COMP-compatibility.csv](TC-COMP-compatibility.csv) | 11 |
| Operations & support (fault injection) | [TC-OPS-operations-support.csv](TC-OPS-operations-support.csv) | 14 |

## Columns

| Column | Rule |
|---|---|
| `id` | `<SUITE>-NN`, unique, never reused |
| `title` | What is verified, in one line |
| `requirement` | One or more `REQ-*` IDs from the [test plan](../test-plan/TEST-PLAN.md) |
| `priority` | `P1` (smoke / release-blocking), `P2`, `P3` |
| `technique` | Test design technique: EP, BVA, decision table, state transition, error guessing, exploratory, load, soak… |
| `os_scope` | `Windows`, `Linux`, `Windows+Linux` |
| `preconditions` | Snapshot and setup required |
| `steps` | Numbered steps |
| `expected_result` | Observable pass criterion |
| `automation` | `Manual`, `Semi: <script>`, `Automated: <script>` |
| `status` | `Not Run`, `Pass`, `Fail`, `Blocked`, `N/A` |
| `evidence` | Path under `evidence/` when status is not `Not Run` |
| `linked_bug` | Issue number (`#12`) when status is `Fail` |

The linter ([testcase_lint.py](../automation/python/edrtest/testcase_lint.py)) enforces these rules: a `Fail` without a linked bug, or a result without evidence, breaks CI.

## Test management tool

For each build the CSVs are imported into **Qase** (free plan) to run a test cycle with per-step results, the way QA teams use TestRail, Xray or Zephyr. Git stays the source of truth: results are copied back into the CSV `status` and `evidence` columns, and the Qase run report is saved to `evidence/`.

## Execution workflow

1. Revert the VM to the snapshot in `preconditions`.
2. Execute the steps, collecting evidence with the scripts in `automation/`.
3. Set `status`, fill `evidence`, and for failures open an issue and fill `linked_bug`.
4. Commit: `test: run DET-01 on win11-01 (Pass)`.
5. At the end of a cycle generate the release report with `python -m edrtest.report`.
