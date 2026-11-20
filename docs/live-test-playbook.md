# `LootTrackTest` v1.4.0 Live In-Game Test Playbook

Use this playbook to run one clean test scenario at a time, using `/reloadui` between each scenario so `/ltt` contains only that single test's log output.

See [`loot-scenarios.md`](loot-scenarios.md) for the overall coverage matrix and [`loot-tracking-history.md`](loot-tracking-history.md) for prior test findings.

---

## Standard Procedure (Every Test)

1. **Deploy `v1.3.0` first:** Run `scripts/deploy_steam_eso_addons.sh --prune` (or the `Deploy: Steam ESO addons` task) before launching or reloading the game so `LibLootTracker`, `LootTrackTest`, and `MatLog` are up to date.
2. **Reset state before each test:** Type `/reloadui` in chat and wait **2–3 seconds** until chat displays:

   ```text
   [LTT] v1.5.4 Addon Loaded & Router Active.
   ```

   *(If you had `/ltt` open before reloading, `/reloadui` wipes `LTT.SessionLogText` cleanly while keeping the `Startup:` header line for version/API confirmation.)*
3. **Avoid extra loot during the test:** Do not open unrelated containers, nodes, or corpses between `/reloadui` and finishing the scenario steps.
4. **Copy the full LTT log:** Open `/ltt` -> **Raw Text Log** tab -> click inside the text box -> `Ctrl+A`, `Ctrl+C` -> paste the entire output into that scenario's **`LTT Raw Text Log`** block below.
5. **Mer Torchbug captures (`info2601`):**
   * Some scenarios below list a **proactive Torchbug check** (e.g., `/tbd 2 GetGameCameraInteractableActionInfo()` while aiming at the target *before* interacting).
   * For **any** test where `/ltt` logs **`World Loot`**, **`Unknown Source`**, wrong source category/name, missing item, or **`Unclassified`**:
     * Run `/tbug LibLootTracker._state` (or `/tbug LibLootTracker`) to inspect `lockedInteractTarget`, `lastReticleTarget`, `lastLootTarget`, `expectedLoot`, etc.
     * Open `/tbe` (Events tab) to capture the exact firing order and arguments around `EVENT_RETICLE_TARGET_CHANGED`, `EVENT_LOOT_UPDATED`, `EVENT_LOOT_RECEIVED`, and `EVENT_INVENTORY_SINGLE_SLOT_UPDATE`.
     * Run `/tbiinfo <shift-click or paste item link>` for any item logged as `Unclassified`.

---

## New Session Handoff Prompt

Copy and paste the prompt below when starting a new agent session while testing/refining `LibLootTracker` via `LootTrackTest`:

```markdown
You are taking over active live testing, debugging, and refinement of `LibLootTracker` (via the `LootTrackTest` UI test harness) in `/home/mrbasa/Projects/ESO-Addons`.

### 1. Project Context & Architecture
- `LibLootTracker` (`LibLootTracker/LibLootTracker.lua`, `## IsLibrary: true`) is a standalone, deterministic Elder Scrolls Online (ESO) loot- and mail-tracking library using `ZO_CallbackObject` (`LibLootTracker.EVENT.LOOT_RECEIVED` and `LibLootTracker.EVENT.DEBUG`). It is consumed by both `MatLog` (`MatLog/MatLog_Track.lua`) and `LootTrackTest`.
- `LootTrackTest` (`LootTrackTest/LootTrackUI.lua` and `LootTrackTest/LootTrackUI.xml`) is the **UI test harness** for `LibLootTracker`. `/ltt` or `/loottrack` opens the UI (`Raw Text Log` shows `[LTT]` + `[LTT Debug]` lines; `Data Table` shows a sortable `ZO_ScrollList`; `Chat Output` checkbox toggles chat printing).

