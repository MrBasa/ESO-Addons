#!/usr/bin/env bash
# Run ESO-Taneth unit tests offline using ESOLua and the local ESOUI reference tree.
# Usage:
#   scripts/run_tests.sh                  # runs all 7 test manifests / 8 Taneth suites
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
    "$REPO/BasaTools/BasaTools.txt" \
    "$REPO/BasaTools/tests/BasaToolsLootTrack_Tests.txt" \
    "$REPO/BasaTools/tests/BasaTools_Tests.txt" \
    "$REPO/PortAuthority/PortAuthority.txt" \
    "$REPO/PortAuthority/tests/PortAuthority_Tests.txt" \
    "$REPO/DungeonDash/DungeonDash.txt" \
    "$REPO/DungeonDash/tests/DungeonDash_Tests.txt" \
    "$REPO/MaterialWorld/MaterialWorld.txt" \
    "$REPO/MaterialWorld/tests/MaterialWorld_Tests.txt" \
    "$REPO/LibScanner/LibScanner.txt" \
    "$REPO/LibScanner/tests/LibScanner_Tests.txt"
fi

exec "$TANETH_SH" "$@"
