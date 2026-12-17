<#
.SYNOPSIS
    First-line troubleshooting tool: checks everything an agent needs to reach its server and
    prints PASS/WARN/FAIL with the likely fix. Used in deployment verification and support tickets.

.DESCRIPTION
    Checks: service state and start type, manager address in config, DNS resolution,
    TCP 1514 and 1515, local outbound block rules, clock offset against the manager's HTTPS
    Date header (if 443 is open), recent errors in ossec.log, agent registration (client.keys present).
    Exit code = number of FAIL results, so it can gate a deployment script.

.EXAMPLE
    .\Test-AgentConnectivity.ps1
    .\Test-AgentConnectivity.ps1 -Manager edr.lab.local -Json > check.json
#>
[CmdletBinding()]
param(
    [string]$Manager,
    [string]$AgentDir = 'C:\Program Files (x86)\ossec-agent',
    [string]$ServiceName = 'WazuhSvc',
    [int]$LogLines = 300,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'
$results = New-Object System.Collections.Generic.List[object]

function Add-Check {
    param([string]$Name, [ValidateSet('PASS', 'WARN', 'FAIL')][string]$Status, [string]$Detail, [string]$Fix = '')
    $results.Add([pscustomobject]@{ check = $Name; status = $Status; detail = $Detail; fix = $Fix })
}

$conf = Join-Path $AgentDir 'ossec.conf'

# 1. Service
$svc = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue
if (-not $svc) {
    Add-Check 'Service installed' 'FAIL' "$ServiceName not found" 'Install the agent (Deploy-Agent.ps1)'
} else {
    $st = if ($svc.State -eq 'Running') { 'PASS' } else { 'FAIL' }
    Add-Check 'Service running' $st $svc.State 'Start-Service WazuhSvc; if it stops again read ossec.log'
    $sm = if ($svc.StartMode -eq 'Auto') { 'PASS' } else { 'WARN' }
    Add-Check 'Service start type' $sm $svc.StartMode 'sc.exe config WazuhSvc start= auto'
}

# 2. Manager address
if (-not $Manager -and (Test-Path $conf)) {
    $m = Select-String -Path $conf -Pattern '<address>([^<]+)</address>' | Select-Object -First 1
    if ($m) { $Manager = $m.Matches[0].Groups[1].Value }
}
if (-not $Manager) {
    Add-Check 'Manager address' 'FAIL' 'not found in ossec.conf' 'Set <client><server><address> or reinstall with WAZUH_MANAGER'
} else {
    Add-Check 'Manager address' 'PASS' $Manager

    # 3. DNS
    $ip = $null
    if ($Manager -match '^\d{1,3}(\.\d{1,3}){3}$') {
        $ip = $Manager
        Add-Check 'DNS resolution' 'PASS' 'IP address used, no DNS needed'
    } else {
        try {
            $ip = (Resolve-DnsName -Name $Manager -Type A -ErrorAction Stop | Where-Object IPAddress | Select-Object -First 1).IPAddress
            Add-Check 'DNS resolution' 'PASS' "$Manager -> $ip"
        } catch {
            Add-Check 'DNS resolution' 'FAIL' $_.Exception.Message 'Check DNS server settings (ipconfig /all) and the A record'
        }
    }

    # 4. Ports
    if ($ip) {
        foreach ($port in 1514, 1515) {
            $ok = Test-NetConnection -ComputerName $ip -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue
            $fix = if ($port -eq 1515) { 'Only needed for enrollment; open it if the agent is not registered yet' } else { 'Check endpoint firewall, network firewall and that the manager listens (ss -ltnp)' }
            $status = if ($ok) { 'PASS' } elseif ($port -eq 1515) { 'WARN' } else { 'FAIL' }
            Add-Check "TCP $port reachable" $status "$ip`:$port open=$ok" $fix
        }
    }
}

# 5. Local outbound block rules on agent ports
$blocking = @(Get-NetFirewallRule -Direction Outbound -Action Block -Enabled True -ErrorAction SilentlyContinue |
    Where-Object { (Get-NetFirewallPortFilter -AssociatedNetFirewallRule $_).RemotePort -match '^(1514|1515|Any)$' })
if ($blocking.Count -gt 0) {
    Add-Check 'Local firewall' 'FAIL' ("blocking rules: " + ($blocking.DisplayName -join '; ')) 'Remove or scope the rule; record who created it (possible tampering)'
} else {
    Add-Check 'Local firewall' 'PASS' 'no outbound block rule on 1514/1515'
}

# 6. Clock offset (uses the HTTP Date header of the dashboard if reachable)
if ($Manager) {
    try {
        $resp = Invoke-WebRequest -Uri "https://$Manager" -Method Head -UseBasicParsing -TimeoutSec 5 -SkipCertificateCheck -ErrorAction Stop
        $serverTime = [datetime]::Parse($resp.Headers['Date']).ToUniversalTime()
        $offset = [math]::Abs(((Get-Date).ToUniversalTime() - $serverTime).TotalSeconds)
        $status = if ($offset -le 60) { 'PASS' } else { 'WARN' }
        Add-Check 'Clock offset' $status ("{0:N0} s" -f $offset) 'w32tm /resync; check the NTP source'
    } catch {
        Add-Check 'Clock offset' 'WARN' 'could not read server time (443 closed or PowerShell 5.1)' 'Compare manually: w32tm /stripchart /computer:<ntp-server> /samples:3'
    }
}

# 7. Registration
$keys = Join-Path $AgentDir 'client.keys'
if ((Test-Path $keys) -and (Get-Item $keys).Length -gt 0) {
    Add-Check 'Agent registered' 'PASS' 'client.keys present (content not read)'
} else {
    Add-Check 'Agent registered' 'FAIL' 'client.keys missing or empty' 'Enrollment failed: check TCP 1515, duplicate agent name, enrollment password'
}

# 8. Recent errors in the agent log
$log = Join-Path $AgentDir 'ossec.log'
if (Test-Path $log) {
    $errors = @(Get-Content $log -Tail $LogLines | Where-Object { $_ -match 'ERROR|CRITICAL' })
    if ($errors.Count -gt 0) {
        Add-Check 'Agent log' 'WARN' ("{0} error lines, last: {1}" -f $errors.Count, $errors[-1]) 'Match the message in support/TROUBLESHOOTING.md'
    } else {
        Add-Check 'Agent log' 'PASS' "no ERROR in last $LogLines lines"
    }
}

if ($Json) {
    $results | ConvertTo-Json
} else {
    $results | Format-Table check, status, detail -AutoSize -Wrap
    $results | Where-Object status -ne 'PASS' | ForEach-Object { Write-Host ("[{0}] {1}: {2}" -f $_.status, $_.check, $_.fix) }
}
exit @($results | Where-Object status -eq 'FAIL').Count
