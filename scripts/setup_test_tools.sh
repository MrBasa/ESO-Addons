#!/usr/bin/env bash
# Bootstrap ESOLua (compiled from source for Linux) and shallow-cloned ESOUI sources
# into .shared/tools/ (gitignored) for offline Taneth unit testing.
#
# Usage:
#   scripts/setup_test_tools.sh           # idempotent bootstrap (skip if already present)
#   scripts/setup_test_tools.sh --update  # refresh esoui/esoui and rebuild latest ESOLua
set -euo pipefail

UPDATE=0
for arg in "$@"; do
  case "$arg" in
    --update|-u) UPDATE=1 ;;
    -h|--help)
      echo "Usage: scripts/setup_test_tools.sh [--update]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_DIR="$REPO/.shared/tools"
ESOLUA_DIR="$TOOLS_DIR/esolua"
ESOUI_REPO="$TOOLS_DIR/esoui"

mkdir -p "$TOOLS_DIR" "$ESOLUA_DIR"

if [[ ! -d "$ESOUI_REPO/.git" ]]; then
  echo "Cloning esoui/esoui (depth 1) into $ESOUI_REPO..."
  git clone --depth 1 https://github.com/esoui/esoui.git "$ESOUI_REPO"
elif ((UPDATE)); then
  echo "Updating esoui/esoui at $ESOUI_REPO..."
  git -C "$ESOUI_REPO" fetch --depth 1 origin
  git -C "$ESOUI_REPO" reset --hard FETCH_HEAD
else
  echo "ESOUI tree already present at $ESOUI_REPO"
fi

if [[ ! -x "$ESOLUA_DIR/esolua" ]] || ((UPDATE)); then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  echo "Downloading and building sirinsidiator/ESOLua..."
  curl -sSfL https://codeberg.org/sirinsidiator/ESOLua/archive/main.zip -o "$TMP_DIR/esolua.zip"
  unzip -q "$TMP_DIR/esolua.zip" -d "$TMP_DIR"
  # Patch two upstream 1-byte stack buffer overflows triggered under Ubuntu's _FORTIFY_SOURCE=3:
  #   1. lesolib.c: eso_resolvefilepath omits the '/' separator in path[strlen(cwd) + strlen(filePath) + 1]
  #   2. eso/id64.c: ESO_MAXNUMBER2STR (20) omits the NUL terminator for 20-digit UINT64_MAX
  sed -i 's/char path\[strlen(cwd) + strlen(filePath) + 1\];/char path[strlen(cwd) + strlen(filePath) + 2];/' \
    "$TMP_DIR/esolua/src/lesolib.c"
  sed -i -E 's/([[:space:]])20([[:space:]]+\/\/ highest value is 2\^64-1)/\121\2/' \
    "$TMP_DIR/esolua/src/eso/id64.c"
  make -C "$TMP_DIR/esolua" linux
  cp "$TMP_DIR/esolua/src/lua" "$ESOLUA_DIR/esolua"
  cp "$TMP_DIR/esolua/src/luac" "$ESOLUA_DIR/esoluac"
  chmod +x "$ESOLUA_DIR/esolua" "$ESOLUA_DIR/esoluac"
  echo "Built $ESOLUA_DIR/esolua"
else
  echo "ESOLua already present at $ESOLUA_DIR/esolua"
fi
