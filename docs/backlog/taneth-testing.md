# Backlog: Taneth automated tests for BasaTools suite

## Status

**Partially implemented:** Taneth + ESOLua are installed and running offline via [`scripts/setup_test_tools.sh`](../../scripts/setup_test_tools.sh) and [`scripts/run_tests.sh`](../../scripts/run_tests.sh) for:

- [`LibLootTracker`](../../LibLootTracker/tests/LibLootTracker_spec.lua) (loot/mail engine, classification, TTLs, and `ZO_CallbackObject` pub/sub)
- [`LootTrackTest`](../../LootTrackTest/tests/LootTrackUI_spec.lua) (UI consumer, chat formatting/toggle, and `LibLootTracker` integration)

Remaining backlog: adding `MatLog`-specific specs (`MatLog_Data` & `MatLog_Track` consumer filtering) and `BasaTools` / `WritMatch` specs.

## Why

[Taneth](https://www.esoui.com/downloads/info3584-1.1.0.html) (sirinsidiator; Mocha/busted-style) runs suites both in-game (`/taneth`) and offline via [ESOLua](https://codeberg.org/sirinsidiator/ESOLua). For `MatLog` (which now delegates event/mail/bag tracking to `LibLootTracker` via `MatLog_Track.lua`, with `MatLog_Mail.lua` removed), pure unit tests fit:

- Compact key / source / kind helpers (`MatLog_Data`, `MatLog_Classify`)
- `MatLog_Track` `LibLootTracker` consumer filtering (`MapLibLootKind` / `MapLibLootSource`: materials, surveys, master writs; hireling mail + writ + world only)
- `LibDataEncode` round-trip of a sample `matlog` tree

## Non-goals

- Shipping Taneth (or ESOLua) inside the GitHub suite zip
- Driving `ZO_ScrollList` / XML panels under Taneth
- Blocking releases on in-game test green

## Remaining layout (for `MatLog` / `BasaTools`)

1. Add `MatLog/tests/MatLog_Tests.txt` (`## IsLibrary: true`, `## DependsOn: BasaTools LibDataEncode LibLootTracker MatLog`) and `MatLog_Data_spec.lua` / `MatLog_Track_spec.lua` that early-return if `Taneth` is missing.
2. Exclude `tests/` from [`scripts/package_basatools_suite.sh`](../../scripts/package_basatools_suite.sh) (and include `LibLootTracker/` as a suite dependency if packaging).
3. Wire `MatLog/tests/` into [`scripts/run_tests.sh`](../../scripts/run_tests.sh).
4. Optional: document `/taneth MatLog` for in-game smoke after a Steam deploy.

## Prerequisites completed

- `MatLog` split into `MatLog_*.lua` modules (done)
- Compact SV + `LibDataEncode` path (done)
- Shared helpers on `BasaTools` (done)
- `LibLootTracker` extracted as standalone library (`## IsLibrary: true`) with Taneth + ESOLua harness (done)