### 2. Required Reading Before Making Changes
Read these files first so you understand what is already verified, rejected, or pending:
1. `docs/loot-tracking-history.md` — historical ESO API findings, live test traces, and rejected approaches (do NOT repeat rejected ideas)
2. `docs/loot-scenarios.md` — full loot scenario & item category coverage matrix
3. `docs/live-test-playbook.md` — current test checklist, `/reloadui` test workflow, and any pasted live logs
4. `LibLootTracker/LibLootTracker.txt`, `LibLootTracker/LibLootTracker.lua`, `LibLootTracker/tests/LibLootTracker_spec.lua`, `LootTrackTest/LootTrackTest.txt`, `LootTrackTest/LootTrackUI.lua`, and `LootTrackTest/tests/LootTrackUI_spec.lua`

### 3. Repo & AddOn Rules (Must Follow)
- Follow `ESO-Global-RULE`, `ESO-LuaAPI-RULE`, and `ESO-LootTrack-RULE` (see `.cursor/rules/`).
- **Verify ESO APIs before coding:** Check signatures and `@private` markers in `.shared/eso-api/library/api.lua`, `.shared/eso-api-stubs/eso_api_prefix.lua`, and `.shared/tools/esoui/` before calling or hooking ESO functions. Never access or hook `@private` functions (e.g., `GameCameraInteractStart`). Notice ESO's keybinds route through public `INTERACTIVE_WHEEL_MANAGER:StartInteraction(ZO_INTERACTIVE_WHEEL_TYPE_FISHING)`.
- **Version bumps on every change:** Whenever you modify `LibLootTracker` or `LootTrackTest` code or manifests, always increment `## Version:` and `## AddOnVersion:` in `LibLootTracker/LibLootTracker.txt` (and keep `LIB_VERSION` / `LIB_ADDON_VERSION` in `LibLootTracker.lua` in sync) and/or `LootTrackTest/LootTrackTest.txt` (and `LTT.version` / `LTT.addOnVersion` in `LootTrackUI.lua`), and update `docs/loot-scenarios.md`, `docs/loot-tracking-history.md`, and `docs/live-test-playbook.md`.
- **Offline verification after edits:** Run `scripts/run_tests.sh` (Taneth + ESOLua for both `LibLootTracker` and `LootTrackTest` — inspect suite pass/fail counts explicitly since `Taneth.sh` may still exit 0 on assertion failures), `luac -p` on modified `.lua` files, and `xmllint --noout` if XML changes. Add Taneth unit specs in `LibLootTracker/tests/LibLootTracker_spec.lua` (or `LootTrackTest/tests/LootTrackUI_spec.lua` for UI changes) for every bug fix or new rule.

### 4. How We Will Work Together
- I am working through `docs/live-test-playbook.md` (running `/reloadui` between each scenario so `/ltt` stays noise-free), **and I may also bring you unexpected bugs, misclassifications, UI/chat issues, or new edge-case scenarios I encounter during normal gameplay.**
- When I share test results (either pasted in chat or added to `docs/live-test-playbook.md`):
  1. Analyze the actual `[LTT]` / `[LTT Debug]` logs and any Mer Torchbug output rather than guessing ESO event order.
  2. If ESO event timing, API return values, `LibLootTracker._state` internal state, or an `Unclassified` itemLink is unclear, give me the exact **Mer Torchbug (`info2601`)** command(s) to run in-game (`/tbe` Events tab, `/tbd 2 ...`, `/tbug LibLootTracker._state`, `/tbiinfo <link>`).
  3. Update `docs/loot-scenarios.md` (`Test Status`, `Tested Version`, notes) and checklist items in `docs/live-test-playbook.md` as scenarios pass or reveal bugs.
  4. When fixes are ready and verified offline, remind me to run `scripts/deploy_steam_eso_addons.sh --prune` (or `Deploy: Steam ESO addons`) before re-testing in-game.

