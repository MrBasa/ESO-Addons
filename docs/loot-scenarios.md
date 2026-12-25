# ESO Loot Scenarios & Coverage Matrix (`LibLootTracker` / `BasaTools LootTrack`)

This document tracks every Elder Scrolls Online (ESO) loot acquisition scenario, its implementation state in [`LibLootTracker.lua`](../LibLootTracker/LibLootTracker.lua), its live verification status, and the `LibLootTracker` / `BasaTools LootTrack` version it was last tested against.

For developer integration docs and payload reference, see [`LibLootTracker/README.md`](../LibLootTracker/README.md).

## Status Legend

- **Implementation Status**
  - `Implemented` — Explicit source rule/handler implemented end-to-end in `LibLootTracker.lua`.
  - `Partial` — Handled via generic fallback or incomplete edge-case coverage (e.g., missing event/API specialization).
  - `Not Implemented` — No dedicated handler yet (falls back to `World Loot` / `Unknown` or is not captured).
- **Test Status**
  - `Tested - Pass` — Verified in-game with expected source category, source name, item category, and quantity.
  - `Tested - Open Bug` — Tested in-game; uncovered a bug or misclassification (re-test pending).
  - `Not Tested` — Not yet verified in a live in-game test session.

---

## 1. World, Overland, Delve & Dungeon Sources

