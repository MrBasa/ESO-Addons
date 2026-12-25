<p align="right">
  <a href="https://github.com/sponsors/MrBasa"><img src="https://img.shields.io/badge/Sponsor-GitHub-313244?style=flat-square&logo=githubsponsors&logoColor=f5c2e7" alt="GitHub Sponsors" /></a>
  <a href="https://ko-fi.com/mrbasa"><img src="https://img.shields.io/badge/Support-Ko--fi-313244?style=flat-square&logo=ko-fi&logoColor=f38ba8" alt="Ko-fi" /></a>
</p>

# 📚 LibLootTracker

I built **LibLootTracker** as a shared library for *The Elder Scrolls Online* so add-ons (like my **Material World** add-on) can reliably tell *where* loot came from — whether you harvested an ore node, opened a daily writ coffer, took hireling mail, dug up an antiquity, filleted fish, or looted a chest or enemy.

If you're installing this because another add-on requires it, all you need to do is install and enable it in **Settings → Add-Ons**. It has no windows, slash commands, settings panels, or SavedVariables of its own — it just runs quietly in the background for whichever add-ons depend on it.

![LibLootTracker overview banner](../assets/LibLootTracker/01-overview-banner.png)

---

## 🛠️ For Add-On Developers

If you've ever tried writing a loot tracker in ESO, you've probably hit the same snags I did: `EVENT_LOOT_RECEIVED` tells you *what* you looted, not *what you interacted with*, and several common loot paths (mail attachments, bulk "Take All" mail into the Craft Bag, fish filleting, antiquity bonus excavations, and looted currency) either skip `EVENT_LOOT_RECEIVED` altogether or arrive without context.

I put all of that correlation logic — interaction hooks, reticle state, lockpicking, container opens, mail caches, fillet hooks, antiquity events, and currency updates — into `LibLootTracker` so you can subscribe to one clean callback (`LibLootTracker.EVENT.LOOT_RECEIVED`) and get deterministic `sourceType`, `subSourceType`, `sourceName`, `itemCategory`, and `isStolen` fields out of the box.

### 1. Manifest Declaration

Add `LibLootTracker` to your add-on's manifest:

```text
## DependsOn: LibLootTracker>=10400
```

> **Note:** `LibLootTracker` sets `## IsLibrary: true` and `## OptionalDependsOn: DolgubonsLazyWritCreator` so its auto-loot pre-hooks (`LootAll`, `LootItem`) stay deterministic when Lazy Writ Crafter auto-opens daily writ reward coffers.

### 2. Quick Start

```lua
local ADDON_NAME = "MyLootAddon"

local function OnLoot(payload)
    -- Treat `payload` as read-only (shared across subscribers).
    if payload.sourceType == LibLootTracker.SOURCE_TYPE.MAIL
        and payload.subSourceType ~= LibLootTracker.SUB_SOURCE_TYPE.HIRELING_MAIL
    then
        return -- ignore non-hireling mail
    end

    if payload.itemCategory == LibLootTracker.ITEM_CATEGORY.CURRENCY then
        if payload.currencyType == CURT_MONEY then
            d(string.format("Looted %d gold from %s", payload.quantity, payload.sourceName))
        end
        return
    end

    d(string.format(
        "[%s / %s] %s -> %dx %s (%s)%s",
        payload.sourceType,
        payload.subSourceType,
        payload.sourceName,
        payload.quantity,
        payload.itemName,
        payload.itemCategory,
        payload.isStolen and " [STOLEN]" or ""
    ))
end

EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, function(_, addonName)
    if addonName ~= ADDON_NAME then return end
    EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)

    LibLootTracker:RegisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, OnLoot)
end)
```

To unsubscribe later:

```lua
LibLootTracker:UnregisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, OnLoot)
```

---

## 📋 Public API Reference

`LibLootTracker` inherits from `ZO_CallbackObject`.

### Metadata & Lifecycle

| Field / Method | Type / Signature | Description |
| :--- | :--- | :--- |
| `LibLootTracker.name` | `string` | `"LibLootTracker"` |
| `LibLootTracker.version` | `string` | Semantic version string (e.g., `"1.4.0"`) |
| `LibLootTracker.addOnVersion` | `integer` | Monotonic integer matching `## AddOnVersion` (e.g., `10400`) |
| `LibLootTracker:GetVersion()` | `→ string, integer` | Returns `version, addOnVersion` |
| `LibLootTracker:IsInitialized()` | `→ boolean` | `true` once `EVENT_ADD_ON_LOADED` has wired hooks and events |

