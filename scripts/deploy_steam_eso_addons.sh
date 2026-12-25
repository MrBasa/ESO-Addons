#!/usr/bin/env bash
# Copy repo add-ons with valid manifests into the Steam Proton live/AddOns tree.
# VS Code tasks:
#   - Deploy: Full BasaTools (debug + tests)        (--prune --with-tests)
#   - Deploy: Full BasaTools (non-debug)            (--prune)
#   - Deploy: Standalone & libs (debug + tests)     (--standalone-only --prune --with-tests)
#   - Deploy: Standalone & libs (non-debug)         (--standalone-only --prune)
#
# Default (no flags): additive copy (does not delete stale files or excluded folders).
# With --prune (or DEPLOY_PRUNE=1): removes stale files inside deployed folders
# (including nested tests/ directories), deletes empty subdirectories, and removes
# any repo-managed folders (BasaTools, *_Tests, Taneth) excluded by the current mode.
# Third-party add-ons in the destination are never touched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
default_addons_dir() {
  case "$(uname -s 2>/dev/null || echo Linux)" in
    Darwin)
      printf '%s\n' "$HOME/Documents/Elder Scrolls Online/live/AddOns"
      ;;
    MINGW*|MSYS*|CYGWIN*)
      local win_home="${USERPROFILE:-$HOME}"
      if command -v cygpath >/dev/null 2>&1 && [[ -n "${USERPROFILE:-}" ]]; then
        win_home="$(cygpath -u "$USERPROFILE")"
      fi
      printf '%s\n' "${win_home}/Documents/Elder Scrolls Online/live/AddOns"
      ;;
    *)
      printf '%s\n' "$HOME/.steam/steam/steamapps/compatdata/306130/pfx/drive_c/users/steamuser/Documents/Elder Scrolls Online/live/AddOns"
      ;;
  esac
}

DEST_ROOT="${ESO_ADDONS_DIR:-${ESO_ADDONS:-$(default_addons_dir)}}"
LEGACY_MANAGED_DIRS=(LibScanner LibScanner_Tests)
SKIP_NAMES=".shared .vscode docs scripts dist"
PRUNE=0
WITH_TESTS=0
STANDALONE_ONLY=0

# shellcheck source=lib/mocha.sh
source "${SCRIPT_DIR}/lib/mocha.sh"

MOCHA_TAG="deploy-eso-addons"

usage() {
  cat <<'EOF'
Usage: deploy_steam_eso_addons.sh [--prune] [--with-tests] [--standalone-only] [--help]

  Copies repo add-on folders (excluding nested tests/) into the Steam Proton
  live/AddOns tree. Default is additive; combine flags for the 4 managed modes:

    1. Full BasaTools (debug + tests):      --prune --with-tests
    2. Full BasaTools (non-debug):          --prune
    3. Standalone & libs (debug + tests):   --standalone-only --prune --with-tests
    4. Standalone & libs (non-debug):       --standalone-only --prune

  --prune             Delete stale files under deployed folders (including any
                      nested tests/ files), remove empty subdirs, and remove
                      repo-managed folders excluded by the active mode.
  DEPLOY_PRUNE=1      Same as --prune (env).
  --with-tests        Deploy each included add-on's tests/ folder as its own
                      <SuiteName>/ library add-on for in-game /taneth runs, plus
                      Taneth from .shared/tools/Taneth/ when present.
  DEPLOY_TESTS=1      Same as --with-tests (env).
  --standalone-only   Exclude BasaTools and BasaTools*_Tests; deploy only
                      standalone add-ons and libraries.
  DEPLOY_STANDALONE=1 Same as --standalone-only (env).

  ESO_ADDONS_DIR / ESO_ADDONS override the destination root.
EOF
}

for arg in "$@"; do
  case "$arg" in
    --prune) PRUNE=1 ;;
    --with-tests) WITH_TESTS=1 ;;
    --standalone-only) STANDALONE_ONLY=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ "${DEPLOY_PRUNE:-0}" == "1" ]]; then
  PRUNE=1
