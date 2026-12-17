<#
.SYNOPSIS
    Turns on the Windows telemetry an EDR-style detection needs, and reports what is on.

.DESCRIPTION
    - Installs or updates Sysmon with the given configuration.
    - Enables PowerShell script block logging (Event ID 4104).
    - Enables process-creation auditing with command line (Event ID 4688).
    - Enables account and group management auditing (4720, 4732, ...).
    Uses audit subcategory GUIDs so it works on any display language.
    Run as administrator. Prints one line per setting; -WhatIf shows the changes only.

.EXAMPLE
    .\Enable-EndpointTelemetry.ps1 -SysmonPath D:\edr-tools\Sysmon64.exe -SysmonConfig D:\edr-tools\sysmonconfig.xml
    .\Enable-EndpointTelemetry.ps1 -ReportOnly
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$SysmonPath,
    [string]$SysmonConfig,
    [switch]$ReportOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$auditSubcategories = [ordered]@{
    'Process Creation'          = '{0CCE922B-69AE-11D9-BED3-505054503030}'
    'User Account Management'   = '{0CCE9235-69AE-11D9-BED3-505054503030}'
    'Security Group Management' = '{0CCE9237-69AE-11D9-BED3-505054503030}'
}
$sbKey  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'
$cmdKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit'

function Set-RegValue([string]$Path, [string]$Name, [int]$Value) {
    if ($PSCmdlet.ShouldProcess("$Path\$Name", "set $Value")) {
        if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
        Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord
    }
}

if (-not $ReportOnly) {
    if ($SysmonPath -and $SysmonConfig) {
        $installed = Get-Service -Name Sysmon64 -ErrorAction SilentlyContinue
        if ($PSCmdlet.ShouldProcess('Sysmon', 'install or update config')) {
            if ($installed) { & $SysmonPath -c $SysmonConfig } else { & $SysmonPath -accepteula -i $SysmonConfig }
        }
    }
    Set-RegValue $sbKey 'EnableScriptBlockLogging' 1
    Set-RegValue $cmdKey 'ProcessCreationIncludeCmdLine_Enabled' 1
    foreach ($guid in $auditSubcategories.Values) {
        if ($PSCmdlet.ShouldProcess($guid, 'auditpol success+failure')) {
            auditpol /set /subcategory:"$guid" /success:enable /failure:enable | Out-Null
        }
    }
}

# Report
$sysmon = Get-Service -Name Sysmon64 -ErrorAction SilentlyContinue
$sb  = (Get-ItemProperty -Path $sbKey -ErrorAction SilentlyContinue).EnableScriptBlockLogging
$cmd = (Get-ItemProperty -Path $cmdKey -ErrorAction SilentlyContinue).ProcessCreationIncludeCmdLine_Enabled
$sysmonState = if ($sysmon) { $sysmon.Status.ToString() } else { 'not installed' }
"{0,-34} {1}" -f 'Sysmon64 service', $sysmonState
"{0,-34} {1}" -f 'Script block logging (4104)', $(if ($sb -eq 1) { 'on' } else { 'off' })
"{0,-34} {1}" -f 'Command line in 4688', $(if ($cmd -eq 1) { 'on' } else { 'off' })
foreach ($name in $auditSubcategories.Keys) {
    $line = (auditpol /get /subcategory:"$($auditSubcategories[$name])" /r | ConvertFrom-Csv | Select-Object -First 1)
    $setting = ($line.PSObject.Properties | Where-Object Name -like '*Inclusion*' | Select-Object -First 1).Value
    "{0,-34} {1}" -f "Audit: $name", $setting
}
