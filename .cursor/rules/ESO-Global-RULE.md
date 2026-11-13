---
description: ESO-Addons repo overview — layout, LuaLS stubs, lint-every-task
alwaysApply: true
---

## Purpose

This repository is a collection of **[Elder Scrolls Online](https://www.elderscrollsonline.com/)** (**ESO**) add-ons. **ESO** means *Elder Scrolls Online*.

## Layout

- Each **immediate child directory** of the repo root whose contents constitute one installable add-on is **one individual ESO add-on**. The manifest file **must** be named **`AddonFolderName.txt`** inside that folder (same name as the folder, e.g. [`LibScanner/LibScanner.txt`](../../LibScanner/LibScanner.txt)); the game **does not** load `manifest.txt` or other arbitrary names, so the add-on will not appear in the in-game list or run its Lua/XML.
- Deploy/copy scripts should treat **`AddonFolder/AddonFolder.txt`** as the canonical manifest (optional `manifest.txt` in-repo is **non-runtime** legacy only—not what the client loads).
- Shared editor/LSP assets live under `.shared/` (not an add-on).

## Lua language server (Sumneko + FlatBadger)

IDE **Problems** are **Sumneko LuaLS** diagnostics (`sumneko.lua`), not Selene/Luacheck. ESO injects many globals at runtime; local analysis uses EmmyLua libraries:

- **Prefix (wins on conflict):** [`.shared/eso-api-stubs/eso_api_prefix.lua`](../../.shared/eso-api-stubs/eso_api_prefix.lua)
- **Breadth:** vendored **FlatBadger** [`.shared/eso-api/library`](../../.shared/eso-api/library)
- Config: [`.luarc.json`](../../.luarc.json) (mirror [`.vscode/settings.json`](../../.vscode/settings.json))

**Docs:** [`docs/eso-lua-api.md`](../../docs/eso-lua-api.md). **Skill:** `eso-lua-devtools`. **Rule detail:** [`ESO-LuaAPI-RULE.md`](ESO-LuaAPI-RULE.md).

Do **not** regenerate from UESP; if a symbol is missing, add it to the prefix (or `diagnostics.globals` for XML / optional libs). Do **not** switch primary analyzer without updating that doc, the skill, and these rules.

Add-on-specific conventions belong in per-add-on Cursor rules (for example [`ESO-Libscan-RULE.md`](ESO-Libscan-RULE.md), [`ESO-WritMatch-RULE.md`](ESO-WritMatch-RULE.md), [`ESO-BasaTools-RULE.md`](ESO-BasaTools-RULE.md)).

## Linting (required for every task)

As part of **every** task—before considering the work finished—**check the code and config you touched for linter / diagnostic errors** and resolve them (or explicitly justify any intentional exception in the task outcome).

- **Lua:** Sumneko LuaLS diagnostics on changed `.lua` files (and ensure [`.luarc.json`](../../.luarc.json) still matches how the project is meant to analyze add-on code; keep settings.json in sync).
- **Other:** Use the appropriate linter or schema validation for the file types you edited (for example JSON / JSONC under [`.vscode/`](../../.vscode/), Markdown if your toolchain reports issues).

Do not stop at “it looks fine”; run or consult whatever lint/diagnostic pass your environment provides (e.g. IDE **Problems** / `read_lints` on edited paths) and leave the workspace clean of new errors introduced by the task.
