# Loot Tracking History & Lessons Learned (`LootTrackTest`)

This document tracks architectural decisions, failed approaches (so we do not repeat them), and ongoing findings for `LootTrackTest` and [`LibLootTracker`](../LibLootTracker/LibLootTracker.lua). The verified engine is now extracted into the standalone [`LibLootTracker`](../LibLootTracker/LibLootTracker.lua) library consumed by both `LootTrackTest` and `MatLog`.

For the full scenario-by-scenario status and test-version matrix, see [`docs/loot-scenarios.md`](loot-scenarios.md).

### 35. Live Stolen Detection Gaps (`OwnedContainer`, `Pickpocket`, `Safebox`, Murdered Citizen `Corpse`) & `LOOT_TYPE_QUEST_ITEM` (`LibLootTracker v1.3.13` / `LootTrackTest v1.5.4`)
- **Live Report (2026-11-20):** Screenshot of `LootTrackTest` `Data Table` showed `OwnedContainer` (`Barrel`, `Sack`, `Trunk`), `Pickpocket` (`Goldyn Dalvani`), and murdered citizen `Corpse` (`Goldyn Dalvani`) all missing `Yes` in the `Stolen` column and `OwnedContainer` rendering yellow instead of red (`Coins` only worked via `CURRENCY_CHANGE_REASON_LOOT_STOLEN`, and `Pickpocket` only appeared red because `SOURCE_COLORS[ST.PICKPOCKET]` is hardcoded to `STOLEN_OTHER_COLOR`).
- **Root Cause:**
  1. In live ESO, `EVENT_LOOT_RECEIVED`'s 11th parameter (`isStolen`) and `IsItemLinkStolen(rawItemLink)` both return `false` for stolen items in world containers, pickpocketing, safeboxes, and citizen corpses (`effectiveStolen` only checked `isStolen`, `THIEVES_TROVE`, and `IsItemLinkStolen`).
  2. `SnapshotCurrentLootWindow()` only unpacked 2 of `GetLootItemInfo(i)`'s 11 returns, discarding the 8th return `bool isStolen`.
  3. `OnInventoryUpdate()` did not capture `IsItemStolen(BAG_BACKPACK, slotIndex)` for stolen items entering the backpack (needed for sources like murdered citizen corpses whose `Corpse` source type is shared with non-stolen mobs).
- **Fixed in `LibLootTracker v1.3.13` / `LootTrackTest v1.5.4`:**
  1. Added `IsAlwaysStolenSource(sourceType, subSourceType)` (`PICKPOCKET`, `OWNED_CONTAINER`, `THIEVES_TROVE`, `SAFEBOX`) applied in both `OnLootReceived()` and `OnCurrencyUpdate()`.
  2. Recorded newly acquired `IsItemStolen(BAG_BACKPACK, slotIndex)` item IDs in `state.recentStolenItems` (`2000ms` counted window) inside `OnInventoryUpdate()` (using `GetItemId(bagId, slotIndex)` without touching `GetItemLink` for non-stolen items) and consumed them in `OnLootReceived()` as `invStolen` so murdered citizen corpses flag `isStolen = true` without misflagging non-stolen mobs/livestock.
  3. Unpacked `GetLootItemInfo(i)`'s 8th return (`lootIsStolen`) in `SnapshotCurrentLootWindow()`, stored `expected.isStolen`, and unified `knownStolen` across `isStolen`, `isPickpocket`, `expectedStolen`, `linkStolen`, and `invStolen` (also upgrading `WORLD_CONTAINER` -> `OWNED_CONTAINER`).
  4. Added `LOOT_TYPE_QUEST_ITEM` -> `ITEM_CATEGORY.QUEST_ITEM` (clearing non-link plain text `rawItemLink` to `""`) in `OnLootReceived()` and `IsValidItemLink` guard in `LootTrackUI.ShowItemTooltip`, plus exposed `LTT.SetupRow` for unit testing `Stolen` column rendering and row colors.
- **Offline Verification:** `LibLootTracker` **46/46** and `LootTrackTest` **9/9** Taneth specs passing. Pending live re-test (`Tests A1, A3, A10, A13`).

### 34. Live Verification (Thieves Trove, Antiquity Excavation, Resource Nodes) & `LootTrackTest v1.5.3` Column Layout
- **Live Verification (2026-11-17):**
  - **Test A5 (`Thieves Trove`, `LibLootTracker v1.3.12`):** Verified working in-game with `isStolen = true`.
  - **Test A15 (`Antiquity Excavation`, `LibLootTracker v1.3.11`):** Verified on `Fossil, Mud Hopper` (`Furnishing` + bonus `Indeko` `Material`, `Guar Tallow Candle` `Treasure`, `Dragon Paperweight` `Treasure`), all attributed to `[Treasure/Antiquity] Fossil, Mud Hopper`.
  - **Test A6 (`Resource Nodes`, `LibLootTracker v1.3.11`):** Verified on `Platinum Seam`, `Rubedite Ore`, `Runestone`, `Ancestor Silk`, `Bugloss`, and `Fleshflies` (`Critter`).
- **UI Column Adjustments (`LootTrackTest v1.5.3`):**
  - Moved `Category` (`Cat`) to the left of `Item` (`Time -> SourceType -> SubSourceType -> SourceName -> Qty -> Stolen -> Cat -> Item`).
  - Widened `Time` (`66` -> `72`), `SourceType` (`114` -> `120`), `SubSourceType` (`118` -> `136`), `SourceName` (`128` -> `175` so `"Fossil, Mud Hopper"` fits without ellipsis), `Qty` (`42` -> `44`), `Stolen` (`52` -> `66` so `"STOLEN"` no longer truncates to `"STOL..."`), and `Cat` (`84` -> `96`).

### 33. Thieves Trove Items Missing `isStolen` Flag (`LibLootTracker v1.3.12`)
- **Live Report (2026-11-17):** Looting a `Thieves Trove` logged `[Treasure/ThievesTrove] Thieves Trove` with `Gold` flagged `Stolen = Yes` (via `CURRENCY_CHANGE_REASON_LOOT_STOLEN`), but all 4 items (`Wondrous Nowhere Key`, `Coarse Chalk`, `Large Stolen Shipment`, `Lockpick`) had `Stolen` blank because `EVENT_LOOT_RECEIVED` passed `isStolen = false`.
- **Fixed in `LibLootTracker v1.3.12`:** Added `effectiveStolen` in `OnLootReceived()` checking `isStolen == true`, `subSourceType == SUB_SOURCE_TYPE.THIEVES_TROVE`, or `IsItemLinkStolen(rawItemLink) == true`.
- **Offline Verification:** `LibLootTracker` **39/39** and `LootTrackTest` **7/7** Taneth specs passing. Pending live re-test (Test A5).

### 32. Antiquity Digging Bonus Loot & Gold (`LibLootTracker v1.3.11`)
- **Problem:** Bonus loot unearthed during antiquarian digs (gold, materials, and sellable `ITEMTYPE_TREASURE` items) was not tracked or attributed by `LibLootTracker`.
- **Root Cause:**
  1. Gold from antiquity digs arrives via `EVENT_CURRENCY_UPDATE` with `CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD` (`11`), which was not in `lootCurrencyReasons`.
  2. Bonus items from antiquity digs enter `BAG_BACKPACK` / `BAG_VIRTUAL` via `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` (outside `EVENT_LOOT_RECEIVED`), which `OnInventoryUpdate()` fast-exited past.
- **Implemented in `LibLootTracker v1.3.11`:**
  1. Added `SUB_SOURCE_TYPE.ANTIQUITY = "Antiquity"` (under `SOURCE_TYPE.TREASURE`), `INTERACTION_ANTIQUITY_DIG_SPOT` support in `ClassifyWorldSource()`, and `CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD` (`11`) in `InitLootCurrencyReasons()` / `OnCurrencyUpdate()`.
  2. Registered `EVENT_ANTIQUITY_DIGGING_READY_TO_PLAY`, `EVENT_ANTIQUITY_DIGGING_BONUS_LOOT_UNEARTHED`, `EVENT_ANTIQUITY_DIGGING_GAME_OVER` (clearing on non-victory flags, arming 10s post-dig window on victory), and `EVENT_STOP_ANTIQUITY_DIGGING`, resolving the antiquity name via `GetDigSpotAntiquityId()` + `GetAntiquityName()`.
  3. Handled `pendingAntiquityDig` in `OnInventoryUpdate()` and `ResolveLootSource()` / `OnLootReceived()` with item deduplication (`RecordAntiquityItem` / `ConsumeDuplicateAntiquityItem`).
- **Offline Verification:** `LibLootTracker` **37/37** and `LootTrackTest` **7/7** Taneth specs passing. Pending live verification.

### 31. Treat Killed Critters/Livestock as `Corpse` (`Search` + `OBJECT`), Keep `Critter` for Gathered Insects (`LibLootTracker v1.3.10`)
- **Live Log & `/tbe` Trace (2026-11-16 17:28:08–17:50:12):**
  - `Shadowsilk Ravager` (`17:28:08`) classified as `ResourceNode / Critter` when `recentUnitNames` supplied `INTERACT_TARGET_TYPE_OBJECT` while `isDeadUnit` was false.
  - Killed critters (`Snake`, `Scuttler`, `Spider`, `Sheep`) can also be AoE-looted alongside enemies, so classifying `Search` + `INTERACT_TARGET_TYPE_OBJECT` as `Corpse / Corpse` is cleaner and avoids misclassifying real enemies as `Critter`, while gathered flying insects (`Torchbug`, `Butterfly`, `Fleshfly`, etc., using `"Take"` + `ITEMTYPE_REAGENT`/`ITEMTYPE_LURE`) remain `ResourceNode / Critter`.
  - `/tbe` on AoE corpse loot (`17:50:12`) confirmed that with **Auto-Loot enabled**, ESO skips `EVENT_LOOT_UPDATED` completely (`EVENT_CLIENT_INTERACT_RESULT` -> `EVENT_LOOT_RECEIVED` -> `EVENT_CURRENCY_UPDATE` -> `EVENT_LOOT_CLOSED`), so `GetLootTargetInfo()` never returns `INTERACT_TARGET_TYPE_AOE_LOOT` (`6`). `(AoE)` / `CorpseAoE` therefore only applies when the loot window opens (`EVENT_LOOT_UPDATED` with Auto-Loot off or unlooted items).
