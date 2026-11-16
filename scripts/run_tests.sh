#!/usr/bin/env bash
# Run ESO-Taneth unit tests offline using ESOLua and the local ESOUI reference tree.
# Usage:
#   scripts/run_tests.sh                  # runs LootTrackTest Taneth suite
#   scripts/run_tests.sh <args...>        # passes args directly to Taneth.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_DIR="$REPO/.shared/tools"
ESOLUA_DIR="$TOOLS_DIR/esolua"
TANETH_SH="$TOOLS_DIR/Taneth/Taneth.sh"
ESOUI_DIR="$TOOLS_DIR/esoui/esoui"

if [[ ! -x "$ESOLUA_DIR/esolua" || ! -d "$ESOUI_DIR/libraries" ]]; then
  echo "Missing ESOLua binary or ESOUI tree. Run: scripts/setup_test_tools.sh" >&2
  exit 1
fi

export PATH="$ESOLUA_DIR:$PATH"
export ESOUI_HOME="${ESOUI_HOME:-$ESOUI_DIR}"

if [[ "$#" -eq 0 ]]; then
  exec "$TANETH_SH" \
    "$REPO/LibLootTracker/LibLootTracker.txt" \
    "$REPO/LibLootTracker/tests/LibLootTracker_Tests.txt" \
    "$REPO/LootTrackTest/LootTrackTest.txt" \
    "$REPO/LootTrackTest/tests/LootTrackTest_Tests.txt"
fi

exec "$TANETH_SH" "$@"