fi
if [[ "${DEPLOY_TESTS:-0}" == "1" ]]; then
  WITH_TESTS=1
fi
if [[ "${DEPLOY_STANDALONE:-0}" == "1" ]]; then
  STANDALONE_ONLY=1
fi

skip_member() {
  local d="$1"
  case " $d " in
    *"/../"*|*"/./"*) return 0 ;;
  esac
  case " $SKIP_NAMES " in
    *" $d "*) return 0 ;;
  esac
  [[ "$d" == .* ]] && return 0
  return 1
}

has_manifest() {
  local dir="$1"
  local name="$2"
  [[ -f "$dir/$name.txt" || -f "$dir/$name.addon" || -f "$dir/manifest.txt" ]]
}

# Copy add-on directory contents while excluding nested tests/.
copy_addon_dir() {
  local src="$1"
  local dest="$2"
  mkdir -p "$dest"
  if command -v tar >/dev/null 2>&1; then
    tar -C "$src" --exclude='./tests' --exclude='./tests/*' -cf - . | tar -C "$dest" -xf -
  else
    cp -a "$src"/. "$dest/"
    rm -rf "$dest/tests"
  fi
}

# Remove live files under $dest that have no counterpart under $src.
# When $exclude_tests == 1, any live files under tests/ are also treated as orphans.
# Requires a valid manifest in $dest so we never prune a wrong/empty destination.
prune_orphans() {
  local name="$1"
  local src="$2"
  local dest="$3"
  local exclude_tests="${4:-0}"
  local removed=0

  if [[ ! -d "$dest" ]]; then
    log_warn "prune skip ${name}: dest missing"
    return 0
  fi
  if ! has_manifest "$dest" "$name"; then
    MOCHA_WARN=1
    log_warn "prune refused ${name}: no manifest in dest (${dest})"
    return 0
  fi

  while IFS= read -r -d '' live_file; do
    local rel="${live_file#"$dest"/}"
    if [[ "$exclude_tests" == "1" && ( "$rel" == tests/* || "$rel" == "tests" ) ]]; then
      log "${C_YELLOW}prune${C_RST} ${C_SUB}${name}/${rel}${C_RST}"
      rm -f "$live_file"
      removed=$((removed + 1))
      continue
    fi
    if [[ ! -e "$src/$rel" ]]; then
      log "${C_YELLOW}prune${C_RST} ${C_SUB}${name}/${rel}${C_RST}"
      rm -f "$live_file"
      removed=$((removed + 1))
    fi
  done < <(find "$dest" -type f -print0)

  # Clean up empty directories (e.g., nested tests/) after removing orphan files.
  find "$dest" -depth -type d -empty -delete

  if ((removed > 0)); then
    log_ok "pruned ${C_PEACH}${removed}${C_RST} ${C_SUB}orphan(s) from ${name}${C_RST}"
  fi
}

# Safely remove a repo-managed directory excluded by the current deployment mode.
remove_managed_dir() {
  local name="$1"
  local dest="$2"

  if [[ -z "$name" || "$name" == */* || "$name" == ".." || "$name" == "." ]]; then
    MOCHA_WARN=1
    log_warn "remove refused: unsafe name (${name})"
    return 0
  fi
  if [[ "$dest" != "$DEST_ROOT/$name" ]]; then
    MOCHA_WARN=1
    log_warn "remove refused ${name}: unexpected path (${dest})"
    return 0
  fi
  if [[ ! -d "$dest" ]]; then
    return 0
  fi
  if ! has_manifest "$dest" "$name"; then
    MOCHA_WARN=1
    log_warn "remove refused ${name}: no manifest in dest (${dest})"
    return 0
  fi
  log "${C_YELLOW}prune${C_RST} ${C_SUB}${name} (excluded)${C_RST}"
  rm -rf "$dest"
}

cd "$REPO"

mode_label="Full BasaTools"
if ((STANDALONE_ONLY)); then
  mode_label="Standalone & libs"
fi
if ((WITH_TESTS)); then
  mode_label="${mode_label} (debug + tests)"
else
  mode_label="${mode_label} (non-debug)"
fi

mocha_begin "Deploy: ${mode_label}" \
  "repo add-ons → ${DEST_ROOT}"

trap 'rc=$?; mocha_finish "${rc}"; exit "${rc}"' EXIT

if ((PRUNE)); then
  log "${C_LAVENDER}prune enabled${C_RST} ${C_SUB}(--prune / DEPLOY_PRUNE=1)${C_RST}"
  for legacy in "${LEGACY_MANAGED_DIRS[@]}"; do
    remove_managed_dir "$legacy" "$DEST_ROOT/$legacy"
  done
fi

copied=0
for dir in */; do
  name="${dir%/}"
  skip_member "$name" && continue
  # ESO addon manifest should match folder name: <AddonName>.txt or .addon.
  # Keep manifest.txt fallback for older local folders.
  has_manifest "$name" "$name" || continue

  if ((STANDALONE_ONLY)) && [[ "$name" == "BasaTools" ]]; then
    if ((PRUNE)); then
      remove_managed_dir "BasaTools" "$DEST_ROOT/BasaTools"
      if [[ -d "$name/tests" ]]; then
        for test_manifest in "$name"/tests/*_Tests.txt; do
          [[ -f "$test_manifest" ]] || continue
          suite_name="$(basename "$test_manifest" .txt)"
          remove_managed_dir "$suite_name" "$DEST_ROOT/$suite_name"
        done
      fi
    fi
    continue
  fi

  dest="$DEST_ROOT/$name"
  log "${C_PEACH}${name}${C_RST} ${C_SUB}→ ${dest}${C_RST}"
  copy_addon_dir "$REPO/$name" "$dest"
  if ((PRUNE)); then
    prune_orphans "$name" "$REPO/$name" "$dest" 1
  fi
  log_ok "${name}"
  copied=$((copied + 1))

  if [[ -d "$name/tests" ]]; then
    for test_manifest in "$name"/tests/*_Tests.txt; do
      [[ -f "$test_manifest" ]] || continue
      suite_name="$(basename "$test_manifest" .txt)"
      test_dest="$DEST_ROOT/$suite_name"
      if ((WITH_TESTS)); then
        log "${C_LAVENDER}${suite_name}${C_RST} ${C_SUB}→ ${test_dest} (test suite)${C_RST}"
        mkdir -p "$test_dest"
        cp -a "$name/tests"/. "$test_dest/"
        if ((PRUNE)); then
          prune_orphans "$suite_name" "$REPO/$name/tests" "$test_dest" 0
        fi
        log_ok "${suite_name}"
        copied=$((copied + 1))
      elif ((PRUNE)); then
        remove_managed_dir "$suite_name" "$test_dest"
      fi
    done
  fi
done

if [[ -d "$REPO/.shared/tools/Taneth" && -f "$REPO/.shared/tools/Taneth/Taneth.addon" ]]; then
  taneth_dest="$DEST_ROOT/Taneth"
  if ((WITH_TESTS)); then
    log "${C_LAVENDER}Taneth${C_RST} ${C_SUB}→ ${taneth_dest} (test runner)${C_RST}"
    mkdir -p "$taneth_dest"
    cp -a "$REPO/.shared/tools/Taneth"/. "$taneth_dest/"
    if ((PRUNE)); then
      prune_orphans "Taneth" "$REPO/.shared/tools/Taneth" "$taneth_dest" 0
    fi
    sed -i \
      -e 's/@VERSION_NUMBER@/2.0.2/g' \
      -e 's/@BUILD_NUMBER@/91/g' \
      -e 's/@API_VERSION@/101050 101051/g' \
      "$taneth_dest/Taneth.addon"
    log_ok "Taneth"
    copied=$((copied + 1))
  elif ((PRUNE)); then
    remove_managed_dir "Taneth" "$taneth_dest"
  fi
fi

if ((copied == 0)); then
  MOCHA_WARN=1
  log_warn "no add-ons with valid manifests"
else
  log_ok "${C_PEACH}${copied}${C_RST} ${C_SUB}add-on(s) copied${C_RST}"
fi
