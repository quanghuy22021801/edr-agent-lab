# Defect report template

Defects are filed as GitHub Issues with the [bug form](../.github/ISSUE_TEMPLATE/bug_report.yml). This page shows what a good report contains and the workflow it follows.

## Workflow (mirrors a Jira setup)

`New → Triaged → In progress → Fixed → Retest → Closed`, with `Retest → Reopened` when the fix fails.
Labels: `bug`, `severity: critical|high|medium|low`, `priority: P1|P2|P3`, `status: …`, `area: det|sp|perf|off|inst|comp`.

## Anatomy of a good report

| Field | Rule | Weak | Strong |
|---|---|---|---|
| Title | Case ID + symptom + condition | "Agent bug" | "[OFF-05] Agent drops all buffered events when buffer overflows instead of only the excess" |
| Severity | Technical impact | | High |
| Priority | Business urgency | | P1 |
| Environment | Versions, build, snapshot, other products | "Windows" | "Agent 4.x.y MSI, Windows 11 23H2 22631.xxxx, win11-01 @ S1-agent-20261215, Defender ON" |
| Steps | Numbered, from a known snapshot, one action per step | "Disconnect and check" | "1. Revert to S1 2. Run Test-OfflineResilience.ps1 -Events 6000 …" |
| Expected | Quote the requirement | | "REQ-OFF-03: only events above the limit are dropped; warning logged" |
| Actual | Observable facts, numbers, exact messages | "Doesn't work" | "0/6000 markers delivered; ossec.log shows '…' at 10:42:13" |
| Reproducibility | Attempts | | "3/3" |
| Evidence | Diagnostics archive, log excerpt, dump, screenshot, SHA-256 | | "diag-OFF-05-WIN11-01-20261215-104500.zip (sha256 …)" |

## Severity vs priority

Severity is how bad the defect is technically; priority is how soon it must be fixed. They differ: a typo in the uninstall dialog shown to every customer can be Low severity but P1 before a release; a crash on an unsupported legacy OS can be High severity but P3.

## Retest

After a fix: retest the exact steps on the fixed build, then run the related smoke cases (regression). Close only when both pass; record the build number in the issue.
