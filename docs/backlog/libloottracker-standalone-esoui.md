# Backlog Plan: Standalone `ESO-LibLootTracker` Repository & ESOUI Release

## Goal Description

Extract `LibLootTracker` from `ESO-Addons` into its own standalone GitHub repository (`MrBasa/ESO-LibLootTracker`, preserving git history), polish the library code, tests, CI, and release packaging, add community documentation (`README.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `LICENSE` with `MrBasa` copyright), replace vendor-specific agent rules with a single vendor-agnostic `AGENTS.md`, and submit `LibLootTracker` to **ESOUI** under **Libraries** (`https://www.esoui.com/downloads/index.php?cid=53`).

Once extracted, `LibLootTracker/` will be removed from `ESO-Addons`, and a multi-root `.code-workspace` will load `ESO-Addons` and `ESO-LibLootTracker` together so local Cursor/Antigravity rules and Steam deployment tasks continue working seamlessly.

---

## Key Decisions (Confirmed)

1. **Repo & Addon Naming:**
   - **GitHub repository & local directory:** `ESO-LibLootTracker` (`https://github.com/MrBasa/ESO-LibLootTracker`, `/home/mrbasa/Projects/ESO-LibLootTracker`) — clearly namespaces the repo as an ESO library on GitHub.
   - **In-game library, manifest, global, & ESOUI title:** `LibLootTracker` (`LibLootTracker.txt`, `LibLootTracker` global, `LibLootTracker/` folder inside release zip) — follows the universal ESO `Lib*` naming convention and preserves compatibility with `MatLog`, `LootTrackTest`, and `## DependsOn: LibLootTracker`.
2. **Repo Layout (Option A — Root-is-addon):**
   - `LibLootTracker.txt`, `LibLootTracker.lua`, `lang/`, `tests/` live at the repository root.
   - `scripts/package.sh` stages only runtime files into `LibLootTracker/` inside `dist/LibLootTracker-vX.Y.Z.zip`.
3. **Git History:**
   - Preserve `LibLootTracker/` commit history from `ESO-Addons` (`74948c2`, `b48de05`, `d15553f`, etc.) via `git filter-repo --path LibLootTracker --path-rename LibLootTracker/:`.
4. **Copyright:**
   - `MIT License` with `Copyright (c) 2026 MrBasa`.
5. **Testing & Scripts (Community Standard):**
   - Keep `tests/` (`LibLootTracker_Tests.txt`, `LibLootTracker_spec.lua`, `test_stubs.lua`) in the repo with `if not Taneth then return end` guards so they work both offline (`ESOLua` + `Taneth`) and in-game (`/taneth`).
   - Do **not** vendor `ESOLua`, `Taneth`, or `esoui/esoui` in git (`.tools/` is gitignored).
   - Keep `scripts/setup_test_tools.sh`, `scripts/run_tests.sh`, and `scripts/package.sh` in `scripts/` so local contributors and GitHub Actions CI run the exact same commands.
   - Exclude `tests/`, `scripts/`, `docs/`, `.github/`, `AGENTS.md`, and `CONTRIBUTING.md` from the ESOUI/Minion release zip.

## Open Decision (Before Execution)

- **Initial ESOUI release version:** Keep `1.3.12` (`AddOnVersion: 10312`) or bump to `1.3.13` (`10313`) / `1.4.0` (`10400`) after polish.

---

## Proposed Changes

### 1. Extract Repository with History

1. Clone `ESO-Addons` to `/home/mrbasa/Projects/ESO-LibLootTracker` and run:
   ```bash
   git filter-repo --path LibLootTracker --path-rename LibLootTracker/:
   ```
2. Point `origin` to `https://github.com/MrBasa/ESO-LibLootTracker.git` (default branch `main`).
3. Target repository layout:

```text
ESO-LibLootTracker/
├── .github/
│   └── workflows/
│       ├── ci.yml                  # luac -p + offline Taneth/ESOLua tests
│       └── release.yml             # Tag v* -> build ESOUI/Minion zip + GitHub Release
├── docs/
│   └── loot-scenarios.md           # Library-focused scenario & payload reference
├── lang/
│   └── en.lua                      # English localization & keyword rules
├── scripts/
│   ├── package.sh                  # Build clean dist/LibLootTracker-vX.Y.Z.zip
│   ├── run_tests.sh                # Standalone Taneth + ESOLua test runner
│   └── setup_test_tools.sh         # Bootstrap ESOLua + Taneth + esoui/esoui into .tools/
├── tests/
│   ├── LibLootTracker_Tests.txt    # Taneth test manifest
│   ├── LibLootTracker_spec.lua     # Unit specs (39+ passing)
│   └── test_stubs.lua              # Offline ESOLua C-global fallbacks
├── .gitignore                      # Ignore dist/, .tools/, *.swp, .DS_Store
├── AGENTS.md                       # Single vendor-agnostic agent guide
├── CHANGELOG.md                    # Version history (1.0.0 -> current)
├── CONTRIBUTING.md                 # Dev setup, tests, LuaLS, PR & translation guide
├── LICENSE                         # MIT License (Copyright (c) 2026 MrBasa)
├── LibLootTracker.lua              # Core library
├── LibLootTracker.txt              # ESO addon manifest
└── README.md                       # Consumer docs, API reference, install & links
```

---

### 2. Code & Manifest Polish

- **`LibLootTracker.txt`:** Verify `## APIVersion: 101050 101051` against live ESO at release time; keep `## IsLibrary: true` and `## OptionalDependsOn: DolgubonsLazyWritCreator`.
- **`LibLootTracker.lua`:**
  - Add EmmyLua/LuaDoc annotations for the public API (`EVENT`, `SOURCE_TYPE`, `SUB_SOURCE_TYPE`, `ITEM_CATEGORY`, `SetDebugMode`, `IsDebugMode`, `Debug`, and the `LOOT_RECEIVED` `payload` table).
  - Mark `lib._state`, `lib.Internal`, and `lib.ResetState` as internal/testing-only.
  - Verify `luac -p` and Sumneko LuaLS diagnostics are clean.
- **`lang/en.lua`:** Remove stale development `NOTE:` comments and the commented-out generic container block (lines 25–51) so `lang/en.lua` serves as a clean template for community translators.

---

### 3. Documentation & Community Files

- **`README.md`:** Overview, Minion/ESOUI/manual install instructions, `## DependsOn: LibLootTracker` quick-start example (`RegisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, ...)`), full API & payload reference, localization guide (`LibLootTracker.L`), and MIT License.
- **`CONTRIBUTING.md`:** Offline test setup (`scripts/setup_test_tools.sh`, `scripts/run_tests.sh`), Lua 5.1 & version-sync rules (`LibLootTracker.txt` <-> `LibLootTracker.lua`), adding `lang/<language>.lua` translations, writing Taneth specs in `tests/LibLootTracker_spec.lua`, and PR checklist.
- **`CHANGELOG.md`:** Distill `LibLootTracker` milestones (`v1.0.0` through current) from `ESO-Addons/docs/loot-tracking-history.md`.
- **`docs/loot-scenarios.md`:** Library-scoped scenario matrix (without `LootTrackTest`, `MatLog`, or `BasaTools` references).

---

### 4. Vendor-Agnostic `AGENTS.md`

- Do **not** include `.cursor/`, `.claude/`, `.gemini/`, `.vscode/`, or vendor-specific frontmatter (`globs:`, `alwaysApply:`).
- Add a single root `AGENTS.md` covering:
  - Repo layout & ESO manifest rules (`LibLootTracker.txt` must match packaged `LibLootTracker/` folder name).
  - Lua 5.1 & ESO API conventions (`ZO_CallbackObject`, `LibLootTracker.L`).
  - Version sync rule (`LibLootTracker.txt` <-> `LibLootTracker.lua`).
  - Verification commands (`scripts/run_tests.sh`, `luac -p`, `scripts/package.sh`).

---

### 5. Build, CI & ESOUI Packaging

- **`scripts/package.sh`:** Stages only runtime files (`LibLootTracker.txt`, `LibLootTracker.lua`, `lang/*.lua`, `LICENSE`, `README.md`) into `dist/stage/LibLootTracker/` and builds `dist/LibLootTracker-v<VERSION>.zip` with `LibLootTracker/` as the single top-level directory.
- **`.github/workflows/ci.yml`:** Runs `luac -p` and `scripts/setup_test_tools.sh` + `scripts/run_tests.sh` on push/PR (fails on any test failure/error).
- **`.github/workflows/release.yml`:** On `v*` tag push, runs `scripts/package.sh` and creates a GitHub Release with `dist/LibLootTracker-v<VERSION>.zip`.

---

### 6. `ESO-Addons` Cleanup & Multi-Root Workspace

- Remove `LibLootTracker/` from `ESO-Addons`.
- Create a multi-root workspace file (e.g., `/home/mrbasa/Projects/ESO-Addons.code-workspace`) loading both `ESO-Addons` and `ESO-LibLootTracker`, preserving `.cursor/rules`, Antigravity rules, and `.vscode/tasks.json`.
- Update `ESO-Addons/scripts/deploy_steam_eso_addons.sh` to also deploy `../ESO-LibLootTracker` into Steam Proton `live/AddOns/LibLootTracker` (excluding `tests/`, `scripts/`, `.github/`, etc.) when present.
- Update `ESO-Addons/scripts/run_tests.sh` to resolve `../ESO-LibLootTracker/LibLootTracker.txt` when running `LootTrackTest` tests.
- Update `ESO-Addons` docs (`README.md`, `MatLog`, `LootTrackTest`) to link to `MrBasa/ESO-LibLootTracker` and its ESOUI page.

---

### 7. ESOUI Submission (`cid=53` — Libraries)

1. Run `scripts/package.sh` and verify `unzip -l dist/LibLootTracker-v<VERSION>.zip` shows `LibLootTracker/LibLootTracker.txt` at the top level with no dev/test files.
2. Open `https://www.esoui.com/downloads/index.php?cid=53` -> **Add File** (Category: **Libraries**):
   - **File:** `dist/LibLootTracker-v<VERSION>.zip`
   - **Title:** `LibLootTracker`
   - **Version:** `<VERSION>` (matching `## Version:` in `LibLootTracker.txt`)
   - **Compatibility:** Matching live ESO patch(es) for `## APIVersion`
   - **Description (BBCode):** Features, consumer quick-start (`## DependsOn: LibLootTracker` + `RegisterCallback`), GitHub repo link, and MIT License (`MrBasa`).
   - **Change Log:** Initial public release notes.
3. Add the assigned ESOUI URL (`infoXXXX-LibLootTracker.html`) to `README.md` in `ESO-LibLootTracker` and `ESO-Addons`.
4. *(Optional)* Add `ESOUI_API_TOKEN` to GitHub Actions `release.yml` for automated future ESOUI updates.

---

## Verification Plan

### Automated Tests
```bash
luac -p LibLootTracker.lua lang/*.lua tests/*.lua
scripts/setup_test_tools.sh
scripts/run_tests.sh
scripts/package.sh && unzip -l dist/LibLootTracker-v*.zip
```

### Manual Verification
1. Deploy via the `Deploy: Steam ESO addons` task (using the multi-root workspace) and launch ESO with `LootTrackTest` / `MatLog` enabled.
2. Confirm `LibLootTracker` appears under **Libraries** in Settings -> Add-Ons and logs `[LTT] ... (LibLootTracker vX.Y.Z)` on `/reloadui`.
3. Verify the ESOUI listing renders BBCode cleanly and downloads/installs via Minion.