Let me know once you've read the files and whether you want logs for the next playbook test or an ad-hoc bug I ran into.
```

---

## Progress Checklist

* **Part A — World, Lockpick & Container Sources**
  * [x]  A1: Safebox / Strongbox (Lockpicked & Stolen)
  * [x]  A2: World Container — Unowned (Grape Basket / Crate / Barrel)
  * [ ]  A3: Owned Container — Stolen (Cupboard / Nightstand / Drawers)
  * [ ]  A4: Treasure Chest (World Chest)
  * [x]  A5: Thieves Trove
  * [x]  A6: Resource Node
  * [ ]  A7: Survey Node (`Rich` / `Lush`)
  * [ ]  A8: Heavy Sack
  * [ ]  A9: Treasure Map (Dirt Mound)
  * [ ]  A10: Corpse — Single Loot
  * [ ]  A11: Corpses — AoE Loot (2+ Corpses)
  * [ ]  A12: Fishing (Fishing Hole)
  * [ ]  A13: Pickpocketing
  * [ ]  A14: World Currency / Pile of Coins (Unowned & Stolen Gold)
  * [x]  A15: Antiquity Excavation (Bonus Gold, Materials & Sellable Treasure)
* **Part B — Inventory Containers & Lazy Writ Crafter (`LWC`)**
  * [ ]  B1: Daily Writ Reward Coffer — Manual Open
  * [x]  B2: Daily Writ Reward Coffer — Auto-Opened by `LWC`
  * [ ]  B3: Non-Writ Inventory Coffer / Geode / Event Box
  * [x]  B4: Fish Filleting — Inventory `Use` & Provisioning Station `Fillet` / `Fillet All`
  * [ ]  B5: Quest Turn-In Rewards (Items & Gold)
* **Part C — Mail Edge Cases**
  * [ ]  C1: `BAG_BACKPACK` Item — Single-Mail Take
  * [ ]  C2: `BAG_BACKPACK` Items — Bulk "Take All"
  * [ ]  C3: Player Mail
  * [ ]  C4: Guild Store Purchase Mail
  * [ ]  C5: Returned / Expired / Cancelled Mail
  * [ ]  C6: System Mail (Non-Hireling)
  * [ ]  C7: Mixed-Category System Mail — Bulk "Take All"

---

## Part A: World, Lockpick & Container Sources

### Test A1 — Safebox / Strongbox (Lockpicked & Stolen)

**Verifies:** Fix for `v1.0` `[World Loot] Unknown` + `Unclassified` bug (`GetGameCameraInteractableActionInfo` 8 returns, `INTERACTIVE_WHEEL_MANAGER:StartInteraction` hook, `EVENT_BEGIN_LOCKPICK` / `EVENT_LOCKPICK_SUCCESS`, `ITEMTYPE_TREASURE`, `Owned Container` + `[Stolen]`).

**Steps:**

1. Stand in front of a locked **Safebox** or **Strongbox** (make sure auto-loot is in your normal setting).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. **(Proactive Torchbug)** Aim the reticle at the Safebox so the interact prompt is visible, then run:

   ```text
   /tbd 2 GetGameCameraInteractableActionInfo()
   ```

   Copy the output before lockpicking.
4. Interact and **pick the lock** -> loot the items inside -> close loot window if needed.
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If anything logs `World Loot`, `Unknown`, or `Unclassified`, also run `/tbug LTT` and `/tbiinfo <link>`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A2 — World Container (Unowned — e.g. Meal / Grape Basket / Barrel / Crate / Urn)

**Verifies:** `[World Container] Meal` (ESO's real in-world name for grape/food baskets) and `lowerAction == "search"` fallback + clean chat color output (`- Source:` / `- Item:` with no `cFFFF00`/`c00FF00` pipe corruption).

**Steps:**

1. Find an unowned world container (ideally a **Grape Basket** or **Basket**, or Crate/Barrel/Urn/Sack).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. **(Proactive Torchbug)** Aim the reticle directly at the container so the prompt shows (`Search ...` / `Open ...`), then run:

   ```text
   /tbd 2 GetGameCameraInteractableActionInfo()
   ```

   Copy the output.
4. Loot the container (do not touch other containers).
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If it logs `World Loot`, also run `/tbug LTT` right away.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

* [ ] **Quest-Objective Container Item (`LOOT_TYPE_QUEST_ITEM`)** — e.g. looting a quest item like `Preserved Heart` from a `Canopic Jar` logs `Quest Item` (not `Unclassified (ID: ...)`) with an empty `LINK:` / `itemLink`, and hovering the row in `Data Table` does **not** throw `TooltipControl: Attempt to set invalid or malformed link.`

### Test A3 — Owned Container (Stolen — Cupboard / Nightstand / Drawers / Backpack / Barrel / Sack / Trunk)

**Verifies:** Red/owned steal interaction detects `Owned Container`, `Stolen = Yes` in `Data Table`, `[Stolen]` tag in `Raw Text Log`, and red (`STOLEN_OWNED_COLOR`) row highlighting (`LibLootTracker v1.3.13`).

**Steps:**

1. Stand in front of an owned container in town/inn/house (prompt in red, e.g., `Steal from Nightstand` / `Steal from Cupboard` / `Steal from Barrel`).
2. Run `/reloadui` and wait for `[LTT] v1.5.4 Addon Loaded & Router Active.`.
3. Aim at the container and loot at least 1 stolen item.
4. Open `/ltt` -> verify `Stolen = Yes` and red row coloring in **Data Table**, then switch to **Raw Text Log** -> copy all lines below. *(If misclassified or `Stolen` is blank, run `/tbd 2 GetGameCameraInteractableActionInfo()` and `/tbug LibLootTracker._state`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A4 — Treasure Chest (World Chest — Unlocked or Lockpicked)

**Verifies:** Overland/delve/dungeon chest -> `Chest` source with chest name and proper item categories.

**Steps:**

1. Locate an overland/delve **Chest**.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open/lockpick the chest and loot everything inside.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A5 — Thieves Trove

**Verifies:** `Thieves Trove` matching (`Chest` vs. whether we want a dedicated category) and any treasure/fenced items inside.

**Steps:**

1. Locate a **Thieves Trove**.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open and loot the Thieves Trove.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A6 — Resource Node (Ore, Wood, Cloth, Alchemy, Runestone, Jewelry, Water)

**Verifies:** `Resource Node` detection and `Material` classification on harvest. *(Feel free to loot 2–3 different node types in this single run if convenient, or just 1.)*

**Steps:**

1. Stand next to a **Resource Node** (Ore vein, Wood log, Rune, Plant, etc.).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Harvest the node completely.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A7 — Survey Node (`Rich ...` / `Lush ...`)

**Verifies:** `Survey Node` distinction from normal `Resource Node` when harvesting a node spawned by a Survey Map.

**Steps:**

1. Travel to an active Survey site (nodes named `Rich ...` or `Lush ...`).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Harvest **1–2** Survey Nodes.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A8 — Heavy Sack

**Verifies:** `Heavy Sack` keyword rule and multi-item material loot attribution.

**Steps:**

1. Stand next to a **Heavy Sack** in a delve/public dungeon/dungeon.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open and loot the Heavy Sack.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A9 — Treasure Map (Dirt Mound / Buried Treasure)

**Verifies:** `Treasure Map` detection when digging up a Treasure Map mound, and whether `interactType == INTERACTION_TREASURE_MAP` fires reliably so `"buried treasure"` / `"dirt mound"` in `en.lua` can be removed.

**Steps:**

1. Locate a **Dirt Mound** with its matching Treasure Map in your inventory.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Dig up and loot the Dirt Mound.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A10 — Corpse: Single Loot (1 Mob)

**Verifies:** Language-independent `isDeadUnit` (`DoesUnitExist("reticleover") and IsUnitDead("reticleover")`) `Corpse` classification + mob name on single-corpse loot (even when ESO's action is `"Search"`), plus `IsItemStolen(BAG_BACKPACK, slotIndex)` stolen correlation for murdered citizen corpses (`LibLootTracker v1.3.13`).

**Steps:**

1. Run `/reloadui` and wait for `[LTT] v1.5.4 Addon Loaded & Router Active.`.
2. Kill **1** lootable enemy/critter alone (and/or loot a murdered citizen corpse) and loot its corpse.
3. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If a murdered citizen corpse still shows blank `Stolen`, check `/tbe` for firing order of `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` vs `EVENT_LOOT_RECEIVED`, run `/tbd 2 GetGameCameraInteractableActionInfo()` while aiming at the citizen's corpse, and copy the `[LTT Debug] LootResolved(...)` line showing `evt=... inv=...`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test A11 — Corpses: AoE Loot (2+ Close Corpses)

**Verifies:** `SOURCE_TYPE.CORPSE` / `SUB_SOURCE_TYPE.CORPSE_AOE` and `"{target} (AoE)"` source naming (e.g., `"Reef Viper (AoE)"`) when ESO merges multiple corpses under `INTERACT_TARGET_TYPE_AOE_LOOT`.

**Steps:**

1. Make sure **Auto-Loot** and **AoE Loot** are enabled in Gameplay settings.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. *(Optional / helpful if `/tbe` is open)* Clear `/tbe` before looting.
4. Kill **2 or more** different mobs/enemies right next to each other and loot them in **one AoE loot interaction**.
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If source name is empty/wrong or `World Loot`, also paste `/tbe` `EVENT_LOOT_UPDATED` / `EVENT_LOOT_RECEIVED` lines and `/tbug LTT`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A12 — Fishing (Fishing Hole -> Fish and/or Wet Gunny Sack)

**Verifies:** New `v1.2.2` `INTERACTIVE_WHEEL_MANAGER` (`ZO_INTERACTIVE_WHEEL_TYPE_FISHING`) hook, `ADDITIONAL_INTERACT_INFO_FISHING_NODE`, and `Fishing` source category.

**Steps:**

1. Stand in front of an active **Fishing Hole** with bait equipped.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. **(Proactive Torchbug)** Aim at the Fishing Hole (`Fish (...)` prompt visible) and run:

   ```text
   /tbd 2 GetGameCameraInteractableActionInfo()
   ```

   Copy the output.
4. Cast and reel in **1–2 catches**. *(Bonus: if you catch a Wet Gunny Sack, also see Test B3 or note whether opening it is tested separately.)*
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If it logs `World Loot` instead of `Fishing`, also paste `/tbug LTT` and `/tbe` events around reeling in.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A13 — Pickpocketing

**Verifies:** `isPickpocket` flag -> `Pickpocket` category + NPC name + `[Stolen]` + `Stolen = Yes` in `Data Table` (`LibLootTracker v1.3.13`).

**Steps:**

1. Crouch behind a pickpocketable NPC in town.
2. Run `/reloadui` and wait for `[LTT] v1.5.4 Addon Loaded & Router Active.`.
3. Successfully **Pickpocket** the NPC.
4. Open `/ltt` -> verify `Stolen = Yes` in **Data Table**, then copy **Raw Text Log** lines below. *(If NPC name, category, or `Stolen` looks wrong, run `/tbug LibLootTracker._state` and copy `/tbe` `EVENT_LOOT_RECEIVED` arguments.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A14 — World Currency / Pile of Coins (Unowned & Stolen Gold)

**Verifies:** `LibLootTracker v1.1.0` `EVENT_CURRENCY_UPDATE` tracking for looted/stolen gold (`ITEM_CATEGORY.CURRENCY`, `LOOT_TYPE_CURRENCY`, `Owned Container` when stolen, `World Loot` when unowned).

**Steps:**

1. Locate a **pile of coins** in the world (either owned/red `Steal` or unowned `Take`/`Loot`).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.` (`LibLootTracker v1.1.0`).
3. **(Proactive Torchbug)** Aim at the pile of coins and run:

   ```text
   /tbd 2 GetGameCameraInteractableActionInfo()
   ```

   Copy the output.
