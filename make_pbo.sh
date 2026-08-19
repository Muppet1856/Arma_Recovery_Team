#!/usr/bin/env bash
set -euo pipefail

WINE_BIN="${WINE_BIN:-wine}"
TOOLS_DIR="${TOOLS_DIR:-$HOME/.local/share/Steam/steamapps/common/Arma 3 Tools}"
ADDON_BUILDER_EXE="${ADDON_BUILDER_EXE:-$TOOLS_DIR/AddonBuilder/AddonBuilder.exe}"
DSSIGN_EXE="${DSSIGN_EXE:-$TOOLS_DIR/DSSignFile/DSSignFile.exe}"
DSCREATE_EXE="${DSCREATE_EXE:-$TOOLS_DIR/DSSignFile/DSCreateKey.exe}"
RT_BUILD_TEMP="${TMPDIR:-/tmp}/RecoveryTeamBuild"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$ROOT_DIR/addons/core"
DEST_DIR="$ROOT_DIR/@RecoveryTeam/addons"
KEYS_DIR="$ROOT_DIR/keys"
MOD_KEYS_DIR="$ROOT_DIR/@RecoveryTeam/keys"
USERCONFIG_DEST="$ROOT_DIR/@RecoveryTeam/userconfig/RT"
KEY_NAME="${KEY_NAME:-RecoveryTeam}"
BIPRIVATE="$KEYS_DIR/${KEY_NAME}.biprivatekey"
BIKEY="$KEYS_DIR/${KEY_NAME}.bikey"
PBO="$DEST_DIR/rt_core.pbo"
BUILT_PBO="$DEST_DIR/core.pbo"

test -f "$SRC_DIR/config.cpp" || { echo "ERROR: canonical source missing at $SRC_DIR"; exit 1; }
test -f "$ADDON_BUILDER_EXE" || { echo "ERROR: Addon Builder missing at $ADDON_BUILDER_EXE"; exit 1; }
test -f "$DSSIGN_EXE" || { echo "ERROR: DSSignFile missing at $DSSIGN_EXE"; exit 1; }

mkdir -p "$DEST_DIR" "$KEYS_DIR" "$MOD_KEYS_DIR" "$USERCONFIG_DEST" "$RT_BUILD_TEMP"
cp -f "$ROOT_DIR/mod.cpp" "$ROOT_DIR/@RecoveryTeam/mod.cpp"
cp -f "$ROOT_DIR/userconfig/RT/RT_settings.sqf" "$USERCONFIG_DEST/RT_settings.sqf"

echo "==> Packing canonical source: $SRC_DIR"
"$WINE_BIN" "$ADDON_BUILDER_EXE" "$SRC_DIR" "$DEST_DIR" \
  -prefix=rt\\addons\\core \
  -clear \
  -temp="$RT_BUILD_TEMP"

test -f "$BUILT_PBO" && mv -f "$BUILT_PBO" "$PBO"
test -f "$PBO" || { echo "ERROR: PBO not built at $PBO"; exit 1; }

if [[ ! -f "$BIPRIVATE" ]]; then
  test -f "$DSCREATE_EXE" || { echo "ERROR: private key missing and DSCreateKey not found"; exit 1; }
  echo "==> Creating key pair: $KEY_NAME"
  (cd "$KEYS_DIR" && "$WINE_BIN" "$DSCREATE_EXE" "$KEY_NAME")
fi

test -f "$BIPRIVATE" || { echo "ERROR: private key missing at $BIPRIVATE"; exit 1; }
test -f "$BIKEY" || { echo "ERROR: public key missing at $BIKEY"; exit 1; }

echo "==> Signing: $PBO"
"$WINE_BIN" "$DSSIGN_EXE" "$BIPRIVATE" "$PBO"
cp -f "$BIKEY" "$MOD_KEYS_DIR/"

echo "==> Built and signed: $PBO"
echo "==> Public key: $MOD_KEYS_DIR/$(basename "$BIKEY")"
