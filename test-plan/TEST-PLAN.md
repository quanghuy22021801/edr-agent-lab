# Test plan: endpoint agent (Windows and Linux)

Structure follows IEEE 829 / ISO/IEC/IEEE 29119-3.

| Field | Value |
|---|---|
| Plan ID | TP-EDR-001 |
| Product under test | Wazuh agent 4.x (Windows MSI, Linux DEB/RPM) with Sysmon and Microsoft Defender telemetry |
| Server | Wazuh manager 4.x (same minor version as the agent unless a test says otherwise) |
| Author | Quang Huy |
| Status | Draft, execution not started |

## 1. Introduction

The agent runs with SYSTEM/root privileges on every endpoint, collects security telemetry, sends it to the server and executes response actions. A defect can blind the SOC (missed detection, lost events), harm the user (high CPU, slow boot, failed uninstall) or let an attacker disable protection (weak self-protection). This plan defines how those risks are tested.

## 2. Requirements under test

Requirements are written as the product team would write them. Test cases reference them by ID, which gives traceability in both directions.

| ID | Requirement |
|---|---|
| REQ-DET-01 | The agent forwards security events (file, process, registry, authentication, AV detections) to the server within 60 s under normal load. |
| REQ-DET-02 | A known test file (EICAR) placed on disk produces an alert on the server identifying host, path and hash. |
| REQ-DET-03 | Common attacker behaviours (persistence via Run key or scheduled task, discovery commands, encoded PowerShell, new local admin) produce alerts. |
| REQ-RSP-01 | The server can trigger response actions: block IP, kill process, quarantine file, remove autorun entry, isolate host and release isolation. |
| REQ-RSP-02 | Every response action is logged on the endpoint and reported back to the server with its result. |
| REQ-SP-01 | Stopping, uninstalling, reconfiguring or killing the agent is either prevented or reported to the server. |
| REQ-SP-02 | Agent configuration and binaries are protected from modification by non-admin users. |
| REQ-PERF-01 | Idle overhead: average CPU ≤ 2 % of total, private memory ≤ 150 MB. |
| REQ-PERF-02 | Under event load the agent stays within CPU ≤ 10 % average and recovers to idle levels within 5 minutes. |
| REQ-PERF-03 | Boot time increases by no more than 10 % versus the same machine without the agent. |
| REQ-STAB-01 | The agent runs 72 hours without crash, restart or memory growth above 10 %. |
| REQ-OFF-01 | When the server is unreachable the agent keeps collecting and buffers events. |
| REQ-OFF-02 | After reconnection buffered events reach the server with their original timestamps, without duplicates. |
| REQ-OFF-03 | When the buffer limit is exceeded the agent drops events in a controlled way and logs a warning. |
| REQ-INST-01 | Install, silent install, upgrade, downgrade/rollback, repair and uninstall succeed and leave the system in a clean state. |
| REQ-COMP-01 | The agent installs and works on all supported Windows and Linux versions in the compatibility matrix. |
| REQ-COMP-02 | The agent coexists with another antivirus (Microsoft Defender) without crashes, blocking or excessive resource use. |
| REQ-OPS-01 | The agent can be deployed silently with pre-checks and post-checks, and every deployment is recorded. |
| REQ-OPS-02 | Common connectivity and configuration faults (port, address, DNS, clock, enrollment, corrupt config) are identified by the troubleshooting checker and fixed with the documented procedure. |
| REQ-OPS-03 | Console access follows least privilege: each role can perform only its permitted actions. |
| REQ-OPS-04 | Central (group) configuration changes reach the agents in that group. |
| REQ-OPS-05 | Every support case is handled as a ticket with priority, response target, timeline and root cause. |

Threshold values are proposed acceptance criteria for this lab, not vendor specifications.

## 3. Scope

**In scope:** functional detection and response, self-protection, performance, stability, offline behaviour, install lifecycle, compatibility, deployment and support operations (fault injection against the troubleshooting playbook, access roles, central configuration), defect management, user documentation.

