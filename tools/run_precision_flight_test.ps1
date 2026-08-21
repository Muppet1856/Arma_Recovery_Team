[CmdletBinding()]
param(
  [switch] $SkipBuild,
  [switch] $BaseGameOnly,
  [int] $TimeoutSeconds = 240,
  [int] $Port = 2316
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$armaRoot = "C:\Program Files (x86)\Steam\steamapps\common\Arma 3"
$serverExe = Join-Path $armaRoot "arma3server_x64.exe"
$missionSource = Join-Path $repoRoot "tests\PrecisionFlightTest.Stratis"
$missionDestination = Join-Path $armaRoot "MPMissions\PrecisionFlightTest.Stratis"
$serverConfig = Join-Path $PSScriptRoot "precision-flight\server.cfg"
$buildScript = Join-Path $repoRoot "make_pbo.bat"
$builtMod = Join-Path $repoRoot "@RecoveryTeam"
$deployedMod = Join-Path $armaRoot "@RecoveryTeam"
$cbaMod = Join-Path $armaRoot "!Workshop\@CBA_A3"
$aceMod = Join-Path $armaRoot "!Workshop\@ace"
$runStamp = Get-Date -Format "yyyyMMdd-HHmmss"
$runRoot = Join-Path $repoRoot "tests\results\$runStamp"
$profileRoot = Join-Path $runRoot "profiles"

foreach ($requiredPath in @($serverExe, $missionSource, $serverConfig)) {
  if (!(Test-Path -LiteralPath $requiredPath)) {
    throw "Required path not found: $requiredPath"
  }
}

New-Item -ItemType Directory -Path $runRoot -Force | Out-Null
New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null
New-Item -ItemType Directory -Path $missionDestination -Force | Out-Null

if (!$SkipBuild) {
  if (!(Test-Path -LiteralPath $buildScript)) {
    throw "Build script not found: $buildScript"
  }

  Write-Host "Building Recovery Team..."
  & $buildScript
  if ($LASTEXITCODE -ne 0) {
    throw "Recovery Team build failed with exit code $LASTEXITCODE."
  }

  $deployFiles = @(
    @{ Source = (Join-Path $builtMod "addons\rt_core.pbo"); Destination = (Join-Path $deployedMod "addons\rt_core.pbo") },
    @{ Source = (Join-Path $builtMod "addons\rt_core.pbo.RecoveryTeam.bisign"); Destination = (Join-Path $deployedMod "addons\rt_core.pbo.RecoveryTeam.bisign") },
    @{ Source = (Join-Path $builtMod "keys\RecoveryTeam.bikey"); Destination = (Join-Path $deployedMod "keys\RecoveryTeam.bikey") },
    @{ Source = (Join-Path $builtMod "userconfig\RT\RT_settings.sqf"); Destination = (Join-Path $deployedMod "userconfig\RT\RT_settings.sqf") },
    @{ Source = (Join-Path $builtMod "mod.cpp"); Destination = (Join-Path $deployedMod "mod.cpp") }
  )

  foreach ($entry in $deployFiles) {
    if (!(Test-Path -LiteralPath $entry.Source)) {
      throw "Expected build artifact not found: $($entry.Source)"
    }
    New-Item -ItemType Directory -Path (Split-Path -Parent $entry.Destination) -Force | Out-Null
    Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force
  }
}

Get-ChildItem -LiteralPath $missionSource -File | ForEach-Object {
  Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $missionDestination $_.Name) -Force
}

$modPaths = @()
if (!$BaseGameOnly) {
  foreach ($modPath in @($cbaMod, $aceMod, $deployedMod)) {
    if (!(Test-Path -LiteralPath $modPath)) {
      throw "Required test mod not found: $modPath"
    }
    $modPaths += $modPath
  }
}

$arguments = @(
  "-port=$Port",
  "`"-config=$serverConfig`"",
  "`"-profiles=$profileRoot`"",
  "-name=PrecisionFlightTest",
  "-autoInit",
  "-noSplash",
  "-world=empty",
  "-limitFPS=60"
)
if ($modPaths.Count -gt 0) {
  # Start-Process joins ArgumentList entries into one command line. Preserve
  # the semicolon-delimited paths (including "Program Files (x86)") as one
  # quoted Arma parameter.
  $arguments += "`"-mod=$($modPaths -join ';')`""
}

Write-Host "Starting Arma precision-flight test..."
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
    Start-Sleep -Milliseconds 250

    if (!$rptPath) {
      $rptPath = Get-ChildItem -LiteralPath $profileRoot -Recurse -File -Filter "*.rpt" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1 -ExpandProperty FullName
    }

    if ($rptPath -and (Test-Path -LiteralPath $rptPath)) {
      $file = Get-Item -LiteralPath $rptPath
      if ($file.Length -gt $lastReadLength) {
        $matches = Select-String -LiteralPath $rptPath -Pattern "PFLIGHT\|RESULT\|(PASS|FAIL)\|" -ErrorAction SilentlyContinue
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

Copy-Item -LiteralPath $rptPath -Destination (Join-Path $runRoot "precision-flight.rpt") -Force

$telemetry = Select-String -LiteralPath $rptPath -Pattern "PFLIGHT\|TELEMETRY\|" -ErrorAction SilentlyContinue |
  ForEach-Object { $_.Line }
$telemetry | Set-Content -LiteralPath (Join-Path $runRoot "telemetry.log")

$scriptErrors = Select-String -LiteralPath $rptPath -Pattern "Error in expression|Error position:|Undefined variable|Generic error in expression" -ErrorAction SilentlyContinue |
  ForEach-Object { $_.Line }
$scriptErrorPath = Join-Path $runRoot "script-errors.log"
if ($scriptErrors.Count -gt 0) {
  $scriptErrors | Set-Content -LiteralPath $scriptErrorPath
} else {
  New-Item -ItemType File -Path $scriptErrorPath -Force | Out-Null
}

if (!$resultLine) {
  $failure = "PFLIGHT|RESULT|FAIL|reason=EXTERNAL_TIMEOUT_OR_SERVER_EXIT|elapsed=$TimeoutSeconds"
  $failure | Set-Content -LiteralPath (Join-Path $runRoot "result.txt")
  Write-Host $failure
  Write-Host "RPT: $rptPath"
  exit 1
}

$resultLine | Set-Content -LiteralPath (Join-Path $runRoot "result.txt")
Write-Host $resultLine
Write-Host "Artifacts: $runRoot"

if ($scriptErrors.Count -gt 0) {
  Write-Warning "The RPT contains $($scriptErrors.Count) script error line(s)."
  exit 1
}
if ($resultLine -notmatch "PFLIGHT\|RESULT\|PASS\|") {
  exit 1
}

exit 0