- **Offline Verification:** `LibLootTracker` **36/36** and `LootTrackTest` **7/7** Taneth specs passing.

### 30. `LockedInteract` AoE Corpse Flag (`CorpseAoE` / `"{target} (AoE)"`) (`LibLootTracker v1.3.9`)
- **Live Report (2026-11-16):** Multi-corpse AoE looting showed `[Corpse/Corpse] <Targeted Corpse>` without `(AoE)`.
- **Root Cause:** In `ResolveLootSource()`'s `LockedInteract` branch, `ClassifyWorldSource()` was called with `isAoELoot` hardcoded to `false`, even when `lockedTargetType == INTERACT_TARGET_TYPE_AOE_LOOT`.
- **Fixed in `LibLootTracker v1.3.9`:** Passed `lockedIsAoE = (lockedTargetType == INTERACT_TARGET_TYPE_AOE_LOOT)` in `ResolveLootSource()` and checked `targetType == INTERACT_TARGET_TYPE_AOE_LOOT` in `ClassifyWorldSource()`.
- **Offline Verification:** `LibLootTracker` **36/36** and `LootTrackTest` **7/7** Taneth specs passing.

### 29. 1-HP Critter `Search` Timing (`Scuttler` / `Snake` -> `ResourceNode / Critter`) (`LibLootTracker v1.3.8`)
- **Live Log (2026-11-16 17:00:13 & 17:01:21):** Looting dead `Snake` (`Small Game`) and `Scuttler` (`Poultry`) logged `[Container/WorldContainer]` when `EVENT_LOOT_RECEIVED` fired in the same tick as `ClientInteractResult` before `EVENT_LOOT_UPDATED` populated `state.lastLootTarget` (and with `GetLootTargetInfo()` returning `NONE`), whereas `Spider` (`Crawlers, Foul Bait`) was promoted via `ITEMTYPE_LURE`.
- **Fixed in `LibLootTracker v1.3.8`:** `OnReticleTargetChanged()` now records `state.recentUnitNames[lowerUnitName]` (`30000ms` TTL) whenever `DoesUnitExist("reticleover")` is `true` (even on living critters with no interact prompt). `ResolveLootSource()` uses that as a fallback for `lockedTargetType = INTERACT_TARGET_TYPE_OBJECT` when `lastLootTarget` and `GetLootTargetInfo()` are unavailable.
- **Offline Verification:** `LibLootTracker` **35/35** and `LootTrackTest` **7/7** Taneth specs passing.

### 28. Dead `reticleover` Unit Hijacking Nearby Containers (`LibLootTracker v1.3.7`)
- **Live Log (2026-11-16 16:31:49–16:32:04):** After looting dead enemy `Spider` corpses, interacting with a nearby `Heavy Sack` (`16:31:52`) and `Desk` (`16:31:58`) resolved as `[Corpse/Corpse] Heavy Sack` and `[Corpse/Corpse] Desk`.
- **Root Cause:** In ESO, `DoesUnitExist("reticleover")` / `IsUnitDead("reticleover")` can still point to a dead enemy corpse near/behind a world container while `GetGameCameraInteractableActionInfo()` targets the container (`Heavy Sack` / `Desk`), causing `ReadReticleTarget()` to set `isDeadUnit = true` on the container.
- **Fixed in `LibLootTracker v1.3.7`:**
  1. In `ReadReticleTarget()`, `isDeadUnit` now verifies `GetUnitName("reticleover")` matches `cleanName` (when both are non-empty) so a dead mob under/near the reticle does not taint an unrelated container.
  2. In `ClassifyWorldSource()`, `isDeadUnit` no longer overrides `INTERACT_TARGET_TYPE_FIXTURE` targets as `Corpse`.
- **Offline Verification:** `LibLootTracker` **34/34** and `LootTrackTest` **7/7** Taneth specs passing.

### 27. Alphabetical `en.lua` & Evaluating Removal of Generic World Container Keywords (`LibLootTracker v1.3.4`–`v1.3.5`)
- **Implemented in `LibLootTracker v1.3.4`–`v1.3.5`:**
  1. Sorted all keyword/pattern arrays in [`LibLootTracker/lang/en.lua`](../LibLootTracker/lang/en.lua) alphabetically (preserving outer `WORLD_SOURCE_RULES` priority order).
  2. Commented out the generic world container noun list (`backpack`..`wardrobe`) in `WORLD_SOURCE_RULES` while evaluating whether it is needed at all, since `ClassifyWorldSource()` already classifies `isStealing` as `OwnedContainer` and `isSearchAction` (`SI_GAMECAMERAACTIONTYPE1` `"Search"`) as `WorldContainer`.
- **Offline Verification:** `LibLootTracker` **33/33** and `LootTrackTest` **7/7** Taneth specs passing.

### 26. Full UESP Hireling Senders + `BasaTools` Visible Resize Grip & `LootTrackTest` Table Resize Refresh (`LibLootTracker v1.3.3` / `LootTrackTest v1.5.2` / `BasaTools v1.5.2`)
- **Implemented in `LibLootTracker v1.3.3`:**
  1. Populated `lib.L.MAIL_HIRELING_SENDERS` in [`LibLootTracker/lang/en.lua`](../LibLootTracker/lang/en.lua) with all 25+ ESO hireling NPCs (including `Abnab`/`Ezdab`, `Aksel Rockbiter`, `Eron Salt`, `Farrokh`, `Gaereleth Surefoot`, `Gavin Gavonne`, `Granny Gravius`, `Karamel Little-Leaf`, `Low-Neck`, `Ludovic Laumont`, `Madam Firilanya`/`Madame Firilanya`, `Margog the Hammer`, `Melina Cassel`, `Nonette Gavonne`, `Orbinor`, `Pacrooti`, `Sixul the Thorough`, `Uraviin Dres`, `Urbek`, `Valgus the Barrow-breaker`, `Valinka Stoneheaver`, `Valyne Hlan`, `Veesk-Olan`, `Velothril Sisters`, and `Zukki-dar`). Note: ESO's `GetMailItemInfo()` only provides `MAIL_CATEGORY_PLAYER_MAIL`, `MAIL_CATEGORY_SYSTEM_MAIL`, and `MAIL_CATEGORY_INFO_ONLY_SYSTEM_MAIL` with no dedicated hireling flag, so subject + sender matching remains required.
  2. Updated `MatchesAnyPattern(lowerText, patterns, plain)` in [`LibLootTracker/LibLootTracker.lua`](../LibLootTracker/LibLootTracker.lua) so `MAIL_HIRELING_SENDERS` uses plain substring matching (`plain = true`) instead of Lua patterns, preventing `-` in hyphenated names (`Karamel Little-Leaf`, `Low-Neck`, `Valgus the Barrow-breaker`, `Veesk-Olan`, `Zukki-dar`) from being treated as a non-greedy quantifier.
- **Implemented in `BasaTools v1.5.2` / `LootTrackTest v1.5.2`:**
  1. Increased `BasaToolsWindow` `resizeHandleSize` from `12` to `16` in [`BasaTools/BasaTools.xml`](../BasaTools/BasaTools.xml) / [`BasaTools/BasaTools.lua`](../BasaTools/BasaTools.lua), added a visible bottom-right `ResizeGrip` indicator (`mouseEnabled="false"`), and wired `spec.onResize` in `OnResizeStop` so active tabs refresh on resize.
  2. Added `LTT.OnPanelResized(panel)` in [`LootTrackTest/LootTrackUI.lua`](../LootTrackTest/LootTrackUI.lua) (wired via [`BasaTools/BasaToolsLootTrackTest.lua`](../BasaTools/BasaToolsLootTrackTest.lua)) to update `ZO_ScrollList` height and re-commit visible rows when `Data Table` is resized.
- **Offline Verification:** `LibLootTracker` **33/33** and `LootTrackTest` **7/7** Taneth specs passing.

### 26. 1-HP Critters (`Frog`, `Spider`, `Snake`) `Search` + `Reagent`/`Lure` Promotion (`LibLootTracker v1.3.5`)
- **Live Log (2026-11-16 16:08:09):** `ClientInteractResult(0): target=Frog locked=Frog action=Search` -> `LootResolved(LockedInteract): item=Guts, Lake Bait -> [Container/WorldContainer] Frog` (under Auto-Loot, `GetLootTargetInfo()` had already cleared by the time `EVENT_LOOT_RECEIVED` fired).
- **Fixed in `LibLootTracker v1.3.5`:** Extended `OnLootReceived()`'s `ITEMTYPE_REAGENT` / `ITEMTYPE_LURE` `ResourceNode / Critter` promotion to also cover unlisted `Container / WorldContainer` targets (when `sourceName` doesn't match `WORLD_SOURCE_RULES`), so 1-HP critters (`Frog`, `Spider`, `Snake`) classify as `ResourceNode / Critter` even when `GetLootTargetInfo()` clears before `EVENT_LOOT_RECEIVED`.
- **Offline Verification:** `LibLootTracker` **32/32** and `LootTrackTest` **6/6** Taneth specs passing.

