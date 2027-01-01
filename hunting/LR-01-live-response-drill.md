# LR-01: Live response drill on a masqueraded process

> Drill on `win-assets-01` on 2026-12-30, in my own lab. Times are UTC+7.
> The "malware" is harmless: a copy of `powershell.exe` named `updater.exe` that opens a local port and sleeps for an hour.

**Question:** starting from a suspicious process, can I confirm it, explain it, remove it and collect evidence without logging on to the machine?

## Finding

`Windows.Network.NetstatEnriched` returned the process while it was still running ([row](../evidence/LR-01/LR-01-win-assets-01-20261230-1503-netstat-updater.json)):

| Field | Value | Reading |
|---|---|---|
| Path | `C:\Users\Public\updater.exe` | any user can write here; real software rarely runs from it |
| Command line | `-NoProfile -Command "…TcpListener…"` | PowerShell arguments, not those of an updater |
| Network | listening on `127.0.0.1:4444` | unexpected port |
| Signature | Microsoft, trusted | a genuine Microsoft file under another name |

Conclusion: masquerading by renaming a system utility (T1036.003). A valid signature alone would have cleared this file.

## Timeline

| Time | Source | Event |
|---|---|---|
| 14:57:35 | Sysmon 11 | `updater.exe` created in `C:\Users\Public` |
| 14:57:36 | Sysmon 1, Security 4688 | Process started |
| 14:57:36–40 | Wazuh | Alerts 92207 and 92151 (level 12), 92213 (level 15) |
| about 15:03 | Velociraptor | Process, port, command line, hash and signature collected |
| 15:57:45 | Sysmon 5 | Process ended by itself after one hour |
| 17:43:23 | Velociraptor | Removal command sent from the remote shell |
| 17:43:30 | Wazuh 553 | File deletion recorded |

Evidence: [Wazuh alerts](../evidence/LR-01/LR-01-manager-20261230-wazuh-alerts.txt), [remote shell](../evidence/LR-01/LR-01-win-assets-01-20261230-1807-remote-shell.png), [package check](../evidence/LR-01/LR-01-win-assets-01-20261230-2204-package-check.txt).

The remote step deleted the file. It did not stop the process, which had already ended.

## Wazuh or Velociraptor?

This was **not** a detection gap: Wazuh raised a level 12 alert within about a second of the file being created. The live response answered what the alerts did not: is it still running, which port does it hold, and what is it really?

Alert 92213 (level 15) was a side effect. The timing and the collected Sysmon log point to `__PSScriptPolicyTest_*.ps1`, a temporary file that PowerShell writes when it starts.

## Evidence package

Security, Sysmon and PowerShell event logs plus Prefetch were collected with `Windows.Search.FileFinder`: 473 files, all matching the SHA-256 values recorded on the endpoint. The package itself is private because it contains logon records.

- `UPDATER.EXE-D0546012.pf` still shows that the program ran, after the file was deleted.
- The PowerShell log on the host starts on 23 December, so the INC-01 activity of 21 December is no longer there. The file is at its 15 MB limit, so it was most likely overwritten. Sysmon and Security logs still cover that day.

## Follow-up

| Finding | Action |
|---|---|
| PowerShell log too small to survive nine days | Raise the log size through central configuration |
| The Wazuh isolation script allowed only ports 1514 and 1515 to the manager, so Velociraptor would lose contact exactly when it is needed | Port 8000 added to the [response script](../automation/active-response/README.md) |
| In this drill the file was removed before the evidence was collected | In a real case, collect first and remove afterwards |
