<#
.SYNOPSIS
    Response actions under test for DET-12..DET-18: kill process, quarantine/restore file,
    remove autorun entry, isolate/unisolate host.

.DESCRIPTION
    Two ways to run it:
    1. As a Wazuh active-response command. Wazuh 4.x writes a JSON message to STDIN;
       the action and target are taken from parameters.extra_args, e.g. ["kill-process","1234"].
       Deploy edr-response.ps1 and edr-response.cmd to the agent's active-response\bin folder.
    2. Directly, for development and manual tests:
         .\edr-response.ps1 -Action kill-process -Target 1234

    Every action appends one JSON line to active-responses.log (action, target, result, detail),
    which is what DET-17 checks on the endpoint and the server.

    Notes worth knowing (and worth testing):
    - Active response runs as SYSTEM, so HKCU is SYSTEM's hive. Removing a user's autorun
      therefore searches HKU\<user SID> as well as HKLM.
    - Outbound allow rules override the default outbound block, so isolation disables them and
      restores the exported policy on release.
    - Isolation keeps two channels to the manager: Wazuh (1514/1515) and Velociraptor (8000), so the
      host can still be investigated while it is cut off.
    - The Wazuh agent keeps active-responses.log open. Add-Content fails on it with "being used by
      another process", so lines are appended through a stream that allows sharing.