### 25. Livestock & 1-HP Critters (`ResourceNode / Critter`) + Live `GetLootTargetInfo()` Fallback (`LibLootTracker v1.3.2`)
- **Live Log (2026-11-16 15:04:58):** `ClientInteractResult(0): target=Sheep locked=Sheep action=Search` -> `LootResolved(LockedInteract)` ran before `EVENT_LOOT_UPDATED` populated `state.lastLootTarget`, leaving `lockedTargetType = nil`.
- **Fixed in `LibLootTracker v1.3.2`:**
  1. In `ResolveLootSource()`, when `state.lastLootTarget` is `nil`, fall back to `GetLootTargetInfo()` to read `liveTargetType` (`INTERACT_TARGET_TYPE_OBJECT` vs `FIXTURE`).
  2. Mapped `isDeadUnit == false` + `INTERACT_TARGET_TYPE_OBJECT` + `Search` (dead livestock like `Sheep`/`Cow` and 1-HP critters like `Spider`/`Snake`) to `SOURCE_TYPE.RESOURCE_NODE` / `SUB_SOURCE_TYPE.CRITTER` alongside live-gathered insects (`Torchbug`, `Butterfly`, `Fleshfly`), while combat enemies (`isDeadUnit == true` or `AOE_LOOT`) remain `Corpse`.
- **Offline Verification:** `LibLootTracker` **32/32** and `LootTrackTest` **6/6** Taneth specs passing.

### 24. Livestock Corpse (`INTERACT_TARGET_TYPE_OBJECT`) Fix & UI Column Widths (`LibLootTracker v1.3.1` / `LootTrackTest v1.5.1`)
- **Live Finding (2026-11-16):** Dead livestock (`Cow`, `Sheep`) return `DoesUnitExist("reticleover") == false` and `IsUnitDead("reticleover") == false`, with `GetLootTargetInfo()` reporting `targetType = INTERACT_TARGET_TYPE_OBJECT` (`1`), `action = "Search"`, and `isOwned = true`—which caused them to classify as `Container / WorldContainer`.
- **Fixed in `LibLootTracker v1.3.1`:** Passed `targetType` into `ClassifyWorldSource()` so `INTERACT_TARGET_TYPE_OBJECT` + `Search` (after `WORLD_SOURCE_RULES` / `Treasure` / `ResourceNode` checks) classifies as `SOURCE_TYPE.CORPSE` / `SUB_SOURCE_TYPE.CORPSE` even when `isDeadUnit == false` and `isOwned == true`.
- **Fixed in `LootTrackTest v1.5.1`:** Widened `SourceType` (`104` → `114`) and `Stolen` (`44` → `52`) columns in `LootTrackUI.xml` so `"ResourceNode"` and `"Stolen"` no longer truncate.
- **Offline Verification:** `LibLootTracker` **32/32** and `LootTrackTest` **6/6** Taneth specs passing.

### 23. `SOURCE_TYPE` / `SUB_SOURCE_TYPE` Contract & AoE Corpse Naming (`LibLootTracker v1.3.0` / `LootTrackTest v1.5.0` / `MatLog v1.2.3`)
- **Implemented in `LibLootTracker v1.3.0`:**
  1. Replaced `SOURCE_CATEGORY` / `payload.sourceCategory` with a 2-level PascalCase enum hierarchy: `SOURCE_TYPE` (`Corpse`, `Container`, `Treasure`, `ResourceNode`, `QuestReward`, `Mail`, `Fishing`, `Pickpocket`, `WorldLoot`, `Unknown`) and `SUB_SOURCE_TYPE` (`Corpse`, `CorpseAoE`, `WorldContainer`, `OwnedContainer`, `DailyWritReward`, `InventoryCoffer`, `Chest`, `Safebox`, `HeavySack`, `ThievesTrove`, `TreasureMap`, `HiddenTreasureBag`, `SurveyNode`, `PsijicPortal`, `GiantClam`, `Critter`, `DeliveryCrate`, `HirelingMail`, `PlayerMail`, `GuildStorePurchase`, `ReturnedMail`, `SystemMail`, `FishingHole`, `FishFillet`, etc.).
  2. Formatted `INTERACT_TARGET_TYPE_AOE_LOOT` corpse `sourceName` as `"{target} (AoE)"` (e.g., `"Reef Viper (AoE)"`) via `lib.L.AOE_CORPSE_FORMAT` in `LibLootTracker/lang/en.lua`.
- **Updated Consumers:**
  - `LootTrackTest v1.5.0`: Added a sortable **`Sub-Source`** column (`SubSourceType`) to `LootTrackUI.xml` / `LootTrackUI.lua` and updated `LTT.GetSourceColor(sourceType, subSourceType, isStolen)` and `[SourceType/SubSourceType]` chat/log formatting.
  - `MatLog v1.2.3`: Updated `MatLog.MapLibLootSource(sourceType, subSourceType)` to switch cleanly on `SUB_SOURCE_TYPE.HIRELING_MAIL`, `SUB_SOURCE_TYPE.DAILY_WRIT_REWARD`, and `SOURCE_TYPE.MAIL`.
- **Offline Verification:** `LibLootTracker` **32/32** and `LootTrackTest` **6/6** Taneth specs passing.

### 22. Language-Independent `Corpse` Detection, `Hidden Treasure Bag`, `Resource Node` Insects/Clams/Portals & `Unknown` Fallback (`LibLootTracker v1.2.4` / `BasaTools v1.5.1`)
- **Live Observations (2026-11-16):**
  - Dead enemies (`Salamander`, `Gryphon`, `Coral Crab`) use ESO's `"Search"` action (`SI_GAMECAMERAACTIONTYPE1`), causing `lowerAction == "search"` to misclassify corpses as `World Container`, while `Psijic Portal` uses `"Loot"` and misclassified as `Corpse`.
  - Mer Torchbug `/tbd` on a Gryphon corpse confirmed `DoesUnitExist("reticleover") == true` and `IsUnitDead("reticleover") == true`.
  - `Hidden Treasure Bag` (Isobel companion Treasure Chest bonus) was logging as `Inventory Coffer`; overland insects (`Torchbug`, `Butterfly`, etc.) and `Giant Clam` were logging as `World Loot`.
- **Implemented in `LibLootTracker v1.2.4`:**
  1. Captured `isDeadUnit = DoesUnitExist("reticleover") and IsUnitDead("reticleover")` in `ReadReticleTarget()` and treated `INTERACT_TARGET_TYPE_AOE_LOOT` as `isDeadUnit = true`, classifying `Corpse` before `WorldSourceRules` / `World Container` (and using localized `GetString(SI_GAMECAMERAACTIONTYPE*)` for `Search` / `Harvest` / `Steal`).
  2. Added `"hidden treasure bag"` -> `SOURCE_CATEGORY.TREASURE` in `ClassifyInventoryContainer()`.
  3. Added `"giant clam"` and `"psijic portal"` -> `SOURCE_CATEGORY.RESOURCE_NODE` in `WorldSourceRules`, and promoted `WORLD_LOOT` items with `ITEMTYPE_REAGENT` or `ITEMTYPE_LURE` (when `sourceName ~= "Unknown"` and `not isStolen`) to `RESOURCE_NODE` in `OnLootReceived()` to cover all insect types without a species list.
  4. Changed `ResolveLootSource()`'s completely unresolved `Fallback` (when `not isStolen`) from `WORLD_LOOT` to `SOURCE_CATEGORY.UNKNOWN` (`"Unknown Source"`).
  5. Added language-independent `isLockpick` / `ADDITIONAL_INTERACT_INFO_LOCKED` and `INTERACTION_TREASURE_MAP` → `TREASURE` enum checks, and extracted all remaining keyword lists (`WORLD_SOURCE_RULES`, inventory container keywords, mail keywords) into `LibLootTracker/lang/en.lua` using ESO's standard `lang/en.lua` + `lang/$(language).lua` manifest pattern.
- **Implemented in `BasaTools v1.5.1`:**
  - Defined `BasaTools.BRAND_COLOR_HEX = "FF69B4"` in `BasaToolsShared.lua` and wired `SI_BINDING_CATEGORY_BASATOOLS` in `Bindings.xml` / `BasaTools.lua` so the Keybindings UI category matches the Add-On Manager title color.
- **Offline Verification:** `LibLootTracker` **32/32** and `LootTrackTest` **6/6** Taneth specs passing.

### 21. `Quest Reward` Tracking, `Treasure` Consolidation, & Stolen UI Color Categories (`LibLootTracker v1.2.2`–`v1.2.3` / `LootTrackTest v1.4.5`)
- **Scope Decisions:**
  - **Out of scope:** Golden Pursuits (`PROMOTIONAL_EVENTS`), Tamriel Tomes / Seasons (`TAMRIEL_TOMES`), Crown Store (`MARKET`), and general multi-currency wallet accounting (keep `EVENT_CURRENCY_UPDATE` scoped to looted/stolen/pickpocketed/kill/currency-container gold + quest reward gold).
- **Implemented in `LibLootTracker v1.2.2`–`v1.2.3`:**
  1. Added `SOURCE_CATEGORY.QUEST_REWARD = "Quest Reward"` via `EVENT_QUEST_COMPLETE_DIALOG`, `CompleteQuest()` pre-hook, `EVENT_QUEST_COMPLETE`, and `"delivery crate"` in `WorldSourceRules` (so daily writ turn-ins at Delivery Crates and quest gold share `Quest Reward`, while opened coffers remain `Daily Writ Reward`).
  2. Added `CURRENCY_CHANGE_REASON_QUESTREWARD` (`4`) to `OnCurrencyUpdate()` so quest gold also logs under `[Quest Reward] <Quest Name>`.
  3. Consolidated `HEAVY_SACK`, `CHEST`, and `TREASURE_MAP` (plus `Safebox` / `Strongbox`) into `SOURCE_CATEGORY.TREASURE = "Treasure"`, relying on `isStolen` to distinguish stolen safebox/strongbox loot from overland treasure.
