# Requires Pester 5+
Describe "AD Backup/Restore environment checks" {
  It "Is running as Administrator" {
    $isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")
    $isAdmin | Should -BeTrue
  }

  It "wbadmin is available" {
    (Get-Command wbadmin -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
  }

  It "ActiveDirectory module available (optional)" {
    # This test only warns; not required on all DCs
    (Get-Module -ListAvailable -Name ActiveDirectory -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
  }
}
