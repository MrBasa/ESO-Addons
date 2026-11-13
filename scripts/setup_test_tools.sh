#!/usr/bin/env bash
# Bootstrap ESOLua (compiled from source for Linux) and shallow-cloned ESOUI sources
# into .shared/tools/ (gitignored) for offline Taneth unit testing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_DIR="$REPO/.shared/tools"
ESOLUA_DIR="$TOOLS_DIR/esolua"
ESOUI_REPO="$TOOLS_DIR/esoui"

mkdir -p "$TOOLS_DIR" "$ESOLUA_DIR"

if [[ ! -d "$ESOUI_REPO/.git" ]]; then
  echo "Cloning esoui/esoui (depth 1) into $ESOUI_REPO..."
  git clone --depth 1 https://github.com/esoui/esoui.git "$ESOUI_REPO"
else
  echo "ESOUI tree already present at $ESOUI_REPO"
fi

if [[ ! -x "$ESOLUA_DIR/esolua" ]]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  echo "Downloading and building sirinsidiator/ESOLua..."
  curl -sSfL https://codeberg.org/sirinsidiator/ESOLua/archive/main.zip -o "$TMP_DIR/esolua.zip"
  unzip -q "$TMP_DIR/esolua.zip" -d "$TMP_DIR"
  make -C "$TMP_DIR/esolua" linux
  cp "$TMP_DIR/esolua/src/lua" "$ESOLUA_DIR/esolua"
  cp "$TMP_DIR/esolua/src/luac" "$ESOLUA_DIR/esoluac"
  chmod +x "$ESOLUA_DIR/esolua" "$ESOLUA_DIR/esoluac"
  echo "Built $ESOLUA_DIR/esolua"
else
  echo "ESOLua already present at $ESOLUA_DIR/esolua"
fi