- **Implemented in `LootTrackTest v1.4.5`:**
  1. Added `isStolen` to `LTT.TableRows` and a sortable **`Stolen`** column in `LootTrackUI.xml` / `LootTrackUI.lua`.
  2. Updated `LTT.GetSourceColor(sourceType, isStolen)` with distinct red shades for stolen `Treasure` (`{ 0.95, 0.30, 0.30 }`), `Owned Container` (`{ 1.0, 0.45, 0.40 }`), and other stolen items (`{ 0.88, 0.35, 0.45 }`).
- **Offline Verification:** `LibLootTracker` **31/31** and `LootTrackTest` **6/6** Taneth specs passing.

### 20. Optimization & Simplification Pass (`LibLootTracker v1.2.1` / `LootTrackTest v1.4.4`)
- **Evaluated Community Libraries:** Kept `LibLootTracker` zero-dependency (`## IsLibrary: true`) because ESO's event correlation (`EVENT_LOOT_RECEIVED`, `EVENT_INVENTORY_SINGLE_SLOT_UPDATE`, `EVENT_MAIL_*`, `EVENT_CRAFT_COMPLETED`) has no community library drop-in replacement, and `LootTrackTest` is hosted inside `BasaTools` using native `ZO_ScrollList` / `ZO_SortHeaderGroup`.
- **Optimizations & Simplifications (`LibLootTracker.lua`: 1,209 -> 1,156 lines, 53 lines eliminated):**
  1. Unified `materialTypes` and `ClassifyItem()` into a single `O(1)` lookup table (`ITEM_TYPE_TO_CATEGORY`, lazily initialized once via `InitItemCategories()`).
  2. Added an `O(1)` fast-path early return at the top of `OnInventoryUpdate()` when no `pendingBulkMailTake`, `pendingMailStrictMatches`, or `pendingFishUse` is active.
  3. Extracted `ReadReticleTarget()`, `EmitResolvedItemLoot()`, `PreHookGlobal()`, and `ApplyPickpocketOverride()`, and removed unused `reason` parameter from `UpdateMailCache()`.
- **`LootTrackTest` (`v1.4.4`) UI Optimizations:**
  1. `AddLog()` now refreshes only the currently visible pane (`LogPane` or `TablePane`) instead of sorting/committing `ZO_ScrollList` on every loot event while viewing `Raw Text Log`.
  2. Extracted `SetRowLabel()` in `SetupRowCallback()` and capped `LTT.SessionLogText` at 2,000 lines via `AppendSessionLogLine()`.
- **Offline Verification:** `LibLootTracker` **30/30** and `LootTrackTest` **6/6** Taneth specs passing.

### 19. Fish Filleting Support — Inventory `Use` & Provisioning Station `Fillet` / `Fillet All` (`LibLootTracker v1.2.0`)
- **Problem:** Filleting fish (both single `Use` in inventory and `Fillet` / `Fillet All` at a Provisioning station) does not fire `EVENT_LOOT_RECEIVED` in ESO.
- **Mer Torchbug `/tbe` Live Traces (2026-11-15):**
  1. **Single fish `Use` in inventory:** Fires `EVENT_INVENTORY_ITEM_USED(itemSoundCategory)` (`ITEM_SOUND_CATEGORY_FISH = 43`), followed by `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` (consuming the fish, `stackCountChange < 0`) and `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` (granting `Fish` / `Perfect Roe`, `stackCountChange > 0`). Note: `UseItem` is `@protected` in ESO, so we do NOT hook `UseItem`.
  2. **Provisioning station `Fillet` / `Fillet All`:** `ZO_FishFillet_Shared` calls `PrepareDeconstructMessage()` -> `AddItemToDeconstructMessage(bagId, slotIndex, quantity)` -> `SendDeconstructMessage()`, firing `EVENT_CRAFT_STARTED`, intermediate `EVENT_INVENTORY_SINGLE_SLOT_UPDATE`s, and `EVENT_CRAFT_COMPLETED(CRAFTING_TYPE_PROVISIONING)`.
- **Implemented in `LibLootTracker v1.2.0`:**
  1. Registered `EVENT_INVENTORY_ITEM_USED` (`ITEM_SOUND_CATEGORY_FISH`) to arm `state.pendingFishUse` (`3000ms` window) so positive `BAG_BACKPACK` / `BAG_VIRTUAL` `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` gains log under `[Fishing] Fillet (Inventory)`.
  2. Pre-hooked public `PrepareDeconstructMessage`, `AddItemToDeconstructMessage` (checking `GetItemType(bagId, slotIndex) == ITEMTYPE_FISH`), and `SendDeconstructMessage`, plus `EVENT_CRAFT_STARTED` and `EVENT_CRAFT_COMPLETED`, logging `GetNumLastCraftingResultItemsAndPenalty()` / `GetLastCraftingResultItemInfo(i)` / `GetLastCraftingResultItemLink(i)` under `[Fishing] Fillet (N Fish)` while suppressing duplicate `OnInventoryUpdate` logging during station crafts and ignoring non-fish deconstruction.
  3. Added 2 Taneth specs (`29` total in `LibLootTracker` suite).
- **Verified in-game (2026-11-15):** Both single-fish inventory `Use` and Provisioning station `Fillet All` confirmed working in `LootTrackTest` (`v1.4.3` / `LibLootTracker v1.2.0`) and `MatLog`.

### 18. `LootTrackTest v1.4.0` as `BasaTools` Tab & Unified Table/Text UI (`BasaTools v1.5.0` / `MatLog v1.2.1`)
- **UI & Module Integration:**
  1. Integrated `LootTrackTest` (`v1.4.0`, `## DependsOn: BasaTools LibLootTracker`, `LootTrackTestSaved`) as a `BasaTools` tab via [`BasaTools/BasaToolsLootTrackTest.lua`](../BasaTools/BasaToolsLootTrackTest.lua); `/ltt` and `/loottrack` now open `BasaTools` directly to the **LootTrack** tab.
  2. Added an **Enable** checkbox (`LTT.SetEnabled(enabled)`) to dynamically register/unregister `LibLootTracker` callbacks and persist state across `/reloadui`.
  3. Standardized `LootTrackTest` on `BasaTools` / `LibScanner` read-only multiline `EditBox` (`ZO_MultiLineEditBackdrop_Keyboard` + `ZO_DefaultEditMultiLineForBackdrop`) and `MatLog`-style `ZO_DefaultBackdrop` + `ZO_SortHeaderGroup` + `ZO_ScrollList` + `ZO_ThinListBgStrip` + `ItemTooltip` hover popups.
  4. Compacted `MatLog` (`v1.2.1`) rows (`42px` → `26px`, `ZoFontGameSmall`) by splitting `Gold` into separate single-line **Unit** and **Total** sortable columns.

### 17. World & Container Currency / Gold Loot Tracking (`LibLootTracker v1.1.0`)
- **Problem:** Looting or stealing gold from a pile of coins in the world (or currency from containers/pickpocketing) does not fire `EVENT_LOOT_RECEIVED` — ESO delivers currency changes via `EVENT_CURRENCY_UPDATE(currencyType, currencyLocation, newAmount, oldAmount, reason, reasonSupplementaryInfo)`.
- **Implemented in `LibLootTracker v1.1.0`:**
  1. Added `LibLootTracker.ITEM_CATEGORY.CURRENCY` (`"Currency"`).
  2. Extracted shared `ResolveLootSource(isStolen, isPickpocket)` from `OnLootReceived` so both item and currency loot use the exact same source-resolution priority (`LastLootTarget(Item)` -> `LockedInteract` -> `LastLootTarget` -> `LastReticle` -> `Pickpocket` -> `Fallback`).
  3. Registered `EVENT_CURRENCY_UPDATE` (`OnCurrencyUpdate`), filtering to `CURRENCY_LOCATION_CHARACTER` / `CURRENCY_LOCATION_ACCOUNT`, positive deltas (`newAmount > oldAmount`), and loot-related reasons (`CURRENCY_CHANGE_REASON_LOOT`, `CURRENCY_CHANGE_REASON_LOOT_STOLEN`, `CURRENCY_CHANGE_REASON_PICKPOCKET`, `CURRENCY_CHANGE_REASON_LOOT_CURRENCY_CONTAINER`, `CURRENCY_CHANGE_REASON_KILL`).
  4. Added 3 Taneth specs (`27` total in `LibLootTracker` suite). Pending live verification.

### 16. Standalone `LibLootTracker` Library & `MatLog` Integration (`LibLootTracker v1.0.0` / `LootTrackTest v1.3.0` / `MatLog v1.2.0`)
- **Architectural Refactor:**
  1. Extracted the loot-tracking engine from `LootTrackTest/LootTrackLib.lua` into standalone library add-on [`LibLootTracker/LibLootTracker.txt`](../LibLootTracker/LibLootTracker.txt) (`## IsLibrary: true`) + [`LibLootTracker/LibLootTracker.lua`](../LibLootTracker/LibLootTracker.lua).
  2. Replaced single-consumer `LTT.AddLog` with ESO's `ZO_CallbackObject` pub/sub (`LibLootTracker:RegisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, fn)` and `LibLootTracker.EVENT.DEBUG`), silent by default (`debugMode = false`, no unsolicited `CHAT_ROUTER` output).
  3. Replaced magic numbers/enums with ESO API globals (`LINK_STYLE_DEFAULT`, `INTERACTION_NONE`, `INTERACTION_PICKPOCKET`, `LOOT_TYPE_*`, `SPECIALIZED_ITEMTYPE_MASTER_WRIT`) and exposed `LibLootTracker.SOURCE_CATEGORY` / `LibLootTracker.ITEM_CATEGORY` plus structured event payloads.
  4. `LootTrackTest` (`v1.3.0`) is now a pure test UI consumer (`## DependsOn: LibLootTracker`) with a **Chat Output** checkbox (`LTT.ChatOutputEnabled`) in the `/ltt` window to toggle chat output on/off while preserving `Raw Text Log` and `Data Table`.
  5. `MatLog` (`v1.2.0`) now depends on `LibLootTracker` (`MatLog/MatLog_Track.lua`), replacing its custom event/hook/mail-diffing code (`MatLog_Mail.lua` removed) with a `LibLootTracker` subscriber that filters strictly to **Materials**, **Master Writs**, and **Survey Reports** from **Hireling Mail**, **Daily Writ Rewards**, and **World/Farming** sources (ignoring non-hireling mail).

