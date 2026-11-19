# Price Watch (BasaTools Tab + Optional AwesomeGuildStore Integration)

**TL;DR:** Megaserver-wide background polling of live TTC listings is **not possible** inside ESO (addons have no network access, `TamrielTradeCentre` only loads static aggregated `PriceTable*.lua` snapshots at login/`/reloadui` via `Client.exe`, and `LibHistoire` only caches guild history for your own 5 guilds). However, a **PriceWatch** tab in `BasaTools` paired with an optional **AwesomeGuildStore (AGS)** integration (enabled via `BasaTools` Tweaks, with zero edits to AGS) is **fully feasible**: maintain your watch list in `BasaTools`, and automatically scan/filter/alert whenever you visit a guild trader.

---

## 1. Feasibility & ESO Constraints

| Requirement | In-Game Status | Notes |
| :--- | :--- | :--- |
| **Live megaserver TTC listings & trader locations** | Not available | `TamrielTradeCentre` in-game only loads aggregated stats (`SuggestedPrice`, `Avg`, `Min`, `Max`, `EntryCount`) from static `PriceTableNA.lua` / `PriceTableEU.lua` files. Individual listings + trader locations only exist on `tamrieltradecentre.com`. |
| **Periodic background checks while logged in** | Not available | ESO addons cannot make HTTP requests and only read `.lua` data files at startup or `/reloadui`. `TamrielTradeCentrePrice:GetPriceInfo(itemLink)` returns the same snapshot until `/reloadui`. |
| **`LibHistoire` trader listings** | Not available | `LibHistoire` only caches guild history (past sales, deposits, etc.) for the player's own up to 5 guilds. |
| **At-trader scanning & filtering via AGS** | **Feasible** | AGS exposes a public API (`AGS.GetAPIVersion() == 4`, `API.lua`, `CallbackNames.lua`) for registering custom filters and reacting to fetched store pages without modifying AGS files. |

---

## 2. Proposed Architecture

### A. `BasaTools` — New `PriceWatch` Tab

* **Registration:** Use `BasaTools.RegisterTab({ id = "pricewatch", title = "Price Watch", ... })` following `ESO-BasaTools-RULE.md` (dedicated Lua module + virtual XML panel template).
* **Persistence:** Account-wide in `BasaToolsSaved` via `ZO_SavedVars:NewAccountWide` (keyed per megaserver/world).
* **Watch-List Entry Schema (proposed):**
  * `key`: normalized item identifier (`itemId` or `itemLink` / base link, depending on whether quality/trait matters)
  * `name`: display name
  * `mode`: `"ttc_avg"` | `"ttc_suggested"` | `"max_unit_gold"`
  * `threshold`: percentage of TTC reference price (e.g. `100` = at or below 100% of TTC Avg) or max unit gold cap
  * `enabled`: boolean
* **UI:**
  * Autocomplete search box + "Add" button to register items.
  * Scrollable watch list showing item name/icon, rule (`<= 95% TTC Avg` or `<= 500g/ea`), current TTC `SuggestedPrice` / `Avg` / `Min` (if TTC is loaded), enable toggle, and remove button.

---

### B. Autocomplete Item Search (How AGS Does It & Options)

1. **What AGS uses (`AwesomeGuildStore/backend/ItemNameMatcher.lua`):**
   * AGS uses ESO's built-in Trading House name-matcher API—zero external library required:
     * `MatchTradingHouseItemNames(text)`
     * `EVENT_MATCH_TRADING_HOUSE_ITEM_NAMES_COMPLETE` (`id, numResults`)
     * `GetMatchTradingHouseItemNamesResult(id, i)` → `name, hash`
     * `GetMinLettersInTradingHouseItemNameForCurrentLanguage()`
   * **Important caveat:** `MatchTradingHouseItemNames` returns `(name, hash)` for trading-house server queries rather than `itemId` / `itemLink`, and needs verification on whether it functions outside an open trading-house interaction.
2. **Practical approach for `BasaTools`:**
   * **Primary (when TTC is loaded):** Search TTC's in-memory `ItemLookUpTable` (or index item names lazily on first tab open) so autocomplete resolves directly to `itemId` / `itemLink` + current TTC stats.
   * **Fallback (no TTC):** Match against an item-name cache (items seen in bags/bank/traders) and/or `MatchTradingHouseItemNames` when at a trader, plus allow pasting/linking an item directly into the search box (e.g., via chat link or bag click).

---

### C. Price Data Source (`TamrielTradeCentre` / `LibPrice`)

* `BasaTools/BasaTools.txt` already declares `LibPrice` in `OptionalDependsOn`.
* Add `TamrielTradeCentre` as an optional dependency (or check `rawget(_G, "TamrielTradeCentrePrice")`) so `BasaTools` degrades gracefully if TTC is not installed:
  * **With TTC:** `TamrielTradeCentrePrice:GetPriceInfo(itemLink)` provides `SuggestedPrice`, `Avg`, `Min`, `Max`, and `EntryCount`.
  * **With `LibPrice` only:** Fall back to `LibPrice.ItemLinkToPriceGold(itemLink)` for reference pricing.
  * **Neither loaded:** Still allow fixed `max_unit_gold` watch rules.

---

### D. Optional AwesomeGuildStore Integration (via `BasaTools` Tweaks)

Gated behind a new checkbox in **BasaTools Tweaks** (e.g., *"AGS Price Watch Integration"*) and `AwesomeGuildStore ~= nil` (`AGS.GetAPIVersion() == 4`):

1. **Real-Time Page Scan (`AGS.callback.ITEM_DATABASE_UPDATE`):**
   * Fires with `(itemDatabase, guildId, hasAnyResultAlreadyStored)` whenever AGS updates its in-memory `ItemDatabase` for the current guild/trader.
   * Iterate newly seen `ItemData` entries (`itemLink`, `name`, `stackCount`, `purchasePricePerUnit`, `sellerName`, `guildName`, `itemUniqueId`).
   * If an entry matches an enabled watch-list item and `purchasePricePerUnit <= targetUnitPrice`, notify the user (chat message with clickable item link, price/unit, % vs TTC Avg, guild name, and optional sound/on-screen alert).
   * Track alerted `itemUniqueId`s per session/trader to avoid repeat spam when paging or switching filters.

2. **Custom AGS Filter (`AGS.callback.AFTER_FILTER_SETUP`):**
   * Register a custom filter + UI fragment via `AGS:RegisterFilter(filter)` and `AGS:RegisterFilterFragment(filterFragment)` (e.g., *"BasaTools: Price Watch"* toggle: **Off / Watched Only / Deals Only**).
   * Lets AGS's `ItemDatabase:GetFilteredView` filter any trader's results down to your watched items or deals without modifying AGS source files.

---

## 3. Open Questions to Verify Before Implementing

1. **Exact matching vs base-item matching:** For gear/recipes/writs, should watch entries match by `itemId` only, or `(itemId, quality, trait)`? (Materials/consumables only need `itemId`.)
2. **`MatchTradingHouseItemNames` outside trader UI:** Verify in-game whether ESO allows calling `MatchTradingHouseItemNames` when no guild trader window is open, vs relying on TTC's lookup table + link-drop.
3. **Login snapshot summary (optional bonus):** Even without live listings, `PriceWatch` could optionally flag on login/`/reloadui` if any watched item's TTC `priceInfo.Min` is already at/below your threshold (reminding you to check `tamrieltradecentre.com`).
