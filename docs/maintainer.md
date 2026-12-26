# Maintainer notes

Technical notes for developing, testing, and releasing add-ons in this repository. Player-facing docs live in [README.md](../README.md) and contributor setup lives in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Repository layout

| Path | Role |
| :--- | :--- |
| `PortAuthority/`, `DungeonDash/`, `MaterialWorld/` | Standalone publishable ESO user add-ons |
| `LibLootTracker/` | Shared loot/mail tracking library (`## IsLibrary: true`) |
| `BasaTools/` | Personal test harness & control panel (Tweaks, WritMatch, LootTrack, SalesRank) + optional host tabs |
| `assets/` | Screenshot stubs & ESOUI media guide (`assets/README.md`) — never included in add-on zips |
| `.shared/` | Vendored Taneth + FlatBadger ESO API stubs & overrides (not an add-on) |
| `scripts/` | Standalone packaging, local deploy, offline Taneth tests, offline add-on/SavedVariables audit CLI, API stub refresh |
| `.vscode/` | Editor tasks (`Ctrl+Shift+B` deploy & package pickers), settings mirror, recommended Lua extension |

## Versions & releases

Each publishable add-on defines its own `## Version` and monotonic integer `## AddOnVersion` in `<Addon>/<Addon>.txt`.

1. Bump **only** add-ons that changed. Keep `## AddOnVersion` monotonically increasing (`MMmmpp`, e.g., `1.4.0` → `10400`).
2. Package a single ESOUI zip:
   ```bash
   scripts/package_addon.sh PortAuthority
   ```
   Output: `dist/PortAuthority-v1.0.0.zip` (sole top-level directory `PortAuthority/`, excludes `tests/`, `libs/`, and `assets/`, includes `PortAuthority/LICENSE`, and runs an automated check confirming zero bundled third-party libraries).
3. Package all publishable add-ons:
   ```bash
   scripts/package_addon.sh --all
   ```
4. Tagging and pushing triggers [`.github/workflows/release.yml`](../.github/workflows/release.yml):
   - Per-addon tag (e.g. `PortAuthority-v1.0.0`) publishes that single zip.
   - Repo tag (e.g. `v2.0.0`) packages and attaches all standalone zips.

## Local deploy

[`scripts/deploy_steam_eso_addons.sh`](../scripts/deploy_steam_eso_addons.sh) and `.vscode/tasks.json` (`Ctrl+Shift+B`) support 4 pruning deploy modes:

1. `Deploy: Full BasaTools (debug + tests)` — `--prune --with-tests`
2. `Deploy: Full BasaTools (non-debug)` — `--prune`
3. `Deploy: Standalone & libs (debug + tests)` — `--standalone-only --prune --with-tests`
4. `Deploy: Standalone & libs (non-debug)` — `--standalone-only --prune`

Override the destination path via `ESO_ADDONS_DIR` (inherited by VS Code build tasks; defaults to Steam Proton on Linux, with standard Documents fallbacks on macOS/Windows).

## Offline tests & add-on audit

```bash
scripts/setup_test_tools.sh   # one-time download of ESOLua + ESOUI reference
scripts/run_tests.sh          # runs all 6 test manifests / 8 Taneth suites
python3 -m unittest discover -s scripts/tests -v
```

Run the read-only offline audit against your local ESO `live/AddOns` and `live/SavedVariables` directories (honors `ESO_ADDONS_DIR`) to spot unused libraries, broken required dependencies, misplaced nested folders, and orphaned/bloated SavedVariables:

```bash
python3 scripts/audit_addons.py            # full report (use --show-used or --json as needed)
```

## Lua language server / FlatBadger

IDE **Problems** come from **Sumneko LuaLS** (`sumneko.lua`). Refresh FlatBadger stubs after major ESO patches:

```bash
scripts/update_eso_api.sh --check
scripts/update_eso_api.sh
```

See [eso-lua-api.md](eso-lua-api.md) for details.
