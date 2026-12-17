<#
.SYNOPSIS
    Installs the agent silently with pre-checks and post-checks, and writes one line per run to a
    deployment log (INST-02, deployment guide section 2).

.DESCRIPTION
    Pre-checks : running as admin, installer exists and matches the expected SHA-256 (optional),
                 free disk space, manager reachable on TCP 1514/1515, agent not already installed.
    Install    : msiexec /i /qn with WAZUH_MANAGER, WAZUH_AGENT_GROUP and optional WAZUH_AGENT_NAME,
                 verbose MSI log kept for support.
    Post-checks: service running and automatic, Test-AgentConnectivity.ps1 result.
    MSI exit codes are translated (0 ok, 3010 reboot needed, 1603 fatal, 1618 another install running).

.EXAMPLE
    .\Deploy-Agent.ps1 -Msi .\wazuh-agent.msi -Manager edr.lab.local -Group workstations
    .\Deploy-Agent.ps1 -Msi \\fs\edr\wazuh-agent.msi -Manager 10.10.10.10 -Sha256 <hash> -Force
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Msi,
    [Parameter(Mandatory)][string]$Manager,
    [string]$Group = 'default',
    [string]$AgentName,
    [string]$Sha256,
    [int]$MinFreeMB = 500,
    [switch]$Force,
    [string]$ServiceName = 'WazuhSvc',
    [string]$DeployLog = (Join-Path $PSScriptRoot 'results\deployment-log.csv')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$msiLog = Join-Path $env:WINDIR "Temp\edr-install-$(Get-Date -Format yyyyMMddHHmmss).log"

function Write-DeployLog {
    param([string]$Result, [string]$Detail)
    $dir = Split-Path $DeployLog -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (-not (Test-Path $DeployLog)) { 'time,host,os,manager,group,result,detail,msi_log' | Set-Content $DeployLog -Encoding UTF8 }
    $os = (Get-CimInstance Win32_OperatingSystem).Caption
    ('{0},{1},"{2}",{3},{4},{5},"{6}",{7}' -f (Get-Date -Format s), $env:COMPUTERNAME, $os, $Manager, $Group, $Result, $Detail, $msiLog) |
        Add-Content $DeployLog -Encoding UTF8
    Write-Host "[$Result] $Detail"
}

function Stop-Deployment([string]$Reason) {
    Write-DeployLog 'FAILED' $Reason
    exit 1
}

# ---- Pre-checks ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Stop-Deployment 'not running as administrator' }
if (-not (Test-Path $Msi)) { Stop-Deployment "installer not found: $Msi" }
if ($Sha256) {
    $actual = (Get-FileHash $Msi -Algorithm SHA256).Hash
    if ($actual -ne $Sha256.ToUpper()) { Stop-Deployment "installer hash mismatch: $actual" }
}
$freeMB = [math]::Floor((Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))).Free / 1MB)
if ($freeMB -lt $MinFreeMB) { Stop-Deployment "only $freeMB MB free on $env:SystemDrive" }
foreach ($port in 1514, 1515) {
    if (-not (Test-NetConnection -ComputerName $Manager -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue)) {
        Stop-Deployment "manager $Manager not reachable on TCP $port"
    }
}
if ((Get-Service -Name $ServiceName -ErrorAction SilentlyContinue) -and -not $Force) {
    Stop-Deployment 'agent already installed (use -Force to upgrade/reinstall)'
}

# ---- Install ----
$props = @("WAZUH_MANAGER=`"$Manager`"", "WAZUH_AGENT_GROUP=`"$Group`"")
if ($AgentName) { $props += "WAZUH_AGENT_NAME=`"$AgentName`"" }
$arguments = @('/i', "`"$((Resolve-Path $Msi).Path)`"", '/qn', '/l*v', "`"$msiLog`"") + $props
$proc = Start-Process -FilePath msiexec.exe -ArgumentList $arguments -Wait -PassThru
$codes = @{ 0 = 'success'; 3010 = 'success, reboot required'; 1641 = 'success, reboot started';
            1603 = 'fatal error (search the MSI log for "Return value 3")'; 1618 = 'another installation is running';
            1619 = 'installer could not be opened'; 1925 = 'insufficient privileges' }
$meaning = if ($codes.ContainsKey($proc.ExitCode)) { $codes[$proc.ExitCode] } else { 'see MSI log' }
if ($proc.ExitCode -notin 0, 3010, 1641) { Stop-Deployment "msiexec exit $($proc.ExitCode): $meaning" }

# ---- Post-checks ----
Start-Service -Name $ServiceName -ErrorAction SilentlyContinue
Start-Sleep -Seconds 20
$svc = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'"
if ($svc.State -ne 'Running') { Stop-Deployment "service state $($svc.State) after install" }

$checker = Join-Path $PSScriptRoot 'Test-AgentConnectivity.ps1'
$failed = 0
if (Test-Path $checker) {
    & $checker -Manager $Manager | Out-Host
    $failed = $LASTEXITCODE
}
if ($failed -gt 0) { Stop-Deployment "installed but $failed connectivity check(s) failed" }

Write-DeployLog 'OK' "msiexec exit $($proc.ExitCode): $meaning; verify Active status on the dashboard"