| # | Scenario | Target `SourceCategory` | Implementation Status | Test Status | Tested Version | Notes / Key APIs & Events |
|---|---|---|---|---|---|---|
| 1 | **Resource Nodes** (Ore, Wood, Cloth, Alchemy, Runestones, Jewelry, Psijic Portals, Giant Clams, Insects, Water) | `Resource Node` | Implemented | Tested - Pass | `1.3.11` | `INTERACTIVE_WHEEL_MANAGER:StartInteraction` (`ZO_INTERACTIVE_WHEEL_TYPE_FISHING`), `EVENT_RETICLE_TARGET_CHANGED`, `EVENT_LOOT_UPDATED`; verified in-game (`1.3.11`) for `Platinum Seam`, `Rubedite Ore`, `Runestone`, `Ancestor Silk`, `Bugloss`, and `Fleshflies` (`Critter`). |
| 2 | **Survey Nodes** (`Rich ...`, `Lush ...` harvest nodes) | `Survey Node` | Implemented | Not Tested | — | `ClassifyWorldSource` checks `"rich "` / `"lush "` on harvest nodes. |
| 3 | **Heavy Sacks** | `Treasure` | Implemented | Not Tested | — | Consolidated into `SOURCE_CATEGORY.TREASURE` in `LibLootTracker v1.2.2` (`SourceName = "Heavy Sack"`). |
| 4 | **Treasure Chests** (Unlocked & Lockpicked) | `Treasure` | Implemented | Not Tested | — | Consolidated into `SOURCE_CATEGORY.TREASURE` in `LibLootTracker v1.2.2` (`EVENT_BEGIN_LOCKPICK` / `EVENT_LOCKPICK_SUCCESS` timestamp refresh). |
| 5 | **Thieves Troves** | `Treasure` (`isStolen = true`) | Implemented | Tested - Pass | `1.3.12` | Consolidated into `SOURCE_CATEGORY.TREASURE` in `LibLootTracker v1.2.2`; `SUB_SOURCE_TYPE.THIEVES_TROVE` + `IsItemLinkStolen()` `isStolen` fix verified in-game (`1.3.12`). |
| 6 | **Safeboxes & Strongboxes** (Lockpicked / Stolen) | `Treasure` (`isStolen = true`) | Implemented | Tested - Pass | `1.2.4` | Verified in `1.2.4`; consolidated into `SOURCE_CATEGORY.TREASURE` with `isStolen = true` in `LibLootTracker v1.2.2` (`LootTrackTest v1.4.5` `Stolen` column + stolen-treasure red highlight). `LibLootTracker v1.3.13` adds `IsAlwaysStolenSource` (`SAFEBOX`) + `GetLootItemInfo` + `BAG_BACKPACK` `IsItemStolen` correlation (re-test pending for `Stolen` column). |
| 7 | **World Containers** (Unowned: Barrel, Crate, Basket, Urn, Trunk, Sack, Meal, etc.) | `World Container` | Implemented | Tested - Pass | `1.2.4` | Verified in-game (`23:58:28`–`23:59:46`): `Sack`, `Barrel`, `Jewelry Box`, `Meal` (`Jazbay Grapes`), and `Millet Sack` all logged as `[World Container]` with `Material`. |
| 8 | **Owned Containers** (Stolen: Cupboard, Nightstand, Drawers, Wardrobe, Desk, Cabinet, etc.) | `Owned Container` | Implemented | Tested - Open Bug | `1.3.12 (re-test 1.3.13)` | Uses `isOwned`/`isCriminalInteract` (reticle), `isOwned` (`GetLootTargetInfo`), `isStolen` (`EVENT_LOOT_RECEIVED`), plus `"steal"` / `"steal from"`. Live screenshot showed `OwnedContainer` (`Barrel`, `Sack`, `Trunk`) missing `Stolen = Yes` and red color because `EVENT_LOOT_RECEIVED` passed `isStolen = false`; fixed in `LibLootTracker v1.3.13` via `IsAlwaysStolenSource` (`OWNED_CONTAINER`), `GetLootItemInfo` 8th return, and `BAG_BACKPACK` `IsItemStolen` correlation (re-test pending). |
| 9 | **Treasure Maps** (Dirt Mound / Buried Treasure) | `Treasure` | Implemented | Not Tested | — | Consolidated into `SOURCE_CATEGORY.TREASURE` in `LibLootTracker v1.2.2`; `INTERACTION_TREASURE_MAP` added in `v1.2.4`. `"buried treasure"` / `"dirt mound"` keywords in `en.lua` are marked potentially redundant pending Test A9. |
| 10 | **Corpses / Mobs / Bosses** (Single & AoE Loot) | `Corpse` | Implemented | Tested - Pass | `1.3.10` | `DoesUnitExist("reticleover") and IsUnitDead("reticleover")` (`isDeadUnit`, verified against `GetUnitName`), `Search` + `OBJECT`, and `INTERACT_TARGET_TYPE_AOE_LOOT`. Note: with Auto-Loot enabled, `/tbe` confirmed ESO skips `EVENT_LOOT_UPDATED`, so AoE loots resolve as `Corpse / Corpse` under the targeted corpse name (`CorpseAoE` only fires when the loot window opens). Murdered citizen corpses (`Goldyn Dalvani`) missing `isStolen = true` in `v1.3.12`; fixed in `LibLootTracker v1.3.13` via `BAG_BACKPACK` `IsItemStolen` correlation (citizen corpse re-test pending). |
| 11 | **Fishing** (Fishing Holes, Fish, Wet Gunny Sacks) | `Fishing` | Implemented | Not Tested | — | Added `SourceCategory.FISHING`, `INTERACTIVE_WHEEL_MANAGER.StartInteraction` (`ZO_INTERACTIVE_WHEEL_TYPE_FISHING`), `ADDITIONAL_INTERACT_INFO_FISHING_NODE`, and `INTERACTION_FISH` in `1.2.0`. Needs live verification. |
| 12 | **Pickpocketing / Blade of Woe** | `Pickpocket` | Implemented | Tested - Open Bug | `1.3.12 (re-test 1.3.13)` | Added `SourceCategory.PICKPOCKET` in `1.2.0` via `OnLootReceived` `isPickpocket` flag. Live screenshot showed `Pickpocket` (`Goldyn Dalvani`) missing `Stolen = Yes` despite `isPickpocket = true` because `EVENT_LOOT_RECEIVED` passed `isStolen = false`; fixed in `LibLootTracker v1.3.13` via `knownStolen` (`isPickpocket`) + `IsAlwaysStolenSource` (re-test pending). |
| 13 | **Antiquity Excavation** (Bonus Gold, Materials & Sellable Treasure) | `Treasure` (`Antiquity`) | Implemented | Tested - Pass | `1.3.11` | Added in `LibLootTracker v1.3.11`. Verified in-game (`1.3.11`) on `Fossil, Mud Hopper` (`Furnishing`) + bonus `Indeko` (`Material`), `Guar Tallow Candle` (`Treasure`), and `Dragon Paperweight` (`Treasure`). (Bonus gold via `CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD` verified by Taneth spec.) |
| 13b | **World Currency / Pile of Coins** (Unowned & Stolen Gold) | `World Loot` / `Owned Container` | Implemented | Not Tested | — | Added in `LibLootTracker v1.1.0`: `EVENT_CURRENCY_UPDATE` (`CURRENCY_LOCATION_CHARACTER` / `CURRENCY_LOCATION_ACCOUNT`, loot reasons `LOOT`, `LOOT_STOLEN`, `PICKPOCKET`, `LOOT_CURRENCY_CONTAINER`, `KILL`) resolved via `ResolveLootSource`. Needs live verification. |