### Events & Subscriptions

| Method / Constant | Signature / Value | Description |
| :--- | :--- | :--- |
| `LibLootTracker.EVENT.LOOT_RECEIVED` | `"OnLootReceived"` | Fired for every resolved loot, mail attachment, fillet, antiquity, or looted currency gain |
| `LibLootTracker.EVENT.DEBUG` | `"OnDebug"` | Fired with `(message: string)` when debug mode is enabled |
| `LibLootTracker:RegisterCallback(eventName, fn)` | `ZO_CallbackObject` | Subscribe to `EVENT.LOOT_RECEIVED` or `EVENT.DEBUG` |
| `LibLootTracker:UnregisterCallback(eventName, fn)` | `ZO_CallbackObject` | Remove a previously registered callback |
| `LibLootTracker:SetDebugMode(enabled)` | `(boolean)` | Enable/disable `EVENT.DEBUG` trace output *(shared global flag — intended for development/diagnostics)* |
| `LibLootTracker:IsDebugMode()` | `→ boolean` | Current debug mode state |

### Classification & Formatting Helpers

| Method | Signature | Description |
| :--- | :--- | :--- |
| `LibLootTracker:ClassifyItem(itemLink, itemId)` | `→ itemCategory, itemType, specializedItemType, resolvedItemId` | Classifies any ESO item link or numeric item ID into `LibLootTracker.ITEM_CATEGORY.*` |
| `LibLootTracker:GetCleanName(itemLinkOrName)` | `→ string` | Returns a clean formatted item name from an item link or raw string |
| `LibLootTracker:IsUnclassified(categoryOrPayload)` | `→ boolean` | Returns `true` if a payload table or category string equals `ITEM_CATEGORY.UNCLASSIFIED` |

> **Internal fields:** `LibLootTracker._state`, `LibLootTracker.Internal`, and `LibLootTracker.ResetState()` exist solely for unit testing and diagnostics and are not part of the stable public contract.

---

## 📦 `EVENT.LOOT_RECEIVED` Payload Schema

Each callback receives a single read-only `payload` table:

| Field | Lua Type | Always Present? | Description |
| :--- | :--- | :--- | :--- |
| `sourceType` | `string` | Yes | Top-level source category (`LibLootTracker.SOURCE_TYPE.*`) |
| `subSourceType` | `string` | Yes | Granular sub-source (`LibLootTracker.SUB_SOURCE_TYPE.*`) |
| `sourceName` | `string` | Yes | Display name of the container, mob, node, quest, sender, or dig site (e.g., `"Rubedite Ore"`, `"Granny Gravius"`, `"Safebox"`) |
| `itemName` | `string` | Yes | Clean formatted item or currency name |
| `itemLink` | `string` | Yes (`""` for currency / non-hyperlink quest items) | Raw ESO item hyperlink (`|H...|h`) |
| `itemId` | `integer \| nil` | Items only | Numeric ESO item ID (`nil` for currency or quest items without links) |
| `quantity` | `integer` | Yes | Positive stack count or currency delta |
| `itemCategory` | `string` | Yes | Normalized category (`LibLootTracker.ITEM_CATEGORY.*`) |
| `itemType` | `integer \| nil` | Items only | ESO `ITEMTYPE_*` constant |
| `specializedItemType` | `integer \| nil` | Items only | ESO `SPECIALIZED_ITEMTYPE_*` constant |
| `lootType` | `integer \| nil` | Usually | ESO `LOOT_TYPE_*` constant (`LOOT_TYPE_ITEM`, `LOOT_TYPE_QUEST_ITEM`, `LOOT_TYPE_CURRENCY`, etc.) |
| `currencyType` | `integer \| nil` | Currency only | ESO `CURT_*` constant (e.g., `CURT_MONEY`, `CURT_TELVAR_STONES`, `CURT_ALLIANCE_POINTS`) |
| `isStolen` | `boolean` | Yes | `true` for stolen containers, safeboxes, thieves troves, pickpocketing, stolen currency, and stolen items correlated in backpack |
| `bagId` | `integer \| nil` | Inventory-correlated loots | `BAG_BACKPACK` or `BAG_VIRTUAL` for mail, fish fillet (`Use`), and antiquity inventory-update loots; `nil` for direct `EVENT_LOOT_RECEIVED` |
| `slotIndex` | `integer \| nil` | Inventory-correlated loots | Slot index when `bagId` is present; otherwise `nil` |
| `timestamp` | `integer \| nil` | Yes (in-game) | Wall-clock Unix timestamp in seconds (`GetTimeStamp()`) |
| `timestampMs` | `integer` | Yes | Session timestamp in milliseconds (`GetGameTimeMilliseconds()`) |

