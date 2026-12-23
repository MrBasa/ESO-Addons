# MaterialWorld

Track gathered crafting materials, survey reports, hireling mail, and master writ rewards over a rolling 3-day window with optional pricing summaries.

## Features

- **World, Writ & Hireling Tracking:** Logs materials, survey caches, daily-writ coffer contents, and hireling mail via `LibLootTracker` (skips vendor/guild-store purchases and player mail).
- **Full & Summary Views:** Switch between per-character entries (**Full**) and stacked item totals (**Summary**).
- **Pricing Integration:** Optional NPC vendor, Tamriel Trade Centre, or Master Merchant prices via `LibPrice`.
- **Filtering & Sorting:** Filter by day, character, or category (`Writ`, `Hireling`, `World`), and click column headers to sort.
- **Standalone or Hosted:** Works standalone via `/materialworld` (`/mw`) or inside `BasaTools` when both are installed.

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/materialworld` *(or `/mw`)* | Toggle the MaterialWorld window (or BasaTools tab if hosted) |

## Dependencies

- **Required:** `LibDataEncode`, `LibLootTracker`
- **Optional:** `LibAddonMenu-2.0` (`>=38`), `LibPrice`, `LibDebugLogger`

## License

MIT — see `LICENSE`.
