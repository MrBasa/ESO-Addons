# ESO Loot Scenarios & Coverage Matrix (`LootTrackTest`)

This document tracks every Elder Scrolls Online (ESO) loot acquisition scenario, its implementation state in [`LootTrackLib.lua`](../LootTrackTest/LootTrackLib.lua), its live verification status, and the `LootTrackTest` version it was last tested against.

See [`docs/loot-tracking-history.md`](loot-tracking-history.md) for detailed live test logs, event traces, and rejected approaches.

## Status Legend

- **Implementation Status**
  - `Implemented` — Explicit source rule/handler implemented end-to-end in `LootTrackLib.lua`.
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
| 1 | **Resource Nodes** (Ore, Wood, Cloth, Alchemy, Runestones, Jewelry, Psijic Portals, Water) | `Resource Node` | Implemented | Not Tested | — | `GameCameraInteractStart`, `EVENT_RETICLE_TARGET_CHANGED`, `EVENT_LOOT_UPDATED` (`INTERACTION_HARVEST` / Mine / Collect / Cut / Harvest). |
| 2 | **Survey Nodes** (`Rich ...`, `Lush ...` harvest nodes) | `Survey Node` | Implemented | Not Tested | — | `ClassifyWorldSource` checks `"rich "` / `"lush "` on harvest nodes. |
| 3 | **Heavy Sacks** | `Heavy Sack` | Implemented | Not Tested | — | `LTT.WorldSourceRules` matches `"heavy sack"`. |
| 4 | **Treasure Chests** (Unlocked & Lockpicked) | `Chest` | Implemented | Not Tested | — | `LTT.WorldSourceRules` (`"chest"`), `EVENT_BEGIN_LOCKPICK`, `EVENT_LOCKPICK_SUCCESS` timestamp refresh. |
| 5 | **Thieves Troves** | `Chest` (or dedicated?) | Implemented | Not Tested | — | Currently mapped to `CHEST` in `LTT.WorldSourceRules` (`"thieves trove"`). |
| 6 | **Safeboxes & Strongboxes** (Lockpicked / Stolen) | `Owned Container` (if stealing) / `Chest` | Implemented | Tested - Open Bug | `1.0` (pre-v1.1.0) | Live Test #1 (`1.0`) logged `[World Loot] Unknown` + `Unclassified`. Fixed in `1.2.0`: `GameCameraInteractStart` hook, 8-return `GetGameCameraInteractableActionInfo()` (`isOwned`/`isCriminalInteract`), `isStolen` propagation, `EVENT_BEGIN_LOCKPICK`/`LOCKPICK_SUCCESS`, `ITEMTYPE_TREASURE`. Needs re-test in `1.2.0`. |
| 7 | **World Containers** (Unowned: Barrel, Crate, Basket, Urn, Trunk, Sack, etc.) | `World Container` | Implemented | Tested - Open Bug | `1.0` (pre-v1.1.0) | Live Test #1 (`1.0`) Grape Basket logged `[World Loot] Meal`. Fixed `GameCameraInteractStart` + `LockedInteractTarget` priority in `OnLootUpdated` in `1.2.0`; needs re-test in `1.2.0`. |
| 8 | **Owned Containers** (Stolen: Cupboard, Nightstand, Drawers, Wardrobe, Desk, Cabinet, etc.) | `Owned Container` | Implemented | Not Tested | — | Uses `isOwned`/`isCriminalInteract` (reticle), `isOwned` (`GetLootTargetInfo`), `isStolen` (`EVENT_LOOT_RECEIVED`), plus `"steal"` / `"steal from"`. |
| 9 | **Treasure Maps** (Dirt Mound / Buried Treasure) | `Treasure Map` | Implemented | Not Tested | — | `LTT.WorldSourceRules` matches `"dirt mound"`, `"buried treasure"`. |
| 10 | **Corpses / Mobs / Bosses** (Single & AoE Loot) | `Corpse` | Implemented | Not Tested | — | `ClassifyWorldSource` checks `lowerAction == "loot"`; AoE loot (`INTERACT_TARGET_TYPE_AOE_LOOT`) needs live verification when multiple corpse names are collapsed. |
| 11 | **Fishing** (Fishing Holes, Fish, Wet Gunny Sacks) | `Fishing` | Implemented | Not Tested | — | Added `SourceCategory.FISHING`, `INTERACTIVE_WHEEL_MANAGER.StartInteraction` (`ZO_INTERACTIVE_WHEEL_TYPE_FISHING`), `ADDITIONAL_INTERACT_INFO_FISHING_NODE`, and `INTERACTION_FISH` in `1.2.0`. Needs live verification. |
| 12 | **Pickpocketing / Blade of Woe** | `Pickpocket` | Implemented | Not Tested | — | Added `SourceCategory.PICKPOCKET` in `1.2.0` via `OnLootReceived` `isPickpocket` flag. Needs live verification. |
| 13 | **Antiquity Excavation** (Leads & Bonus Treasure) | Dedicated / `Treasure Map`? | Not Implemented | Not Tested | — | `INTERACTION_ANTIQUITY_DIG_SPOT` and antiquity lead notifications are not yet handled. |

