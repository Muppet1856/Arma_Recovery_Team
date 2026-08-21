@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Recovery Team - PBO Build and Sign

set "ADDON_BUILDER=C:\Program Files (x86)\Steam\steamapps\common\Arma 3 Tools\AddonBuilder\AddonBuilder.exe"
set "ARMA_TOOLS=C:\Program Files (x86)\Steam\steamapps\common\Arma 3 Tools"
set "DSSIGN=C:\Program Files (x86)\Steam\steamapps\common\Arma 3 Tools\DSSignFile\DSSignFile.exe"
set "DSCREATE=C:\Program Files (x86)\Steam\steamapps\common\Arma 3 Tools\DSSignFile\DSCreateKey.exe"

set "ROOT=%~dp0"
set "SRC_DIR=%ROOT%addons\core"
set "DEST_DIR=%ROOT%@RecoveryTeam\addons"
set "KEYS_DIR=%ROOT%keys"
set "MOD_KEYS_DIR=%ROOT%@RecoveryTeam\keys"
set "USERCONFIG_SRC=%ROOT%userconfig\RT\RT_settings.sqf"
set "USERCONFIG_DEST=%ROOT%@RecoveryTeam\userconfig\RT"
set "INCLUDE_LIST=%ROOT%tools\addonbuilder_include.txt"
set "KEY_NAME=RecoveryTeam"
set "BIPRIVATE=%KEYS_DIR%\%KEY_NAME%.biprivatekey"
set "BIKEY=%KEYS_DIR%\%KEY_NAME%.bikey"

if not exist "!ADDON_BUILDER!" (
  echo [ERROR] Addon Builder not found: !ADDON_BUILDER!
  exit /b 1
)
if not exist "!DSSIGN!" (
  echo [ERROR] DSSignFile not found: !DSSIGN!
  exit /b 1
)
if not exist "!SRC_DIR!\config.cpp" (
  echo [ERROR] Canonical source folder not found: !SRC_DIR!
  exit /b 1
)
if not exist "!INCLUDE_LIST!" (
  echo [ERROR] Addon Builder include list not found: !INCLUDE_LIST!
  exit /b 1
)

if not exist "%DEST_DIR%" mkdir "%DEST_DIR%"
if not exist "%KEYS_DIR%" mkdir "%KEYS_DIR%"
if not exist "%MOD_KEYS_DIR%" mkdir "%MOD_KEYS_DIR%"
if not exist "%USERCONFIG_DEST%" mkdir "%USERCONFIG_DEST%"
copy /Y "%ROOT%mod.cpp" "%ROOT%@RecoveryTeam\mod.cpp" >nul
copy /Y "%USERCONFIG_SRC%" "%USERCONFIG_DEST%\RT_settings.sqf" >nul

echo [BUILD] Packing canonical source: %SRC_DIR%
"%ADDON_BUILDER%" "%SRC_DIR%" "%DEST_DIR%" "-prefix=rt\addons\core" -clear "-temp=%TEMP%\RecoveryTeamBuild" "-toolsDirectory=%ARMA_TOOLS%" "-include=%INCLUDE_LIST%"
if errorlevel 1 (
  echo [ERROR] Addon Builder failed.
  exit /b 1
)

set "BUILT_PBO=%DEST_DIR%\core.pbo"
set "PBO=%DEST_DIR%\rt_core.pbo"
if exist "%BUILT_PBO%" move /Y "%BUILT_PBO%" "%PBO%" >nul
if not exist "%PBO%" (
  echo [ERROR] Expected PBO not found: %PBO%
  exit /b 1
)

if not exist "!BIPRIVATE!" (
  if not exist "!DSCREATE!" (
    echo [ERROR] No private key exists and DSCreateKey was not found.
    exit /b 1
  )
  echo [SIGN] Creating key pair !KEY_NAME!.
  pushd "!KEYS_DIR!"
  "!DSCREATE!" "!KEY_NAME!"
  set "KEY_EXIT=!ERRORLEVEL!"
  popd
  if not "!KEY_EXIT!"=="0" (
    echo [ERROR] Key generation failed.
    exit /b 1
  )
)

if not exist "!BIPRIVATE!" (
  echo [ERROR] Private key was not created at !BIPRIVATE!.
  exit /b 1
)
if not exist "!BIKEY!" (
  echo [ERROR] Public key is missing: !BIKEY!
  exit /b 1
)

echo [SIGN] Signing %PBO%.
"%DSSIGN%" "%BIPRIVATE%" "%PBO%"
if errorlevel 1 (
  echo [ERROR] Signing failed.
  exit /b 1
)

copy /Y "%BIKEY%" "%MOD_KEYS_DIR%\%KEY_NAME%.bikey" >nul
echo [OK] Built and signed %PBO%
echo [OK] Public key: %MOD_KEYS_DIR%\%KEY_NAME%.bikey
exit /b 0
