# Lab setup

The lab reuses the VMware environment of [soc-home-lab](https://github.com/quanghuy22021801/soc-home-lab). Only the machines needed for a session are powered on.

## Machines

| Machine | Role | Used in sessions | Notes |
|---|---|---|---|
| SOCV2-pfSense-FW | Firewall, routing between zones | all | Port policy for 1514/1515 (Wazuh), 8000 (Velociraptor clients), 8889 (Velociraptor GUI, admin only) |
| WAZUH-SIEM | Wazuh manager, indexer, dashboard; Velociraptor server from session 6 | all | Ubuntu; at least 8 GB RAM recommended for the indexer |
| WINDOWS-ENDPOINT | Main Windows endpoint | 1–9 | Wazuh agent, Sysmon, PowerShell logging, Defender, Atomic Red Team |
| UBUNTU-ENDPOINT | Main Linux endpoint; lateral-movement target in INC-01 | 1–9 | Wazuh agent, auditd |
| Windows 7, Windows Server 2016, Ubuntu Server 18.04 | Compatibility checks | 8 (optional) | Only if time and RAM allow |
| Kali, other VMs | Not used | – | Keep powered off |

Host RAM guide: pfSense 1 GB + WAZUH-SIEM 8 GB + WINDOWS-ENDPOINT 4 GB + UBUNTU-ENDPOINT 2 GB ≈ 15 GB. On a 16 GB host, give WAZUH-SIEM 6 GB and power off UBUNTU-ENDPOINT in sessions that do not use it.

## Network

| Flow | Port | Purpose |
|---|---|---|
| Endpoints → WAZUH-SIEM | TCP 1514 | Agent events and active-response commands |
| Endpoints → WAZUH-SIEM | TCP 1515 | Enrollment (only while registering) |
| Endpoints → WAZUH-SIEM | TCP 8000 | Velociraptor client channel (session 6) |
| Admin host → WAZUH-SIEM | TCP 443, 55000, 8889 | Dashboard, Wazuh API, Velociraptor GUI |
| WINDOWS-ENDPOINT → UBUNTU-ENDPOINT | TCP 22 | Lateral movement step of INC-01 |

Endpoints have no Internet access during detection tests. Tools (Sysmon, Atomic Red Team atomics, Velociraptor) are downloaded beforehand.

## Snapshots

| Snapshot | Taken | Used to |
|---|---|---|
| `baseline-soc` | before this project | return to the original SOC lab |
| `S1-assessed` | end of session 1 | start telemetry changes |
| `S2-telemetry` | end of session 2 | rerun detection tests from a known state |
| `S5-response-ready` | end of session 5 | reset the endpoint after intrusion and response tests |
| `S7-before-tamper` | start of session 7 | recover from tamper tests |
| `S8-before-lifecycle` | start of session 8 | uninstall, upgrade and rollback tests |

Rules: revert to the stated snapshot before a test that changes the endpoint; record the snapshot name in the result; keep VM clocks in sync so timestamps line up across machines.