---

## 2. Inventory Containers, Writs, Quests & Crafting Sources

| # | Scenario | Target `SourceCategory` | Implementation Status | Test Status | Tested Version | Notes / Key APIs & Events |
|---|---|---|---|---|---|---|
| 14 | **Daily Writ Reward Coffers — Manual Open** (`Blacksmith's Crate`, `Shipment of Ounces`, etc.) | `Daily Writ Reward` | Implemented | Not Tested | — | `INTERACT_TARGET_TYPE_ITEM` + keyword check (`crate`, `coffer`, `satchel`, `case`, `vessel`, `pack`, `shipment`, `reward`). |
| 15 | **Daily Writ Reward Coffers — Auto-Opened by Lazy Writ Crafter (`LWC`)** | `Daily Writ Reward` | Partial | Not Tested | — | `LootAll` / `LootItem` pre-hooks capture `LastLootTarget` (`3000ms` window); needs live verification under rapid LWC auto-open chains. |
| 16 | **Inventory Coffers / Geodes / Event Boxes** (`Undaunted Coffer`, `Transmute Geode`, `Jubilee Box`, etc.) | `Inventory Coffer` | Implemented | Not Tested | — | `INTERACT_TARGET_TYPE_ITEM` when name doesn't match Daily Writ keywords (note: many event/pvp coffers also contain `"coffer"`/`"box"`/`"satchel"` and may collide with Daily Writ heuristic!). |
| 17 | **Quest Turn-In Rewards** | Dedicated `Quest Reward`? | Not Implemented | Not Tested | — | Quest rewards may fire `EVENT_LOOT_RECEIVED` without `EVENT_LOOT_UPDATED` or reticle target (falls back to `World Loot`). |
| 18 | **Crafting Deconstruction / Extraction / Refining** | Dedicated `Deconstruction` / `Refining`? | Not Implemented | Not Tested | — | Returns may arrive via `EVENT_INVENTORY_SINGLE_SLOT_UPDATE` / `EVENT_LOOT_RECEIVED` outside interaction flow. |
| 19 | **Vendor / Fence / Guild Trader (Direct) / Player Trade** | Dedicated / Excluded? | Not Implemented | Not Tested | — | Need policy decision on whether purchases/trades are tracked or excluded from loot logs. |
| 20 | **Daily Login / Level-Up / Endeavor / Crown Crates** | Dedicated / Excluded? | Not Implemented | Not Tested | — | Direct inventory grants outside `EVENT_LOOT_RECEIVED`. |

---

## 3. Mail Sources

