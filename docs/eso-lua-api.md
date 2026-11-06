# LuaLS, FlatBadger, and ESO API stubs

Editor tooling for this repo’s Elder Scrolls Online (ESO) add-on Lua. Stubs improve completions and diagnostics in Cursor / VS Code; they are **not** a runtime substitute for the game.

Maintainer packaging / deploy notes: [maintainer.md](maintainer.md). Agent entry: skill **eso-lua-devtools** (`.cursor/skills/eso-lua-devtools/`).

## LuaLS vs a linter

**Sumneko Lua Language Server (LuaLS)** — VS Code / Cursor extension `sumneko.lua` — is an **LSP** (Language Server Protocol) server. It provides completions, hover, go-to-definition, EmmyLua typing, **and** diagnostics that appear in the IDE **Problems** view.

Those diagnostics *look* like linter output, but LuaLS is not the same class of tool as **Selene** or **Luacheck** (CLI / static linters without this repo’s EmmyLua ESO library).

**Problems in this project = LuaLS diagnostics**, driven by:

1. [`.luarc.json`](../.luarc.json) (primary) and mirrored [`.vscode/settings.json`](../.vscode/settings.json) (`Lua.*` keys)
2. Hand **prefix** + vendored **FlatBadger** libraries under [`.shared/`](../.shared/)

Recommended extension: see [`.vscode/extensions.json`](../.vscode/extensions.json).

## Why we stay on Sumneko

| Tool | Role | This repo |
|------|------|-----------|
| **Sumneko LuaLS** | Full IDE LSP + diagnostics; EmmyLua libraries | **Keep.** FlatBadger is built for this stack. |
| EmmyLua Analyzer (`emmylua_ls`) | Alternate Rust LSP | Possible later; not worth migrating while FlatBadger + LuaLS work. |
| Selene | Fast modern linter | Optional **complement** (e.g. CI) only — not a FlatBadger replacement. |
| Luacheck | Older globals/unused linter | Do not adopt. |

Do **not** switch the primary analyzer without updating this doc, the **eso-lua-devtools** skill, and the Cursor rules that point here.

## Two stub layers

Listed in this order in `.luarc.json` / settings (`workspace.library`). **Prefix wins on conflict.**

| Layer | Path | Role |
|-------|------|------|
| **Prefix** | [`.shared/eso-api-stubs/eso_api_prefix.lua`](../.shared/eso-api-stubs/eso_api_prefix.lua) | Small hand EmmyLua file: live-checked arities (e.g. AddOnManager six-return `GetAddOnInfo` / `GetAddOnDependencyInfo`), plus symbols FlatBadger is missing that we actually call. |
| **FlatBadger** | [`.shared/eso-api/library/`](../.shared/eso-api/library/) | Breadth + constant values (`CRAFTING_TYPE_*`, events, classes, …). |

**FlatBadger** is the upstream package [eso-api](https://github.com/Flat-Badger-1971/eso-api), published on ESOUI as [info4074 — ESO lua API intellisense for Visual Studio Code](https://www.esoui.com/downloads/info4074-ESOluaAPIintellisenseforVisualStudioCode.html). Zip names look like `eso-api-update-51.zip`.

Pinned package in-tree: [`.shared/eso-api/SOURCE.txt`](../.shared/eso-api/SOURCE.txt).

### Rules of thumb

- **Never edit FlatBadger files in place** to “fix” a signature — the next `update_eso_api.sh` overwrite would wipe it. Put overrides in the **prefix**.
- **Never** regenerate stubs from UESP / `esoapi.uesp.net`. There is no UESP generator in this repo; do not add one.
- If a live client or installed reference add-on (LibDebugLogger, WritWorthy, …) disagrees with FlatBadger on arity, update the **prefix**.
- Game `## APIVersion:` in add-on manifests may be newer than the vendored FlatBadger tree — refresh FlatBadger after major patches (below).

Readable API docs for humans: **[ESOUI wiki](https://wiki.esoui.com/)**.

## Refreshing FlatBadger

From the ESO-Addons repo root:

```bash
scripts/update_eso_api.sh --check    # current vs latest on ESOUI; no write
scripts/update_eso_api.sh            # download latest zip, replace .shared/eso-api/
scripts/update_eso_api.sh --from-zip /path/to/eso-api-update-NN.zip   # offline
```

Or Cursor / VS Code tasks: **update:eso-api** and **update:eso-api (check only)**.

The script rewrites `SOURCE.txt`, refuses a package where `CRAFTING_TYPE_WOODWORKING` is `nil`, and **never** touches the prefix. After refresh, confirm `.luarc.json` still lists **prefix first**, then `./.shared/eso-api/library`.

Optional upstream load-time tradeoff: `library/zoclasses.lua` is large. To use the min cut, rename `zoclasses.lua` → `zoclasses.max` and `zoclasses.min` → `zoclasses.lua`.

## `diagnostics.globals` and optional libs

ESO creates many globals at runtime (XML top-level controls, optional libraries). Names that are not in FlatBadger / prefix need to be listed in **both**:

- `.luarc.json` → `diagnostics.globals`
- `.vscode/settings.json` → `Lua.diagnostics.globals`

Keep those two lists in sync whenever you change them. Typical entries: suite add-on tables (`BasaTools`, `MatLog`, …), XML controls (`BasaToolsWindow`, …), optional deps (`LibPrice`, `LibDataEncode`, `LibLazyCrafting`, `LLC_*`, …).

## Interpreting / quieting Problems

Common codes:

| Code | Usual cause | Preferred fix |
|------|-------------|---------------|
| `undefined-global` | Missing stub or missing `diagnostics.globals` entry | Add to prefix (ESO API) or globals list (XML / optional lib) |
| `undefined-field` | Weakly typed control / incomplete class stub | Prefix annotation or narrow local type — not a FlatBadger in-place edit |
| `param-type-mismatch` | FlatBadger enums (`BAG_*`, …) vs plain `integer` | Disabled in project config (FlatBadger’s own recommendation when using their library) |
| `inject-field` | Dynamic SavedVars / table fields | Often acceptable; do not mass-cast unless it blocks real work |
| `redundant-parameter` | Stub typed as 0-arg (e.g. fallback logger) | Fix EmmyLua / stub arity in our code or prefix |

Do **not** chase every type warning in application code. Prefer stub + config hygiene so Problems flag real missing APIs and typos.

`workspace.ignoreDir` should include `dist` (packaging output). FlatBadger’s vendored `config.json` is **not** auto-applied when we load the library via `workspace.library`; project disables live in `.luarc.json` / settings instead.
