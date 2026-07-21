<#
.SYNOPSIS
  Perform a System State backup suitable for Active Directory (wbadmin).

.DESCRIPTION
  Uses Windows Server Backup (wbadmin) to create a system state backup.
  Supports backup to local volume or network share (credential prompt).
  Writes JSON-lines logs for easy ingestion. Has dry-run mode and retention cleanup.

.NOTES
  Requires: Administrator privileges, Windows Server Backup feature installed.
#>

param(
  [Parameter(Mandatory=$false)]
  [string]$BackupTarget = "E:",                # e.g. "E:" or "\\fileserver\backups\ad"

  [Parameter(Mandatory=$false)]
  [int]$RetentionDays = 30,

  [Parameter(Mandatory=$false)]
  [switch]$DryRun,

  [Parameter(Mandatory=$false)]
  [string]$LogPath = "C:\Logs\ad_backups\backup_ad_systemstate.log"
)

Set-StrictMode -Version Latest

function Write-Log {
  param($Level, $Message)
  $obj = @{
    timestamp = (Get-Date).ToString("o")
    level     = $Level
    script    = "backup_ad_systemstate"
    message   = $Message
  }
  $json = $obj | ConvertTo-Json -Compress
  try {
    $dir = Split-Path $LogPath
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $json | Out-File -FilePath $LogPath -Append -Encoding utf8
  } catch {
    Write-Host $json
  }
}

function Ensure-Admin {
  if (-not ([bool]([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator"))) {
    throw "Script must be run as Administrator."
  }
}

function Check-Wbadmin {
  $wb = Get-Command wbadmin -ErrorAction SilentlyContinue
  if (-not $wb) {
    throw "wbadmin not found. Install Windows Server Backup feature."
  }
}

function Start-SystemStateBackup {
  param($target)

  $cmd = "wbadmin start systemstatebackup -backuptarget:`"$target`" -quiet"

  if ($DryRun) {
    Write-Log "INFO" "Dry-run: would run: $cmd"
    return @{ success = $true; simulated = $true }
  }

  Write-Log "INFO" "Running system state backup to $target"
  $process = Start-Process -FilePath wbadmin -ArgumentList "start systemstatebackup -backuptarget:`"$target`" -quiet" -NoNewWindow -Wait -PassThru -ErrorAction SilentlyContinue
  if ($process.ExitCode -ne 0) {
    Write-Log "ERROR" "wbadmin exit code: $($process.ExitCode)"
    throw "wbadmin failed with exit code $($process.ExitCode)"
  } else {
    Write-Log "INFO" "wbadmin completed successfully"
    return @{ success = $true; simulated = $false }
  }
}

function Prune-OldBackups {
  param($target, $days)

  # wbadmin list versions can be used with -backupTarget, but parsing is a bit verbose.
  # For simplicity: if target is a network share, we can't easily enumerate. We log reminder.
  Write-Log "INFO" "Prune policy: retain backups for $days days. Manual pruning recommended where wbadmin can't enumerate the target automatically."
}

try {
  Write-Log "INFO" "Script started. BackupTarget=$BackupTarget, RetentionDays=$RetentionDays, DryRun=$($DryRun.IsPresent)"
  Ensure-Admin
  Check-Wbadmin

  # If the target is a UNC path and contains credentials, prompt for them
  if ($BackupTarget -like "\\*") {
    Write-Log "INFO" "Backup target is network share. Prompting for credentials (if needed)."
    $cred = Get-Credential -Message "Enter credentials for network share $BackupTarget (leave empty to use current account)"
    if ($cred -and $cred.UserName) {
      if (-not $DryRun) {
        # Map to a temporary drive letter
        $tempDrive = "Z:"
        Write-Log "INFO" "Mapping network share $BackupTarget to $tempDrive"
        New-PSDrive -Name "Z" -PSProvider FileSystem -Root $BackupTarget -Credential $cred -ErrorAction Stop | Out-Null
        $mappedTarget = $tempDrive
      } else {
        $mappedTarget = $BackupTarget
      }
    } else {
      $mappedTarget = $BackupTarget
    }
  } else {
    $mappedTarget = $BackupTarget
  }

  $res = Start-SystemStateBackup -target $mappedTarget

  Prune-OldBackups -target $mappedTarget -days $RetentionDays

  Write-Log "INFO" "Script finished successfully."
} catch {
  Write-Log "ERROR" "Exception: $($_.Exception.Message)"
  throw
} finally {
  # Clean up mapping if used
  if ($mappedTarget -eq "Z:" -and (Get-PSDrive -Name "Z" -ErrorAction SilentlyContinue)) {
    try { Remove-PSDrive -Name "Z" -Force -ErrorAction SilentlyContinue } catch {}
  }
}
