# Lab setup

The endpoints run on the **SOC V4 enterprise network** from [soc-home-lab](https://github.com/quanghuy22021801/soc-home-lab): VMware Workstation, one pfSense firewall routing seven zones. The **Wazuh manager runs in Oracle Cloud** and is reached through a **WireGuard site-to-site tunnel** terminated on pfSense, the same shape as a managed security provider monitoring a customer site from its own cloud. Every flow crosses pfSense, so each port this project needs is an explicit rule.

```mermaid
flowchart TB
    FW["pfSense<br/>7 zones, every flow is an explicit rule"]
    U50["USER 10.10.50.0/24<br/>win-assets-01"] --- FW
    A30["APP_SERVER 10.10.30.0/24<br/>ubuntu-endpoint"] --- FW
    T20["SEC_TEST 10.10.20.0/24<br/>Kali"] --- FW
    P40["PAM_MGMT 10.10.40.0/24<br/>JumpServer"] --- FW
    AD["ADMIN 192.168.210.0/24<br/>admin host"] --- FW
    FW ==>|"WireGuard"| OC["Oracle Cloud 10.99.0.1<br/>Wazuh manager, Velociraptor server"]
```

## Machines used in this project

| Role | Machine | Zone | IP | Wazuh agent |
|---|---|---|---|---|
| WAZUH-SIEM | Wazuh manager + indexer + dashboard + Velociraptor server | Oracle Cloud (ARM, aarch64), via WireGuard | 10.99.0.1 | manager |
| WINDOWS-ENDPOINT | `win-assets-01`, Windows workstation, Sysmon | USER (50) | 10.10.50.30 | 002 |
| UBUNTU-ENDPOINT | Ubuntu application server, Docker lab, Suricata, auditd | APP_SERVER (30) | 10.10.30.20 | 001 |
| ATTACKER (optional) | Kali Linux | SEC_TEST (20) | 10.10.20.40 | – |
| Admin host | physical admin machine, AI-SOC pipeline | ADMIN (210) | 192.168.210.1 | – |
| Firewall | pfSense V4, alias `SOC_BLOCKLIST` | all | gateways `.1` / `.254` | – |

JumpServer PAM (PAM_MGMT, 10.10.40.10) is not needed. Power on only pfSense, the Wazuh manager and the machines a session uses.

Local RAM: pfSense 1 GB + Windows 4 GB + Ubuntu 2 GB ≈ 7 GB; the manager uses Oracle resources.

**Cloud side:** WireGuard terminates on the Oracle VM itself (`wg0`), so the Oracle VCN security list only needs UDP 51820. Each agent port below must be open in two places: the pfSense rule on the zone, and the VM's iptables on `wg0`, inserted before the final REJECT (Oracle Ubuntu images ship with that REJECT rule).

## Firewall rules this project relies on

| Source zone | Destination | Port | Purpose |
|---|---|---|---|
| USER, APP_SERVER | 10.99.0.1 | TCP 1514 | agent events, active-response commands |
| USER, APP_SERVER | 10.99.0.1 | TCP 1515 | enrollment (only while registering) |
| ADMIN | 10.99.0.1 | TCP 443, 55000 | dashboard, Wazuh API (`edr-respond.sh`) |
| USER, APP_SERVER | 10.99.0.1 | TCP 8000 | Velociraptor clients |
| ADMIN | 10.99.0.1 | TCP 22 | SSH tunnel to the Velociraptor GUI, which listens on `127.0.0.1:8889` only |
| USER → APP_SERVER | 10.10.30.20 | TCP 22 | lateral-movement step of INC-01, disabled after the incident |

## Snapshots

| Snapshot | Taken | Used to |
|---|---|---|
| `baseline-soc` | before this project | return to the original lab |
| `S1-assessed` | after the baseline assessment | undo telemetry changes |
| `S2-telemetry` | after telemetry was enabled | rerun detection tests from a known state |
| `S4-compromised` | after the INC-01 attack | practise response and live response |
| `S5-response-ready` | after the INC-01 clean-up | clean endpoint with response scripts |
| `S7-before-tamper` | before TAMPER-01 | recover from tamper tests |

Endpoints use VMware snapshots. The manager runs in the cloud and is not reverted: its rules and configuration live in git and are redeployed from there. VM clocks must be compared before any timing test.
