<#
.SYNOPSIS
    Creates harmless test artifacts for detection tests (DET-01, DET-03, DET-09) and logs the action time.

.DESCRIPTION
    -Eicar        Writes the industry-standard EICAR antivirus test file. It is not malware.
                  The string is assembled at runtime so this script itself is not flagged.
    -Persistence  Adds a Run-key value named EDRTestMarker under HKCU (benign command).
    -Cleanup      Removes both artifacts.
    Every action is appended to actions.csv (action_time in ISO 8601) so detection latency
    can be computed later with: python -m edrtest.perf_analysis latency <csv>.

    Run only inside lab VMs.

.EXAMPLE
    .\New-TestArtifacts.ps1 -Eicar -Path C:\EDRTest
    .\New-TestArtifacts.ps1 -Persistence
    .\New-TestArtifacts.ps1 -Cleanup -Path C:\EDRTest
#>
[CmdletBinding()]
param(
    [switch]$Eicar,
    [switch]$Persistence,
    [switch]$Cleanup,
    [string]$Path = 'C:\EDRTest',
    [string]$LogFile = (Join-Path $PSScriptRoot 'results\actions.csv')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$MarkerName = 'EDRTestMarker'

function Write-ActionLog {
    param([string]$Action, [string]$Target)
    $dir = Split-Path $LogFile -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (-not (Test-Path $LogFile)) { 'action_time,host,action,target' | Set-Content -Path $LogFile -Encoding UTF8 }
    $line = '{0},{1},{2},"{3}"' -f (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffzzz'), $env:COMPUTERNAME, $Action, $Target
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    Write-Host "[$Action] $Target"
}

if (-not ($Eicar -or $Persistence -or $Cleanup)) {
    throw 'Choose at least one of -Eicar, -Persistence, -Cleanup.'
}

if ($Eicar) {
    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path -Force | Out-Null }
    $parts = @('X5O!P%@AP[4\PZX54(P^)7CC)7}$', 'EICAR-STANDARD-ANTIVIRUS', '-TEST-FILE!$H+H*')
    $file = Join-Path $Path ('eicar-{0}.com' -f (Get-Date -Format 'yyyyMMddHHmmss'))
    # ASCII, no BOM, no trailing newline: the format the EICAR specification expects
    [System.IO.File]::WriteAllText($file, ($parts -join ''), [System.Text.Encoding]::ASCII)
    Write-ActionLog -Action 'eicar_created' -Target $file
}

if ($Persistence) {
    Set-ItemProperty -Path $RunKey -Name $MarkerName -Value 'cmd.exe /c echo EDRTestMarker'
    Write-ActionLog -Action 'runkey_created' -Target "$RunKey\$MarkerName"
}

if ($Cleanup) {
    if (Test-Path $Path) {
        Get-ChildItem -Path $Path -Filter 'eicar-*.com' -ErrorAction SilentlyContinue | Remove-Item -Force
    }
    if (Get-ItemProperty -Path $RunKey -Name $MarkerName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $RunKey -Name $MarkerName
    }
    Write-ActionLog -Action 'cleanup' -Target $Path
}
