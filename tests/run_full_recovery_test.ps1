[CmdletBinding()]
param(
  [int] $TimeoutSeconds = 7800,
  [int] $Port = 2317,
  [ValidateSet("Rally", "Repair", "OffMap", "Tanoa")]
  [string] $TestMode = "Rally"
)

$ErrorActionPreference = "Stop"

$workspaceRoot = Split-Path -Parent $PSScriptRoot
$armaRoot = "C:\Program Files (x86)\Steam\steamapps\common\Arma 3"
$serverExe = Join-Path $armaRoot "arma3server_x64.exe"
$missionFolderName = switch ($TestMode) {
  "OffMap" { "OffMapRecoveryWorkflow.Stratis" }
  "Tanoa" { "FullRecoveryWorkflow.Tanoa" }
  "Repair" { "FullRecoveryWorkflow.Stratis" }
  default { "FullRecoveryWorkflow.Stratis" }
}
$missionSource = Join-Path $PSScriptRoot $missionFolderName
$missionDestination = Join-Path $armaRoot "MPMissions\$missionFolderName"
$serverConfig = switch ($TestMode) {
  "OffMap" { Join-Path $PSScriptRoot "offmap-recovery-server.cfg" }
  "Tanoa" { Join-Path $PSScriptRoot "full-recovery-tanoa-server.cfg" }
  "Repair" { Join-Path $PSScriptRoot "repair-recovery-server.cfg" }
  default { Join-Path $PSScriptRoot "full-recovery-server.cfg" }
}
$profileName = switch ($TestMode) {
  "OffMap" { "OffMapRecoveryWorkflow" }
  "Tanoa" { "FullRecoveryWorkflowTanoa" }
  "Repair" { "FocusedRepairReturn" }
  default { "FullRecoveryWorkflow" }
}
$resultPrefix = if ($TestMode -eq "OffMap") { "RT_OFFMAP_E2E" } else { "RT_E2E" }
$cbaMod = Join-Path $armaRoot "!Workshop\@CBA_A3"
$aceMod = Join-Path $armaRoot "!Workshop\@ace"
$recoveryMod = Join-Path $armaRoot "@RecoveryTeam"
$runStamp = Get-Date -Format "yyyyMMdd-HHmmss"
$runRoot = Join-Path $PSScriptRoot "results\$runStamp"
$profileRoot = Join-Path $runRoot "profiles"

foreach ($requiredPath in @($serverExe, $missionSource, $serverConfig, $cbaMod, $aceMod, $recoveryMod)) {
  if (!(Test-Path -LiteralPath $requiredPath)) {
    throw "Required path not found: $requiredPath"
  }
}

New-Item -ItemType Directory -Path $runRoot -Force | Out-Null
New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null
New-Item -ItemType Directory -Path $missionDestination -Force | Out-Null
Get-ChildItem -LiteralPath $missionSource -File | ForEach-Object {
  Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $missionDestination $_.Name) -Force
}

$modPaths = @($cbaMod, $aceMod, $recoveryMod)
$arguments = @(
  "-port=$Port",
  "`"-config=$serverConfig`"",
  "`"-profiles=$profileRoot`"",
  "-name=$profileName",
  "-autoInit",
  "-nosplash",
  "-world=empty",
  "-limitFPS=60",
  "`"-mod=$($modPaths -join ';')`""
)

Write-Host "Starting full Recovery Team workflow test..."
$process = Start-Process `
  -FilePath $serverExe `
  -ArgumentList $arguments `
  -WorkingDirectory $armaRoot `
  -WindowStyle Hidden `
  -PassThru

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$rptPath = $null
$resultLine = $null
$lastReadLength = 0L

try {
  while ((Get-Date) -lt $deadline -and !$process.HasExited -and !$resultLine) {
    Start-Sleep -Milliseconds 500

    if (!$rptPath) {
      $rptPath = Get-ChildItem -LiteralPath $profileRoot -Recurse -File -Filter "*.rpt" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1 -ExpandProperty FullName
    }

    if ($rptPath -and (Test-Path -LiteralPath $rptPath)) {
      $file = Get-Item -LiteralPath $rptPath
      if ($file.Length -gt $lastReadLength) {
        $matches = Select-String -LiteralPath $rptPath -Pattern "$resultPrefix\|RESULT\|(PASS|FAIL)\|" -ErrorAction SilentlyContinue
        if ($matches) {
          $resultLine = $matches[-1].Line
        }
        $lastReadLength = $file.Length
      }
    }
  }
}
finally {
  if (!$process.HasExited) {
    Stop-Process -Id $process.Id -Force
    $process.WaitForExit()
  }
}

if (!$rptPath) {
  throw "Arma produced no RPT under $profileRoot."
}

$savedRpt = Join-Path $runRoot "full-recovery.rpt"
Copy-Item -LiteralPath $rptPath -Destination $savedRpt -Force

$workflowLines = Select-String -LiteralPath $rptPath -Pattern "RT(_OFFMAP)?_E2E\||\[RT\]" -ErrorAction SilentlyContinue |
  ForEach-Object { $_.Line }
$workflowLines | Set-Content -LiteralPath (Join-Path $runRoot "workflow.log")

$scriptErrors = Select-String -LiteralPath $rptPath -Pattern "Error in expression|Error position:|Undefined variable|Generic error in expression" -ErrorAction SilentlyContinue |
  ForEach-Object { $_.Line }
$scriptErrorPath = Join-Path $runRoot "script-errors.log"
if ($scriptErrors.Count -gt 0) {
  $scriptErrors | Set-Content -LiteralPath $scriptErrorPath
} else {
  New-Item -ItemType File -Path $scriptErrorPath -Force | Out-Null
}

if (!$resultLine) {
  $resultLine = "$resultPrefix|RESULT|FAIL|reason=EXTERNAL_TIMEOUT_OR_SERVER_EXIT|elapsed=$TimeoutSeconds"
}
$resultLine | Set-Content -LiteralPath (Join-Path $runRoot "result.txt")
Write-Host $resultLine
Write-Host "Artifacts: $runRoot"

if ($scriptErrors.Count -gt 0) {
  Write-Warning "The RPT contains $($scriptErrors.Count) script error line(s)."
  exit 1
}
if ($resultLine -notmatch "$resultPrefix\|RESULT\|PASS\|") {
  exit 1
}

exit 0