| # | Scenario | Target `SourceCategory` | Implementation Status | Test Status | Tested Version | Notes / Key APIs & Events |
|---|---|---|---|---|---|---|
| 21 | **Hireling Mail — Single-Mail Take (`BAG_VIRTUAL` Craft Bag)** | `Hireling Mail` | Implemented | Tested - Pass | `1.0` (pre-v1.1.0) | Live Tests #2 & #5 (`Granny Gravius`, `Urbek`): all mats logged accurately via `EVENT_MAIL_READABLE` + `ZO_MailInboxShared_TakeAll` + `EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS`. |
| 22 | **Hireling Mail — Bulk "Take All" (`BAG_VIRTUAL` Craft Bag)** | `Hireling Mail` | Implemented | Tested - Pass | `1.0` (pre-v1.1.0) | Live Test #4 (`11 Mails`, 25 merged stacks): `TakeAllMailAttachmentsInCategory` -> `PrepareBulkMailTake` -> `BAG_VIRTUAL` `InvUpdate` -> `EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE`. |
| 23 | **Mail — `BAG_BACKPACK` Non-Stackable / Stackable Items** (Gear, Master Writs, Survey Reports, Recipes, Containers) | `Hireling Mail` / `Player Mail` / etc. | Implemented | Not Tested | — | Code supports `BAG_BACKPACK` in both `PendingBulkMailTake` (`GetSlotStackSize` fallback) and `PendingMailStrictMatches`; needs live test for both single-mail and bulk Take All. |
| 24 | **Player Mail** (Single Take & Bulk Take All) | `Player Mail` | Implemented | Not Tested | — | `ClassifyMail`: `not fromSystem`, attributes to `sender`. |
| 25 | **Guild Store Purchase Mail** (Single Take & Bulk Take All) | `Guild Store Purchase` | Implemented | Not Tested | — | `ClassifyMail`: `fromSystem` + subject contains `"purchased"` or `"bought"`. |
| 26 | **Returned / Expired / Cancelled Mail** (Single Take & Bulk Take All) | `Returned Mail` | Implemented | Not Tested | — | `ClassifyMail`: `returned == true` or subject matches `"returned"`, `"expired"`, `"canceled"`. |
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
| `Container` | Implemented (Not Tested) | `ITEMTYPE_CONTAINER`, `ITEMTYPE_CONTAINER_STACKABLE`, `ITEMTYPE_CONTAINER_CURRENCY` |
| `Glyph` | Implemented (Not Tested) | `ITEMTYPE_GLYPH_ARMOR`, `ITEMTYPE_GLYPH_JEWELRY`, `ITEMTYPE_GLYPH_WEAPON` |
| `Gear` | Implemented (Not Tested) | `ITEMTYPE_ARMOR`, `ITEMTYPE_WEAPON` |
| `Consumable` | Implemented (Not Tested) | `ITEMTYPE_POTION`, `ITEMTYPE_POISON`, `ITEMTYPE_FOOD`, `ITEMTYPE_DRINK` |
| `Recipe` | Implemented (Not Tested) | `ITEMTYPE_RECIPE` |
| `Furnishing` | Implemented (Not Tested) | `ITEMTYPE_FURNISHING` |
| `Treasure` | Implemented (Needs re-test in `1.1.0`) | `ITEMTYPE_TREASURE` (added after Safebox test logged `Unclassified`) |
| `Trash` | Implemented (Not Tested) | `ITEMTYPE_TRASH` |
| `Motif` | Implemented (Not Tested) | `ITEMTYPE_RACIAL_STYLE_MOTIF` |
| `Misc` | Implemented (Not Tested) | `LOCKPICK`, `TOOL`, `SOUL_GEM`, `LURE`, `FISH`, `SIEGE`, `*_REPAIR` |
| `Style Page` / `Collectible` / `Currency` / `Dye Stamp` / `Crown` | Not Implemented | Will currently log as `Unclassified (ID: ...)` with itemType/specType debug trace so we can map them accurately from live logs. |

