# Endpoint agent: user and administrator guide

> Written by QA from tested behaviour. Every procedure here was executed during testing; the case ID in brackets shows where. Fill in each section after the case passes.

## 1. What the agent does

Plain-language description for end users: what is collected, what is not, what the user may notice (for example, a file being quarantined).

## 2. System requirements

Supported operating systems (from [compatibility-matrix.csv](../environment/compatibility-matrix.csv)), disk, memory, network ports (TCP 1514/1515 to the server).

## 3. Installation

- 3.1 Interactive installation on Windows (INST-01)
- 3.2 Silent installation for mass deployment, with parameters and exit codes (INST-02)
- 3.3 Linux packages: DEB and RPM (INST-11, INST-12)
- 3.4 Verifying the installation: service status, server status

## 4. Upgrade and rollback

- 4.1 Upgrading to a new version; what is preserved (INST-05)
- 4.2 What happens if an upgrade is interrupted (INST-06)

## 5. Uninstallation

- 5.1 Windows and Linux removal (INST-09, INST-11)
- 5.2 Files intentionally left behind and how to remove them

## 6. Working with other antivirus software

Tested coexistence with Microsoft Defender and the recommended exclusions (COMP-07, COMP-08).

## 7. Response actions

What each action does on the endpoint and how an administrator reverses it: release isolation, restore a quarantined file (DET-13..16).

## 8. When the server is unreachable

What the agent keeps doing, how much it buffers and what happens beyond that limit (OFF-01..05).

## 9. Troubleshooting

| Symptom | Check | Fix |
|---|---|---|
| Agent shows Disconnected | Service running? Port 1514 reachable? `ossec.log` errors | |
| High CPU | Which component? (Process Explorer threads) | |
| Install fails | MSI verbose log (`/l*v`) | |

How to collect diagnostics for support: `Collect-AgentDiagnostics.ps1` / `collect_agent_diagnostics.sh`.
