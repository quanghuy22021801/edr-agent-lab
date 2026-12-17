# Pre-deployment assessment: current state of the lab

> Session 1 of the EDR rollout. Read-only assessment before any configuration change, the same first step as on a customer site.
> Date: `YYYY-MM-DD HH:MM (UTC+7)` · Assessed by: `<name>`

## Summary

| Item | Result |
|---|---|
| Agents reporting to manager | `x / 2` Active |
| Connectivity checker | Windows: `__` FAIL, `__` WARN · Ubuntu: `__` FAIL, `__` WARN |
| Issues found / fixed during assessment | `__ / __` (details in section 6) |
| Ready for EDR hardening (session 2) | **Go / No-go** — reason: |

## 1. Server

| Item | Value |
|---|---|
| Wazuh manager version (`<VER>`) | |
| Previous version for upgrade tests (`<VER_OLD>`) | |
| Server OS | |
| wazuh-manager / indexer / dashboard / filebeat | active / active / active / active |
| Listening ports | 1514 ☐ · 1515 ☐ · 55000 ☐ · 443 ☐ · 9200 ☐ |
| Free disk on `/` · RAM total / free | |
| pfSense rule for endpoints → manager TCP 1514/1515 | present / missing / too broad |

## 2. Hosts

| Host | Role | OS (build) | IP | Agent ID | Agent version | Status on manager | Group(s) |
|---|---|---|---|---|---|---|---|
| WAZUH-SIEM | Manager | | `<IP_MGR>` | 000 | – | – | – |
| WINDOWS-ENDPOINT | Windows endpoint | | `<IP_WIN>` | `<WIN_ID>` | | Active / Disconnected | default, workstations |
| UBUNTU-ENDPOINT | Linux endpoint | | `<IP_UBU>` | `<UBU_ID>` | | Active / Disconnected | default, servers |
| SOCV2-pfSense-FW | Firewall / routing | | | – | – | – | – |

## 3. Connectivity check: WINDOWS-ENDPOINT (`Test-AgentConnectivity.ps1`)

| Check | Result | Detail / fix |
|---|---|---|
| Service installed | | |
| Service running | | |
| Service start type | | |
| Manager address | | |
| DNS resolution | | |
| TCP 1514 reachable | | |
| TCP 1515 reachable | | |
| Local firewall | | |
| Clock offset | | |
| Agent registered | | |
| Agent log | | |

Exit code (number of FAIL): `__`

## 4. Connectivity check: UBUNTU-ENDPOINT (`check_agent_connectivity.sh`)

| Check | Result | Detail / fix |
|---|---|---|
| service | | |
| start at boot | | |
| manager address | | |
| dns | | |
| tcp 1514 | | |
| tcp 1515 | | |
| local firewall | | |
| clock | | |
| registration | | |
| agent log | | |

Exit code (number of FAIL): `__`

## 5. Agent groups after assignment

```
# agent_groups -l -g workstations
# agent_groups -l -g servers
```

## 6. Findings

Write exactly what was observed. If nothing was wrong, write "No issues found" and keep the table empty.

| # | Finding | Root cause | Action taken | Verified by |
|---|---|---|---|---|
| 1 | | | | |

## 7. Risks and recommendations before session 2

| Risk | Impact | Recommendation |
|---|---|---|
| e.g. manager has < 8 GB RAM | indexer may stop under load during PERF tests | raise VM RAM before session 7 |
| | | |

Rollback point: VMware snapshot `S1-assessed` on WAZUH-SIEM, WINDOWS-ENDPOINT, UBUNTU-ENDPOINT.

## 8. Evidence

| File | What it shows |
|---|---|
| [manager-baseline.txt](manager-baseline.txt) | versions, agents, listening ports, services, recent errors |
| [windows-connectivity.txt](windows-connectivity.txt) | Windows agent checker output |
| [ubuntu-connectivity.txt](ubuntu-connectivity.txt) | Linux agent checker output |
