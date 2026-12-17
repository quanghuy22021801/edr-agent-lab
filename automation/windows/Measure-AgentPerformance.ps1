<#
.SYNOPSIS
    Samples agent CPU, private memory and I/O plus whole-machine CPU into a CSV (PERF-01..05, PERF-08).

.DESCRIPTION
    Output schema matches edrtest.perf_analysis:
        timestamp, cpu_percent, private_mb, io_bytes_per_sec, system_cpu_percent
    Agent CPU is computed from TotalProcessorTime deltas and normalised by the logical
    processor count, so 100 = every core busy. If no agent process exists (baseline run on
    snapshot S0) the agent columns are 0.

    -BootTime reads the last boot durations from the Diagnostics-Performance log
    (event 100, BootTime in ms) instead of sampling.

.EXAMPLE
    .\Measure-AgentPerformance.ps1 -Minutes 30 -Label agent-idle-run1
    .\Measure-AgentPerformance.ps1 -Minutes 30 -Label baseline-run1
    .\Measure-AgentPerformance.ps1 -Minutes 4320 -IntervalSeconds 60 -Label soak
    .\Measure-AgentPerformance.ps1 -BootTime
#>
[CmdletBinding()]
param(
    [string[]]$ProcessName = @('wazuh-agent'),
    [int]$Minutes = 30,
    [int]$IntervalSeconds = 5,
    [string]$Label = 'run',
    [string]$OutDir = (Join-Path $PSScriptRoot 'results'),
    [switch]$BootTime
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

if ($BootTime) {
    # Requires admin. Event 100 = boot performance; BootTime is in milliseconds.
    $events = Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = 100 } -MaxEvents 20
    $rows = foreach ($e in $events) {
        $xml = [xml]$e.ToXml()
        $boot = ($xml.Event.EventData.Data | Where-Object { $_.Name -eq 'BootTime' }).'#text'
        [pscustomobject]@{ time = $e.TimeCreated.ToString('s'); boot_time_ms = [int]$boot }
    }
    $file = Join-Path $OutDir "boottime-$env:COMPUTERNAME-$(Get-Date -Format yyyyMMddHHmm).csv"
    $rows | Export-Csv -Path $file -NoTypeInformation -Encoding UTF8
    $rows | Format-Table
    Write-Host "Saved $file"
    return
}

$cores = [Environment]::ProcessorCount
$file = Join-Path $OutDir "perf-$Label-$env:COMPUTERNAME-$(Get-Date -Format yyyyMMddHHmm).csv"
'timestamp,cpu_percent,private_mb,io_bytes_per_sec,system_cpu_percent' | Set-Content -Path $file -Encoding UTF8

function Get-AgentSnapshot {
    $procs = @(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue)
    $cpu = [TimeSpan]::Zero
    $priv = 0L
    foreach ($p in $procs) {
        try { $cpu += $p.TotalProcessorTime; $priv += $p.PrivateMemorySize64 } catch { }
    }
    [pscustomobject]@{ Count = $procs.Count; Cpu = $cpu; PrivateBytes = $priv; Time = Get-Date }
}

function Get-AgentIoRate {
    $total = 0.0
    foreach ($name in $ProcessName) {
        try {
            $sample = Get-Counter -Counter "\Process($name)\IO Data Bytes/sec" -ErrorAction Stop
            $total += ($sample.CounterSamples | Measure-Object -Property CookedValue -Sum).Sum
        } catch { }
    }
    $total
}

$end = (Get-Date).AddMinutes($Minutes)
$previous = Get-AgentSnapshot
Write-Host "Sampling every $IntervalSeconds s until $end -> $file"

while ((Get-Date) -lt $end) {
    # Get-Counter blocks for one sample interval, which also paces the loop
    $system = (Get-Counter -Counter '\Processor(_Total)\% Processor Time' -SampleInterval $IntervalSeconds -MaxSamples 1).CounterSamples[0].CookedValue
    $current = Get-AgentSnapshot
    $elapsed = ($current.Time - $previous.Time).TotalSeconds
    $agentCpu = 0.0
    if ($current.Count -gt 0 -and $elapsed -gt 0) {
        $agentCpu = [Math]::Max(0, ($current.Cpu - $previous.Cpu).TotalSeconds) / ($elapsed * $cores) * 100
    }
    $line = '{0},{1:F3},{2:F1},{3:F0},{4:F3}' -f $current.Time.ToString('s'), $agentCpu, ($current.PrivateBytes / 1MB), (Get-AgentIoRate), $system
    Add-Content -Path $file -Value $line -Encoding UTF8
    $previous = $current
}

Write-Host "Done. Analyse with: python -m edrtest.perf_analysis summary `"$file`""
