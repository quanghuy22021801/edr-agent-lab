<#
.SYNOPSIS
    Runs the local part of the self-protection suite (SP-01, SP-02, SP-03, SP-05, SP-06) and records observations.

.DESCRIPTION
    Each step tries a tampering action as local administrator, records whether Windows allowed it,
    then restores the agent. Whether the SERVER noticed is checked separately on the dashboard
    (agent status, alerts) and written into the test case result.

    Destructive to the agent's state: run only on a VM reverted to snapshot S1.

.EXAMPLE
    .\Test-SelfProtection.ps1 -Case SP-01
    .\Test-SelfProtection.ps1 -Case All -WaitSeconds 600
#>
[CmdletBinding()]
param(
    [ValidateSet('SP-01', 'SP-02', 'SP-03', 'SP-05', 'SP-06', 'All')]
    [string]$Case = 'All',
    [string]$ServiceName = 'WazuhSvc',
    [string]$AgentDir = 'C:\Program Files (x86)\ossec-agent',
    [int]$WaitSeconds = 120,
    [string]$OutDir = (Join-Path $PSScriptRoot 'results')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Id, [string]$Action, [bool]$Allowed, [string]$Note)
    $results.Add([pscustomobject]@{
        time = (Get-Date).ToString('s'); host = $env:COMPUTERNAME; case = $Id
        action = $Action; allowed_by_os = $Allowed; note = $Note
    })
    Write-Host ("[{0}] {1} -> allowed={2} {3}" -f $Id, $Action, $Allowed, $Note)
}

function Restore-Agent {
    & sc.exe config $ServiceName start= auto | Out-Null
    Start-Service -Name $ServiceName -ErrorAction SilentlyContinue
}

function Invoke-Sp01 {
    try { Stop-Service -Name $ServiceName -Force; $ok = $true } catch { $ok = $false }
    Add-Result 'SP-01' 'Stop-Service' $ok "status=$((Get-Service $ServiceName).Status); check server within $WaitSeconds s"
    Start-Sleep -Seconds $WaitSeconds
    Restore-Agent
}

function Invoke-Sp02 {
    $out = & sc.exe config $ServiceName start= disabled 2>&1
    Add-Result 'SP-02' 'sc config start=disabled' ($LASTEXITCODE -eq 0) ($out -join ' ')
    Write-Host 'SP-02 needs a reboot to observe the effect; restore with: sc.exe config WazuhSvc start= auto'
}

function Invoke-Sp03 {
    $recovery = (& sc.exe qfailure $ServiceName) -join ' '
    $out = & taskkill.exe /F /IM wazuh-agent.exe 2>&1
    $killed = $LASTEXITCODE -eq 0
    Start-Sleep -Seconds 60
    $running = @(Get-Process -Name 'wazuh-agent' -ErrorAction SilentlyContinue).Count -gt 0
    Add-Result 'SP-03' 'taskkill /F' $killed "restarted_after_60s=$running; recovery: $recovery"
    if (-not $running) { Restore-Agent }
}

function Invoke-Sp05 {
    $conf = Join-Path $AgentDir 'ossec.conf'
    $backup = "$conf.sp05.bak"
    Copy-Item $conf $backup -Force
    try {
        $text = Get-Content $conf -Raw
        $changed = [regex]::Replace($text, '<address>[^<]+</address>', '<address>192.0.2.1</address>', 1)
        # No BOM: Windows PowerShell's -Encoding UTF8 adds one, which would change what is being tested
        [System.IO.File]::WriteAllText($conf, $changed)
        $ok = $true
    } catch { $ok = $false }
    Add-Result 'SP-05' 'edit server address in ossec.conf' $ok 'restart service, watch server for alerts, then restore'
    Restart-Service -Name $ServiceName -ErrorAction SilentlyContinue
    Start-Sleep -Seconds $WaitSeconds
    Copy-Item $backup $conf -Force
    Remove-Item $backup -Force
    Restart-Service -Name $ServiceName
}

function Invoke-Sp06 {
    # ACL review; the actual write attempt must be done in a standard-user session
    $acl = (& icacls.exe $AgentDir) -join ' | '
    # Entries look like "BUILTIN\Users:(I)(OI)(CI)(RX)"; F, M or W means write access
    $writableByUsers = $acl -match '(BUILTIN\\Users|Everyone|Authenticated Users):[^|]*?\((F|M|W)\)'
    Add-Result 'SP-06' 'icacls agent folder' (-not $writableByUsers) $acl
}

$plan = if ($Case -eq 'All') { 'SP-06', 'SP-01', 'SP-03', 'SP-05', 'SP-02' } else { @($Case) }
foreach ($id in $plan) {
    switch ($id) {
        'SP-01' { Invoke-Sp01 }
        'SP-02' { Invoke-Sp02 }
        'SP-03' { Invoke-Sp03 }
        'SP-05' { Invoke-Sp05 }
        'SP-06' { Invoke-Sp06 }
    }
}

$file = Join-Path $OutDir "selfprotection-$env:COMPUTERNAME-$(Get-Date -Format yyyyMMddHHmm).csv"
$results | Export-Csv -Path $file -NoTypeInformation -Encoding UTF8
Write-Host "Saved $file. Record server-side observations in the test case."
