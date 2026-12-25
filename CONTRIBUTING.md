# Contributing

Thanks for helping improve **ESO-Addons**! Every standalone add-on folder in this repository is packaged independently for ESOUI / Minion with zero bundled third-party libraries.

## Development Setup

1. **Editor:** VS Code with the **Sumneko Lua** extension (`sumneko.lua`, see `.vscode/extensions.json`).
2. **ESO API IntelliSense:** Already configured in `.luarc.json` and `.vscode/settings.json` using `.shared/eso-api-stubs/eso_api_prefix.lua` (overrides) and `.shared/eso-api/library/` (FlatBadger). Never edit FlatBadger files directly — put verified fixes in the prefix file instead. See [docs/eso-lua-api.md](docs/eso-lua-api.md).
3. **Offline Test Runner:** Install ESOLua and the ESOUI reference tree once (Taneth is vendored under `.shared/tools/Taneth/`):
   ```bash
   scripts/setup_test_tools.sh
   scripts/run_tests.sh
   ```

## Conventions

- **Manifests:** `<AddonFolder>/<AddonFolder>.txt` must match the folder name. Bump `## Version` and monotonic integer `## AddOnVersion` only for add-ons you change.
- **Standalone Integrity:** `PortAuthority`, `DungeonDash`, `MaterialWorld`, and `LibLootTracker` must run with zero dependency on `BasaTools` and never bundle third-party libraries.
- **Single-UI Definitions:**
  - `PortAuthority` / `DungeonDash` share one `GetLamOptions()` table across `LibAddonMenu-2.0` and `BasaToolsOptionsHost`.
  - `MaterialWorld` shares one virtual XML panel (`MaterialWorldPanel`) across its standalone window and `BasaTools`.
- **Localization:** Add or override strings in `<Addon>/lang/<language>.lua` (loaded after `lang/en.lua`).
- **Config Sync:** When adding a runtime global or optional library, update both `.luarc.json` and `.vscode/settings.json`.

## Packaging & Testing

Before opening a PR:

```bash
find PortAuthority DungeonDash MaterialWorld LibLootTracker BasaTools -name '*.lua' -print0 | xargs -0 -n1 luac -p
python3 -c 'import glob, xml.etree.ElementTree as ET; [ET.parse(f) for f in glob.glob("*/*.xml")]; print("All XML valid")'
python3 -c 'import json; [json.load(open(f)) for f in [".luarc.json", ".vscode/settings.json", ".vscode/tasks.json", ".vscode/extensions.json"]]; print("All JSON valid")'
scripts/run_tests.sh
scripts/package_addon.sh --all
```

Test standalone add-ons in-game with `BasaTools` **disabled** first (using `Deploy: Standalone & libs`), then optionally with `BasaTools` **enabled** if your change affects host integration.

## Local Deploy (`ESO_ADDONS_DIR`)

Copy add-ons into your local ESO `live/AddOns/` folder with:

```bash
scripts/deploy_steam_eso_addons.sh --prune
```

The default destination on Linux is the Steam Proton path (`~/.steam/steam/steamapps/compatdata/306130/pfx/drive_c/users/steamuser/Documents/Elder Scrolls Online/live/AddOns`). To target Windows, macOS, or a non-Steam Linux path — including from VS Code `Ctrl+Shift+B` build tasks — set the `ESO_ADDONS_DIR` environment variable before launching VS Code or running the script:

- **Linux (non-Steam / Lutris):** `export ESO_ADDONS_DIR="$HOME/Games/ESO/live/AddOns"`
- **macOS:** `export ESO_ADDONS_DIR="$HOME/Documents/Elder Scrolls Online/live/AddOns"`
- **Windows (Git Bash / PowerShell):** `ESO_ADDONS_DIR="C:/Users/<you>/Documents/Elder Scrolls Online/live/AddOns"`
