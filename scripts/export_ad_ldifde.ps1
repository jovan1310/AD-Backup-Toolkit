<#
.SYNOPSIS
  Export AD objects using ldifde and optionally PowerShell ActiveDirectory module.

.NOTES
  Requires Active Directory PowerShell module or ldifde tool.
#>

param(
  [Parameter(Mandatory=$false)]
  [string]$ExportDir = "C:\Backups\AD-Exports",

  [Parameter(Mandatory=$false)]
  [switch]$UseLDIFDE = $true,

  [Parameter(Mandatory=$false)]
  [switch]$ExportAllObjects = $true,

  [Parameter(Mandatory=$false)]
  [switch]$DryRun
)

Set-StrictMode -Version Latest

function Write-Log {
  param($Level, $Message)
  $log = "${ExportDir}\export_ad_ldifde.log"
  $obj = @{ timestamp=(Get-Date).ToString("o"); level=$Level; script="export_ad_ldifde"; message=$Message }
  ($obj | ConvertTo-Json -Compress) | Out-File -FilePath $log -Append -Encoding utf8 -ErrorAction SilentlyContinue
}

try {
  if (-not (Test-Path $ExportDir)) {
    if ($DryRun) {
      Write-Log "INFO" "Dry-run: would create $ExportDir"
    } else {
      New-Item -ItemType Directory -Path $ExportDir -Force | Out-Null
    }
  }

  $timestamp = (Get-Date).ToString("yyyyMMddTHHmmss")
  if ($UseLDIFDE) {
    $ldifFile = Join-Path $ExportDir "ad_export_$timestamp.ldf"
    $cmd = "ldifde -f `"$ldifFile`" -s `"$env:COMPUTERNAME`" -d `"$((Get-ADDomain).DistinguishedName)`" -p subtree"
    Write-Log "INFO" "LDIFDE command: $cmd"
    if (-not $DryRun) {
      # Execute via Start-Process to capture exit code
      $p = Start-Process -FilePath ldifde -ArgumentList "-f","$ldifFile","-s",$env:COMPUTERNAME,"-d",(Get-ADDomain).DistinguishedName,"-p","subtree" -NoNewWindow -Wait -PassThru -ErrorAction Stop
      if ($p.ExitCode -ne 0) { throw "ldifde failed with exit code $($p.ExitCode)" }
      Write-Log "INFO" "LDIF export completed: $ldifFile"
    }
  }

  if (Get-Module -ListAvailable -Name ActiveDirectory) {
    Import-Module ActiveDirectory -ErrorAction SilentlyContinue
    $xmlFile = Join-Path $ExportDir "ad_export_$timestamp.xml"
    Write-Log "INFO" "Exporting AD objects via Get-ADObject to $xmlFile"
    if (-not $DryRun) {
      # choose properties to export; full export can be heavy
      $objs = Get-ADObject -Filter * -Properties * -ResultSetSize $null
      $objs | Export-Clixml -Path $xmlFile
      Write-Log "INFO" "PowerShell AD export completed: $xmlFile"
    }
  } else {
    Write-Log "INFO" "ActiveDirectory module not available on this host; skipped PS XML export."
  }

  Write-Log "INFO" "Export script completed."
} catch {
  Write-Log "ERROR" $_.Exception.Message
  throw
}
