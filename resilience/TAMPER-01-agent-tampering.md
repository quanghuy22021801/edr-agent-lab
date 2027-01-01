# TAMPER-01: Blinding the agent

> Run on 2026-12-31 in my own lab, on `win-assets-01` with administrator rights. Times are UTC.

**Question:** an attacker who becomes administrator usually goes for the EDR first. Does the server notice, and are the events from that time lost?

## Result

| Attack | Default settings | After hardening |
|---|---|---|
| Stop the service | Level 3 "agent stopped". **0 of 20** attacker events arrived | Level 14 and 12 alerts. **20 of 20** arrived |
| Kill the process | No alert until I started the agent again by hand. **0 of 20** | Windows restarts the service, level 12 alert names the command. **20 of 20** |
| Point the agent at a wrong server | tested after hardening only | Level 12 on the edit, level 14 when the agent went silent 31 s later |
| Disable the service and reboot | tested after hardening only | Level 12 on the command, level 14 when the host went down |

While the agent was down, a script ran 20 numbered commands and created a Run key, the same kind of activity that rule 100220 normally catches. With default settings that alert never came. After hardening it appeared within seconds of the agent coming back.

## What I changed

| Change | Why |
|---|---|
| `only-future-events` set to `no` for every Windows and Linux log ([workstations](../configs/wazuh/workstations.agent.conf), [servers](../configs/wazuh/servers.agent.conf)) | By default a restarted agent skips everything written while it was down |
| `agents_disconnection_time` from 15 minutes to 2 | A killed agent sends no goodbye, so this timer is the only sign |
| Windows service recovery: restart after 5 seconds, three times | The default installation has no recovery action |
| Nine rules, [100270 to 100278](../detections/README.md#attacks-on-the-agent-itself) | The stock alerts for a lost agent are level 3 |

## Alerting without drowning the SOC

A laptop with its lid closed looks exactly like a killed agent. Raising a high alert for every silent host would teach analysts to ignore it, so the rules are tiered:

| Situation | Rule | Level |
|---|---|---|
| A workstation goes silent, nothing suspicious before | 100275 | 7 |
| An always-on server goes silent | 100277 | 12 |
| A tampering command, then the **same host** stops or goes silent within 10 minutes | 100278 | 14 |

## Timeline after hardening

| Time | Event | Rule (level) |
|---|---|---|
| 05:11:39 | Service recovery configured with `sc.exe failure` | 100270 (12) |
| 05:17:18 | Agent stopped with `Stop-Service` | 100278 (14) |
| 05:17:47 | The `Stop-Service` command itself, read after restart | 100271 (12) |
| 05:17:49 | Run key created while the agent was down | 100220 (10) |
| 05:37:58 | Agent back by itself after `taskkill /f` | 503 (3) |
| 05:38:02 | The `taskkill` command | 100270 (12) |
| 05:38:04 | Run key created while the agent was down | 100220 (10) |
| 06:09:47 | Manager address changed in `ossec.conf` | 100276 (12) |
| 06:10:18 | Agent gone from the real manager | 100278 (14) |
| 06:11:25 | Service start-up set to disabled | 100270 (12) |
| 06:15:33 | Host rebooted, agent does not return | 100278 (14) |
| 06:20:11 | Agent restored | 503 (3) |

My own hardening command at 05:11:39 counted as tampering, which is why the stop six minutes later reached level 14 at once. That is the intended behaviour: the rule cannot know who typed the command. In production, a change ticket tells maintenance apart from an attack.

## Takeaways

- **Silence is a signal.** The worst case was the kill: with default settings the console still showed the agent as active.
- **Detection has to replace prevention here.** Wazuh cannot stop a Windows administrator from stopping the agent, while commercial EDR products protect their own process. Fast alerts and complete logs make up for part of that.
- **Logs on the endpoint outlive the agent.** Sysmon and PowerShell kept writing while the agent was down, so the evidence existed all along. The agent only had to be told to go back for it.

## Evidence

| | Before | After |
|---|---|---|
| What the server saw | [timeline](../evidence/TAMPER-01/TAMPER-01-manager-20261231-0323-before-timeline.png) | [timeline](../evidence/TAMPER-01/TAMPER-01-manager-20261231-0503-after-timeline.png) |
| Events that arrived | [0 of 20, twice](../evidence/TAMPER-01/TAMPER-01-manager-20261231-0408-before-count.png) | [20 of 20, twice](../evidence/TAMPER-01/TAMPER-01-manager-20261231-0552-after-count.png) |
| Alerts in Wazuh | | [dashboard](../evidence/TAMPER-01/TAMPER-01-manager-20261231-0552-wazuh-alerts.png) |

Test cases: SP-01, SP-02, SP-03 and SP-05 in [TC-SP](../test-cases/TC-SP-self-protection.csv). Live view used during the test: [watch_tamper.sh](../automation/linux/watch_tamper.sh).
