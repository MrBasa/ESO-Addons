# Screenshot Stubs & ESOUI Media Guide

This folder holds placeholder PNG screenshots embedded in each standalone add-on's `README.md`. Keeping screenshots at the repository root (`assets/`) ensures they render cleanly on GitHub while **never** bloating the packaged ESOUI `.zip` files produced by `scripts/package_addon.sh`.

Replace each stub file in-place (keeping the exact filename) with a live in-game PNG capture. On **ESOUI**, upload your `#01` screenshot first — ESOUI automatically uses the first uploaded screenshot (or selected Main Image) as the thumbnail shown on ESOUI and inside **Minion**.

---

## Port Authority (`assets/PortAuthority/`)

| File | What to Capture | ESOUI Image Description |
| :--- | :--- | :--- |
| [01-locations-tab.png](PortAuthority/01-locations-tab.png) | **Hero / Thumbnail shot:** World Map open to the **Locations** tab showing the **Favorite Wayshrines & Houses** section at the top with 3–5 saved entries (mix of wayshrines, own house with `(Inside)`/`(Outside)` note, another player's house, and **Travel to Quest Objective**), plus the Manage gear icon. | Favorite wayshrines, player houses, and one-click Travel to Quest Objective pinned at the top of the World Map Locations tab. |
| [02-map-stars-context-menu.png](PortAuthority/02-map-stars-context-menu.png) | World Map zoomed into a zone showing gold star badges on favorited wayshrine/house pins, with the right-click context menu open (`Add to Favorites` or `Edit Favorite / Remove from Favorites`). | Gold star overlays mark favorited pins on the World Map; right-click any wayshrine, house pin, or housing link to add or edit favorites. |
| [03-house-arrival-dialog.png](PortAuthority/03-house-arrival-dialog.png) | The Add/Edit Favorite dialog open for one of your own houses showing the short note input box and the **Inside / Outside** arrival radio buttons. | Add an optional short note and choose Inside or Outside arrival when saving your own houses. |
| [04-settings-favorites-list.png](PortAuthority/04-settings-favorites-list.png) | **Settings → Add-Ons → Port Authority** showing the settings checkboxes, **Sort A-Z**, reorder up/down arrows, and the compact Travel / Edit / Remove action buttons. | Manage favorites and travel options directly under Settings → Add-Ons → Port Authority (`/portauth`). |

---

## Dungeon Dash (`assets/DungeonDash/`)

| File | What to Capture | ESOUI Image Description |
| :--- | :--- | :--- |
| [01-hud-active-countdown.png](DungeonDash/01-hud-active-countdown.png) | **Hero / Thumbnail shot:** Active Veteran dungeon speedrun HUD during a live run (cropped tightly with dungeon backdrop visible) showing the clickable achievement link, red-X / green-check completion icon, and crisp green countdown timer. | Active Veteran dungeon speedrun HUD showing the zone's clickable speedrun achievement link, completion status icon, and live countdown timer. |
| [02-hud-warning-pulse.png](DungeonDash/02-hud-warning-pulse.png) | HUD inside the warning threshold window (can also be staged with a short `/dungeondash 1` countdown) showing the yellow-to-red timer color and pulsing border glow. | Smooth green → yellow → red color gradient and pulsing border glow as the speedrun timer enters the warning window. |
| [03-settings-and-preview.png](DungeonDash/03-settings-and-preview.png) | **Settings → Add-Ons → Dungeon Dash** with **Toggle HUD Preview** enabled so the movable preview HUD is visible alongside the opacity, warning threshold, and general timer controls. | Customize opacity, warning threshold, audio cues, and HUD placement under Settings → Add-Ons → Dungeon Dash (`/dungeondash`). |

---

## Material World (`assets/MaterialWorld/`)

| File | What to Capture | ESOUI Image Description |
| :--- | :--- | :--- |
| [01-full-view.png](MaterialWorld/01-full-view.png) | **Hero / Thumbnail shot:** Standalone **Material World** window in **Full** view populated with a mix of `Writ`, `Hireling`, and `World` materials/surveys/master writs, showing the day/character/category dropdowns and `LibPrice` Unit & Total gold columns. | Standalone Material World window in Full view showing gathered materials, daily writ rewards, and hireling mail with optional LibPrice totals. |
| [02-summary-view.png](MaterialWorld/02-summary-view.png) | Standalone **Material World** window with **Summary** checked, stacking identical items across characters, ideally hovering an item row to show the native ESO item tooltip. | Summary view stacks identical items across all characters for the selected day with sortable Unit and Total gold columns and item tooltips. |
| [03-lam-settings.png](MaterialWorld/03-lam-settings.png) | **Settings → Add-Ons → Material World** showing Enable recording, Summary view, Show button in Inventory & Craft Bag, History retention (1–7 days) slider, Price source selector, and Open Material World button. | Optional quick settings under Settings → Add-Ons → Material World (when LibAddonMenu-2.0 is installed). |
| [04-inventory-footer-button.png](MaterialWorld/04-inventory-footer-button.png) | ESO **Inventory** or **Craft Bag** window cropped around the bottom footer bar showing the **Material World** crafting icon button sitting neatly to the left of the Gold total (with tooltip hovered). | Quick-launch Material World icon button in the Inventory and Craft Bag footer bar (toggleable in Settings, alongside a Controls keybind and `/mw`). |

---

## LibLootTracker (`assets/LibLootTracker/`)

| File | What to Capture | ESOUI Image Description |
| :--- | :--- | :--- |
| [01-overview-banner.png](LibLootTracker/01-overview-banner.png) | Optional clean `512×256` or `256×256` title graphic (or a cropped shot of a consumer add-on like Material World / LootTrack displaying categorized loot sources) for the ESOUI/Minion thumbnail. | LibLootTracker — deterministic loot, container, writ, antiquity, fishing, and mail attachment tracking library for ESO add-on authors. |