---

## 🏷️ Enums

### `LibLootTracker.SOURCE_TYPE`

`CORPSE`, `CONTAINER`, `TREASURE`, `RESOURCE_NODE`, `QUEST_REWARD`, `MAIL`, `FISHING`, `PICKPOCKET`, `WORLD_LOOT`, `UNKNOWN`

### `LibLootTracker.SUB_SOURCE_TYPE`

- **Corpse:** `CORPSE`, `CORPSE_AOE`
- **Container:** `WORLD_CONTAINER`, `OWNED_CONTAINER`, `DAILY_WRIT_REWARD`, `INVENTORY_COFFER`
- **Treasure:** `TREASURE`, `CHEST`, `SAFEBOX`, `HEAVY_SACK`, `THIEVES_TROVE`, `TREASURE_MAP`, `HIDDEN_TREASURE_BAG`, `ANTIQUITY`
- **Resource Node:** `RESOURCE_NODE`, `SURVEY_NODE`, `PSIJIC_PORTAL`, `GIANT_CLAM`, `CRITTER`
- **Quest Reward:** `QUEST_REWARD`, `DELIVERY_CRATE`
- **Mail:** `MAIL`, `HIRELING_MAIL`, `PLAYER_MAIL`, `GUILD_STORE_PURCHASE`, `RETURNED_MAIL`, `SYSTEM_MAIL`
- **Fishing:** `FISHING_HOLE`, `FISH_FILLET`
- **Pickpocket:** `PICKPOCKET`
- **Other:** `WORLD_LOOT`, `UNKNOWN`

### `LibLootTracker.ITEM_CATEGORY`

`MATERIAL`, `MASTER_WRIT`, `SURVEY_REPORT`, `CONTAINER`, `GLYPH`, `GEAR`, `CONSUMABLE`, `RECIPE`, `FURNISHING`, `TREASURE`, `TRASH`, `MOTIF`, `TROPHY`, `COLLECTIBLE`, `MISC`, `CURRENCY`, `QUEST_ITEM`, `UNCLASSIFIED`

---

## ✅ Supported & Verified Loot Scenarios

All scenarios below are covered by automated Taneth unit tests (`46+` specs in `LibLootTracker_spec.lua`). Live in-game verification status is also tracked in [docs/loot-scenarios.md](../docs/loot-scenarios.md).

### World, Overland, Delve & Dungeon

| Scenario | `sourceType` | `subSourceType` | `isStolen` | Verification |
| :--- | :--- | :--- | :--- | :--- |
| **Harvest Nodes** (Ore, Wood, Cloth, Alchemy, Runestones, Jewelry, Water) | `ResourceNode` | `ResourceNode` | `false` | ✅ Live + Unit Tested |
| **Survey Nodes** (`Rich ...`, `Lush ...` harvest nodes) | `ResourceNode` | `SurveyNode` | `false` | 🧪 Unit Tested |
| **Psijic Portals & Giant Clams** | `ResourceNode` | `PsijicPortal` / `GiantClam` | `false` | 🧪 Unit Tested |
| **Overland Insects & Critters** (Torchbugs, Butterflies, Frogs, etc.) | `ResourceNode` | `Critter` | `false` | ✅ Live + Unit Tested |
| **Corpses / Mobs / Bosses** (single & AoE loot, plus stolen citizen corpses) | `Corpse` | `Corpse` / `CorpseAoE` | Dynamic | ✅ Live + Unit Tested |
| **World Containers** (unowned barrels, crates, sacks, baskets, urns, trunks) | `Container` | `WorldContainer` | `false` | ✅ Live + Unit Tested |
| **Owned Containers** (stolen cupboards, nightstands, desks, barrels, sacks) | `Container` | `OwnedContainer` | `true` | ✅ Live + Unit Tested |
| **Treasure Chests & Heavy Sacks** (unlocked & lockpicked) | `Treasure` | `Chest` / `HeavySack` | `false` | 🧪 Unit Tested |
| **Thieves Troves & Safeboxes / Strongboxes** | `Treasure` | `ThievesTrove` / `Safebox` | `true` | ✅ Live + Unit Tested |
| **Treasure Map Mounds** (`INTERACTION_TREASURE_MAP`) | `Treasure` | `TreasureMap` | `false` | 🧪 Unit Tested |
| **Antiquity Excavation** (primary item, bonus materials/treasure, bonus gold) | `Treasure` | `Antiquity` | `false` | ✅ Live + Unit Tested |
| **Pickpocketing / Blade of Woe** | `Pickpocket` | `Pickpocket` | `true` | ✅ Live + Unit Tested |
| **Fishing Holes** | `Fishing` | `FishingHole` | `false` | 🧪 Unit Tested |
| **Looted Currency** (corpse gold, stolen coins, pickpocket gold, quest/antiquity gold) | Resolved source | Resolved sub-source | Dynamic | 🧪 Unit Tested |