4. Loot/steal the coins.
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If it does not log or logs `Unknown`, also check `/tbe` for `EVENT_CURRENCY_UPDATE` arguments and run `/tbug LibLootTracker._state`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test A15 — Antiquity Excavation (Bonus Gold, Materials & Sellable Treasure)

**Verifies:** `LibLootTracker v1.3.11` `Treasure / Antiquity` tracking (`EVENT_ANTIQUITY_DIGGING_READY_TO_PLAY`, `EVENT_ANTIQUITY_DIGGING_BONUS_LOOT_UNEARTHED`, `EVENT_ANTIQUITY_DIGGING_GAME_OVER`, `EVENT_STOP_ANTIQUITY_DIGGING`, `CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD`, and `OnInventoryUpdate` / `OnLootReceived` deduplication).

**Steps:**

1. Scry an antiquity and travel to its **Dig Site**.
2. Run `/reloadui` and wait for `[LTT] v1.5.2 Addon Loaded & Router Active.` (`LibLootTracker v1.3.11`).
3. Excavate the antiquity **and** unearth at least 1 bonus loot spot (gold, materials, and/or sellable treasure).
4. Finish the dig and exit the summary screen.
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below. *(If any bonus item or gold is missing or misclassified, paste `/tbe` events around `EVENT_ANTIQUITY_DIGGING_GAME_OVER` / `EVENT_CURRENCY_UPDATE` / `EVENT_INVENTORY_SINGLE_SLOT_UPDATE`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

## Part B: Inventory Containers & Dolgubon's Lazy Writ Crafter (`LWC`)

### Test B1 — Daily Writ Reward Coffer — Manual Open

**Verifies:** `INTERACT_TARGET_TYPE_ITEM` + Daily Writ keyword rule when manually opening a coffer in inventory.

**Steps:**

1. Have at least 1 **Daily Writ Reward coffer** (e.g., `Blacksmith's Crate`, `Clothier's Satchel`, etc.) in your backpack, with **LWC auto-open disabled** (or hold/open a coffer you kept).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open your inventory (`I`) and manually open **1** Daily Writ coffer.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified):**

