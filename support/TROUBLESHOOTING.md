# Troubleshooting playbook

Symptom → checks → fix, ordered from the most common cause. Start every ticket with the checker:
`Test-AgentConnectivity.ps1` (Windows) or `check_agent_connectivity.sh` (Linux), and attach its output.
Each scenario was reproduced on purpose in the lab (test case in brackets) so the fix is proven.

## 1. Agent never appears on the server

| # | Check | Command | Fix |
|---|---|---|---|
| 1 | Service running? | `Get-Service WazuhSvc` / `systemctl status wazuh-agent` | Start it; if it stops again go to step 6 |
| 2 | Correct manager address? | `<address>` in `ossec.conf` | Fix and restart, or reinstall with `WAZUH_MANAGER` [OPS-02] |
| 3 | Name resolves? | `Resolve-DnsName` / `getent hosts` | Fix DNS record or client DNS server [OPS-03] |
| 4 | TCP 1515 open (enrollment)? | `Test-NetConnection <mgr> -Port 1515` | Firewall request for 1515 [OPS-01] |
| 5 | Enrollment refused? | `ossec.log`: messages about duplicate name or invalid password | Remove the old agent entry on the server, or use a unique name / correct enrollment password [OPS-05] |
| 6 | Errors at start-up? | last 50 lines of `ossec.log`, Windows System log 7031/7034 | Corrupt config: validate XML, restore from backup [OPS-06] |

## 2. Agent shows Disconnected (it worked before)

| # | Check | Fix |
|---|---|---|
| 1 | Service stopped or disabled? Who did it? (System 7036/7040, Security 4688 for `sc.exe`/`net stop`) | Start and set automatic; if unexplained, open a security incident (possible tampering) [SP-01, SP-02] |
| 2 | TCP 1514 blocked by a new firewall rule (local or network)? | Remove rule; find the change that added it [OPS-01] |
| 3 | Manager IP changed but endpoints use the old IP? | Use an FQDN; update config centrally [OPS-02] |
| 4 | Endpoint clock far off? | Resync NTP [OPS-04] |
| 5 | Server overloaded or down? | Several agents disconnected at the same time points to the server, not the endpoint |

## 3. Agent connected but data is missing

| # | Check | Fix |
|---|---|---|
| 1 | Is the source collected? (`localfile` / event channel in config) | Add it to the group's `agent.conf` |
| 2 | Is the source producing events? (Event Viewer, Sysmon running, audit policy enabled) | Enable auditing / start Sysmon |
| 3 | Buffer warnings in `ossec.log`? | Event flood: tune noisy sources or raise buffer settings [OFF-05] |
| 4 | Events arrive late or "in the past"? | Clock offset, time zone [COMP-11, OPS-04] |
| 5 | Rules decoding the event? | Test with the manager's log test tool; this becomes a detection engineering ticket |

## 4. Installation fails

| Symptom | Cause | Fix |
|---|---|---|
| msiexec exit **1603** | Generic fatal error | Open the `/l*v` log, search `Return value 3`, read the lines above it |
| exit **1618** | Another installation running (often Windows Update) | Wait and retry; schedule outside update windows |
| exit **1925** / access denied | Not elevated | Run as administrator / SYSTEM |
| exit **3010** | Success, reboot pending | Plan the reboot; agent usually runs already |
| Linux dependency errors | Missing packages or wrong architecture | Install with the package manager (`apt install ./x.deb`), not `dpkg -i`, so dependencies resolve |
| Disk full | Less free space than required | Free space; installer rolls back cleanly [INST-04, OPS-07] |

## 5. High CPU or memory on the endpoint

1. Which agent process? Process Explorer (Threads tab) or `top -p $(pgrep -d, -f wazuh-)`.
2. What is it doing? Process Monitor filtered on the process: a file-integrity scan of a huge folder, or a chatty log file.
3. Another antivirus scanning the agent's files? Check its CPU at the same time [COMP-08].
4. Fix: narrow file-integrity scope, schedule scans off-hours, add mutual exclusions. Capture a WPR trace if the developer needs it [PERF-11].

## 6. Response action did not work

| Check | Fix |
|---|---|
| Action reached the endpoint? `active-responses.log` | If absent: command not defined on the manager, or agent disconnected |
| Script error in the log line? | Missing target, insufficient rights, locked file [DET-18] |
| Host isolated and cannot be released? | Run `unisolate` locally as administrator; the exported policy is in `C:\ProgramData\EDRTest` [DET-16] |

## Escalation

Escalate to L2 with: checker output, diagnostics archive (`Collect-AgentDiagnostics.ps1` / `collect_agent_diagnostics.sh`), what you already tried, and the ticket history. See [TICKET-WORKFLOW.md](TICKET-WORKFLOW.md).
