# Deployment guide: rolling out the agent

A runbook for installing and configuring the agent on Windows and Linux endpoints, written the way it would be handed to a customer's IT team. Each step was executed in the lab; the test case in brackets holds the evidence.

## 0. Before you start

| Item | Check |
|---|---|
| Network | [NETWORK-REQUIREMENTS.md](NETWORK-REQUIREMENTS.md) checklist complete |
| Server | Manager reachable, version known; agent version must not be newer than the manager |
| Installer | MSI / DEB / RPM of the approved version, SHA-256 verified |
| Accounts | Local admin (Windows) or sudo (Linux) on endpoints; console account with deploy rights |
| Inventory | List of hostnames, OS versions, groups (for example `servers`, `workstations`) |
| Change | Change request approved, rollback plan agreed, maintenance window booked |

Verify the installer before distributing it:

```powershell
Get-FileHash .\wazuh-agent.msi -Algorithm SHA256
```

## 1. Pilot first

Deploy to 2–5 representative endpoints (one per OS version and role), watch them for 24 hours (connection, CPU, user complaints), then roll out in waves. Never start with servers that run critical services.

## 2. Windows

### Interactive (single machine) [INST-01]

Run the MSI, enter the manager address, finish, then verify (section 4).

### Silent, scripted [INST-02]

```powershell
.\Deploy-Agent.ps1 -Msi \\fileserver\edr\wazuh-agent.msi -Manager edr.lab.local -Group workstations
```

[Deploy-Agent.ps1](../automation/windows/Deploy-Agent.ps1) runs pre-checks (admin rights, connectivity, disk, existing install), installs with `msiexec /qn /l*v`, interprets the exit code, starts the service and verifies connectivity. The underlying command:

```powershell
msiexec.exe /i wazuh-agent.msi /qn /l*v C:\Windows\Temp\edr-install.log WAZUH_MANAGER="edr.lab.local" WAZUH_AGENT_GROUP="workstations"
```

### Mass rollout with Group Policy (done in the lab on `dc01`)

1. Create the share `\\dc01\EDR$`: the MSI, `Deploy-Agent.ps1`, `Test-AgentConnectivity.ps1`. Share and NTFS permissions: *Domain Computers* read, *Domain Admins* full. Endpoints run startup scripts as SYSTEM, i.e. as the computer account, so the computer accounts need read access, not users.
2. Create an OU `Workstations-EDR-Pilot` and move the pilot computers into it.
3. Create a GPO linked to that OU: *Computer Configuration → Policies → Windows Settings → Scripts → Startup → PowerShell Scripts* → `\\dc01\EDR$\Deploy-Agent.ps1` with parameters `-Msi \\dc01\EDR$\wazuh-agent.msi -Manager edr.lab.local -Group workstations -DeployLog \\dc01\EDRLogs$\deployment-log.csv` (a second share writable by *Domain Computers* collects every machine's result in one file).
4. `gpupdate /force` on one pilot machine and reboot, or wait for the next restart. Confirm with `gpresult /r` that the GPO applied.
5. Check the central deployment log and the dashboard; then link the GPO to the next OU (next wave).

Alternative: *Software Installation* policy assigning the MSI directly. It cannot pass the manager address as a property on its own (it needs an MST transform), which is why the startup-script method is used here.

### Other rollout options

- **Software distribution tools** (SCCM/Intune or equivalent): package the same silent command and its detection rule (service `WazuhSvc` exists).
- Stagger waves so enrollment requests do not arrive all at once.

## 3. Linux [INST-11, INST-12]

```bash
# Debian / Ubuntu
sudo WAZUH_MANAGER="edr.lab.local" WAZUH_AGENT_GROUP="servers" apt-get install ./wazuh-agent_<version>_amd64.deb
# RHEL / Rocky
sudo WAZUH_MANAGER="edr.lab.local" WAZUH_AGENT_GROUP="servers" dnf install ./wazuh-agent-<version>.x86_64.rpm

sudo systemctl daemon-reload
sudo systemctl enable --now wazuh-agent
```

## 4. Verify every deployment

| Check | Windows | Linux |
|---|---|---|
| Service running and automatic | `Get-Service WazuhSvc` | `systemctl is-active wazuh-agent; systemctl is-enabled wazuh-agent` |
| Connected | `Test-AgentConnectivity.ps1` | `check_agent_connectivity.sh` |
| Visible on server as **Active** | Dashboard → Agents | same |
| Data arriving | Generate a test event (log on/off) and find it on the dashboard | `logger EDR-DEPLOY-TEST` and search |
| Correct group and policy | Dashboard → agent → group | same |

Record each endpoint in the deployment log: hostname, OS, agent version, time, result, ticket number.

## 5. Configuration

- Central configuration per **group** (`agent.conf` on the manager) is preferred over editing each endpoint's `ossec.conf`.
- Typical settings: monitored folders for file integrity, event channels (Security, Sysmon, Defender), log files on Linux, active response scripts.
- After a central change, confirm the agent received it (configuration hash on the dashboard, or the agent log line about the new shared configuration).

## 6. Upgrade and rollback [INST-05, INST-06]

1. Upgrade the manager first, then agents.
2. Pilot the new agent version on the pilot group.
3. Upgrade in waves with the same silent command (MSI upgrades in place and keeps keys and config).
4. Rollback: reinstall the previous version from the approved installer; confirm the agent keeps its ID.

## 7. Uninstall [INST-09]

```powershell
# Read the product code from the Uninstall registry keys.
# Avoid Win32_Product: querying it makes Windows re-validate every MSI on the machine.
$app = Get-ItemProperty 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                       'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' |
       Where-Object DisplayName -like 'Wazuh Agent*'
msiexec.exe /x $app.PSChildName /qn /l*v C:\Windows\Temp\edr-uninstall.log
```

```bash
sudo apt-get purge wazuh-agent      # or: sudo dnf remove wazuh-agent
```

Then remove the agent entry on the server so the name can be reused.

## 8. Handover

Deliver to the customer: deployment log, list of endpoints not deployed and why, open tickets, the [troubleshooting playbook](../support/TROUBLESHOOTING.md) and the [user guide](../user-guide/AGENT-USER-GUIDE.md).
