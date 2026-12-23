#!/usr/bin/env bash
# Build standalone ESOUI / Minion release zip(s): dist/<AddonName>-v<VERSION>.zip
# Usage:
#   scripts/package_addon.sh <AddonName> [version]
#   scripts/package_addon.sh --all
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="${DIST_DIR:-$REPO/dist}"
PUBLISHABLE_ADDONS=(PortAuthority DungeonDash MaterialWorld LibScanner LibLootTracker BasaTools)

# shellcheck source=lib/mocha.sh
source "${SCRIPT_DIR}/lib/mocha.sh"

MOCHA_TAG="package-addon"

manifest_version() {
  local folder="$1"
  local manifest="$REPO/$folder/$folder.txt"
  if [[ ! -f "$manifest" ]]; then
    manifest="$REPO/$folder/$folder.addon"
  fi
  [[ -f "$manifest" ]] || return 1
  awk -F': *' '/^## Version:/{print $2; exit}' "$manifest" | tr -d '\r'
}

package_one() {
  local name="$1"
  local override_ver="${2:-}"

  if [[ ! -d "$REPO/$name" ]]; then
    log_err "missing add-on folder: $name"
    return 1
  fi
  if [[ ! -f "$REPO/$name/$name.txt" && ! -f "$REPO/$name/$name.addon" ]]; then
    log_err "missing manifest: $name/$name.txt"
    return 1
  fi

  local ver="${override_ver#v}"
  if [[ -z "$ver" ]]; then
    ver="$(manifest_version "$name" || true)"
  fi
  if [[ -z "$ver" ]]; then
    log_err "unreadable ## Version in $name"
    return 1
  fi

  local out="$DIST_DIR/${name}-v${ver}.zip"
  local stage="$DIST_DIR/stage-${name}-$$"
  rm -rf "$stage"
  mkdir -p "$stage/$name" "$DIST_DIR"

  # Copy add-on contents while excluding dev/test files.
  if command -v tar >/dev/null 2>&1; then
    tar -C "$REPO/$name" \
      --exclude='./tests' \
      --exclude='./tests/*' \
      --exclude='__pycache__' \
      --exclude='*.swp' \
      --exclude='*~' \
      --exclude='.DS_Store' \
      --exclude='Thumbs.db' \
      -cf - . | tar -C "$stage/$name" -xf -
  else
    cp -a "$REPO/$name"/. "$stage/$name/"
    rm -rf "$stage/$name/tests"
  fi

  if [[ -f "$REPO/LICENSE" && ! -f "$stage/$name/LICENSE" ]]; then
    cp -a "$REPO/LICENSE" "$stage/$name/LICENSE"
  fi

  rm -f "$out"
  (
    cd "$stage"
    if command -v zip >/dev/null 2>&1; then
      zip -qr "$out" "$name"
    else
      python3 - "$out" "$name" <<'PY'
import sys
import zipfile
from pathlib import Path

out = Path(sys.argv[1])
name = sys.argv[2]
root = Path(name)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
    for path in sorted(root.rglob("*")):
        if path.is_file():
            zf.write(path, path.as_posix())
PY
    fi
  )
  rm -rf "$stage"
  log_ok "${C_PEACH}${name}${C_RST} ${C_SUB}v${ver} → ${out} ($(du -h "$out" | awk '{print $1}'))${C_RST}"
}

usage() {
  cat <<EOF
Usage: package_addon.sh <AddonName> [version]
       package_addon.sh --all

Publishable add-ons: ${PUBLISHABLE_ADDONS[*]}
EOF
}

if [[ "$#" -eq 0 ]]; then
  usage >&2
  exit 2
fi

mocha_begin "Package: ESO add-on(s)" "$*"
trap 'rc=$?; mocha_finish "${rc}"; exit "${rc}"' EXIT

if [[ "$1" == "--help" || "$1" == "-h" ]]; then
  usage
  exit 0
fi

if [[ "$1" == "--all" ]]; then
  for addon in "${PUBLISHABLE_ADDONS[@]}"; do
    package_one "$addon"
  done
  exit 0
fi

package_one "$1" "${2:-}"
