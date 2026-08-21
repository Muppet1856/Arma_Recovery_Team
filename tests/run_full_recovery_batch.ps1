[CmdletBinding()]
param(
  [int] $Runs = 5,
  [int] $TimeoutSeconds = 7800,
  [int] $BasePort = 2317
)

$ErrorActionPreference = "Stop"

$runner = Join-Path $PSScriptRoot "run_full_recovery_test.ps1"
$powershellExe = "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
$batchStamp = Get-Date -Format "yyyyMMdd-HHmmss"
$batchRoot = Join-Path $PSScriptRoot "results\batch-$batchStamp"
$summaryPath = Join-Path $batchRoot "summary.log"
New-Item -ItemType Directory -Path $batchRoot -Force | Out-Null

$results = @()
for ($runNumber = 1; $runNumber -le $Runs; $runNumber++) {
  $port = $BasePort + $runNumber - 1
  $before = @(Get-ChildItem (Join-Path $PSScriptRoot "results") -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
  Write-Host "BATCH|START|run=$runNumber|port=$port"

  & $powershellExe `
    -NoProfile `
    -ExecutionPolicy Bypass `
    -File $runner `
    -TimeoutSeconds $TimeoutSeconds `
    -Port $port
  $exitCode = $LASTEXITCODE

  $after = @(Get-ChildItem (Join-Path $PSScriptRoot "results") -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notin $before -and $_.Name -notlike "batch-*" } |
    Sort-Object LastWriteTime -Descending)
  $runDirectory = $after | Select-Object -First 1
  $resultLine = "RT_E2E|RESULT|FAIL|reason=RUN_ARTIFACT_NOT_FOUND"
  $scriptErrorCount = -1
  if ($runDirectory) {
    $resultFile = Join-Path $runDirectory.FullName "result.txt"
    $errorFile = Join-Path $runDirectory.FullName "script-errors.log"
    if (Test-Path -LiteralPath $resultFile) {
      $resultLine = Get-Content -LiteralPath $resultFile -Raw
      $resultLine = $resultLine.Trim()
    }
    if (Test-Path -LiteralPath $errorFile) {
      $scriptErrorCount = @(Get-Content -LiteralPath $errorFile).Count
    }
  }

  $passed = $exitCode -eq 0 -and $resultLine -match "RT_E2E\|RESULT\|PASS\|" -and $scriptErrorCount -eq 0
  $entry = [pscustomobject]@{
    Run = $runNumber
    Port = $port
    Passed = $passed
    ExitCode = $exitCode
    ScriptErrors = $scriptErrorCount
    Result = $resultLine
    Artifacts = if ($runDirectory) { $runDirectory.FullName } else { "" }
  }
  $results += $entry
  $entry | ConvertTo-Json -Compress | Add-Content -LiteralPath $summaryPath
  Write-Host "BATCH|FINISH|run=$runNumber|passed=$passed|exit=$exitCode|scriptErrors=$scriptErrorCount"
}

$passCount = @($results | Where-Object Passed).Count
$failCount = $Runs - $passCount
$finalLine = "BATCH|RESULT|runs=$Runs|passed=$passCount|failed=$failCount"
$finalLine | Add-Content -LiteralPath $summaryPath
Write-Host $finalLine
Write-Host "Batch artifacts: $batchRoot"

if ($failCount -gt 0) {
  exit 1
}
exit 0
