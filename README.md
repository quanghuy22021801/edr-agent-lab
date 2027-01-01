# EDR Operations Lab

**Detect, investigate, contain and hunt on Windows and Linux endpoints, using Wazuh and Velociraptor on a segmented network.**

![CI](https://github.com/quanghuy22021801/edr-agent-lab/actions/workflows/ci.yml/badge.svg)

Wazuh 4.14 · Sysmon · PowerShell 4104 · auditd · Velociraptor · Atomic Red Team · MITRE ATT&CK · pfSense · WireGuard · Python · PowerShell · Bash · GitHub Actions

I run the endpoint side of a small SOC: two monitored hosts in separate network zones, a cloud-hosted manager, my own detection rules, and a simulated intrusion taken from first alert to verified clean-up.

## Results

| | Result | Proof |
|---|---|---|
| **Detection** | 16 custom rules covering 11 ATT&CK techniques. Median time from event to alert: **1.0 s** (21 alerts, slowest 2.9 s) | [Coverage](detections/README.md) |
| **Investigation** | Intrusion followed across two hosts, from encoded PowerShell to lateral SSH, with a timeline and process tree | [INC-01](incidents/INC-01/README.md) |
| **Response** | Workstation isolated, persistence and rogue accounts removed, both hosts verified clean, isolation released | [INC-01, response](incidents/INC-01/README.md#5-response) |
| **Hunting** | Fleet hunt for the incident's indicators: 2 of 2 hosts answered, no leftovers, positive control found | [HUNT-01](hunting/HUNT-01-inc01-iocs.md) |
| **Live response** | Disguised process identified remotely; 473 collected files match the hashes taken on the endpoint | [LR-01](hunting/LR-01-live-response-drill.md) |
| **Resilience** | Four ways to blind the agent, all detected. Attacker events recovered after a stop or kill: **0 of 20 → 20 of 20** | [TAMPER-01](resilience/TAMPER-01-agent-tampering.md) |

![Tampering alerts in Wazuh](evidence/TAMPER-01/TAMPER-01-manager-20261231-0552-wazuh-alerts.png)

_Custom rules firing while I attack the agent on the workstation, 31 December 2026._

## Architecture

```mermaid
flowchart LR
    subgraph USER["USER zone 10.10.50.0/24"]
        W["win-assets-01<br/>Wazuh agent, Sysmon<br/>PowerShell 4104, Defender"]
    end
    subgraph APP["APP_SERVER zone 10.10.30.0/24"]
        U["ubuntu-endpoint<br/>Wazuh agent, auditd"]
    end
    FW["pfSense<br/>7 zones, port policy"]
    subgraph CLOUD["Oracle Cloud 10.99.0.1"]
        M["Wazuh manager<br/>detection, logs, isolation"]
        V["Velociraptor<br/>live response, hunts"]
    end
    W -->|"TCP 1514, 8000"| FW
    U -->|"TCP 1514, 8000"| FW
    FW ==>|"WireGuard tunnel"| M
    FW ==>|"WireGuard tunnel"| V
    M -.->|"active response"| W
```

Each tool has one job. Wazuh watches around the clock, stores the logs and isolates hosts. Velociraptor takes a close look at a host, hunts across all of them and packages evidence. Isolation always needs a person's approval.

## Case files

### INC-01: from encoded PowerShell to lateral movement

A script on the workstation ran encoded PowerShell, set two persistence points and created a hidden administrator. The operator then disabled Defender, tried to dump LSASS and moved to the Linux server over SSH.

- The first custom rule fired about 1.2 seconds after execution.
- The process tree showed two separate activities: the script, and a person typing in a console.
- The LSASS alert proved an attempt, not a success. I checked LSASS protection, disk and file events before concluding that no dump was made.

[Read the full report](incidents/INC-01/README.md)

### TAMPER-01: what happens when the attacker goes for the EDR

With administrator rights on the workstation I stopped the agent, killed it, pointed it at a wrong server, and disabled it before a reboot. With default settings, a stop or a kill hid everything I did in the meantime. After four changes, every attempt raised a level 12 to 14 alert, and the events written while the agent was down arrived.

[Read the full report](resilience/TAMPER-01-agent-tampering.md)

### HUNT-01: is anything left?

Five days after the clean-up, one Velociraptor artifact searched both operating systems for the incident's files, hash, accounts and persistence. The quarantined sample served as a positive control, so an empty result would have meant a broken hunt.

[Read the full report](hunting/HUNT-01-inc01-iocs.md)

## Repository map

| Path | Content |
|---|---|
| [detections/](detections/README.md) | Custom Wazuh rules and ATT&CK coverage |
| [incidents/](incidents/INC-01/README.md) | Incident report |
| [hunting/](hunting/README.md) | Hunt and live response reports, Velociraptor artifact |
| [resilience/](resilience/TAMPER-01-agent-tampering.md) | Agent tampering tests, before and after hardening |
| [configs/](configs) | Central agent configuration for Windows and Linux, auditd rules |
| [automation/](automation) | PowerShell, Bash and Python tools, including [response actions](automation/active-response/README.md) |
| [environment/](environment/LAB-SETUP.md) · [deployment/](deployment/DEPLOYMENT-GUIDE.md) | Lab network, rollout guide, ports and access roles |
| [support/](support/TROUBLESHOOTING.md) | Troubleshooting playbook and ticket workflow |
| [test-plan/](test-plan/TEST-PLAN.md) · [test-cases/](test-cases/README.md) | Test plan, test cases and their results, checked in CI |
| [evidence/](evidence/README.md) | Raw evidence behind each result, with SHA-256 checksums |

## Related projects

- [soc-home-lab](https://github.com/quanghuy22021801/soc-home-lab): the Wazuh and pfSense lab this project builds on, with five investigations.
- [ai-soc-automation](https://github.com/quanghuy22021801/ai-soc-automation): alert collection and human-reviewed triage.

## Safety

Everything runs on my own isolated virtual machines with synthetic data. Attack behaviour comes from the EICAR test string, Atomic Red Team and scripts written for this lab. No real malware. Secrets, account names and raw logon records are kept out of the repository.
