# Telemetry map

What each action on an endpoint leaves behind, and whether the default Wazuh ruleset alerts on it. Collected on 2026-12-20 with Sysmon, PowerShell script block logging, process-creation auditing and auditd, all shipped through central agent configuration.

| Action | Source and event | What it shows | Default alert (rule, level) |
|---|---|---|---|
| `cmd.exe /c whoami` | Sysmon 1, Security 4688 | full command line and parent | 92004 (4), 92032 (3), 67027 (3) |
| `powershell -enc dwBoAG8AYQBtAGkA` | Sysmon 1, Security 4688 | the encoded text only | 92027 (4) |
| | PowerShell 4104 | the decoded command, `whoami` | none |
| DNS lookup of a test name | Sysmon 22 | queried name | none |
| Create and delete `C:\Users\Public\test.txt` | Sysmon 11, Wazuh FIM | path | 554 (5), 553 (7) |
| Add Run key `EDRTest` | Sysmon 13 | key, value name and data | 92302 (6) |
| | Sysmon 1 | `reg add` command line | 92041 (10) |
| Create a local user | Security 4720, 4722, 4738 | new account and who created it | 60109 (8), 60110 (8) |
| Delete a local user | Security 4726 | deleted account | 60111 (8) |
| EICAR test file | Defender 1116, 1117 | threat name, path, process | 62123 (12), 62124 (3) |
| Linux `useradd` and `userdel` | auditd key `identity`, auth log | program and files touched | 5901 and 5902 (8), 5903 (3) |
| Linux file in `/etc/cron.d` | auditd key `persistence`, Wazuh FIM | program and path | 554 (5), 553 (7) |

## What I took from it

- **Encoded PowerShell needs two sources.** Sysmon shows that something was encoded. Only event 4104 shows what it was.
- **Good data, quiet alerts.** Encoded PowerShell reached level 4 and a Run key level 6, easy to miss among hundreds of others. These became rules 100210 and 100220, see [detection coverage](../../detections/README.md).
- **Command lines leak secrets.** A password typed after `net user` ends up in Sysmon, in 4688 and in 4104. Log access has to be restricted, and evidence redacted before sharing.

Sources: [event list](TELEMETRY-manager-20261220-1551-events.txt), [group configuration check](TELEMETRY-manager-20261220-group-config-sync.txt).
