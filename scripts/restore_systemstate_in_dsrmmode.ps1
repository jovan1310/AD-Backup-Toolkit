<#
.SYNOPSIS
  Run System State recovery using wbadmin. This should be executed in DSRM by an administrator.

.NOTES
  This script attempts to detect DSRM environment but relies on operator confirmation.
#>

param(
  [Parameter(Mandatory=$true)]
  [string]$VersionIdentifier,   # as reported by wbadmin get versions
  [Parameter(Mandatory=$true)]
  [string]$BackupTarget,
  [Parameter(Mandatory=$false)]
  [switch]$DryRun,
  [Parameter(Mandatory=$false)]
  [string]$LogPath = "C:\Logs\ad_backups\restore_systemstate.log"
)

function Write-Log { param($lvl,$msg) ($([pscustomobject]@{ timestamp=(Get-Date).ToString("o"); level=$lvl; script="restore_systemstate_in_dsrmmode"; message=$msg }) | ConvertTo-Json -Compress) | Out-File -FilePath $LogPath -Append -Encoding utf8 -ErrorAction SilentlyContinue }

Set-StrictMode -Version Latest

try {
  Write-Log "INFO" "Starting restore script. Version=$VersionIdentifier, BackupTarget=$BackupTarget, DryRun=$($DryRun.IsPresent)"

  # Basic DSRM detection - AD DS service shouldn't be running in DSRM
  $svc = Get-Service -Name NTDS -ErrorAction SilentlyContinue
  if ($svc -and $svc.Status -eq 'Running') {
    Write-Log "WARN" "NTDS service is running. Are you sure you are in DSRM? Aborting."
    throw "NTDS service appears to be running. This script should be run in Directory Services Restore Mode (DSRM)."
  } else {
    Write-Log "INFO" "NTDS service not running (expected in DSRM)."
  }

  $cmd = "wbadmin start systemstaterecovery -version:$VersionIdentifier -backuptarget:`"$BackupTarget`" -quiet"

  if ($DryRun) {
    Write-Log "INFO" "Dry-run: would run: $cmd"
    Write-Host "Dry-run: $cmd"
    exit 0
  }

  Write-Log "INFO" "Executing: $cmd"
  $p = Start-Process -FilePath wbadmin -ArgumentList "start systemstaterecovery","-version:$VersionIdentifier","-backuptarget:$BackupTarget","-quiet" -NoNewWindow -Wait -PassThru
  if ($p.ExitCode -ne 0) {
    Write-Log "ERROR" "wbadmin restore returned exit code $($p.ExitCode)"
    throw "wbadmin restore failed with exit code $($p.ExitCode)"
  }

  Write-Log "INFO" "wbadmin systemstaterecovery completed successfully."
  Write-Host "Restore completed. Follow prepared authoritative-restore steps if you need to make the restore authoritative."
} catch {
  Write-Log "ERROR" $_.Exception.Message
  throw
}