### 13. `LockedInteractTarget` Hijacking `LWC` Auto-Opened Inventory Coffers (`v1.2.3` Fix)
- **Live Test `v1.2.1` (`22:43:18`–`22:43:38`):**
  - While turning in daily writs and looting a world `Sack`, Dolgubon's Lazy Writ Crafter (`LWC`) auto-opened writ reward coffers (`Shipment of Ounces V`, `Shipment of Ingots X`, `Enchanter's Coffer X`, `Alchemist's Vessel VII`, `Provisioner's Pack VII`).
  - Because `LTT.LockedInteractTarget` (`6000ms` window) was checked before `LTT.LastLootTarget` (`3000ms` window) in `OnLootReceived`, all `LWC` coffer items looted within 6 seconds of interacting with `Woodworker Delivery Crate`, `Blacksmith Delivery Crate`, or `Sack` were falsely attributed to `[World Container] Sack` / `Delivery Crate`. Once `Sack` expired at `22:43:34`, `LastLootTarget` took over and logged the remaining coffers correctly.
- **Fixed in `v1.2.3`:**
  1. Extracted `ClassifyInventoryContainer(name)` to unify `DAILY_WRIT_REWARD` / `INVENTORY_COFFER` classification.
  2. In `UpdateLastLootTarget()`, when `targetType == INTERACT_TARGET_TYPE_ITEM`, `LTT.LockedInteractTarget` is cleared.
  3. In `OnLootReceived()`, an active `LTT.LastLootTarget` with `type == INTERACT_TARGET_TYPE_ITEM` (`< 3000ms`) is now checked **before** `LTT.LockedInteractTarget`.
  4. Added Taneth spec (`16` total in `LootTrackTest` suite).

### 14. Stale `LastLootTarget(Item)` Hijacking Newer `LockedInteractTarget` (`v1.2.4` Fix)
- **Live Test `v1.2.3` (`23:44:09`–`23:44:31`):**
  - `LWC` auto-opened coffers were now attributed cleanly to `[Daily Writ Reward] <Coffer>`, **except** when turning in `Clothier Delivery Crate` (`23:44:15`) and `Blacksmith Delivery Crate` (`23:44:20`) within `3000ms` of `LastLootTarget(Item)` (`Provisioner's Pack VII`, `Alchemist's Vessel VII`), which attributed `Clothier's Satchel (Cloth) X` and `Blacksmith's Crate X` to the older bag coffer.
  - Also noted: the Apple Basket and Sack opened during this run produced no `EVENT_LOOT_RECEIVED` items at all (likely empty containers in-world, as `OnLootReceived` logs every `lootedBySelf` item).
- **Fixed in `v1.2.4`:**
  1. `CaptureInteractTarget()` now clears `LTT.LastLootTarget = nil` when locking a new world interaction.
  2. `OnLootReceived()` only prefers `LastLootTarget(Item)` over a fresh `LockedInteractTarget` when `LastLootTarget.time >= LockedInteractTarget.time`.
  3. Added Taneth spec (`17` total in `LootTrackTest` suite).

### 15. `LootAll` / `LootItem` `ExpectedLoot` Snapshot for In-Flight `LWC` Coffers (`v1.2.5` Fix)
- **Live Test `v1.2.4` (`00:22:46`–`00:23:04`):**
  - `Clothier's Satchel (Cloth) X` (`00:22:53`) and `Blacksmith's Crate X` (`00:22:59`) were now attributed accurately to their `Delivery Crate`s, and `Sack` (`Rose`), `Apple Basket` (`Apples`), and `Meal` (`Jazbay Grapes`) all logged as `[World Container]`.
  - However, at `00:22:57`, `Superb Glyph of Poison` and `Soul Gem (Empty)` from `Enchanter's Coffer X` arrived after `Apple Basket` was interacted with (`CaptureInteractTarget()` cleared `LastLootTarget` before the server delivered `EVENT_LOOT_RECEIVED` for `Enchanter's Coffer X`), attributing those two items to `Apple Basket`.
  - Also confirmed `EVENT_LOOT_UPDATED` does not fire with `numItems > 0` during `LWC` auto-looting, so `ExpectedLoot` was empty.
- **Fixed in `v1.2.5`:**
  1. Extracted `SnapshotCurrentLootWindow(caller)` (deduped by `lootId` within `5000ms`) and called it from `ZO_PreHook("LootAll", ...)`, `ZO_PreHook("LootItem", ...)`, and `OnLootUpdated()` so in-flight coffer items are queued into `LTT.ExpectedLoot` before `LootAll` closes the window.
  2. Added Taneth spec (`18` total in `LootTrackTest` suite).
- **Verified in `v1.2.5` Live Stress Test (2026-11-15):**
  - Stress-tested across 3 different characters interleaving daily writ turn-ins (`LWC` auto-opening) with single and back-to-back world container loots; every item and source was captured and attributed accurately.
  - Key architectural lesson: in ESO with Auto-Loot or add-on auto-openers (`LWC`), `EVENT_LOOT_UPDATED` may not fire with `numItems > 0`, whereas `LootAll()` / `LootItem()` pre-hooks see the open loot window (`GetLootTargetInfo()` + `GetNumLootItems()`), making `SnapshotCurrentLootWindow` essential alongside timestamp-ordered `LockedInteractTarget` / `LastLootTarget(Item)` fallbacks.

---

## Current Architecture Snapshot

- **Files:**
  - [`LibLootTracker/LibLootTracker.txt`](../LibLootTracker/LibLootTracker.txt) — Library manifest (`## IsLibrary: true`, `## APIVersion: 101050 101051`, `## Version: 1.1.0`, `## AddOnVersion: 10100`, `## OptionalDependsOn: DolgubonsLazyWritCreator`).
  - [`LibLootTracker/LibLootTracker.lua`](../LibLootTracker/LibLootTracker.lua) — Core `ZO_CallbackObject` pub/sub engine, `SOURCE_CATEGORY` / `ITEM_CATEGORY` enums, item & source classifiers, hooks, event listeners, Master Loot Router, and Strict Correlation Mail Engine (silent by default).
  - [`LootTrackTest/LootTrackTest.txt`](../LootTrackTest/LootTrackTest.txt) — Test UI harness manifest (`## DependsOn: LibLootTracker`, `## Version: 1.3.0`, `## AddOnVersion: 1300`).
  - [`LootTrackTest/LootTrackUI.lua`](../LootTrackTest/LootTrackUI.lua) — Consumer UI harness: optional chat output (`CHAT_ROUTER:AddSystemMessage` gated by **Chat Output** checkbox) and `/ltt` / `/loottrack` debug window (`Raw Text Log` + sortable `ZO_ScrollList` `Data Table`).
  - [`MatLog/MatLog_Track.lua`](../MatLog/MatLog_Track.lua) — `MatLog` (`v1.2.0`, `## DependsOn: BasaTools LibDataEncode LibLootTracker`) consumer filtering `LibLootTracker` events to Materials, Master Writs, and Survey Reports from Hireling Mail, Daily Writ Rewards, and World/Farming sources.