---

## 2. Inventory Containers, Writs, Quests & Crafting Sources

| # | Scenario | Target `SourceCategory` | Implementation Status | Test Status | Tested Version | Notes / Key APIs & Events |
|---|---|---|---|---|---|---|
| 14 | **Daily Writ Reward Coffers — Manual Open** (`Blacksmith's Crate`, `Shipment of Ounces`, etc.) | `Daily Writ Reward` | Implemented | Not Tested | — | `INTERACT_TARGET_TYPE_ITEM` + keyword check (`crate`, `coffer`, `satchel`, `case`, `vessel`, `pack`, `shipment`, `reward`). |
| 15 | **Daily Writ Reward Coffers — Auto-Opened by Lazy Writ Crafter (`LWC`)** | `Daily Writ Reward` | Implemented | Tested - Pass | `1.2.5` | Verified in `1.2.5` across 3 characters with interleaved writ turn-ins, `LWC` auto-open chains, and world container loots; `SnapshotCurrentLootWindow` (`LootAll`/`LootItem`/`LootUpdated`, deduped by `lootId`) + `CaptureInteractTarget`/`LastLootTarget(Item)` timestamp ordering attributed all items accurately. |
| 16 | **Inventory Coffers / Geodes / Event Boxes** (`Undaunted Coffer`, `Transmute Geode`, `Jubilee Box`, etc.) | `Inventory Coffer` | Implemented | Not Tested | — | `INTERACT_TARGET_TYPE_ITEM` when name doesn't match Daily Writ keywords (note: many event/pvp coffers also contain `"coffer"`/`"box"`/`"satchel"` and may collide with Daily Writ heuristic!). |
| 17 | **Quest Turn-In Rewards** (Items & Quest Gold) | `Quest Reward` | Implemented | Not Tested | — | Added in `LibLootTracker v1.2.2`: `EVENT_QUEST_COMPLETE_DIALOG`, `CompleteQuest` pre-hook, `EVENT_QUEST_COMPLETE`, and `CURRENCY_CHANGE_REASON_QUESTREWARD` (`[Quest Reward] <Quest Name>`). Needs live verification. |
| 18 | **Crafting Deconstruction / Extraction / Refining** | Dedicated `Deconstruction` / `Refining`? | Not Implemented | Not Tested | — | Returns may arrive via `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` / `EVENT_LOOT_RECEIVED` outside interaction flow. |
| 18b | **Fish Filleting** (Inventory `Use` & Provisioning Station `Fillet` / `Fillet All`) | `Fishing` | Implemented | Tested - Pass | `1.4.3` | Added in `LibLootTracker v1.2.0`: inventory `Use` via `EVENT_INVENTORY_ITEM_USED(ITEM_SOUND_CATEGORY_FISH)` + `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` (`[Fishing] Fillet (Inventory)`), and station `Fillet` / `Fillet All` via `PrepareDeconstructMessage` / `AddItemToDeconstructMessage(ITEMTYPE_FISH)` / `SendDeconstructMessage` + `EVENT_CRAFT_COMPLETED` (`GetLastCraftingResultItemInfo` / `GetLastCraftingResultItemLink`, `[Fishing] Fillet (N Fish)`). Verified in-game in both `BasaTools LootTrack` and `Material World` (2026-11-15). |
| 19 | **Vendor / Fence / Guild Trader (Direct) / Player Trade** | Dedicated / Excluded? | Not Implemented | Not Tested | — | Need policy decision on whether purchases/trades are tracked or excluded from loot logs. |
| 20 | **Daily Login / Level-Up / Endeavor / Crown Crates** | Dedicated / Excluded? | Not Implemented | Not Tested | — | Direct inventory grants outside `EVENT_LOOT_RECEIVED`. |