**Out of scope:** server scalability, dashboard UI testing, kernel-level fuzzing, real malware, cloud deployment.

## 4. Approach

| Level / type | How |
|---|---|
| System testing | End-to-end: endpoint action → agent → server alert or response result |
| Functional, black-box | Test design techniques: equivalence partitioning, boundary value analysis (buffer limits, thresholds), decision tables (response actions × OS × privilege), state transition (service states, connection states) |
| Negative and error-guessing | Tampering, corrupt config, disk full, clock skew, wrong server address |
| Non-functional | Performance (baseline vs agent), soak (72 h), compatibility, installability |
| Regression | Smoke suite (P1 cases) re-run on every agent version |
| Exploratory | Timeboxed 60-minute charters per area, notes in `evidence/` |
| Automation | PowerShell/Bash for setup, measurement and evidence collection; Python for analysis and reporting; CI lints test cases and runs unit tests |

Each run records: agent version, OS build, snapshot, tester, date, result, evidence path.

## 5. Entry and exit criteria

**Entry:** lab built per [LAB-SETUP.md](../environment/LAB-SETUP.md); snapshots `S0` and `S1` exist; agent enrolled and visible as Active; test cases reviewed.

**Exit (per release):** 100 % of P1 cases executed; ≥ 90 % of all cases executed; no open Critical or High defects without an agreed workaround; release test report published.

**Suspension:** server unavailable, snapshot corruption, or a Critical defect that blocks more than 30 % of remaining cases. **Resumption:** after the blocker is fixed and the smoke suite passes.

## 6. Defect management

Defects are filed as GitHub Issues using the [bug form](../.github/ISSUE_TEMPLATE/bug_report.yml) and the workflow `New → Triaged → In progress → Fixed → Retest → Closed / Reopened`, mirroring a Jira setup.

| Severity | Meaning | Example |
|---|---|---|
| Critical | Protection or system unusable | Agent crashes the host; isolation cannot be released |
| High | Core function broken, no workaround | EICAR not detected; buffered events lost after reconnect |
| Medium | Function impaired, workaround exists | Upgrade needs manual service restart |
| Low | Cosmetic or documentation | Wrong text in uninstall dialog |

Priority (P1–P3) is set separately by business impact. Each defect attaches agent logs, relevant event logs and, for crashes, a dump, collected with the diagnostics scripts.

## 7. Risks

| Risk | Mitigation |
|---|---|
| Wazuh is an open-source agent without commercial tamper protection, so many self-protection cases will fail by design | Record as product gaps against REQ-SP; the value is in the method and the evidence |
| Legacy OS ISOs unavailable | Mark cases Blocked with reason; prioritise supported versions |
| Lab host resources distort performance results | Baseline and agent runs on the same VM, same snapshot, nothing else running; repeat 3 times |
| Test material triggers the host's antivirus | Keep test artifacts generated at runtime inside VMs only |

## 8. Deliverables

Test plan · test cases with results · defect reports · automation scripts · release test report · certification evidence pack · agent user guide.

## 9. Release cycles and comparative run

- **Builds:** each agent version is treated as a release candidate. Versions N-2, N-1 and N are tested in order: full suite on N, P1 smoke on N-1 and N-2, upgrade paths between them. One release test report per version.
- **Test management:** cases are imported from CSV into a test management tool (Qase, free plan) to run test cycles per build; exports and screenshots of the runs go to `evidence/`. Git CSVs remain the source of truth.
- **Product B:** the P1 cases of TC-DET, TC-SP, TC-PERF and TC-OFF are re-run against a commercial EDR sensor (LimaCharlie, free tier) and recorded in `comparison/product-b-results.csv`, so the method is shown on a kernel-level product too.

## 10. Schedule

See [ROADMAP-VI.md](../docs/ROADMAP-VI.md) (four weeks).