### 13. `LockedInteractTarget` Hijacking `LWC` Auto-Opened Inventory Coffers (`v1.2.3` Fix)
- **Live Test `v1.2.1` (`22:43:18`–`22:43:38`):**
  - While turning in daily writs and looting a world `Sack`, Dolgubon's Lazy Writ Crafter (`LWC`) auto-opened writ reward coffers (`Shipment of Ounces V`, `Shipment of Ingots X`, `Enchanter's Coffer X`, `Alchemist's Vessel VII`, `Provisioner's Pack VII`).
  - Because `LTT.LockedInteractTarget` (`6000ms` window) was checked before `LTT.LastLootTarget` (`3000ms` window) in `OnLootReceived`, all `LWC` coffer items looted within 6 seconds of interacting with `Woodworker Delivery Crate`, `Blacksmith Delivery Crate`, or `Sack` were falsely attributed to `[World Container] Sack` / `Delivery Crate`. Once `Sack` expired at `22:43:34`, `LastLootTarget` took over and logged the remaining coffers correctly.
- **Fixed in `v1.2.3`:**
  1. Extracted `ClassifyInventoryContainer(name)` to unify `DAILY_WRIT_REWARD` / `INVENTORY_COFFER` classification.
  2. In `UpdateLastLootTarget()`, when `targetType == INTERACT_TARGET_TYPE_ITEM`, `LTT.LockedInteractTarget` is cleared.
  3. In `OnLootReceived()`, an active `LTT.LastLootTarget` with `type == INTERACT_TARGET_TYPE_ITEM` (`< 3000ms`) is now checked **before** `LTT.LockedInteractTarget`.
  4. Added Taneth spec (`16` total in `LootTrackTest` suite).

### 14. Stale `LastLootTarget(Item)` Hijacking Newer `LockedInteractTarget` (`v1.2.4` Fix)
- **Live Test `v1.2.3` (`23:44:09`–`23:44:31`):**
  - `LWC` auto-opened coffers were now attributed cleanly to `[Daily Writ Reward] <Coffer>`, **except** when turning in `Clothier Delivery Crate` (`23:44:15`) and `Blacksmith Delivery Crate` (`23:44:20`) within `3000ms` of `LastLootTarget(Item)` (`Provisioner's Pack VII`, `Alchemist's Vessel VII`), which attributed `Clothier's Satchel (Cloth) X` and `Blacksmith's Crate X` to the older bag coffer.
  - Also noted: the Apple Basket and Sack opened during this run produced no `EVENT_LOOT_RECEIVED` items at all (likely empty containers in-world, as `OnLootReceived` logs every `lootedBySelf` item).
- **Fixed in `v1.2.4`:**
  1. `CaptureInteractTarget()` now clears `LTT.LastLootTarget = nil` when locking a new world interaction.
  2. `OnLootReceived()` only prefers `LastLootTarget(Item)` over a fresh `LockedInteractTarget` when `LastLootTarget.time >= LockedInteractTarget.time`.
  3. Added Taneth spec (`17` total in `LootTrackTest` suite).

### 15. `LootAll` / `LootItem` `ExpectedLoot` Snapshot for In-Flight `LWC` Coffers (`v1.2.5` Fix)
- **Live Test `v1.2.4` (`00:22:46`–`00:23:04`):**
  - `Clothier's Satchel (Cloth) X` (`00:22:53`) and `Blacksmith's Crate X` (`00:22:59`) were now attributed accurately to their `Delivery Crate`s, and `Sack` (`Rose`), `Apple Basket` (`Apples`), and `Meal` (`Jazbay Grapes`) all logged as `[World Container]`.
  - However, at `00:22:57`, `Superb Glyph of Poison` and `Soul Gem (Empty)` from `Enchanter's Coffer X` arrived after `Apple Basket` was interacted with (`CaptureInteractTarget()` cleared `LastLootTarget` before the server delivered `EVENT_LOOT_RECEIVED` for `Enchanter's Coffer X`), attributing those two items to `Apple Basket`.
  - Also confirmed `EVENT_LOOT_UPDATED` does not fire with `numItems > 0` during `LWC` auto-looting, so `ExpectedLoot` was empty.
- **Fixed in `v1.2.5`:**
  1. Extracted `SnapshotCurrentLootWindow(caller)` (deduped by `lootId` within `5000ms`) and called it from `ZO_PreHook("LootAll", ...)`, `ZO_PreHook("LootItem", ...)`, and `OnLootUpdated()` so in-flight coffer items are queued into `LTT.ExpectedLoot` before `LootAll` closes the window.
  2. Added Taneth spec (`18` total in `LootTrackTest` suite).
- **Verified in `v1.2.5` Live Stress Test (2026-11-15):**
  - Stress-tested across 3 different characters interleaving daily writ turn-ins (`LWC` auto-opening) with single and back-to-back world container loots; every item and source was captured and attributed accurately.
  - Key architectural lesson: in ESO with Auto-Loot or add-on auto-openers (`LWC`), `EVENT_LOOT_UPDATED` may not fire with `numItems > 0`, whereas `LootAll()` / `LootItem()` pre-hooks see the open loot window (`GetLootTargetInfo()` + `GetNumLootItems()`), making `SnapshotCurrentLootWindow` essential alongside timestamp-ordered `LockedInteractTarget` / `LastLootTarget(Item)` fallbacks.

---

## Lessons Learned & Rejected Approaches (Do Not Repeat)

### 1. Reticle Info Wiped Before `EVENT_LOOT_RECEIVED` (Auto-Loot / Camera Flick)
- **What failed:** Calling `GetGameCameraInteractableActionInfo()` inside `EVENT_LOOT_RECEIVED` fails when native Auto-Loot is enabled or the player moves the camera immediately after interacting—the reticle target is already cleared. A `1200ms` lock timeout also failed on resource nodes with 3–5 second harvesting animations.
- **Current solution:** `ZO_PreHook` on `INTERACTIVE_WHEEL_MANAGER:StartInteraction` (filtered to `ZO_INTERACTIVE_WHEEL_TYPE_FISHING`, which ESO's `GAME_CAMERA_INTERACT` and `GAMEPAD_JUMP_OR_INTERACT` keybinds invoke on `<Down>` for every world interaction before calling `@private` `GameCameraInteractStart()`), plus `EVENT_BEGIN_LOCKPICK` / `EVENT_LOCKPICK_SUCCESS` and `EVENT_CLIENT_INTERACT_RESULT`, captures `LTT.LockedInteractTarget` at the exact moment of interaction with a **`6000ms`** timeout. **Do NOT access or hook `GameCameraInteractStart`** (it is marked `@private` in the client and throws an untrusted access error from addon code).

### 2. AddOn Auto-Opener Race Conditions (e.g., Dolgubon's Lazy Writ Crafter)
- **What failed:** Add-ons that auto-open/auto-loot daily writ reward coffers (`Blacksmith's Crate`, `Shipment of Ounces`, etc.) bypass normal world interaction flows or collide with concurrent container/node loots.
- **Current solution:** Pre-hooks on `LootAll()` and `LootItem()` update `LTT.LastLootTarget`, and `OnLootReceived` resolves sources in strict priority order:
  1. `LTT.ExpectedLoot` populated by `EVENT_LOOT_UPDATED` (`5000ms` window).
  2. `LTT.LockedInteractTarget` from `StartInteraction` (`6000ms` window).
  3. `LTT.LastLootTarget` (`3000ms` window, with keyword matching for writ reward containers).
  4. Fallback (`World Loot` / `Unknown`).

### 3. Mangled Item Links, Raw `itemId`s, and Chat Pipe Stripping
- **What failed:**
  - Rapid loot events sometimes deliver truncated links missing closing `|h` tags or raw strings, causing `zo_strformat` to mangle item names.
  - Certain items (e.g., Silver Ounce `135142`, Repair Kits) arrive with a raw `itemId` and no full link, causing `GetItemLinkItemType()` to fail.
  - Passing color arguments to `window.buffer:AddMessage(...)` strips `|` characters, breaking ESO links and color/pipe sequences.
- **Current solution:**
  - `GetCleanName()` strips/sanitizes malformed `|H` / `|h` tags before formatting.
  - When `ClassifyItem(itemName)` returns `nil` and a numeric `itemId > 0` is available, `OnLootReceived` builds a 21-zero dummy link (`|H1:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h`) so `GetItemLinkItemType()` resolves the category.
  - Chat messages are emitted exclusively via `CHAT_ROUTER:AddSystemMessage()` with explicit `|cHEX...|r` tags.

### 4. Mail Attachment Tracking Failures & Strict Correlation Design
- **What failed / was explicitly rejected:**
  - **Reading `GetAttachedItemLink` on unread mail or during "Take All":** ESO does not stream item links to the client until a mail is explicitly opened/read. Taking attachments from unread mail or using bulk "Take All" leaves `GetAttachedItemLink(mailId, i)` as `""`, which previously logged `0x Unknown Item`.
  - **Relying solely on hooking `TakeMailAttachedItems`:** Unreliable due to add-on load-order and local-reference timing with other add-ons, and does not solve missing links on unread mails by itself.
  - **Blind time-window bag sweeps:** Explicitly rejected—sweeping inventory additions over a time window misclassifies concurrent world/coffer/writ loots as Mail.
  - *(Related `MatLog` note from commit `e85d835`)*: When iterating backpack slots directly, `0..GetBagSize(BAG_BACKPACK) - 1` skipped the final slot where sealed writs often landed; ESO backpack slot iteration needs `0..GetBagSize(BAG_BACKPACK)` inclusive.
- **Current solution (Strict Icon + Quantity Correlation):**
  - `CacheInboxMails()` / `UpdateMailCache()` run on `EVENT_MAIL_INBOX_UPDATE`, `EVENT_MAIL_READABLE`, `TakeMailAttachedItems` pre-hook, and 2s after add-on load. Even when `link == ""`, `GetAttachedItemInfo(mailId, i)` reliably provides `icon` and `qty`.
  - `ClassifyMail(mailId)` categorizes each mail into `Hireling Mail`, `Player Mail`, `Guild Store Purchase`, `Returned Mail`, or `System Mail`.
  - `OnMailTakeSuccess` (`EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS`): logs immediately when `att.link` is populated, or enqueues `{ icon, qty, sourceCat, sourceName, time }` into `LTT.PendingMailStrictMatches`.
  - `OnInventoryUpdate` (`EVENT_INVENTORY_SINGLE_SLOT_UPDATE` on `BAG_BACKPACK` or `BAG_VIRTUAL`, `stackCountChange > 0`, `10000ms` TTL): strictly matches `GetItemLinkIcon(link)` and `stackCountChange` against `LTT.PendingMailStrictMatches`.

### 5. `ZO_ScrollList` Virtual Row Templates Cannot Be Created via `SetVirtual(true)` in Lua
- **What failed:** `EnsureVirtualRowTemplate()` in `LootTrackUI.lua` called `WINDOW_MANAGER:CreateControl(...)` followed by `tpl:SetVirtual(true)`, throwing `function expected instead of nil` when running `/ltt`. ESO `Control` objects have no `SetVirtual` method; `ZO_ScrollList_AddDataType` calls `CreateControlFromVirtual`, which requires an XML-declared `virtual="true"` template. Also `data.dataEntry` is `nil` inside `SetupRowCallback(control, data, scrollList)` (ESO passes `entry.data` as `data`), and `ZoFontHeader` is invalid in place of `ZoFontGameBold`.
- **Current solution:** Defined `<Control name="LTT_DataRowTemplate" virtual="true">` in [`LootTrackTest/LootTrackUI.xml`](../LootTrackTest/LootTrackUI.xml) (loaded before `LootTrackUI.lua` in `LootTrackTest.txt`), switched sort headers to `ZoFontGameBold`, switched the log backdrop to `ZO_MultiLineEditBackdrop_Keyboard`, and tracked row index via `data._rowIndex` / `control.dataEntry`.

