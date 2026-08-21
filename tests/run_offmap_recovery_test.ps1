[CmdletBinding()]
param(
  [int] $TimeoutSeconds = 1800,
  [int] $Port = 2417
)

$runner = Join-Path $PSScriptRoot "run_full_recovery_test.ps1"
& "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" `
  -NoProfile `
  -ExecutionPolicy Bypass `
  -File $runner `
  -TimeoutSeconds $TimeoutSeconds `
  -Port $Port `
  -TestMode OffMap
exit $LASTEXITCODE
