@echo off
rem Wrapper so the Wazuh agent can launch the PowerShell response script; STDIN is passed through.
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0edr-response.ps1"