### 6. `INTERACTIVE_WHEEL_MANAGER` Is the Quickslot Wheel, Not World Object Interaction
- **What failed:** `SetupInteractionHook()` used `INTERACTIVE_WHEEL_MANAGER or FISHING_MANAGER`. Because `INTERACTIVE_WHEEL_MANAGER` (`ZO_InteractiveWheel_Manager`) is always defined (and is the Quickslot/Utility Radial Wheel, not world `E` interaction), `FISHING_MANAGER` was never hooked and `StartInteraction` never fired when looting containers/safeboxes. Lockpicking a Safebox also exceeds 6000ms without refreshing on `EVENT_LOCKPICK_SUCCESS`.
- **Current solution:** Hook `FISHING_MANAGER` directly, track reticle targets on `EVENT_RETICLE_TARGET_CHANGED`, capture `EVENT_CLIENT_INTERACT_RESULT`, and lock/refresh on `EVENT_BEGIN_LOCKPICK` / `EVENT_LOCKPICK_SUCCESS`.

### 7. Hireling Subject Pattern & Unread Mail `GetAttachedItemInfo` Behavior (Live Test 21:52)
- **What failed / live observation:**
  1. `ClassifyMail()` checked `string.find(lowerSub, "raw material")`, which missed `"Raw Clothier Materials"`, `"Raw Blacksmith Materials"`, `"Raw Woodworker Materials"`, `"Raw Provisioner Materials"`, and `"Raw Enchanter Materials"` (logging them as `[System Mail]`). Updated to match `"raw .*material"`.
  2. Live test confirmed that on **unread** mails during `InboxScan` (before `EVENT_MAIL_READABLE`), `GetAttachedItemInfo(mailId, i)` returns **`qty=0` and `icon=/esoui/art/icons/icon_missing.dds`** (not the real icon and quantity!). Real `qty`, `icon`, and `link` are only populated after `EVENT_MAIL_READABLE`.
  3. Modern ESO uses `TakeMailAttachments(mailId, deleteOnClaim)` / `ZO_MailInboxShared_TakeAll` for single-mail claiming and `TakeAllMailAttachmentsInCategory(category)` (firing `EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE`) for bulk Take All—not just `TakeMailAttachedItems`.

### 8. `ipairs` Silenced All Material Types Because `ITEMTYPE_CRAFTING_MATERIAL` Is `nil` (Live Test 22:14)
- **What failed:** `InitMaterialTypes()` built an array `validTypes = { ITEMTYPE_INGREDIENT, ITEMTYPE_CRAFTING_MATERIAL, ... }` and iterated with `ipairs(validTypes)`. `ITEMTYPE_CRAFTING_MATERIAL` does not exist in ESO (`nil`), so Lua's `ipairs` stopped at index 2—leaving only `ITEMTYPE_INGREDIENT` (e.g., Jazbay Grapes) registered while Quartz, Diamond, Obsidian, Ancestor Silk, and Raw Ancestor Silk all logged as `Unclassified`.
- **Current solution:** Removed `ITEMTYPE_CRAFTING_MATERIAL`, replaced `ipairs` with `select("#", ...)` / `select(i, ...)` (`AddMaterialTypes(...)`) so any `nil` enum can never truncate the list, and unified item classification behind `ResolveItemCategory(itemLink, itemId, cleanName)`.

### 9. Live Single-Mail Event Sequence (Live Test 22:14)
- **Verified event order for single-mail "Take Attachments":**
  1. Selecting the mail triggers `EVENT_MAIL_READABLE`, populating real `qty`, `icon`, and `link` in `LTT.MailMetaCache`.
  2. Clicking Take fires `ZO_MailInboxShared_TakeAll` -> `TakeMailAttachments(mailId, true)`.
  3. `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` (`bag=5` / `BAG_VIRTUAL` for ESO+ Craft Bag, `slot=itemId`, `delta=qty`) fires **before** `EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS`.
  4. `EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS` (`OnMailTakeSuccess`) fires with `metaFound=true` and logs all 5 attachments with exact `qty`, `link`, and `[Hireling Mail] <Sender>`.
  5. `EVENT_MAIL_REMOVED` fires, followed by `InboxScan` + `EVENT_MAIL_READABLE` on the next selected mail.

### 10. Bulk "Take All" (`TakeAllMailAttachmentsInCategory`) Behavior (Live Test 22:23)
- **Verified live behavior:**
  1. Clicking "Take All" calls `TakeAllMailAttachmentsInCategory(category)` (`1` = System Mail, `0` = Player Mail).
  2. ESO does **not** open individual unread mails (`EVENT_MAIL_READABLE` does not fire; unread `att.icon`/`att.qty` remain `icon_missing.dds`/`0`).
  3. ESO **merges identical items across multiple mails** into single `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` deltas (e.g., `bag=5 slot=27043 delta=160` across multiple mails, `slot=71198 delta=116`), each with a valid `GetItemLink(bagId, slotIndex)`!
  4. Therefore, strict per-mail `(icon, qty)` correlation cannot attribute bulk `TakeAllMailAttachmentsInCategory`. Instead, `PrepareBulkMailTake(category)` inspects the attachable mails in `category` at hook time (`Hireling Mail`, `Player Mail`, mixed summary), captures `PendingBulkMailTake`, and `OnInventoryUpdate` logs each claimed `BAG_BACKPACK` / `BAG_VIRTUAL` delta until `EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE` (or 10s / mailbox close).

### 11. `GetGameCameraInteractableActionInfo()` Returns 8 Values, `FISHING_MANAGER` Does Not Exist, & `GameCameraInteractStart` Is `@private` (`v1.2.0`–`v1.2.1` Fixes)
- **Found via FlatBadger [`.shared/eso-api/library/api.lua`](../.shared/eso-api/library/api.lua), ESOUI source (`.shared/tools/esoui/esoui/ingame/`), and `v1.2.0` live login:**
  1. `GetGameCameraInteractableActionInfo()` returns **8** values (`action, name, interactBlocked, isOwned, additionalInteractInfo, contextualInfo, contextualLink, isCriminalInteract`). The 9th local (`interactionType`) in `CaptureInteractTarget()` / `OnReticleTargetChanged()` was always `nil`, while `isOwned` (4th), `additionalInteractInfo` (5th), and `isCriminalInteract` (8th) were unused.
  2. `FISHING_MANAGER` does **not** exist in ESO (`esoui/ingame/fishing/keyboard/fishing_keyboard.lua` uses `FISHING_KEYBOARD`, and `bindings.xml` executes `if not INTERACTIVE_WHEEL_MANAGER:StartInteraction(ZO_INTERACTIVE_WHEEL_TYPE_FISHING) then GameCameraInteractStart() end`). Hooking `FISHING_MANAGER` silently did nothing.
  3. `GameCameraInteractStart` is **`@private`** in ESO (`api.lua` line 11281); even checking `type(GameCameraInteractStart)` or passing `"GameCameraInteractStart"` to `ZO_PreHook` in `v1.2.0` threw `Attempt to access a private function 'GameCameraInteractStart' from insecure code` on login. Because `GAME_CAMERA_INTERACT` and `GAMEPAD_JUMP_OR_INTERACT` both call the public `INTERACTIVE_WHEEL_MANAGER:StartInteraction(ZO_INTERACTIVE_WHEEL_TYPE_FISHING)` on `<Down>` right before `GameCameraInteractStart()`, hooking `INTERACTIVE_WHEEL_MANAGER.StartInteraction` handles every world interact safely without touching private APIs.
  4. `GetLootTargetInfo()` returns a 4th value `isOwned` (`esoui/ingame/zo_loot/loot_shared.lua`).
  5. `GetCleanName()`'s truncated-link regex `gsub("|[Hh]%d?:?[a-zA-Z0-9:]*", "")` matched lowercase `|h` and consumed the first word after `|h` on truncated links (`|H1:item:123:0:0|hTruncated Item` -> `Item`).
- **Fixed in `v1.2.0`–`v1.2.1`:** Hooked `INTERACTIVE_WHEEL_MANAGER:StartInteraction` (filtered strictly to `ZO_INTERACTIVE_WHEEL_TYPE_FISHING`, removing the `@private` `GameCameraInteractStart` reference in `v1.2.1`), updated `GetGameCameraInteractableActionInfo()` and `GetLootTargetInfo()` unpacks, added `FISHING` / `PICKPOCKET` handling, fixed `GetCleanName()` link stripping, and added 14 offline/in-game Taneth unit tests (`LootTrackTest/tests/LootTrackLib_spec.lua`).

### 12. `"Meal"` Container Name & Chat `| ` Pipe Stripping (`v1.2.2` Fix)
- **Live Test `v1.2.1` (`17:50:00`):**
  - Clean startup verified (`Startup: LootTrackTest v1.2.1 (AddOnVersion 1201, API 101051)` — `INTERACTIVE_WHEEL_MANAGER:StartInteraction` hook fired cleanly with no private API error).
  - User confirmed ESO names grape baskets **`Meal`** in-world: `[LTT Debug] LootResolved(LockedInteract): item=Jazbay Grapes stolen=false -> [World Loot] Meal`. `LockedInteractTarget` captured `Meal` accurately, but neither `"meal"` nor `lowerAction == "search"` was matched as `World Container`.
  - Chat screenshot showed `cFFFF00[World Loot] Meal Item: c00FF003x Jazbay Grapes`: the bare literal `|` separators (`" | Source: "` and `" | Item: "`) in `LootTrackUI.lua`'s `chatMsg` corrupted the immediately following `|cFFFF00` / `|c00FF00` color sequences in ESO's chat renderer.
- **Fixed in `v1.2.2`:**
  1. Added `"meal"` to `LTT.WorldSourceRules` and `if lowerAction == "search"` fallback (`WORLD_CONTAINER`) in `ClassifyWorldSource()` (still returning `OWNED_CONTAINER` first when `isStealing` is true).
  2. Replaced `" | "` separators in `LootTrackUI.lua` `chatMsg` with `" - "`, added `EscapePipes()` on formatted plain fields (`||`), and combined quantity + item name into one `Colorize(..., "00FF00")` tag (`plainMsg` in `/ltt` Raw Text Log remains `" | "` since the EditBox renders it verbatim).
  3. Added Taneth specs (`15` total in `LootTrackTest` suite) covering `"Meal"` / `"Search"` classification and chat tag escaping.

