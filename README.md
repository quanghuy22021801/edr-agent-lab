# EDR Operations Lab

**Deploy, detect, investigate and respond on Windows and Linux endpoints: the daily work of an EDR / SOC engineer onboarding a customer, built on a segmented SOC lab (pfSense, seven zones) monitored from a cloud-hosted Wazuh manager over WireGuard.**

![CI](https://github.com/quanghuy22021801/edr-agent-lab/actions/workflows/ci.yml/badge.svg)

Wazuh 4.x · Sysmon · Windows audit & PowerShell logging · auditd · Atomic Red Team · Velociraptor · pfSense · PowerShell · Bash · Python · GitHub Actions

> **Status:** execution in progress (session 1 of 10). Every number in this README is filled in only from executed tests with evidence in [`evidence/`](evidence/README.md). Nothing is marked Pass before it has been run.

## The scenario

A managed security provider takes over a customer's endpoints. The engineer has to:

1. **Assess** what is already deployed and what is broken.
2. **Turn on the right telemetry** so the agent can actually see attacker behaviour.
3. **Write and test detections as code**, mapped to MITRE ATT&CK.
4. **Investigate** a full intrusion on a workstation: process tree, timeline, scope.
5. **Respond** with kill, quarantine, persistence removal and host isolation, following playbooks.
6. **Collect evidence and hunt** across endpoints with a live-response tool.
7. **Prove the agent survives** an attacker trying to blind it, and network outages.
8. **Run it as a service**: rollout, upgrades, health monitoring, support tickets, performance impact.

## Architecture

```mermaid
flowchart LR
    subgraph USER["USER zone 10.10.50.0/24"]
        W["win-assets-01<br/>Wazuh agent · Sysmon<br/>PowerShell 4104 · Defender"]
    end
    subgraph APP["APP_SERVER zone 10.10.30.0/24"]
        U["Ubuntu server<br/>Wazuh agent · auditd"]
    end
    FW["pfSense V4<br/>7 zones · port policy"]
    subgraph CLOUD["Oracle Cloud 10.99.0.1"]
        M["Wazuh manager<br/>rules as code"]
        V["Velociraptor<br/>live response · hunts"]
    end
    W -->|"TCP 1514/1515, 8000"| FW
    U -->|"TCP 1514/1515, 8000"| FW
    FW ==>|"WireGuard tunnel"| M
    FW ==>|"WireGuard tunnel"| V
    M -.->|"active response: kill, quarantine, isolate"| W
```

## Results

| Metric | Result |
|---|---|
| ATT&CK techniques detected / attempted | _pending (session 3–4)_ |
| Median detection latency (event → alert) | _pending (session 3)_ |
| Response actions verified (kill, quarantine, autorun removal, isolate, release) | _pending (session 5)_ |
| Time to contain the simulated intrusion | _pending (session 4–5)_ |
| Agent tampering attempts detected / attempted | _pending (session 7)_ |
| Events lost after a 10-minute outage | _pending (session 7)_ |
| Agent CPU / RAM at idle and under load (Windows) | _pending (session 8)_ |
| Support tickets resolved with root cause | _pending (session 8)_ |

## Featured incident

**INC-01: workstation intrusion, from encoded PowerShell to an attempted credential dump and lateral movement** (sessions 4 and 5).
Timeline, analysis, response and lessons learned: [incidents/INC-01](incidents/INC-01/README.md).

## Roadmap

| # | Session | Main output | Status |
|---|---|---|---|
| 0 | Repository, CI, tools | this repository, green CI | Not started |
| 1 | Pre-deployment assessment | [current-state report](evidence/BASELINE/current-state.md) | In progress |
| 2 | Endpoint telemetry | Sysmon, audit and PowerShell logging through central agent config | Not started |
| 3 | Detection as code | custom rules in git, linted in CI, validated with Atomic Red Team | Not started |
| 4 | Intrusion and investigation | [INC-01 report](incidents/INC-01/README.md) | Done |
| 5 | Response playbooks | kill, quarantine, isolate with approval and rollback | In progress: INC-01 contained, cleaned and released; DET-15 and DET-16 partly tested |
| 6 | Live response and hunting | Velociraptor collections and a fleet-wide hunt | Not started |
| 7 | Agent resilience | tamper and offline tests, tamper detections | Not started |
| 8 | Operations and performance | rollout, upgrade, health check, tickets, overhead | Not started |
| 9 | Report and demo | release report, demo, Wazuh vs commercial EDR gap analysis | Not started |

Step-by-step runbooks (Vietnamese): [docs/sessions/](docs/sessions/README.md).

## Repository map

| Path | Content |
|---|---|
| [docs/sessions/](docs/sessions/README.md) | Runbook for every session: concepts, commands, expected evidence, interview questions |
| [environment/](environment/LAB-SETUP.md) | Lab machines, network, snapshots |
| [deployment/](deployment/DEPLOYMENT-GUIDE.md) | Rollout guide, network requirements, access management |
| [support/](support/TROUBLESHOOTING.md) | Troubleshooting playbook, ticket workflow |
| [test-plan/](test-plan/TEST-PLAN.md) · [test-cases/](test-cases/README.md) | Test plan and test cases (CSV, linted in CI) |
| [automation/](automation) | PowerShell, Bash and Python tooling; [response actions](automation/active-response/README.md) |
| [evidence/](evidence/README.md) | Evidence per case, with SHA-256 checksums |
| [docs/JD-COVERAGE.md](docs/JD-COVERAGE.md) | Job requirements mapped to artifacts |

Added as the sessions are executed: `detections/` (rules, coverage matrix), `playbooks/`, `incidents/`, `hunting/`.

## Related projects

- [soc-home-lab](https://github.com/quanghuy22021801/soc-home-lab): the Wazuh + pfSense lab this project builds on, with five investigations.
- [ai-soc-automation](https://github.com/quanghuy22021801/ai-soc-automation): alert collection and human-reviewed triage on the same lab.

## Safety

Isolated VMware lab, synthetic data only. Attack behaviour comes from the EICAR test string, Atomic Red Team tests and scripts written for this lab. No real malware. Defender exclusions used for specific tests are documented and reverted.
