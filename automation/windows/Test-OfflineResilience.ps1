<#
.SYNOPSIS
    Cuts the agent's path to the server, generates numbered marker events, restores the path
    and records what to count on the server (OFF-01..OFF-05, SP-09).

.DESCRIPTION
    1. Adds an outbound firewall rule blocking TCP 1514 to the server.
    2. Writes N marker events to the Application log (source EDRTest, event 9001),
       message "EDRTEST-OFF <runId> <seq>/<N>".
    3. Waits, removes the rule, waits for back-fill.
    4. Saves the run metadata; count delivered markers on the server, for example in the
       dashboard search:  data.win.system.eventID:9001 AND "<runId>"
       Expected: N distinct sequence numbers, original timestamps, no duplicates.

    Requires the agent to collect the Application log (default on Windows).
    Use -Events around the client_buffer queue_size for the boundary cases OFF-03..05.

.EXAMPLE
    .\Test-OfflineResilience.ps1 -Manager 10.10.10.10 -Events 100 -OfflineMinutes 10
    .\Test-OfflineResilience.ps1 -Manager 10.10.10.10 -Events 5999
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Manager,
    [int]$Events = 100,
    [int]$OfflineMinutes = 10,
    [int]$BackfillMinutes = 5,
    [string]$AgentLog = 'C:\Program Files (x86)\ossec-agent\ossec.log',
    [string]$OutDir = (Join-Path $PSScriptRoot 'results')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ruleName = 'EDRTest-Block-Manager'
$runId = 'R' + (Get-Date -Format 'yyyyMMddHHmmss')
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

if (-not [System.Diagnostics.EventLog]::SourceExists('EDRTest')) {
    New-EventLog -LogName Application -Source 'EDRTest'
}

$logLinesBefore = if (Test-Path $AgentLog) { (Get-Content $AgentLog).Count } else { 0 }

try {
    New-NetFirewallRule -DisplayName $ruleName -Direction Outbound -Action Block -Protocol TCP `
        -RemoteAddress $Manager -RemotePort 1514 | Out-Null
    $offlineAt = Get-Date
    Write-Host "Offline at $offlineAt (run $runId). Generating $Events events..."

    for ($i = 1; $i -le $Events; $i++) {
        Write-EventLog -LogName Application -Source 'EDRTest' -EventId 9001 -EntryType Information `
            -Message ("EDRTEST-OFF {0} {1}/{2}" -f $runId, $i, $Events)
    }
    $generatedAt = Get-Date

    $remaining = $offlineAt.AddMinutes($OfflineMinutes) - (Get-Date)
    if ($remaining.TotalSeconds -gt 0) { Start-Sleep -Seconds ([int]$remaining.TotalSeconds) }
}
finally {
    Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
}
$onlineAt = Get-Date
Write-Host "Online at $onlineAt. Waiting $BackfillMinutes min for back-fill..."
Start-Sleep -Seconds ($BackfillMinutes * 60)

$newLogLines = if (Test-Path $AgentLog) { Get-Content $AgentLog | Select-Object -Skip $logLinesBefore } else { @() }
$bufferWarnings = @($newLogLines | Where-Object { $_ -match 'buffer' })

$meta = [pscustomobject]@{
    run_id = $runId; host = $env:COMPUTERNAME; events = $Events
    offline_at = $offlineAt.ToString('s'); generated_at = $generatedAt.ToString('s'); online_at = $onlineAt.ToString('s')
    buffer_warnings = $bufferWarnings.Count
    server_query = "data.win.system.eventID:9001 AND `"$runId`""
}
$file = Join-Path $OutDir "offline-$runId.json"
$meta | ConvertTo-Json | Set-Content -Path $file -Encoding UTF8
if ($bufferWarnings) { $bufferWarnings | Set-Content -Path (Join-Path $OutDir "offline-$runId-agentlog.txt") -Encoding UTF8 }
$meta | Format-List
Write-Host "Count distinct sequence numbers on the server for run $runId and record delivered/expected."