### 13. `LockedInteractTarget` Hijacking `LWC` Auto-Opened Inventory Coffers (`v1.2.3` Fix)
- **Live Test `v1.2.1` (`22:43:18`–`22:43:38`):**
  - While turning in daily writs and looting a world `Sack`, Dolgubon's Lazy Writ Crafter (`LWC`) auto-opened writ reward coffers (`Shipment of Ounces V`, `Shipment of Ingots X`, `Enchanter's Coffer X`, `Alchemist's Vessel VII`, `Provisioner's Pack VII`).
  - Because `LTT.LockedInteractTarget` (`6000ms` window) was checked before `LTT.LastLootTarget` (`3000ms` window) in `OnLootReceived`, all `LWC` coffer items looted within 6 seconds of interacting with `Woodworker Delivery Crate`, `Blacksmith Delivery Crate`, or `Sack` were falsely attributed to `[World Container] Sack` / `Delivery Crate`. Once `Sack` expired at `22:43:34`, `LastLootTarget` took over and logged the remaining coffers correctly.
- **Fixed in `v1.2.3`:**
  1. Extracted `ClassifyInventoryContainer(name)` to unify `DAILY_WRIT_REWARD` / `INVENTORY_COFFER` classification.
  2. In `UpdateLastLootTarget()`, when `targetType == INTERACT_TARGET_TYPE_ITEM`, `LTT.LockedInteractTarget` is cleared.
  3. In `OnLootReceived()`, an active `LTT.LastLootTarget` with `type == INTERACT_TARGET_TYPE_ITEM` (`< 3000ms`) is now checked **before** `LTT.LockedInteractTarget`.
  4. Added Taneth spec (`16` total in `LootTrackTest` suite).

### 14. Stale `LastLootTarget(Item)` Hijacking Newer `LockedInteractTarget` (`v1.2.4` Fix)
- **Live Test `v1.2.3` (`23:44:09`–`23:44:31`):**
  - `LWC` auto-opened coffers were now attributed cleanly to `[Daily Writ Reward] <Coffer>`, **except** when turning in `Clothier Delivery Crate` (`23:44:15`) and `Blacksmith Delivery Crate` (`23:44:20`) within `3000ms` of `LastLootTarget(Item)` (`Provisioner's Pack VII`, `Alchemist's Vessel VII`), which attributed `Clothier's Satchel (Cloth) X` and `Blacksmith's Crate X` to the older bag coffer.
  - Also noted: the Apple Basket and Sack opened during this run produced no `EVENT_LOOT_RECEIVED` items at all (likely empty containers in-world, as `OnLootReceived` logs every `lootedBySelf` item).
- **Fixed in `v1.2.4`:**
  1. `CaptureInteractTarget()` now clears `LTT.LastLootTarget = nil` when locking a new world interaction.
  2. `OnLootReceived()` only prefers `LastLootTarget(Item)` over a fresh `LockedInteractTarget` when `LastLootTarget.time >= LockedInteractTarget.time`.
  3. Added Taneth spec (`17` total in `LootTrackTest` suite).

### 15. `LootAll` / `LootItem` `ExpectedLoot` Snapshot for In-Flight `LWC` Coffers (`v1.2.5` Fix)
- **Live Test `v1.2.4` (`00:22:46`–`00:23:04`):**
  - `Clothier's Satchel (Cloth) X` (`00:22:53`) and `Blacksmith's Crate X` (`00:22:59`) were now attributed accurately to their `Delivery Crate`s, and `Sack` (`Rose`), `Apple Basket` (`Apples`), and `Meal` (`Jazbay Grapes`) all logged as `[World Container]`.
  - However, at `00:22:57`, `Superb Glyph of Poison` and `Soul Gem (Empty)` from `Enchanter's Coffer X` arrived after `Apple Basket` was interacted with (`CaptureInteractTarget()` cleared `LastLootTarget` before the server delivered `EVENT_LOOT_RECEIVED` for `Enchanter's Coffer X`), attributing those two items to `Apple Basket`.
  - Also confirmed `EVENT_LOOT_UPDATED` does not fire with `numItems > 0` during `LWC` auto-looting, so `ExpectedLoot` was empty.
- **Fixed in `v1.2.5`:**
  1. Extracted `SnapshotCurrentLootWindow(caller)` (deduped by `lootId` within `5000ms`) and called it from `ZO_PreHook("LootAll", ...)`, `ZO_PreHook("LootItem", ...)`, and `OnLootUpdated()` so in-flight coffer items are queued into `LTT.ExpectedLoot` before `LootAll` closes the window.
  2. Added Taneth spec (`18` total in `LootTrackTest` suite).
- **Verified in `v1.2.5` Live Stress Test (2026-11-15):**
  - Stress-tested across 3 different characters interleaving daily writ turn-ins (`LWC` auto-opening) with single and back-to-back world container loots; every item and source was captured and attributed accurately.
  - Key architectural lesson: in ESO with Auto-Loot or add-on auto-openers (`LWC`), `EVENT_LOOT_UPDATED` may not fire with `numItems > 0`, whereas `LootAll()` / `LootItem()` pre-hooks see the open loot window (`GetLootTargetInfo()` + `GetNumLootItems()`), making `SnapshotCurrentLootWindow` essential alongside timestamp-ordered `LockedInteractTarget` / `LastLootTarget(Item)` fallbacks.

---

## Active Investigation: Single-Mail & Bulk "Take All" Testing

### Where We Are Now
- **Mail looting (Single-Mail Take & Bulk "Take All")** is verified working for Hireling Mail batches (`BAG_VIRTUAL` Craft Bag):
  - Single-mail Take (`Urbek`) logged `4x Adamantite`, `2x Dwarven Oil`, `6x Rubedite Ore` as `Material` under `[Hireling Mail] Urbek`.
  - Bulk "Take All" (`TakeAllMailAttachmentsInCategory`) logged 25 merged stacks across 11 mails as `Material` under `[Hireling Mail] Take All (11 Mails)`.
  - Verbose mail-cache/open/close/InvUpdate debug traces were slimmed down to concise summaries and anomaly/cache-miss alerts.
- Still to verify in-game:
  1. **Non-hireling mail & `BAG_BACKPACK` items** (Player Mail, Guild Store Purchase, Returned Mail, non-stackable gear/writs/recipes via single-mail and Take All).
  2. **Safebox / World Containers / Lockpicking / Resource Nodes / Corpses / Daily Writ Coffers (LWC)** with the updated `FISHING_MANAGER` + `EVENT_RETICLE_TARGET_CHANGED` + `EVENT_BEGIN_LOCKPICK`/`LOCKPICK_SUCCESS` + `FIXTURE`/`Treasure` fixes.

### Test Log & Findings
- **2026-11-12 22:14 (Live Test #2 — Single Mail `5091865685` Granny Gravius):**
  - Classified source accurately as `[Hireling Mail] Granny Gravius` and logged all 5 attachments (`2x Quartz`, `2x Diamond`, `4x Obsidian`, `2x Ancestor Silk`, `6x Raw Ancestor Silk`).
  - Revealed `ITEMTYPE_CRAFTING_MATERIAL == nil` + `ipairs` bug causing non-ingredient materials to report `Unclassified`.
  - Confirmed `BAG_VIRTUAL` `InvUpdate` fires **before** `EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS`.
- **2026-11-12 22:23 (Live Test #3 — Bulk "Take All" `category=1`):**
  - Confirmed `TakeAllMailAttachmentsInCategory(1)` delivers merged stacks directly via `BAG_VIRTUAL` `InvUpdate` (`delta=160`, `40`, `4`, `8`, `2`, `116`, ...) with full item links. (Note: this session ran prior to re-deploying the `22:19` `InitMaterialTypes` fix.)
- **2026-11-12 22:31 (Live Test #4 — Bulk "Take All" `category=1`, 11 Hireling Mails):**
  - `PrepareBulkMailTake(cat=1)` -> `[Hireling Mail] Take All (11 Mails)`.
  - All 25 merged stacks logged accurately as `Material` with exact quantities and links; `EVENT_MAIL_TAKE_ALL_RESP` fired (`result=0, headersRemoved=true, logged=25`) and deactivated bulk capture cleanly.
- **2026-11-12 22:36 (Live Test #5 — Single Mail `5093416409` Urbek, post-`InitMaterialTypes` fix):**
  - Logged `4x Adamantite`, `2x Dwarven Oil`, `6x Rubedite Ore` accurately as `Material` under `[Hireling Mail] Urbek`. Mail debug output slimmed afterward.
- **2026-11-12 21:42–21:52 (Live Test #1):**
  - Safebox steal (`62714` Spidersilk Kragenmoor Tapestry, `138850` Coral Pumice Stone) logged `Unclassified` and `[World Loot] Unknown` (led to `Treasure` + `INTERACTIVE_WHEEL_MANAGER` + `EVENT_BEGIN_LOCKPICK`/`LOCKPICK_SUCCESS` + `FIXTURE` fixes).
  - Grape Basket (`28610` Jazbay Grapes) logged `[World Loot] Meal` (added `LootUpdated` + `LootResolved` branch tracing to isolate).
  - Single-mail test (`5091865685` `Raw Clothier Materials`) proved `InboxScan` sees `qty=0, icon=icon_missing.dds` until `EVENT_MAIL_READABLE` fires, and `TakeMailAttachedItems` hook did not fire (modern ESO uses `TakeMailAttachments` / `TakeAllMailAttachmentsInCategory`).

