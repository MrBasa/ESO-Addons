# AGENTS.md

Contributor and AI-agent guide for **ESO-Addons** — a collection of standalone [Elder Scrolls Online](https://www.elderscrollsonline.com/) (ESO) add-ons by **MrBasa**, plus the optional `BasaTools` personal test harness and tweaks hub.

## Repository Layout

Each top-level add-on folder is an independently installable ESO add-on. The manifest file **must** match the folder name (`<Folder>/<Folder>.txt`), while `## Title` uses human-friendly spaced display names for user-facing add-ons:

- `PortAuthority/` (**Port Authority**) — Favorite wayshrines, houses, housing links & Travel to Quest Objective (`DependsOn: LibAddonMenu-2.0>=38 LibCustomMenu`).
- `DungeonDash/` (**Dungeon Dash**) — Veteran Dungeon & Trial speedrun countdown HUD + general timer/stopwatch (`DependsOn: LibAddonMenu-2.0>=38`).
- `MaterialWorld/` (**Material World**) — Daily crafting material, survey, hireling mail & master writ tracker with Inventory/Craft Bag footer button and keybind (`DependsOn: LibDataEncode LibLootTracker>=10400`).
- `LibLootTracker/` (`LibLootTracker`) — Deterministic loot & mail tracking library (`## IsLibrary: true`).
- `BasaTools/` — Personal test harness and control panel consolidating UI **Tweaks**, **WritMatch**, **LootTrack**, and **SalesRank**, plus optional dynamic tabs and hot-pink (`#FF69B4`) title tinting for the three standalone user add-ons.
- `assets/` — Repository-root screenshot stubs and ESOUI media descriptions (excluded from packaged add-on zips).

## Architecture Contracts

- **Zero circular dependencies:** Standalone add-ons (`PortAuthority`, `DungeonDash`, `MaterialWorld`, `LibLootTracker`) must never depend on `BasaTools`. `BasaTools` lists them in `## OptionalDependsOn` and detects them lazily.
- **No bundled external libraries:** Standalone zips built by `scripts/package_addon.sh` must never include third-party libraries or `tests/`.
- **Single-UI rule:**
  - `PortAuthority` and `DungeonDash` define their settings **once** via `GetLamOptions()`, rendered natively by `LibAddonMenu-2.0` and dynamically by `BasaTools/BasaToolsOptionsHost.lua`.
  - `MaterialWorld` defines **one** virtual XML panel (`MaterialWorldPanel`) mounted either inside its standalone `MaterialWorldWindow` or inside a `BasaTools` tab.
- **Lua 5.1 & XML rules:**
  - Target Lua 5.1 (ESO runtime).
  - XML buttons use `<OnClicked>`, never `<OnClick>`. Do not call Lua from XML `OnInitialized`.
  - Guard top-level globals (`EVENT_MANAGER`, `SLASH_COMMANDS`, `WINDOW_MANAGER`, `SCENE_MANAGER`) when loading add-ons under headless `ESOLua` / Taneth.

## Editor Stubs (LuaLS)

Diagnostics use **Sumneko LuaLS** (`sumneko.lua`) with:
1. Prefix overrides: `.shared/eso-api-stubs/eso_api_prefix.lua` (wins on conflict)
2. Vendored FlatBadger API library: `.shared/eso-api/library/`

Keep `.luarc.json` and `.vscode/settings.json` (`diagnostics.globals` / `Lua.diagnostics.globals`) in sync. See `docs/eso-lua-api.md`.

## Verification Commands

```bash
# Lua syntax check
find PortAuthority DungeonDash MaterialWorld LibLootTracker BasaTools -name '*.lua' -print0 | xargs -0 -n1 luac -p

# XML & JSON validation
python3 -c 'import glob, xml.etree.ElementTree as ET; [ET.parse(f) for f in glob.glob("*/*.xml")]; print("All XML valid")'
python3 -c 'import json; [json.load(open(f)) for f in [".luarc.json", ".vscode/settings.json", ".vscode/tasks.json", ".vscode/extensions.json"]]; print("All JSON valid")'

# Offline Taneth unit tests (8 suites)
scripts/run_tests.sh

# Offline add-on/SavedVariables audit CLI unit tests
python3 -m unittest discover -s scripts/tests -v

# Build & verify standalone ESOUI release zips
scripts/package_addon.sh --all
```