---

## 3. Mail Sources

| # | Scenario | Target `SourceCategory` | Implementation Status | Test Status | Tested Version | Notes / Key APIs & Events |
|---|---|---|---|---|---|---|
| 21 | **Hireling Mail — Single-Mail Take (`BAG_VIRTUAL` Craft Bag)** | `Hireling Mail` | Implemented | Tested - Pass | `1.0` (pre-v1.1.0) | Live Tests #2 & #5 (`Granny Gravius`, `Urbek`): all mats logged accurately via `EVENT_MAIL_READABLE` + `ZO_MailInboxShared_TakeAll` + `EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS`. Full UESP hireling sender list (`27` entries, plain-string match for hyphenated names) added in `LibLootTracker v1.3.3`. |
| 22 | **Hireling Mail — Bulk "Take All" (`BAG_VIRTUAL` Craft Bag)** | `Hireling Mail` | Implemented | Tested - Pass | `1.0` (pre-v1.1.0) | Live Test #4 (`11 Mails`, 25 merged stacks): `TakeAllMailAttachmentsInCategory` -> `PrepareBulkMailTake` -> `BAG_VIRTUAL` `InvUpdate` -> `EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE`. |
| 23 | **Mail — `BAG_BACKPACK` Non-Stackable / Stackable Items** (Gear, Master Writs, Survey Reports, Recipes, Containers) | `Hireling Mail` / `Player Mail` / etc. | Implemented | Not Tested | — | Code supports `BAG_BACKPACK` in both `PendingBulkMailTake` (`GetSlotStackSize` fallback) and `PendingMailStrictMatches`; needs live test for both single-mail and bulk Take All. |
| 24 | **Player Mail** (Single Take & Bulk Take All) | `Player Mail` | Implemented | Not Tested | — | `ClassifyMail`: `not fromSystem`, attributes to `sender`. |
| 25 | **Guild Store Purchase Mail** (Single Take & Bulk Take All) | `Guild Store Purchase` | Implemented | Not Tested | — | `ClassifyMail`: `fromSystem` + subject contains `"purchased"` or `"bought"`. |
| 26 | **Returned / Expired / Cancelled Mail** (Single Take & Bulk Take All) | `Returned Mail` | Implemented | Not Tested | — | `ClassifyMail`: `returned == true` or subject matches `"returned"`, `"expired"`, `"canceled"`. `MAIL_RETURNED_KEYWORDS` in `en.lua` is marked potentially redundant pending Test C5 (`returned` flag check on expired/canceled listings). |
| 27 | **System Mail** (Rewards for the Worthy, Campaign Rewards, Event/Admin Mail) | `System Mail` | Implemented | Not Tested | — | `ClassifyMail` fallback for `fromSystem == true`. |
| 28 | **Mixed-Category System Mail Bulk "Take All"** | `Mail` (summary) | Implemented | Not Tested | — | `PrepareBulkMailTake` formats summary (e.g., `Take All (1 Guild Store Purchase, 5 Hireling Mail)`). Needs live test. |
| 29 | **Mail Attached Gold / Currency (COD / Sales / Refunds)** | Currency / Excluded? | Not Implemented | Not Tested | — | Currently only item attachments (`numAttachments > 0`) are cached/logged; attached gold (`attachedMoney`) is not tracked. |

