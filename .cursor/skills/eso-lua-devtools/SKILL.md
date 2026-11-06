---
name: eso-lua-devtools
description: >-
  ESO-Addons LuaLS / FlatBadger EmmyLua stubs: IDE Problems, undefined-global,
  .luarc.json, eso-api refresh (update_eso_api), prefix vs vendor, diagnostics.globals.
  Use when working on Lua diagnostics, ESO API stubs, or Sumneko Lua language server config.
---

# ESO Lua editor tooling

Read **[docs/eso-lua-api.md](../../../docs/eso-lua-api.md)** first for the full procedure. This skill is the short agent contract.

## Stack (do not rediscover)

| Piece | Fact |
|-------|------|
| Analyzer | **Sumneko LuaLS** (`sumneko.lua`) — LSP + diagnostics in Problems, **not** Selene/Luacheck |
| Config | [`.luarc.json`](../../../.luarc.json) primary; mirror [`.vscode/settings.json`](../../../.vscode/settings.json) (`Lua.*`) |
| Prefix (wins) | [`.shared/eso-api-stubs/eso_api_prefix.lua`](../../../.shared/eso-api-stubs/eso_api_prefix.lua) |
| Breadth | Vendored **FlatBadger** [`.shared/eso-api/library`](../../../.shared/eso-api/library) — pin in `SOURCE.txt` |
| Refresh | `scripts/update_eso_api.sh` (`--check` / default / `--from-zip`); tasks **update:eso-api** |

## Contract

1. **Prefix wins** on conflict. Before unpacking multi-return ESO APIs (especially AddOnManager), read the prefix.
2. **Never** edit FlatBadger under `.shared/eso-api/` to fix signatures — next refresh overwrites. Missing/wrong symbols → **prefix** (or `diagnostics.globals` for XML / optional libs).
3. **Never** revive UESP / `generate_eso_api_stubs` / `esoapi.uesp.net`.
4. When changing globals or diagnostic disables, update **both** `.luarc.json` and `.vscode/settings.json`.
5. Do **not** switch primary analyzer (EmmyLua LS, Selene-as-primary, Luacheck) without updating `docs/eso-lua-api.md`, this skill, and `ESO-LuaAPI` / `ESO-Global` rules.
6. Prefer stub + config hygiene over mass-annotating add-on Lua for FlatBadger enum noise.

## Before finishing Lua / stub work

Check LuaLS diagnostics on files you touched (IDE Problems / `read_lints`). Leave no new undefined-global / broken-config issues. See linting requirement in [`ESO-Global-RULE.md`](../../rules/ESO-Global-RULE.md).

## Related rules

- [`ESO-LuaAPI-RULE.md`](../../rules/ESO-LuaAPI-RULE.md) — agent stub contract
- [`ESO-Global-RULE.md`](../../rules/ESO-Global-RULE.md) — layout + lint-every-task
