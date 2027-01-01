# INC-01: Encoded PowerShell, persistence and lateral SSH

> Simulated incident in my own lab. The attack, investigation and response were all run by hand on lab machines.
> **Status:** eradicated and released on 2026-12-25, confirmed by a fleet hunt on 2026-12-30.
> All times are UTC+7.

## 1. Executive summary

A script dropped on a Windows workstation ran through encoded PowerShell. It created two persistence points and a hidden administrator account. The operator then turned off Defender, tried to dump LSASS memory, and moved to a Linux server over SSH, where a second backdoor account was created.

Detection was fast: the first rule fired about 1.2 seconds after execution. Both hosts are clean, the workstation was isolated during clean-up, and the SSH path between the two zones is closed. The LSASS dump attempt did not succeed, so credentials on the workstation are not considered exposed by it.

| Metric | Value | Note |
|---|---|---|
| Time to detect | about 1.2 s | encoded command 14:44:41.8 → alert 100210 at 14:44:43.0, 21 Dec |
| Time to contain | about 4 days 1 hour | alert 100210 → isolation accepted 15:45:35, 25 Dec. **This reflects the lab schedule, not response speed** |
| Isolation → both hosts verified clean | about 3 h 24 min | 15:45:35 → 19:09:05, 25 Dec |

## 2. Scope

| Host | Zone | Impact |
|---|---|---|
| win-assets-01 (agent 002) | USER | script `invoice_update.ps1`, Run key `OneDriveUpdate`, task `MicrosoftEdgeUpdateCheck`, local admin `svc_backup`, Defender real-time protection off |
| ubuntu-endpoint (agent 001) | APP_SERVER | SSH logon with the `devops` account, new sudo user `svc_backup` |
| Wazuh manager | – | not affected |

## 3. Timeline

| Time | Host | Event | Rule (level) | ATT&CK |
|---|---|---|---|---|
| 21 Dec 14:40:52 | Windows | Script dropped in `C:\Users\Public` | 92207 (12) | T1105 |
| 14:44:43 | Windows | Encoded PowerShell runs the script | **100210** (12) | T1059.001 |
| 14:44:45 | Windows | Account and network discovery | **100211** (10) | T1033, T1087.001, T1016 |
| 14:44:46 | Windows | Run key and scheduled task created | **100220**, **100230** (10) | T1547.001, T1053.005 |
| 14:45:13 | Windows | `svc_backup` created and made administrator | 60154 (12) | T1136.001 |
| 14:45:54 | Windows | Defender real-time protection turned off | **100260** (12) | T1562.001 |
| 14:48:38 | Windows | LSASS dump attempt through `comsvcs.dll` | **100240** (14) | T1003.001 |
| 14:53–14:54 | Windows | Pings to the Linux server | none | T1018 |
| about 14:58 | Linux | SSH logon with `devops` from the workstation | 5715 (3) only | T1021.004 |
| 14:59:01 | Linux | `svc_backup` created and added to sudo | **100250** (10) | T1136.001 |
| 25 Dec 15:45:35 | Windows | Host isolated | – | – |
| 18:39–19:09 | Both | Eradicated and verified clean | – | – |
| 19:20:19 | Windows | Isolation released | – | – |

Rules in **bold** are [custom rules](../../detections/README.md). Evidence: [alert timeline](../../evidence/INC-01/INC-01-manager-20261221-1438-alert-timeline.txt).

## 4. Analysis

**Two separate activities.** Walking the [process tree](../../evidence/INC-01/INC-01-manager-20261221-1444-process-tree.txt) down from the encoded command gives eight child processes: the script did the discovery, persistence and account creation. Walking up from the LSASS dump does not reach the script. It ends at an interactive PowerShell console, so that step was hands-on-keyboard.

**Was LSASS dumped? No evidence that it was.** Rule 100240 matches the command line, so it proves an attempt, not a result.

| Check | Result |
|---|---|
| Dump file | no create or delete event for `lsass.dmp`, and no file on disk |
| LSASS protection (PPL) | `protected process with level: 4` at boot on 20 Dec 14:55:42, the only boot between 20 Dec 14:00 and 21 Dec 15:00 (Kernel-General event 12). [Protection events](../../evidence/INC-01/INC-01-win-assets-01-20261225-lsass-protection.txt), [boot check](../../evidence/INC-01/INC-01-win-assets-01-20261225-2201-log-retest-and-boot.txt) |
| Defender | its only detection was an unrelated EICAR test file from 20 Dec |