---

## 4. Item Classification Coverage (`ResolveItemCategory`)

| Category | Status | Notes |
|---|---|---|
| `Material` | Implemented (Craft Bag Hireling mats Tested - Pass in `1.0`) | Uses `AddMaterialTypes(...)` via `select("#", ...)` (safe against `nil` constants). |
| `Master Writ` | Implemented (Not Tested) | `ITEMTYPE_MASTER_WRIT` |
| `Survey Report` | Implemented (Not Tested) | `ITEMTYPE_TROPHY` + `SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT` |
| `Trophy` | Implemented (Not Tested) | `ITEMTYPE_TROPHY` (non-survey) |
| `Container` | Implemented (Tested - Pass in `1.2.4`) | `ITEMTYPE_CONTAINER`, `ITEMTYPE_CONTAINER_STACKABLE`, `ITEMTYPE_CONTAINER_CURRENCY` |
| `Glyph` | Implemented (Tested - Pass in `1.2.4`) | `ITEMTYPE_GLYPH_ARMOR`, `ITEMTYPE_GLYPH_JEWELRY`, `ITEMTYPE_GLYPH_WEAPON` |
| `Gear` | Implemented (Tested - Pass in `1.2.4`) | `ITEMTYPE_ARMOR`, `ITEMTYPE_WEAPON` |
| `Consumable` | Implemented (Not Tested) | `ITEMTYPE_POTION`, `ITEMTYPE_POISON`, `ITEMTYPE_FOOD`, `ITEMTYPE_DRINK` |
| `Recipe` | Implemented (Tested - Pass in `1.2.4`) | `ITEMTYPE_RECIPE` |
| `Furnishing` | Implemented (Not Tested) | `ITEMTYPE_FURNISHING` |
| `Treasure` | Implemented (Tested - Pass in `1.2.4`) | `ITEMTYPE_TREASURE` (verified on Safebox loot) |
| `Trash` | Implemented (Not Tested) | `ITEMTYPE_TRASH` |
| `Motif` | Implemented (Not Tested) | `ITEMTYPE_RACIAL_STYLE_MOTIF` |
| `Misc` | Implemented (Tested - Pass in `1.2.4`) | `LOCKPICK`, `TOOL`, `SOUL_GEM`, `LURE`, `FISH`, `SIEGE`, `*_REPAIR` |
| `Currency` | Implemented (Not Tested) | Added in `LibLootTracker v1.1.0` (`ITEM_CATEGORY.CURRENCY`) via `EVENT_CURRENCY_UPDATE` for loot/stolen/pickpocket/kill/currency-container gains. |
| `Quest Item` | Implemented (Not Tested) | `ITEM_CATEGORY.QUEST_ITEM` via `LOOT_TYPE_QUEST_ITEM` in `OnLootReceived`; clears plain-text `rawItemLink` to `""` when not a valid `|H...|h` hyperlink (and `LootTrackUI.ShowItemTooltip` guards `ItemTooltip:SetLink` with `IsValidItemLink`). |
| `Collectible` | Implemented (`v1.4.0`) | `ITEMTYPE_COLLECTIBLE`, `ITEMTYPE_COSTUME`, `ITEMTYPE_DISGUISE`, `ITEMTYPE_TABARD`, `ITEMTYPE_MOUNT` (`ITEM_CATEGORY.COLLECTIBLE`). |
| `Scribing` / `Dye Stamp` / `Recall Stone` / `Crown` | Implemented (`v1.4.0`) | `ITEMTYPE_DYE_STAMP` & `ITEMTYPE_CONSUMABLE_ABILITY` → `Consumable`; `ITEMTYPE_CRAFTED_ABILITY`, `ITEMTYPE_CRAFTED_ABILITY_SCRIPT`, `ITEMTYPE_RECALL_STONE`, `ITEMTYPE_CROWN_ITEM` → `Misc`. Unknown types emit clean `ITEM_CATEGORY.UNCLASSIFIED` with numeric `payload.itemId`. |