#>
[CmdletBinding()]
param(
    [ValidateSet('kill-process', 'quarantine-file', 'restore-file', 'remove-run-key', 'isolate', 'unisolate')]
    [string]$Action,
    [string]$Target,
    [string]$Manager,
    [string]$StateDir = 'C:\ProgramData\EDRTest',
    [string]$LogFile = 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$QuarantineDir = Join-Path $StateDir 'Quarantine'
$PolicyBackup = Join-Path $StateDir 'firewall-before-isolation.wfw'
$DisabledRules = Join-Path $StateDir 'outbound-rules-disabled.txt'
$FallbackLog = Join-Path $StateDir 'edr-response-fallback.log'

function Add-SharedLine {
    param([string]$Path, [string]$Line)
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $bytes = (New-Object System.Text.UTF8Encoding $false).GetBytes($Line + "`r`n")
    $share = [System.IO.FileShare]'ReadWrite, Delete'
    foreach ($attempt in 1..5) {
        try {
            $stream = New-Object System.IO.FileStream $Path, 'Append', 'Write', $share
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
            return
        } catch {
            if ($attempt -eq 5) { throw }
            Start-Sleep -Milliseconds 200
        }
    }
}

function Write-ResponseLog {
    param([string]$Result, [string]$Detail)
    $entry = [ordered]@{
        time = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffzzz'); host = $env:COMPUTERNAME
        program = 'edr-response'; action = $Action; target = $Target; result = $Result; detail = $Detail
    }
    $line = $entry | ConvertTo-Json -Compress
    try {
        Add-SharedLine -Path $LogFile -Line $line
    } catch {
        # A logging problem must not stop or fail the response action itself
        Add-SharedLine -Path $FallbackLog -Line $line
    }
    Write-Output "$Result $Action $Target $Detail"
}

function Read-WazuhInput {
    # Wazuh sends one JSON line on STDIN when it launches the script
    if (-not [Console]::IsInputRedirected) { return }
    $raw = [Console]::In.ReadLine()
    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    $msg = $raw | ConvertFrom-Json
    $extra = @($msg.parameters.extra_args)
    if ($extra.Count -ge 1) { $script:Action = $extra[0] }
    if ($extra.Count -ge 2) { $script:Target = $extra[1] }
    if ($extra.Count -ge 3) { $script:Manager = $extra[2] }
}

function Invoke-KillProcess {
    $procs = if ($Target -match '^\d+$') { @(Get-Process -Id ([int]$Target) -ErrorAction SilentlyContinue) }
             else { @(Get-Process -Name ($Target -replace '\.exe$', '') -ErrorAction SilentlyContinue) }
    if ($procs.Count -eq 0) { Write-ResponseLog 'error' 'no matching process'; return }
    foreach ($p in $procs) {
        $path = try { $p.Path } catch { '' }
        Stop-Process -Id $p.Id -Force
        Write-ResponseLog 'ok' ("killed pid={0} name={1} path={2}" -f $p.Id, $p.ProcessName, $path)
    }
}

function Protect-QuarantineFolder {
    if (-not (Test-Path $QuarantineDir)) { New-Item -ItemType Directory -Path $QuarantineDir -Force | Out-Null }
    & icacls.exe $QuarantineDir /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null
}

function Invoke-QuarantineFile {
    if (-not (Test-Path -LiteralPath $Target -PathType Leaf)) { Write-ResponseLog 'error' 'file not found'; return }
    Protect-QuarantineFolder
    $hash = (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash.ToLower()
    $dest = Join-Path $QuarantineDir "$hash.quar"
    Move-Item -LiteralPath $Target -Destination $dest -Force
    [ordered]@{ original_path = $Target; sha256 = $hash; quarantined_at = (Get-Date).ToString('s') } |
        ConvertTo-Json | Set-Content -Path "$dest.json" -Encoding UTF8
    Write-ResponseLog 'ok' "sha256=$hash stored=$dest"
}

function Invoke-RestoreFile {
    # Target is the SHA-256 of a quarantined file
    $meta = Join-Path $QuarantineDir "$($Target.ToLower()).quar.json"
    if (-not (Test-Path $meta)) { Write-ResponseLog 'error' 'hash not in quarantine'; return }
    $info = Get-Content $meta -Raw | ConvertFrom-Json
    Move-Item -LiteralPath (Join-Path $QuarantineDir "$($Target.ToLower()).quar") -Destination $info.original_path -Force
    Remove-Item $meta -Force
    Write-ResponseLog 'ok' "restored to $($info.original_path)"
}

function Invoke-RemoveRunKey {
    $hives = @('HKLM:\Software\Microsoft\Windows\CurrentVersion\Run')
    if (-not (Test-Path 'HKU:\')) { New-PSDrive -Name HKU -PSProvider Registry -Root HKEY_USERS | Out-Null }
    $hives += Get-ChildItem 'HKU:\' | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' } |
        ForEach-Object { "HKU:\$($_.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Run" }
    $removed = 0
    foreach ($key in $hives) {
        $value = Get-ItemProperty -Path $key -Name $Target -ErrorAction SilentlyContinue
        if ($value) {
            Write-ResponseLog 'ok' ("removing {0}\{1} = {2}" -f $key, $Target, $value.$Target)
            Remove-ItemProperty -Path $key -Name $Target
            $removed++
        }
    }
    if ($removed -eq 0) { Write-ResponseLog 'error' 'run value not found in HKLM or any user hive' }
}

function Invoke-Isolate {
    if (-not $Manager) { Write-ResponseLog 'error' 'manager address required'; return }
    if (Test-Path $PolicyBackup) { Write-ResponseLog 'error' 'already isolated'; return }
    if (-not (Test-Path $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }
    & netsh.exe advfirewall export $PolicyBackup | Out-Null
    $rules = Get-NetFirewallRule -Direction Outbound -Action Allow -Enabled True
    $rules.Name | Set-Content -Path $DisabledRules -Encoding UTF8
    $rules | Disable-NetFirewallRule
    New-NetFirewallRule -DisplayName 'EDR-Isolation-Allow-Manager' -Direction Outbound -Action Allow `
        -Protocol TCP -RemoteAddress $Manager -RemotePort 1514, 1515, 8000 | Out-Null
    Set-NetFirewallProfile -All -Enabled True -DefaultInboundAction Block -DefaultOutboundAction Block -AllowInboundRules False
    Write-ResponseLog 'ok' "isolated; only TCP 1514/1515/8000 to $Manager allowed; $($rules.Count) outbound rules disabled"
}

function Invoke-Unisolate {
    if (-not (Test-Path $PolicyBackup)) { Write-ResponseLog 'error' 'no saved policy; host not isolated by this tool'; return }
    & netsh.exe advfirewall import $PolicyBackup | Out-Null
    Remove-Item $PolicyBackup, $DisabledRules -Force -ErrorAction SilentlyContinue
    Write-ResponseLog 'ok' 'firewall policy restored from pre-isolation export'
}

Read-WazuhInput
if (-not $Action) { throw 'No action given (parameter or Wazuh extra_args).' }

try {
    switch ($Action) {
        'kill-process'    { Invoke-KillProcess }
        'quarantine-file' { Invoke-QuarantineFile }
        'restore-file'    { Invoke-RestoreFile }
        'remove-run-key'  { Invoke-RemoveRunKey }
        'isolate'         { Invoke-Isolate }
        'unisolate'       { Invoke-Unisolate }
    }
} catch {
    Write-ResponseLog 'error' $_.Exception.Message
    exit 1
}
