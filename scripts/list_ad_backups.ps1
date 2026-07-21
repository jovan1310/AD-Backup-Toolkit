<#
.SYNOPSIS
  List available system state / wbadmin backups on the given backup target.
#>

param(
  [Parameter(Mandatory=$false)]
  [string]$BackupTarget = "E:",

  [Parameter(Mandatory=$false)]
  [string]$LogPath = "C:\Logs\ad_backups\list_ad_backups.log"
)

function Write-Log { param($lvl,$msg) ($([pscustomobject]@{ timestamp=(Get-Date).ToString("o"); level=$lvl; script="list_ad_backups"; message=$msg }) | ConvertTo-Json -Compress) | Out-File -FilePath $LogPath -Append -Encoding utf8 -ErrorAction SilentlyContinue }

try {
  Write-Log "INFO" "Listing backups on $BackupTarget"
  $output = & wbadmin get versions -backupTarget:$BackupTarget 2>&1
  Write-Log "INFO" "wbadmin output captured"
  # Return output to console for user
  $output
} catch {
  Write-Log "ERROR" $_.Exception.Message
  throw
}