```text

```

---

### Test B2 — Daily Writ Reward Coffer — Auto-Opened by Lazy Writ Crafter (`LWC`)

**Verifies:** `LastLootTarget` / `LootAll` / `LootItem` hooks during rapid `LWC` auto-open chains (and reveals whether `EVENT_LOOT_UPDATED` or `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` differs).

**Steps:**

1. Have completed Daily Crafting Writs ready to turn in, with **`DolgubonsLazyWritCreator` auto-open coffers enabled**.
2. Stand next to the Writ Turn-In boxes.
3. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
4. *(Helpful)* Open `/tbe` and clear it right before turning in so you can inspect event order if anything misses.
5. Turn in **all daily writs** and let `LWC` automatically open the reward coffers.
6. Wait ~3 seconds after LWC finishes, then open `/ltt` -> **Raw Text Log** -> copy all lines below. *(Also note how many coffers were opened and paste `/tbe` events if any coffer logged as `World Loot` or `Unknown Source`.)*

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes (how many coffers opened?):**

```text

```

---

### Test B3 — Non-Writ Inventory Coffer / Geode / Event Box

**Verifies:** `Inventory Coffer` vs. Daily Writ keyword collision check (e.g., `Transmute Geode`, `Undaunted Reward Coffer`, `Wet Gunny Sack`, PvP `Rewards for the Worthy`, or Event Box).

