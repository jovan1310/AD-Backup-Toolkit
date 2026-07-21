<#
.SYNOPSIS
  Install AD Backup & Restore toolkit to a target folder and create optional scheduled task wrapper.

.DESCRIPTION
  Copies toolkit scripts to the target folder, creates logs and backups folders, creates helper wrappers in a bin path,
  optionally registers a Scheduled Task for nightly system state backup (uses wbadmin wrapper).

USAGE
  Run PowerShell as Administrator:
  .\install.ps1 -InstallPath "C:\Program Files\AD-Backup-Toolkit" -CreateScheduledTask:$true

PARAMETERS
  -InstallPath : root install path (default: C:\Program Files\AD-Backup-Toolkit)
  -CreateScheduledTask : switch to create a Windows Scheduled Task for nightly backup (default: $false)
#>

param(
  [string]$InstallPath = "C:\Program Files\AD-Backup-Toolkit",
  [switch]$CreateScheduledTask = $false,
  [string]$BinPath = "C:\Program Files\AD-Backup-Toolkit\bin",
  [string]$ScriptsSrc = ".\scripts"  # expects current folder has scripts\*.ps1
)

Set-StrictMode -Version Latest

function Write-Log {
  param($Message)
  Write-Host "[install] $Message"
}

try {
  if (-not (Test-Path $ScriptsSrc)) {
    throw "Scripts folder not found at '$ScriptsSrc'. Run this installer from the package root."
  }

  # Create directories
  Write-Log "Creating install directories..."
  New-Item -ItemType Directory -Path $InstallPath -Force | Out-Null
  New-Item -ItemType Directory -Path $BinPath -Force | Out-Null
  New-Item -ItemType Directory -Path (Join-Path $InstallPath "logs") -Force | Out-Null
  New-Item -ItemType Directory -Path (Join-Path $InstallPath "backups") -Force | Out-Null
  New-Item -ItemType Directory -Path (Join-Path $InstallPath "exports") -Force | Out-Null

  # Copy scripts
  Write-Log "Copying scripts to $InstallPath\scripts"
  $destScripts = Join-Path $InstallPath "scripts"
  Copy-Item -Path (Join-Path $ScriptsSrc "*") -Destination $destScripts -Recurse -Force

  # Make scripts executable (unblock)
  Get-ChildItem -Path $destScripts -Filter *.ps1 -Recurse | ForEach-Object {
    Unblock-File -Path $_.FullName
  }

  # Create simple wrappers in BinPath
  Write-Log "Creating wrappers in $BinPath"
  Get-ChildItem -Path $destScripts -Filter *.ps1 -File | ForEach-Object {
    $scriptName = $_.BaseName
    $wrapperPath = Join-Path $BinPath ($scriptName + ".ps1")
    $content = @"
# Wrapper for $scriptName
powershell -NoProfile -ExecutionPolicy Bypass -File "`"$destScripts\$($_.Name)`" " + '$args'
"@
    $content | Out-File -FilePath $wrapperPath -Encoding UTF8 -Force
  }

  Write-Log "Installation complete."

  if ($CreateScheduledTask) {
    Write-Log "Creating Scheduled Task 'AD-SystemState-Backup-Daily' (requires Administrator)"
    $action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$destScripts\backup_ad_systemstate.ps1`" -BackupTarget `"`"E:`"`""
    $trigger = New-ScheduledTaskTrigger -Daily -At 2am
    $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $task = New-ScheduledTask -Action $action -Trigger $trigger -Principal $principal -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable)
    Register-ScheduledTask -TaskName "AD-SystemState-Backup-Daily" -InputObject $task -Force
    Write-Log "Scheduled Task registered: AD-SystemState-Backup-Daily"
  }

  Write-Log "Installer finished successfully. Please review QUICKSTART.md in the install folder."
} catch {
  Write-Error "Installer failed: $($_.Exception.Message)"
  exit 1
}
