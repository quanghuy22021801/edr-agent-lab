# Lab setup

The lab runs on the **SOC V4 enterprise network** from [soc-home-lab](https://github.com/quanghuy22021801/soc-home-lab): VMware Workstation, one pfSense firewall routing seven zones. Every flow between zones goes through pfSense, so each port this project needs is an explicit firewall rule.

![SOC V4 network](../docs/lab-network-v4.png)

## Machines used in this project

| Role in runbooks | Machine | Zone | IP | Wazuh agent |
|---|---|---|---|---|
| WAZUH-SIEM | Wazuh manager + indexer (+ Velociraptor server from session 6) | SOC (10) | 10.10.10.10 | manager |
| WINDOWS-ENDPOINT | `win-assets-01`, Windows workstation, Sysmon | USER (50) | 10.10.50.30 | 005 |
| UBUNTU-ENDPOINT | Ubuntu application server, Docker lab, Suricata, auditd | APP_SERVER (30) | 10.10.30.20 | 001 |
| ATTACKER (optional) | Kali Linux | SEC_TEST (20) | 10.10.20.40 | – |
| Admin host | physical admin machine, AI-SOC pipeline | ADMIN (210) | 192.168.210.1 | – |
| Firewall | pfSense V4, alias `SOC_BLOCKLIST` | all | gateways `.1` / `.254` | – |

JumpServer PAM (PAM_MGMT, 10.10.40.10) is not needed. Power on only pfSense, the Wazuh manager and the machines a session uses.

Host RAM guide: pfSense 1 GB + Wazuh 6–8 GB + Windows 4 GB + Ubuntu 2 GB ≈ 13–15 GB.

## Firewall rules this project relies on

| Source zone | Destination | Port | Purpose | Session |
|---|---|---|---|---|
| USER, APP_SERVER | 10.10.10.10 | TCP 1514 | agent events, active-response commands | all |
| USER, APP_SERVER | 10.10.10.10 | TCP 1515 | enrollment (only while registering) | 1, 8 |
| ADMIN | 10.10.10.10 | TCP 443, 55000 | dashboard, Wazuh API (`edr-respond.sh`) | all |
| USER, APP_SERVER | 10.10.10.10 | TCP 8000 | Velociraptor clients | 6 |
| ADMIN | 10.10.10.10 | TCP 8889 | Velociraptor GUI | 6 |
| USER → APP_SERVER | 10.10.30.20 | TCP 22 | lateral-movement step of INC-01; **record whether segmentation blocks it** | 4 |

Endpoints have no Internet access during detection tests; tools are downloaded beforehand.

## Snapshots

| Snapshot | Taken | Used to |
|---|---|---|
| `baseline-soc` | before this project | return to the SOC V4 lab |
| `S1-assessed` | end of session 1 | start telemetry changes |
| `S2-telemetry` | end of session 2 | rerun detection tests from a known state |
| `S4-compromised` | after the INC-01 attack (endpoints only) | response and live-response exercises |
| `S5-response-ready` | end of session 5 | clean endpoint with response scripts |
| `S7-before-tamper` | start of session 7 | recover from tamper tests |
| `S8-before-lifecycle` | start of session 8 | uninstall, upgrade and rollback tests |

Rules: revert endpoints to the stated snapshot before a test that changes them; never revert the Wazuh manager after session 3 without redeploying the rules from git; keep VM clocks in sync.