**Persistence quality.** The Run key pointed straight at a `.ps1` file. Windows opens that file type in an editor by default instead of running it, so this entry would probably not have executed at logon. It was removed anyway.

## 5. Response

| Step | Action | Verified by |
|---|---|---|
| Evidence | Processes, connections, sessions, persistence and hash captured before any change; Linux home folders archived before deletion | triage file, kept private because it lists accounts and sessions |
| Contain | Isolated through the Wazuh API with a least-privilege account that can only send response commands | 1.1.1.1:443 blocked, manager port 1514 open ([screenshot](../../evidence/INC-01/INC-01-win-assets-01-20261225-1603-isolation-test.png)) |
| Eradicate, Windows | Script quarantined by hash at 18:39, Run key, task and `svc_backup` removed, Defender on, quick scan run | [clean check](../../evidence/INC-01/INC-01-win-assets-01-20261225-1909-clean-check.txt) |
| Eradicate, Linux | Sessions killed first, `svc_backup` removed, `devops` removed from sudo | [clean check](../../evidence/INC-01/INC-01-ubuntu-endpoint-20261225-1908-clean-check.txt) |
| Cross-check | The manager's own archive shows the delete commands from both hosts, so the result does not rest on the compromised hosts alone | [manager archive](../../evidence/INC-01/INC-01-manager-20261225-2225-eradication.txt) |
| Close the path | pfSense rule for SSH from USER to the server disabled | 10.10.30.20:22 now blocked from Windows |
| Verify | On 30 Dec a hunt over both hosts found no leftovers, only the quarantined copy used as a control | [HUNT-01](../../hunting/HUNT-01-inc01-iocs.md) |
| Recover | Firewall policy restored from the pre-isolation export | 1.1.1.1:443 reachable again ([screenshot](../../evidence/INC-01/INC-01-win-assets-01-20261225-1920-release-test.png)). It predates the pfSense change, so port 22 still shows open |

IOC: `invoice_update.ps1`, SHA-256 `96D7F4BA7A9C9C45DC6E041299A07867A0F3FB0807BB003FFB91858DE791F9F0`.

## 6. Lessons learned

1. **Isolation failed twice** (25 Dec, 08:35 and 09:06) with API error 3021, a timeout ([command log](../../evidence/INC-01/INC-01-manager-20261225-2158-response-actions.txt)). The manager log shows no answer from the agent, during a period with 264 `Agent key already in use` messages for agent 002. The most likely cause is a stale agent connection; this was not proven. The third attempt worked once the agent was stable.
2. **The response script left no log on the endpoint.** Isolation worked, but `Add-Content` could not write to `active-responses.log` because another process had the file open (PowerShell event 4100). The script now opens the file with sharing and has a fallback log. Retested on the endpoint: a harmless command sent at 21:58:15 was logged at 21:58:18 and [reached the manager](../../evidence/INC-01/INC-01-manager-20261225-2224-response-log-received.txt). The isolation at 15:45 has no such log entry; its proof is the connectivity test.
3. **A script update briefly left the endpoint without a response script.** A clipboard copy came through empty and overwrote it, after the host had been released. The file was redeployed through the Wazuh agent group, with a hash check.
4. **An early channel test released the host before clean-up.** On 23 Dec isolation was tested and released while persistence was still present. The full sequence was then repeated in the right order.
5. **Isolation itself creates alerts.** Around 15:46 many 92307 "new service creation" alerts appeared. Those reviewed were firewall rule changes made by the script.

## 7. Detection gaps and follow-up

| Gap | Action |
|---|---|
| SSH from the USER zone to a server raises only a level 3 event | Rule for successful SSH where the source is in the USER subnet |
| Host discovery by ping has no alert | Low-level rule, useful for correlation only |
| Agent connection problems were noticed only when isolation failed | Alert on repeated `Agent key already in use`; test the response channel regularly with a harmless command |
| Defender could be turned off by a local administrator | Enable Tamper Protection |
| Nine days later the PowerShell log on the workstation no longer reached back to the incident ([LR-01](../../hunting/LR-01-live-response-drill.md)) | Raise the log size; collect evidence early |
| Isolation allowed only ports 1514 and 1515 to the manager, which would cut off Velociraptor | Port 8000 added to the [response script](../../automation/active-response/README.md) |
| An attacker with the same rights could have switched the agent off first | Tested and hardened in [TAMPER-01](../../resilience/TAMPER-01-agent-tampering.md) |
