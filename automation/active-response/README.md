# Response actions under test

Commercial EDRs ship kill, quarantine, autorun removal and host isolation. The Wazuh agent ships a
generic active-response framework plus a few built-in scripts (for example firewall blocking),
so this lab adds the missing actions in [edr-response.ps1](edr-response.ps1) and then **tests them as
product features** (DET-11 to DET-18).

| Action | Test cases | What the script does |
|---|---|---|
| `kill-process <pid|name>` | DET-12, DET-18 | Stops matching processes, logs PID, name and path |
| `quarantine-file <path>` | DET-13, DET-18 | Moves the file to a SYSTEM/Administrators-only folder as `<sha256>.quar` with metadata |
| `restore-file <sha256>` | DET-13 | Puts a quarantined file back |
| `remove-run-key <value name>` | DET-14, DET-18 | Removes the value from HKLM and every user hive under HKU |
| `isolate <x> <manager>` | DET-15 | Exports firewall policy, blocks all traffic except TCP 1514, 1515 and 8000 to the manager |
| `unisolate` | DET-16 | Restores the exported policy |

## Deploy on a Windows endpoint

1. Copy `edr-response.ps1` and `edr-response.cmd` to `C:\Program Files (x86)\ossec-agent\active-response\bin\`.
2. On the manager, declare the command and a manual-trigger active response in `ossec.conf`
   (check the exact syntax against the documentation of your Wazuh version):

```xml
<command>
  <name>edr-response</name>
  <executable>edr-response.cmd</executable>
  <timeout_allowed>no</timeout_allowed>
</command>
```

3. Trigger it for a specific agent through the Wazuh API
   (`PUT /active-response?agents_list=<id>` with `"command": "!edr-response.cmd"` and
   `"arguments": ["kill-process", "1234"]`) or bind it to a rule for automatic response.
4. For quick development tests run it directly as administrator:

```powershell
.\edr-response.ps1 -Action kill-process -Target 1234
.\edr-response.ps1 -Action quarantine-file -Target C:\EDRTest\eicar-20261215.com
.\edr-response.ps1 -Action remove-run-key -Target EDRTestMarker
.\edr-response.ps1 -Action isolate -Manager 10.99.0.1
.\edr-response.ps1 -Action unisolate
```

## Things a tester should probe

- Isolation must not cut the agent off from its own server, or the host can never be released (DET-15/16).
- What happens if `unisolate` runs twice, or `isolate` runs on an already isolated host?
- Quarantine of a file that is open or locked, has a Unicode path (COMP-10), or sits on a network share.
- Kill of a protected process (for example `lsass.exe` must be refused by Windows; record the error).
- Two actions triggered at the same moment on the same target.