### Inventory Containers, Writs, Quests & Filleting

| Scenario | `sourceType` | `subSourceType` | Verification |
| :--- | :--- | :--- | :--- |
| **Daily Crafting Writ Reward Coffers** (manual open & Lazy Writ Crafter auto-open) | `Container` | `DailyWritReward` | ✅ Live + Unit Tested |
| **Hidden Treasure Bags** (opened from inventory) | `Treasure` | `HiddenTreasureBag` | 🧪 Unit Tested |
| **Other Inventory Coffers / Geodes / Event Boxes** | `Container` | `InventoryCoffer` | 🧪 Unit Tested |
| **Quest Turn-In Rewards** (items, delivery crates, and quest gold) | `QuestReward` | `QuestReward` / `DeliveryCrate` | 🧪 Unit Tested |
| **Fish Filleting** (inventory `Use` & Provisioning station `Fillet` / `Fillet All`) | `Fishing` | `FishFillet` | ✅ Live + Unit Tested |

### Mail Attachments

| Scenario | `sourceType` | `subSourceType` | Notes | Verification |
| :--- | :--- | :--- | :--- | :--- |
| **Hireling Mail** (single-mail take & Craft Bag/Backpack bulk Take All) | `Mail` | `HirelingMail` | Matches all 27 UESP hireling senders & subject patterns | ✅ Live + Unit Tested |
| **Player Mail** (single take & bulk Take All) | `Mail` | `PlayerMail` | Attributes `sourceName` to sender | 🧪 Unit Tested |
| **Guild Store Purchase Mail** | `Mail` | `GuildStorePurchase` | System mail matching purchase keywords | 🧪 Unit Tested |
| **Returned / Expired / Canceled Mail** | `Mail` | `ReturnedMail` | Uses ESO `returned` flag + keyword fallback | 🧪 Unit Tested |
| **System Mail** (Rewards for the Worthy, campaign/admin rewards) | `Mail` | `SystemMail` | Fallback for other system mail | 🧪 Unit Tested |
| **Mixed-Category Bulk Take All** | `Mail` | `Mail` | Summarizes counts per sub-source in `sourceName` | 🧪 Unit Tested |

### Explicitly Out of Scope (Not Emitted)

To avoid false positives in loot/material trackers, `LibLootTracker` intentionally does **not** emit events for:
- NPC vendor purchases, guild trader direct buys, or player-to-player trades
- Crafting deconstruction, refining, or station-crafted items (other than Provisioning fish filleting)
- Gold attached to mail (COD/sales/refunds)
- Daily login rewards, level-up rewards, or Crown Crates

---

## 🌐 Localization

English fallback rules and keyword tables live in [lang/en.lua](lang/en.lua) under `LibLootTracker.L` (`AOE_CORPSE_FORMAT`, `WORLD_SOURCE_RULES`, `INVENTORY_CONTAINER_RULES`, `MAIL_RETURNED_KEYWORDS`, `MAIL_GUILD_STORE_KEYWORDS`, `MAIL_HIRELING_SUBJECT_PATTERNS`, `MAIL_HIRELING_SENDERS`).

`LibLootTracker.txt` loads `lang/$(language).lua` automatically after `lang/en.lua`. Contributions for German (`de.lua`), French (`fr.lua`), Spanish (`es.lua`), and other client locales are welcome via pull request.

## 💬 Feedback & Support

If you're integrating `LibLootTracker` into your own add-on and spot a missing loot scenario, edge case, or localization gap, feel free to open an issue or PR on GitHub!

- **Source:** [github.com/MrBasa/ESO-Addons](https://github.com/MrBasa/ESO-Addons)
- **Bug Reports & Feature Requests:** [GitHub Issues](https://github.com/MrBasa/ESO-Addons/issues)
- **Support / Tips:** [GitHub Sponsors](https://github.com/sponsors/MrBasa) · [Ko-fi](https://ko-fi.com/mrbasa)

## 📄 License

MIT — see `LICENSE`.
