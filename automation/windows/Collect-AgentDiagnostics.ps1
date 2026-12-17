<#
.SYNOPSIS
    Collects everything a developer needs for a defect report into one zip.

.DESCRIPTION
    Agent version and service state, agent logs and config (keys excluded), Application/System
    event logs (last 24 h), Sysmon and Defender logs, recent crash dumps, firewall rules,
    installed products and OS build. A SHA-256 manifest is written for evidence integrity.
    Run as administrator. Attach the zip to the issue (or keep it under evidence/raw/).

.EXAMPLE
    .\Collect-AgentDiagnostics.ps1 -CaseId DET-12
#>
[CmdletBinding()]
param(
    [string]$CaseId = 'adhoc',
    [string]$AgentDir = 'C:\Program Files (x86)\ossec-agent',
    [string]$ServiceName = 'WazuhSvc',
    [string]$OutDir = (Join-Path $PSScriptRoot 'results'),
    [int]$Hours = 24
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$work = Join-Path $env:TEMP "diag-$CaseId-$env:COMPUTERNAME-$stamp"
New-Item -ItemType Directory -Path $work -Force | Out-Null
$since = (Get-Date).AddHours(-$Hours)

# System and agent identity
Get-ComputerInfo -Property OsName, OsVersion, OsBuildNumber, OsArchitecture, CsProcessors, CsTotalPhysicalMemory |
    Out-File (Join-Path $work 'os.txt')
Get-Service -Name $ServiceName | Format-List * | Out-File (Join-Path $work 'service.txt')
& sc.exe qc $ServiceName | Out-File (Join-Path $work 'service-config.txt')
& sc.exe qfailure $ServiceName | Out-File (Join-Path $work 'service-recovery.txt')
Get-Process -Name 'wazuh-agent' -ErrorAction SilentlyContinue |
    Select-Object Id, ProcessName, StartTime, CPU, PrivateMemorySize64, HandleCount, Path, FileVersion |
    Format-List | Out-File (Join-Path $work 'process.txt')

# Agent files (never copy client.keys)
foreach ($name in @('ossec.log', 'active-response\active-responses.log', 'ossec.conf', 'VERSION')) {
    $src = Join-Path $AgentDir $name
    if (Test-Path $src) { Copy-Item $src -Destination (Join-Path $work ($name -replace '\\', '_')) }
}

# Event logs
$logs = @(
    'Application', 'System',
    'Microsoft-Windows-Sysmon/Operational',
    'Microsoft-Windows-Windows Defender/Operational'
)
foreach ($log in $logs) {
    $safe = $log -replace '[/ ]', '_'
    try {
        Get-WinEvent -FilterHashtable @{ LogName = $log; StartTime = $since } -ErrorAction Stop |
            Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message |
            Export-Csv (Join-Path $work "evt-$safe.csv") -NoTypeInformation -Encoding UTF8
    } catch {
        "No events or log missing: $log" | Out-File (Join-Path $work "evt-$safe.txt")
    }
}

# Crash dumps created in the window (WER and the agent folder)
$dumpDirs = @("$env:LOCALAPPDATA\CrashDumps", "$env:ProgramData\Microsoft\Windows\WER\ReportArchive", $AgentDir)
$dumps = foreach ($d in $dumpDirs) {
    if (Test-Path $d) { Get-ChildItem $d -Recurse -Include *.dmp, *.wer -ErrorAction SilentlyContinue | Where-Object LastWriteTime -gt $since }
}
if ($dumps) {
    $dumpOut = New-Item -ItemType Directory -Path (Join-Path $work 'dumps') -Force
    $dumps | Copy-Item -Destination $dumpOut
}

# Network and coexisting products
Get-NetFirewallRule -Enabled True | Select-Object DisplayName, Direction, Action, Profile |
    Export-Csv (Join-Path $work 'firewall-rules.csv') -NoTypeInformation -Encoding UTF8
Get-MpComputerStatus -ErrorAction SilentlyContinue | Out-File (Join-Path $work 'defender-status.txt')
Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
    Where-Object DisplayName | Select-Object DisplayName, DisplayVersion, Publisher |
    Sort-Object DisplayName | Export-Csv (Join-Path $work 'installed.csv') -NoTypeInformation -Encoding UTF8

# Integrity manifest
Get-ChildItem $work -Recurse -File | ForEach-Object {
    '{0}  {1}' -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.FullName.Substring($work.Length + 1)
} | Set-Content (Join-Path $work 'SHA256SUMS.txt') -Encoding UTF8

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$zip = Join-Path $OutDir "diag-$CaseId-$env:COMPUTERNAME-$stamp.zip"
Compress-Archive -Path (Join-Path $work '*') -DestinationPath $zip -Force
Remove-Item $work -Recurse -Force
Write-Host "Diagnostics saved: $zip"
