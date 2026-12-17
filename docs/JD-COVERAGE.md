# Job requirement coverage

This lab targets three roles around endpoint security agents. Each table maps what job descriptions for that role ask for to the artifact here that demonstrates it. The "Evidence" column is filled only after the work is executed.

## A. Security product QA engineer (endpoint agent, AV/EDR testing)

| Requirement | Artifact | Evidence |
|---|---|---|
| Plan and write test scenarios for Windows and Linux agents from requirements | [TEST-PLAN.md](../test-plan/TEST-PLAN.md) (22 requirements), [test-cases/](../test-cases/README.md) (90 cases) | |
| Test detection and response with sample files and scripts: block, isolate, kill process, quarantine, remove autorun | [TC-DET](../test-cases/TC-DET-detection-response.csv), [New-TestArtifacts.ps1](../automation/windows/New-TestArtifacts.ps1), [active-response/](../automation/active-response/README.md) | |
| Self-protection: stop, uninstall, tamper as local admin | [TC-SP](../test-cases/TC-SP-self-protection.csv), [Test-SelfProtection.ps1](../automation/windows/Test-SelfProtection.ps1) | |
| CPU, RAM, I/O, boot time, long-running stability | [TC-PERF](../test-cases/TC-PERF-performance-stability.csv), [Measure-AgentPerformance.ps1](../automation/windows/Measure-AgentPerformance.ps1), [measure_agent_performance.sh](../automation/linux/measure_agent_performance.sh), [perf_analysis.py](../automation/python/edrtest/perf_analysis.py) | |
| Offline operation and back-fill after reconnection | [TC-OFF](../test-cases/TC-OFF-offline-resilience.csv), [Test-OfflineResilience.ps1](../automation/windows/Test-OfflineResilience.ps1), [test_offline_resilience.sh](../automation/linux/test_offline_resilience.sh) | |
| Compatibility across OS versions; coexistence with another antivirus | [TC-COMP](../test-cases/TC-COMP-compatibility.csv), [compatibility-matrix.csv](../environment/compatibility-matrix.csv) | |
| Install, upgrade, rollback, uninstall | [TC-INST](../test-cases/TC-INST-install-lifecycle.csv) | |
| Defects with logs and crash dumps (WinDbg triage, OPS-13); retest; report per release | [bug form](../.github/ISSUE_TEMPLATE/bug_report.yml), [Collect-AgentDiagnostics.ps1](../automation/windows/Collect-AgentDiagnostics.ps1), [report.py](../automation/python/edrtest/report.py) | |
| User guide; results for product certification | [AGENT-USER-GUIDE.md](../user-guide/AGENT-USER-GUIDE.md), [CERTIFICATION-EVIDENCE-TEMPLATE.md](../reports/CERTIFICATION-EVIDENCE-TEMPLATE.md) | |
| VM environments with snapshots | [LAB-SETUP.md](../environment/LAB-SETUP.md) | |
| Git and Jira (or equivalent) | This repository, GitHub Issues, Jira project screenshots in `evidence/` | |
| Automated tests in Python or PowerShell, integrated with CI | [automation/python](../automation/python), [ci.yml](../.github/workflows/ci.yml) | |
| Sysinternals, Windows Performance Recorder, perf | DET, SP, PERF cases; knowledge notes 02 and 05 | |
| ISTQB (advantage) | Knowledge note 01 as preparation | |

## B. Security product deployment and support engineer (EDR/AV/XDR rollout, L1/L2 support)

| Requirement | Artifact | Evidence |
|---|---|---|
| Install and configure following technical documentation | [DEPLOYMENT-GUIDE.md](../deployment/DEPLOYMENT-GUIDE.md), [Deploy-Agent.ps1](../automation/windows/Deploy-Agent.ps1), OPS-08, OPS-14 (Group Policy) | |
| Troubleshoot portal, installation and agent problems; run troubleshooting tools | [TROUBLESHOOTING.md](../support/TROUBLESHOOTING.md), [Test-AgentConnectivity.ps1](../automation/windows/Test-AgentConnectivity.ps1), [check_agent_connectivity.sh](../automation/linux/check_agent_connectivity.sh), OPS-01..07, OPS-11 | |
| Provide IP/port information, open ports | [NETWORK-REQUIREMENTS.md](../deployment/NETWORK-REQUIREMENTS.md) | |
| Account management and permissions | [ACCESS-MANAGEMENT.md](../deployment/ACCESS-MANAGEMENT.md), OPS-09 | |
| ITSM / helpdesk / ticketing; coordinate with other teams | [TICKET-WORKFLOW.md](../support/TICKET-WORKFLOW.md), OPS-12, tickets in Jira Service Management | |
| Windows and Linux basics; client-server, proxy, firewall, port, IP, DNS | Knowledge notes 02, 03 and 07 | |
| Concepts: agent, EDR, XDR, SOC, SOAR | Knowledge note 04 | |
| Clear communication | Message templates in the ticket workflow; user guide | |

## C. SOC analyst L1

| Requirement | Artifact | Evidence |
|---|---|---|
| Understand what endpoint telemetry shows and how detections are validated | TC-DET, Sysmon and Event ID notes | |
| Triage alerts, recognise tampering with security tools | TC-SP, troubleshooting section 2 | |
| Earlier SOC projects | `soc-home-lab`, `suricata-detection-engineering`, `ai-soc-automation` | |
