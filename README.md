# ESO-Addons

A collection of standalone, open-source add-ons for [The Elder Scrolls Online](https://www.elderscrollsonline.com/), plus **BasaTools** — an optional unified control panel that dynamically embeds whichever add-ons you have installed.

---

## Add-Ons

| Add-On | What it does | Required libraries | Optional libraries | Slash command(s) |
| :--- | :--- | :--- | :--- | :--- |
| **[PortAuthority](PortAuthority/README.md)** | Favorite wayshrines, own houses (inside/outside), player house links, map star badges, and one-click **Travel to Quest Objective** | `LibAddonMenu-2.0>=38`, `LibCustomMenu` | — | `/portauthority`, `/portauth` |
| **[DungeonDash](DungeonDash/README.md)** | Veteran 4-person dungeon & Trial speedrun countdown HUD with achievement status, color gradient, warning pulse, and general timer/stopwatch | `LibAddonMenu-2.0>=38` | — | `/dungeondash`, `/ddash` |
| **[MaterialWorld](MaterialWorld/README.md)** | Track gathered materials, survey caches, hireling mail, and master writs over a rolling 3-day window with optional pricing summaries | `LibDataEncode`, `LibLootTracker` | `LibAddonMenu-2.0>=38`, `LibPrice`, `LibDebugLogger` | `/materialworld`, `/mw` |
| **[LibScanner](LibScanner/README.md)** | Scan enabled add-ons for missing dependencies, outdated API versions, and unused `Lib*` candidates, with chunked TSV export | — | `LibAddonMenu-2.0>=38`, `LibDebugLogger` | `/libscan`, `/scan`, `/libscanexport`, `/libscandebug` |
| **LibLootTracker** | Deterministic loot and mail attachment tracking library (`## IsLibrary: true`) | — | `DolgubonsLazyWritCreator` | — |
| **BasaTools** | Unified control panel hosting UI **Tweaks** (WritWorthy g/v overlay, floating HUD icon, free cursor, sound tester), **WritMatch**, **LootTrack**, and optional dynamic tabs for all standalone add-ons above | — | `LibLazyCrafting`, `LibLootTracker`, `WritWorthy`, `LibPrice`, `DolgubonsLazyWritCreator`, `LibDebugLogger` | `/basatools`, `/writmatch`, `/ltt`, `/loottrack` |

Every standalone add-on works completely independently without `BasaTools`. When `BasaTools` is installed, it lazily detects installed add-ons and presents the **exact same UI** inside one resizable window.

---

## Installing

Each add-on is packaged as its own ESOUI / Minion-compatible zip (`<AddonName>-vX.Y.Z.zip`):

1. Download the desired zip(s) from [GitHub Releases](https://github.com/MrBasa/ESO-Addons/releases) (or install via **Minion** / **ESO Addon Manager** once listed on ESOUI).
2. Extract into your ESO `AddOns` folder:
   - **Windows:** `Documents\Elder Scrolls Online\live\AddOns`
   - **macOS:** `~/Documents/Elder Scrolls Online/live/AddOns`
   - **Linux (Steam):** `~/.steam/steam/steamapps/compatdata/306130/pfx/drive_c/users/steamuser/Documents/Elder Scrolls Online/live/AddOns`
3. Install required libraries (such as `LibAddonMenu-2.0`, `LibCustomMenu`, `LibDataEncode`) via Minion / ESOUI.
4. Enable the add-ons in **Settings → Add-Ons** and reload UI if prompted.

---

## Developing & Contributing

- Contributor guide & test workflow: [CONTRIBUTING.md](CONTRIBUTING.md)
- Maintainer packaging & releases: [docs/maintainer.md](docs/maintainer.md)
- LuaLS / FlatBadger ESO API stubs: [docs/eso-lua-api.md](docs/eso-lua-api.md)
- Agent / contributor architecture summary: [AGENTS.md](AGENTS.md)

## License

MIT — see [LICENSE](LICENSE).
