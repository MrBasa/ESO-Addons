---
description: ESO API LuaLS stubs contract — prefix overrides, FlatBadger library, and pre-edit API signature verification.
alwaysApply: false
---

## Purpose

LuaLS / EmmyLua metadata for **Elder Scrolls Online (ESO)** add-on Lua. It improves diagnostics and completions in the editor; it is **not** a runtime substitute for the game.

**Human + refresh procedure:** [`docs/eso-lua-api.md`](../../docs/eso-lua-api.md). **Agent skill:** `eso-lua-devtools` (`.cursor/skills/eso-lua-devtools/`). Read those before rediscovering Problems / FlatBadger setup.

Two layers, in this order (do **not** run a second full API corpus beside FlatBadger):

1. **Prefix (wins on conflict)** — [`.shared/eso-api-stubs/eso_api_prefix.lua`](../../.shared/eso-api-stubs/eso_api_prefix.lua). Small, hand-written, live-checked arities we verified (AddOnManager six-return `GetAddOnInfo` / `GetAddOnDependencyInfo`, `EVENT_MANAGER`, `SLASH_COMMANDS`, `ZO_ScrollList_*`, plus symbols FlatBadger still misses).
2. **FlatBadger (breadth + constant values)** — [`.shared/eso-api/`](../../.shared/eso-api/) (`library/globals.lua`, `api.lua`, `classes.lua`, …). Vendored [eso-api](https://github.com/Flat-Badger-1971/eso-api) / [ESOUI info4074](https://www.esoui.com/downloads/info4074-ESOluaAPIintellisenseforVisualStudioCode.html). This is where `CRAFTING_TYPE_WOODWORKING = 6` (and the rest of the enum) comes from. Pin: [`.shared/eso-api/SOURCE.txt`](../../.shared/eso-api/SOURCE.txt).

## Agent contract

- Before unpacking multi-return ESO APIs (especially **Add-On Manager**) or adding/modifying ESO API calls, constants (`ITEMTYPE_*`, `INTERACTION_*`, `EVENT_*`), or hooks, **actively inspect** [`.shared/eso-api-stubs/eso_api_prefix.lua`](../../.shared/eso-api-stubs/eso_api_prefix.lua) and [`.shared/eso-api/library/`](../../.shared/eso-api/library/) (plus `.shared/tools/esoui/` if present) directly — do not rely on memory or `luac -p` alone, since `luac -p` checks syntax only and headless terminals may not have `lua-language-server` CLI on `PATH`. If you confirm the live client differs from FlatBadger, **update the prefix**. Do **not** “fix” FlatBadger in place; the next vendor refresh would overwrite it.
- The prefix is **not** generated. Update it only when live ESO or an installed reference add-on (LibDebugLogger, WritWorthy, etc.) disagrees — or when FlatBadger is missing a symbol we call.
- **Constants:** Use game globals `CRAFTING_TYPE_*`, or `GetString("SI_TRADESKILLTYPE", station)` / `SI_*` after checking [ESOUI wiki](https://wiki.esoui.com/) **and** an installed reference addon. **Never invent** station id maps from memory.
- If FlatBadger is **missing a symbol we hit**, add it to the **prefix**. Do **not** revive `scripts/generate_eso_api_stubs.py` or fetch `esoapi.uesp.net`.
- Refresh FlatBadger with `scripts/update_eso_api.sh` (see docs). Keep `.luarc.json` library order: **prefix, then FlatBadger**. Sync `.vscode/settings.json` when changing globals/disables.
- Primary analyzer stays **Sumneko LuaLS**. Do not switch without updating docs + skill + this rule.
- When you change this tooling or stubs, follow the **linting requirement** in [`ESO-Global-RULE.md`](ESO-Global-RULE.md).

## FlatBadger vs live (quick)

`AddOnManager:GetAddOnInfo` live pattern is commonly **six** returns (`name, title, author, description, enabled, state`). `GetAddOnDependencyInfo` sixth value is **`isLibrary`**, not optional-vs-required. Prefer wiki + live / reference add-ons over library annotations alone. Manifest `## APIVersion:` may be newer than the vendored FlatBadger tree.

## Local configuration

- [`.luarc.json`](../../.luarc.json) — `workspace.library` is **prefix, then FlatBadger** (Lua 5.1). `diagnostics.globals` for XML controls and optional libs.
- [`.vscode/settings.json`](../../.vscode/settings.json) — mirror (`Lua.*` keys).
