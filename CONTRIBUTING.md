# Contributing

Thanks for helping improve **ESO-Addons**! Every top-level add-on folder in this repository is packaged independently for ESOUI / Minion.

## Development Setup

1. **Editor:** VS Code with the **Sumneko Lua** extension (`sumneko.lua`, see `.vscode/extensions.json`).
2. **ESO API IntelliSense:** Already configured in `.luarc.json` and `.vscode/settings.json` using `.shared/eso-api-stubs/eso_api_prefix.lua` (overrides) and `.shared/eso-api/library/` (FlatBadger). Never edit FlatBadger files directly—put verified fixes in the prefix file instead. See [docs/eso-lua-api.md](docs/eso-lua-api.md).
3. **Offline Test Runner:** Install ESOLua, Taneth, and the ESOUI reference tree once:
   ```bash
   scripts/setup_test_tools.sh
   scripts/run_tests.sh
   ```

## Conventions

- **Manifests:** `<AddonFolder>/<AddonFolder>.txt` must match the folder name. Bump `## Version` and monotonic integer `## AddOnVersion` only for add-ons you change.
- **Standalone Integrity:** `PortAuthority`, `DungeonDash`, `MaterialWorld`, and `LibScanner` must run with zero dependency on `BasaTools`.
- **Single-UI Definitions:**
  - `PortAuthority` / `DungeonDash` share one `GetLamOptions()` table across `LibAddonMenu-2.0` and `BasaToolsOptionsHost`.
  - `MaterialWorld` / `LibScanner` share one virtual XML panel across their standalone window and `BasaTools`.
- **Localization:** Add or override strings in `<Addon>/lang/<language>.lua` (loaded after `lang/en.lua`).
- **Config Sync:** When adding a runtime global or optional library, update both `.luarc.json` and `.vscode/settings.json`.

## Packaging & Testing

Before opening a PR:

```bash
find PortAuthority DungeonDash MaterialWorld LibScanner LibLootTracker BasaTools -name '*.lua' -print0 | xargs -0 -n1 luac -p
python3 -c 'import glob, xml.etree.ElementTree as ET; [ET.parse(f) for f in glob.glob("*/*.xml")]; print("All XML valid")'
python3 -c 'import json; [json.load(open(f)) for f in [".luarc.json", ".vscode/settings.json", ".vscode/tasks.json", ".vscode/extensions.json"]]; print("All JSON valid")'
scripts/run_tests.sh
scripts/package_addon.sh --all
```

Test standalone add-ons in-game with `BasaTools` **disabled** first, then optionally with `BasaTools` **enabled** if your change affects host integration.

## Local Deploy

Copy add-ons into your local Steam Proton ESO `live/AddOns/` folder with:

```bash
scripts/deploy_steam_eso_addons.sh
```

Override the target path with `ESO_ADDONS_DIR=/path/to/live/AddOns`.
