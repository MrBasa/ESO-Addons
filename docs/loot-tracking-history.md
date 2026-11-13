# Loot Tracking History & Lessons Learned (`LootTrackTest`)

This document tracks architectural decisions, failed approaches (so we do not repeat them), and ongoing findings for `LootTrackTest`. Once the engine in [`LootTrackLib.lua`](../LootTrackTest/LootTrackLib.lua) is verified across all world and UI sources, it will be extracted as a standalone library to replace the older loot-tracking logic in `BasaTools` / `MatLog`.

For the full scenario-by-scenario status and test-version matrix, see [`docs/loot-scenarios.md`](loot-scenarios.md).

---

## Current Architecture Snapshot

- **Files:**
  - [`LootTrackTest/LootTrackTest.txt`](../LootTrackTest/LootTrackTest.txt) — Manifest (`## APIVersion: 101050`, `## Version: 1.2.0`, `## AddOnVersion: 1200`, `## OptionalDependsOn: DolgubonsLazyWritCreator`). Loads `LootTrackLib.lua`, `LootTrackUI.xml`, then `LootTrackUI.lua`.
  - [`LootTrackTest/LootTrackLib.lua`](../LootTrackTest/LootTrackLib.lua) — Core constants/enums (`LTT.version` / `LTT.addOnVersion`), item & source classifiers, hooks, event listeners, Master Loot Router, and Strict Correlation Mail Engine. Kept decoupled from UI rendering.
  - [`LootTrackTest/LootTrackUI.lua`](../LootTrackTest/LootTrackUI.lua) — Chat output (`CHAT_ROUTER:AddSystemMessage`) and `/ltt` / `/loottrack` debug window (`Raw Text Log` + sortable `ZO_ScrollList` `Data Table`).

---

## Lessons Learned & Rejected Approaches (Do Not Repeat)

### 1. Reticle Info Wiped Before `EVENT_LOOT_RECEIVED` (Auto-Loot / Camera Flick)
- **What failed:** Calling `GetGameCameraInteractableActionInfo()` inside `EVENT_LOOT_RECEIVED` fails when native Auto-Loot is enabled or the player moves the camera immediately after interacting—the reticle target is already cleared. A `1200ms` lock timeout also failed on resource nodes with 3–5 second harvesting animations.
- **Current solution:** `ZO_PreHook` on `StartInteraction` (`INTERACTIVE_WHEEL_MANAGER or FISHING_MANAGER`) captures `LTT.LockedInteractTarget` at the exact moment of interaction with a **`6000ms`** timeout.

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

### 11. `GetGameCameraInteractableActionInfo()` Returns 8 Values & `FISHING_MANAGER` Does Not Exist (`v1.2.0` Fix)
- **Found via FlatBadger [`.shared/eso-api/library/api.lua`](../.shared/eso-api/library/api.lua) & ESOUI source (`.shared/tools/esoui/esoui/ingame/`):**
  1. `GetGameCameraInteractableActionInfo()` returns **8** values (`action, name, interactBlocked, isOwned, additionalInteractInfo, contextualInfo, contextualLink, isCriminalInteract`). The 9th local (`interactionType`) in `CaptureInteractTarget()` / `OnReticleTargetChanged()` was always `nil`, while `isOwned` (4th), `additionalInteractInfo` (5th), and `isCriminalInteract` (8th) were unused.
  2. `FISHING_MANAGER` does **not** exist in ESO (`esoui/ingame/fishing/keyboard/fishing_keyboard.lua` uses `FISHING_KEYBOARD`, and `bindings.xml` executes `if not INTERACTIVE_WHEEL_MANAGER:StartInteraction(ZO_INTERACTIVE_WHEEL_TYPE_FISHING) then GameCameraInteractStart() end`). Hooking `FISHING_MANAGER` silently did nothing.
  3. `GetLootTargetInfo()` returns a 4th value `isOwned` (`esoui/ingame/zo_loot/loot_shared.lua`).
  4. `GetCleanName()`'s truncated-link regex `gsub("|[Hh]%d?:?[a-zA-Z0-9:]*", "")` matched lowercase `|h` and consumed the first word after `|h` on truncated links (`|H1:item:123:0:0|hTruncated Item` -> `Item`).
- **Fixed in `v1.2.0`:** Hooked `GameCameraInteractStart` + `INTERACTIVE_WHEEL_MANAGER:StartInteraction` (filtered strictly to `ZO_INTERACTIVE_WHEEL_TYPE_FISHING`), updated `GetGameCameraInteractableActionInfo()` and `GetLootTargetInfo()` unpacks, added `FISHING` / `PICKPOCKET` handling, fixed `GetCleanName()` link stripping, and added 13 offline/in-game Taneth unit tests (`LootTrackTest/tests/LootTrackLib_spec.lua`).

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

