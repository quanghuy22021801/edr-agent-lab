# Telemetry map

What each endpoint action produces, which field carries the evidence, and whether the default Wazuh ruleset alerts on it. Collected in session 2 with Sysmon (sysmon-modular), PowerShell script block logging, process-creation auditing and auditd, all deployed through group-level central configuration.

Date: `YYYY-MM-DD` · Wazuh `<VER>` · Sysmon `<version>`

| # | Action on endpoint | Source / Event ID | Key field (as decoded by Wazuh) and observed value | Default alert (rule ID, level) | Note |
|---|---|---|---|---|---|
| 1 | `cmd.exe /c whoami` | | | | |
| 2 | `powershell -enc dwBoAG8AYQBtAGkA` | | | | Sysmon shows base64; 4104 shows `whoami` |
| 3 | `Invoke-WebRequest http://<manager>` | | | | |
| 4 | Create `C:\Users\Public\test.txt` | | | | |
| 5 | Add and remove Run key `EDRTest` | | | | |
| 6 | `net user edrtest /add`, then delete | | | | |
| 7 | EICAR file with Defender on | | | | COMP-07 |
| 8 | Linux: `useradd` / `userdel` | | | | |
| 9 | Linux: create and remove `/etc/cron.d/edrtest` | | | | |

## Takeaways

- Actions visible only after enabling extra telemetry:
- Actions that produce events but no default alert (input for session 3):
- Noise observed and its source:
