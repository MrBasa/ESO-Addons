# Maintainer notes

Technical notes for developing, testing, and releasing add-ons in this repository. Player-facing docs live in [README.md](../README.md) and contributor setup lives in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Repository layout

| Path | Role |
| :--- | :--- |
| `PortAuthority/`, `DungeonDash/`, `MaterialWorld/`, `LibScanner/` | Standalone publishable ESO add-ons |
| `LibLootTracker/` | Shared loot/mail tracking library (`## IsLibrary: true`) |
| `BasaTools/` | Self-contained control panel (Tweaks, WritMatch, LootTrack) + optional host tabs |
| `.shared/` | LuaLS / FlatBadger ESO API stubs (not an add-on) |
| `scripts/` | Standalone packaging, local deploy, offline Taneth tests, TSV merge, API stub refresh |
| `.vscode/` | Editor tasks, settings mirror, recommended Lua extension |

## Versions & releases

Each add-on defines its own `## Version` and monotonic integer `## AddOnVersion` in `<Addon>/<Addon>.txt`.

1. Bump **only** add-ons that changed. Keep `## AddOnVersion` monotonically increasing.
2. Package a single ESOUI zip:
   ```bash
   scripts/package_addon.sh PortAuthority
   ```
   Output: `dist/PortAuthority-v1.0.0.zip` (sole top-level directory `PortAuthority/`, excludes `tests/`, includes `PortAuthority/LICENSE`).
3. Package all publishable add-ons:
   ```bash
   scripts/package_addon.sh --all
   ```
4. Tagging and pushing triggers [`.github/workflows/release.yml`](../.github/workflows/release.yml):
   - Per-addon tag (e.g. `PortAuthority-v1.0.0`) publishes that single zip.
   - Repo tag (e.g. `v2.0.0`) packages and attaches all standalone zips.

## Local deploy

[`scripts/deploy_steam_eso_addons.sh`](../scripts/deploy_steam_eso_addons.sh) copies repo add-on folders into a local `AddOns` tree (`cp -a`; additive by default). Override the destination with `ESO_ADDONS_DIR`. Pass `--prune` (or `DEPLOY_PRUNE=1`) to remove stale files inside deployed folders.

## Offline tests

```bash
scripts/setup_test_tools.sh   # one-time download of ESOLua + ESOUI reference
scripts/run_tests.sh          # runs LibLootTracker + BasaTools LootTrack Taneth suites
```

## Lua language server / FlatBadger

IDE **Problems** come from **Sumneko LuaLS** (`sumneko.lua`). Refresh FlatBadger stubs after major ESO patches:

```bash
scripts/update_eso_api.sh --check
scripts/update_eso_api.sh
```

See [eso-lua-api.md](eso-lua-api.md) for details.