**Steps:**

1. Have any **non-writ** lootable container item in your backpack (`Transmute Geode`, `Undaunted Coffer`, `Wet Gunny Sack`, `Rewards for the Worthy` coffer, etc.).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open **1–2** of those non-writ containers from your inventory. *(Write down the exact container name(s) you opened.)*
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Container Name(s) Opened & Notes:**

```text

```

---

### Test B4 — Fish Filleting (Inventory `Use` & Provisioning Station `Fillet` / `Fillet All`)

**Verifies:** `LibLootTracker v1.2.0` fish filleting support:
- Inventory `Use` (`EVENT_INVENTORY_ITEM_USED(ITEM_SOUND_CATEGORY_FISH)` -> `EVENT_INVENTORY_SINGLE_SLOT_UPDATE`) -> `[Fishing] Fillet (Inventory)`
- Provisioning Station `Fillet` / `Fillet All` (`SendDeconstructMessage` + `EVENT_CRAFT_COMPLETED`) -> `[Fishing] Fillet (N Fish)` with no duplicate logging.

**Steps:**

1. Have at least 3 filletable fish in your inventory and stand near a **Provisioning Station**.
2. Run `/reloadui` and wait for `[LTT] v1.4.3 Addon Loaded & Router Active.` (`LibLootTracker v1.2.0`).
3. Open inventory (`I`) and **Use** 1 fish.
4. Open the **Provisioning Station** -> **Fillet** tab -> slot a stack of 2+ fish and **Fillet All** (or **Fillet Multiple**).
5. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

## Part C: Remaining Mail Edge Cases

