---
description: LootTrackTest development workflow — version bumps, loot-scenarios matrix updates, Mer Torchbug debug requests, and Taneth/ESOLua testing.
globs: LootTrackTest/**
alwaysApply: false
---

# LootTrackTest Conventions

## Versioning & Scenario Matrix (Required After Changes)

1. **Always increment the version on every `LootTrackTest` code/manifest change:**
   - Bump `## Version:` and `## AddOnVersion:` in [`LootTrackTest/LootTrackTest.txt`](../../LootTrackTest/LootTrackTest.txt).
   - Keep `LTT.version` and `LTT.addOnVersion` in [`LootTrackTest/LootTrackLib.lua`](../../LootTrackTest/LootTrackLib.lua) in exact sync with the manifest (they are emitted on startup via `LTT.Debug(...)` and chat).
2. **Always update [`docs/loot-scenarios.md`](../../docs/loot-scenarios.md) after changes:**
   - Update affected rows' `Implementation Status`, `Test Status`, and `Tested Version` (and note open bugs/notes).
   - Record live test findings, event traces, and rejected approaches in [`docs/loot-tracking-history.md`](../../docs/loot-tracking-history.md).

## In-Game Inspection via Mer Torchbug

- The user has **Mer Torchbug** (`info2601`) installed in-game (`/tbug`, `/tb`, `/tbe` Events tab, `/tbd`, `/tbi`, `/tbiinfo`).
- Whenever ESO event ordering, event arguments, UI control/global state, or itemLink fields are uncertain or ambiguous in logs, **explicitly request the exact Mer Torchbug output from the user** (e.g., `/tbe` filtered event trace, `/tbd 2 GetGameCameraInteractableActionInfo()`, `/tbug LTT`, or `/tbiinfo <link>`) rather than guessing.

## Offline & In-Game Testing (Taneth + ESOLua)

- Offline test runner: `scripts/run_tests.sh` (uses `ESOLua` + `Taneth` under `.shared/tools/` against `.shared/tools/esoui/esoui`).
- Bootstrap binaries/ESOUI tree on a fresh clone with `scripts/setup_test_tools.sh`.
- Run `scripts/run_tests.sh` after editing `LootTrackTest` logic or tests, alongside `luac -p` and XML validation.

