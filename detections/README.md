# Detection coverage

Sixteen custom rules in [edr_rules.xml](wazuh/edr_rules.xml), covering 11 ATT&CK techniques. They come from a gap analysis: run the behaviour, see what the default Wazuh ruleset reports, and write a rule where the answer is "nothing" or "too quiet".

## Attacker behaviour

| Rule | Level | Detects | ATT&CK | Log source | Default ruleset |
|---|---|---|---|---|---|
| 100210 | 12 | PowerShell with an encoded command | T1059.001 | Sysmon 1 | level 4 |
| 100211 | 10 | Discovery tools started by a script in a user-writable folder | T1033, T1087.001, T1016 | Sysmon 1 | no alert |
| 100220 | 10 | Run key written by a scripting tool | T1547.001 | Sysmon 13 | level 6 |
| 100230 | 10 | Scheduled task that starts at logon, at boot or as SYSTEM | T1053.005 | Sysmon 1 | level 3 |
| 100240 | 14 | LSASS memory dump through `comsvcs.dll` | T1003.001 | Sysmon 1 | no alert |
| 100250 | 10 | Linux user added to the `sudo` group | T1098, T1136.001 | auth log | level 5 |
| 100260 | 12 | Defender real-time protection turned off | T1562.001 | Defender log | level 5 |

All seven fired during the simulated intrusion [INC-01](../incidents/INC-01/README.md).

## Attacks on the agent itself

| Rule | Level | Detects | ATT&CK | Log source | Validated on |
|---|---|---|---|---|---|
| 100270 | 12 | `sc`, `net`, `taskkill`, `reg`, `wmic` or `msiexec` used against an agent | T1562.001 | Sysmon 1 | lab workstation |
| 100271 | 12 | The same through PowerShell cmdlets | T1562.001 | PowerShell 4104 | lab workstation |
| 100272 | 12 | Firewall rule that blocks the manager, PowerShell | T1562.004 | PowerShell 4104 | test manager |
| 100273 | 12 | Firewall rule that blocks the manager, `netsh` | T1562.004 | Sysmon 1 | test manager |
| 100274 | 12 | Linux service manager used against an agent | T1562.001 | auditd | test manager |
| 100275 | 7 | Workstation went silent without a normal stop | T1562.001 | Wazuh manager | test manager |
| 100276 | 12 | Local agent configuration edited | T1562.001 | Wazuh FIM | lab workstation |
| 100277 | 12 | Always-on server went silent | T1562.001 | Wazuh manager | test manager |
| 100278 | 14 | Agent stopped or silent within 10 minutes of a tampering action on the same host | T1562.001 | correlation | lab workstation |

"Lab workstation" means a live attack, see [TAMPER-01](../resilience/TAMPER-01-agent-tampering.md). "Test manager" means a disposable Wazuh 4.14.11 server used before deployment.

ATT&CK v19 renumbered T1562.001 to T1685 and T1562.004 to T1686. The rules keep the old IDs because Wazuh 4.14 does not know the new ones.

## Detection speed

Measured on 21 December 2026 with Atomic Red Team tests and hand-run commands on the workstation. The time runs from the Sysmon event to the alert on the manager.

| Rule | Alerts | Fastest | Slowest |
|---|---|---|---|
| 100210 Encoded PowerShell | 3 | 0.83 s | 1.07 s |
| 100211 Discovery | 6 | 0.76 s | 1.17 s |
| 100230 Scheduled task | 6 | 1.25 s | 2.86 s |
| 100240 LSASS dump | 6 | 0.66 s | 1.13 s |
| **All** | **21** | **0.66 s** | **2.86 s** |

Median: 1.04 s. The two clocks belong to different machines, so small differences between rules mean little. Source: [rule-tests.txt](../evidence/DETECTIONS/DETECTIONS-manager-20261221-1224-rule-tests.txt).

![ATT&CK view of the custom rules](../evidence/DETECTIONS/DETECTIONS-manager-20261221-1230-attack-dashboard.png)

## A rule that never fired

The first version of 100220 loaded without errors and stayed silent. The stock rule 92302 matched the same event first, so a rule placed next to it was never evaluated. Making 100220 a child of both 61615 and 92302 fixed it. Since then I run every new rule against real events before I count it as coverage.

## Deploy

```bash
sudo cp detections/wazuh/edr_rules.xml /var/ossec/etc/rules/
sudo /var/ossec/bin/wazuh-analysisd -t && sudo systemctl restart wazuh-manager
```