> **Note for all Mail tests:** After running `/reloadui`, wait **2–3 seconds** until `[LTT] v1.3.0 Addon Loaded & Router Active.` appears *before* opening your mailbox (`'`), so startup inbox caching finishes first.

### Test C1 — `BAG_BACKPACK` Item via Single-Mail Take

**Verifies:** Single-mail Take when attachment goes to `BAG_BACKPACK` (Gear, Master Writ, Survey Report, Recipe, Motif, or Container — not `BAG_VIRTUAL` Craft Bag).

**Steps:**

1. Ensure your mailbox has a mail containing at least **1 backpack item** (e.g., Hireling/Player mail with a Gear piece, Master Writ, Survey Report, Recipe, or Container).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> click that mail -> click **Take Attachments**.
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if misclassified or item qty wrong):**

```text

```

---

### Test C2 — `BAG_BACKPACK` Items via Bulk "Take All"

**Verifies:** `PendingBulkMailTake` + `BAG_BACKPACK` `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` + `GetSlotStackSize` fallback for non-stackable items.

**Steps:**

1. Ensure the mailbox tab you're testing has **2+ mails** containing **backpack items** (e.g. Gear, Master Writs, Survey Reports, Recipes, Containers).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> select the tab -> click **Take All**.
4. Wait 2 seconds after all items land in inventory, then open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output (only needed if items missed / qty wrong):**

```text

```

---

### Test C3 — Player Mail (Single Take &/or Bulk Take All)

**Verifies:** `ClassifyMail` `not fromSystem` -> `Player Mail` attributed to `@Sender`.

**Steps:**

1. Have an unread or read **Player Mail** with item attachment(s) (e.g., sent by a friend or alt account).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> take attachment(s) via **Take Attachments** (and optionally note if tested via **Take All** on the Player tab).
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test C4 — Guild Store Purchase Mail

**Verifies:** `ClassifyMail` `fromSystem` + subject matching `"purchased"` / `"bought"` -> `Guild Store Purchase`.

**Steps:**

1. Buy **1–2 cheap items** from a Guild Trader so **Guild Store Purchase** mail arrives.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> take the Guild Store Purchase attachment(s) (note whether you used **Take Attachments** or **Take All**).
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes:**

```text

```

---

### Test C5 — Returned / Expired / Cancelled Mail

**Verifies:** `ClassifyMail` `returned == true` or subject matching `"returned"`, `"expired"`, `"canceled"` -> `Returned Mail`, and whether expired/canceled guild store mails set `returned == true` so `MAIL_RETURNED_KEYWORDS` in `en.lua` can be trimmed/removed.

**Steps:**

1. Have a **Returned** player mail (friend clicked Return), **Expired** guild store listing mail, or **Cancelled** listing mail with an attached item.
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> take the attachment(s).
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Exact Mail Subject & Notes (if misclassified):**

```text

```

---

### Test C6 — System Mail (Non-Hireling)

**Verifies:** `System Mail` fallback (`Rewards for the Worthy`, PvP Campaign Reward, Endeavor/Event/Admin mail with attachments).

**Steps:**

1. Have a **non-hireling System Mail** with an item attachment (`Rewards for the Worthy`, Event mail, Campaign mail, etc.).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> take the attachment(s).
4. Open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Exact Mail Sender / Subject & Notes:**

```text

```

---

### Test C7 — Mixed-Category System Mail Bulk "Take All"

**Verifies:** `PrepareBulkMailTake` summary label when System tab holds **multiple categories at once** (e.g., Hireling Mail + Guild Store Purchase + System Mail taken together with **Take All**).

**Steps:**

1. Ensure your **System** mail tab currently has **at least 2 different mail categories** with attachments waiting (for example: Hireling Mail + a Guild Store Purchase + Rewards for the Worthy).
2. Run `/reloadui` and wait for `[LTT] v1.3.0 Addon Loaded & Router Active.`.
3. Open Mailbox -> go to the **System** tab -> click **Take All** (without individually opening/taking them first).
4. Wait 2–3 seconds until bulk take completes, then open `/ltt` -> **Raw Text Log** -> copy all lines below.

**LTT Raw Text Log (`/ltt`):**

```text

```

**Mer Torchbug Output / Notes (which mail types were in System tab?):**

```text

```
