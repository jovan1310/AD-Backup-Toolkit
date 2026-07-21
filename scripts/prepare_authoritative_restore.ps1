<#
.SYNOPSIS
  Prepare an ntdsutil script for authoritative restore of a single object or the whole DB.

.NOTES
  This script DOES NOT perform the restore. It prepares the ntdsutil input file and instructions.
#>

param(
  [Parameter(Mandatory=$true)]
  [ValidateSet("object","all")]
  [string]$Mode,

  [Parameter(Mandatory=$false)]
  [string]$DistinguishedName,    # required if Mode=object

  [Parameter(Mandatory=$false)]
  [string]$OutputDir = "C:\Backups\AD-Restore"
)

Set-StrictMode -Version Latest

function Write-Log { param($lvl,$msg) ($([pscustomobject]@{ timestamp=(Get-Date).ToString("o"); level=$lvl; script="prepare_authoritative_restore"; message=$msg }) | ConvertTo-Json -Compress) | Out-File -FilePath (Join-Path $OutputDir "prepare_authoritative_restore.log") -Append -Encoding utf8 -ErrorAction SilentlyContinue }

try {
  if (-not (Test-Path $OutputDir)) { New-Item -Path $OutputDir -ItemType Directory -Force | Out-Null }
  $ts = (Get-Date).ToString("yyyyMMddTHHmmss")
  $ntdsFile = Join-Path $OutputDir "ntdsutil_commands_$ts.txt"

  if ($Mode -eq "object" -and [string]::IsNullOrWhiteSpace($DistinguishedName)) {
    throw "DistinguishedName parameter is required when Mode=object"
  }

  $sb = New-Object System.Text.StringBuilder
  $sb.AppendLine("activate instance ntds") | Out-Null
  $sb.AppendLine("ifm") | Out-Null
  $sb.AppendLine("quit") | Out-Null

  if ($Mode -eq "all") {
    # For whole DB authoritative restore (rare) administrator must first perform non-authoritative restore, reboot to DSRM, then run ntdsutil authoritative restore commands interactively.
    $sb.AppendLine("; NOTE: This file contains guidance only. Authoritative restore of entire DB requires interactive steps.") | Out-Null
  } else {
    $sb.AppendLine("authoritative restore") | Out-Null
    $sb.AppendLine("restore object `"$DistinguishedName`"") | Out-Null
    $sb.AppendLine("quit") | Out-Null
    $sb.AppendLine("quit") | Out-Null
  }

  $sb.ToString() | Out-File -FilePath $ntdsFile -Encoding ascii

  Write-Log "INFO" "Generated ntdsutil script at $ntdsFile"

  $instructions = @"
INSTRUCTIONS (save these with the generated file):
1) Boot the domain controller into Directory Services Restore Mode (DSRM).
   - Reboot and press F8 (or use msconfig) and select Directory Services Restore Mode.
   - Login with the DSRM administrator account (set when AD was installed).

2) On the DC in DSRM:
   a) Ensure you have the correct system state backup restored (non-authoritative):
      - Use wbadmin start systemstaterecovery -version:<VersionIdentifier> -backuptarget:<TARGET> -quiet
   b) After system state is restored and server is still in DSRM:
      - Run ntdsutil and feed it the commands file generated: ntdsutil < `"$ntdsFile`"
      - Example: ntdsutil < `"$ntdsFile`"
   c) If you performed an object-level authoritative restore, the changes will be stamped with a higher version number.
   d) Reboot normally and allow AD replication.

3) Monitor replication and event logs on other DCs.

WARNING: Authoritative restores are destructive and must be planned and communicated to your team.
"@

  $instrFile = Join-Path $OutputDir "README_AUTHORITATIVE_RESTORE_$ts.txt"
  $instructions | Out-File -FilePath $instrFile -Encoding utf8

  Write-Log "INFO" "Instructions written to $instrFile"
  Write-Host "Prepared ntdsutil input: $ntdsFile"
  Write-Host "Read instructions: $instrFile"
} catch {
  Write-Log "ERROR" $_.Exception.Message
  throw
}
