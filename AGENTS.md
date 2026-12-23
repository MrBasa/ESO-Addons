# AGENTS.md

Contributor and AI-agent guide for **ESO-Addons** — a collection of standalone [Elder Scrolls Online](https://www.elderscrollsonline.com/) (ESO) add-ons plus the optional `BasaTools` control panel.

## Repository Layout

Each top-level add-on folder is an independently installable ESO add-on. The manifest file **must** match the folder name (`<Folder>/<Folder>.txt`):

- `PortAuthority/` — Favorite wayshrines, houses, housing links & Travel to Quest Objective (`DependsOn: LibAddonMenu-2.0>=38 LibCustomMenu`).
- `DungeonDash/` — Veteran Dungeon & Trial speedrun countdown HUD + general timer/stopwatch (`DependsOn: LibAddonMenu-2.0>=38`).
- `MaterialWorld/` — Daily crafting material, survey, hireling mail & master writ tracker (`DependsOn: LibDataEncode LibLootTracker`).
- `LibScanner/` — Enabled add-on dependency & version scanner (optional `LibAddonMenu-2.0`).
- `LibLootTracker/` — Deterministic loot & mail tracking library (`## IsLibrary: true`).
- `BasaTools/` — Self-contained hub consolidating UI **Tweaks**, **WritMatch**, and **LootTrack**, plus optional dynamic tabs for the four standalone add-ons.

## Architecture Contracts

- **Zero circular dependencies:** Standalone add-ons (`PortAuthority`, `DungeonDash`, `MaterialWorld`, `LibScanner`) must never depend on `BasaTools`. `BasaTools` lists them in `## OptionalDependsOn` and detects them lazily.
- **Single-UI rule:**
  - `PortAuthority` and `DungeonDash` define their settings **once** via `GetLamOptions()`, rendered natively by `LibAddonMenu-2.0` and dynamically by `BasaTools/BasaToolsOptionsHost.lua`.
  - `MaterialWorld` and `LibScanner` define **one** virtual XML panel (`MaterialWorldPanel`, `LibScannerPanel`) mounted either inside their own standalone window or inside a `BasaTools` tab.
- **Lua 5.1 & XML rules:**
  - Target Lua 5.1 (ESO runtime).
  - XML buttons use `<OnClicked>`, never `<OnClick>`. Do not call Lua from XML `OnInitialized`.
  - Guard top-level globals (`EVENT_MANAGER`, `SLASH_COMMANDS`, `WINDOW_MANAGER`) when loading add-ons under headless `ESOLua` / Taneth.

## Editor Stubs (LuaLS)

Diagnostics use **Sumneko LuaLS** (`sumneko.lua`) with:
1. Prefix overrides: `.shared/eso-api-stubs/eso_api_prefix.lua` (wins on conflict)
2. Vendored FlatBadger API library: `.shared/eso-api/library/`

Keep `.luarc.json` and `.vscode/settings.json` (`diagnostics.globals` / `Lua.diagnostics.globals`) in sync. See `docs/eso-lua-api.md`.

## Verification Commands

```bash
# Lua syntax check
find PortAuthority DungeonDash MaterialWorld LibScanner LibLootTracker BasaTools -name '*.lua' -print0 | xargs -0 -n1 luac -p

# XML & JSON validation
python3 -c 'import glob, xml.etree.ElementTree as ET; [ET.parse(f) for f in glob.glob("*/*.xml")]; print("All XML valid")'
python3 -c 'import json; [json.load(open(f)) for f in [".luarc.json", ".vscode/settings.json", ".vscode/tasks.json", ".vscode/extensions.json"]]; print("All JSON valid")'

# Offline Taneth unit tests
scripts/run_tests.sh

# Build standalone ESOUI release zips
scripts/package_addon.sh --all
```
