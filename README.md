<p align="right">
  <a href="https://github.com/sponsors/MrBasa"><img src="https://img.shields.io/badge/Sponsor-GitHub-313244?style=flat-square&logo=githubsponsors&logoColor=f5c2e7" alt="GitHub Sponsors" /></a>
  <a href="https://ko-fi.com/mrbasa"><img src="https://img.shields.io/badge/Support-Ko--fi-313244?style=flat-square&logo=ko-fi&logoColor=f38ba8" alt="Ko-fi" /></a>
</p>

# ⚔️ ESO-Addons

This is my collection of open-source add-ons for [The Elder Scrolls Online](https://www.elderscrollsonline.com/), plus **BasaTools**, my personal test harness and tweaks workbench.

I build these to solve little everyday annoyances I run into while playing ESO, and I keep each user-facing add-on standalone so you can grab only what you want.

---

## 🧩 Standalone Add-Ons (ESOUI Releases)

Every add-on below works completely on its own without `BasaTools`, and none of them bundle third-party libraries, so be sure to check the dependencies.

| Add-On | What it does | Required libraries | Optional libraries | Entry points / Slash commands |
| :--- | :--- | :--- | :--- | :--- |
| 🗺️ **[Port Authority](PortAuthority/README.md)** (`PortAuthority`) | Pin favorite wayshrines, your own houses (Inside/Outside), and other players' houses to the World Map & Locations tab, with gold map stars and one-click **Travel to Quest Objective** | `LibAddonMenu-2.0>=38`, `LibCustomMenu` | — | Locations gear icon, `/portauthority`, `/portauth` |
| ⏱️ **[Dungeon Dash](DungeonDash/README.md)** (`DungeonDash`) | Veteran 4-person dungeon & Trial speedrun countdown HUD with clickable achievement status, color gradient, warning pulse, audio cues, and a general timer/stopwatch | `LibAddonMenu-2.0>=38` | — | `/dungeondash`, `/ddash` |
| ⛏️ **[Material World](MaterialWorld/README.md)** (`MaterialWorld`) | Track gathered crafting materials, survey reports, daily writ rewards, and hireling mail over a configurable 1–7 day window with optional pricing summaries | `LibDataEncode`, `LibLootTracker>=10400` | `LibAddonMenu-2.0>=38`, `LibPrice`, `LibDebugLogger` | Inventory/Craft Bag footer icon, Keybind, `/materialworld`, `/mw` |
| 📚 **[LibLootTracker](LibLootTracker/README.md)** (`LibLootTracker`) | Shared library for deterministic loot, container, writ, antiquity, fishing, and mail attachment tracking (`## IsLibrary: true`) | — | `DolgubonsLazyWritCreator` | *(library API — no UI)* |

---

## 🧰 BasaTools (My Test Harness & Personal Tweaks)

You do **not** need **BasaTools** (`BasaTools/`) to use any of the standalone add-ons above. It's mainly my personal test harness where I experiment, run in-game Taneth unit tests (`/bttest` or the **Run Tests** button), and keep a few personal utilities and UI tweaks:

- **UI Tweaks:** WritWorthy gold-per-voucher overlay, Granny's Eel Pie writ helper, optional floating HUD icon, free-cursor toggle, and an ESO sound tester.
- **WritMatch:** Reconciles sealed master writs against `LibLazyCrafting` queues.
- **LootTrack:** Live `LibLootTracker` diagnostic log and filterable loot table (`/ltt`, `/loottrack`).
- **SalesRank:** On-demand guild trader sales totals & rankings via `LibHistoire` with zero SavedVariables storage (`/salesrank`, `/srank`).
- **Unified Window:** When installed alongside my standalone add-ons (`Port Authority`, `Dungeon Dash`, `Material World`), it detects them automatically so I can open their exact same UI inside one window and tint their titles hot pink (`#FF69B4`) in the Add-Ons list and settings headers.

---

## 📥 Installing Standalone Add-Ons

Each standalone add-on is packaged as its own ESOUI / Minion-compatible zip (`<AddonName>-vX.Y.Z.zip`) with no bundled external libraries:

1. Install via **Minion** / **ESOUI** (easiest), or grab the zip(s) from [GitHub Releases](https://github.com/MrBasa/ESO-Addons/releases).
2. If you install manually, extract into your ESO `AddOns` folder:
   - **Windows:** `Documents\Elder Scrolls Online\live\AddOns`
   - **macOS:** `~/Documents/Elder Scrolls Online/live/AddOns`
   - **Linux (Steam):** `~/.steam/steam/steamapps/compatdata/306130/pfx/drive_c/users/steamuser/Documents/Elder Scrolls Online/live/AddOns`
3. Install any required libraries (`LibAddonMenu-2.0`, `LibCustomMenu`, `LibDataEncode`) via Minion / ESOUI.
4. Enable the add-ons in **Settings → Add-Ons** and reload UI if prompted.

---

## 📖 Documentation & Links

### Add-On READMEs

- [Port Authority](PortAuthority/README.md)
- [Dungeon Dash](DungeonDash/README.md)
- [Material World](MaterialWorld/README.md)
- [LibLootTracker](LibLootTracker/README.md) *(includes developer API & verified loot scenarios)*
- [Screenshot Stubs & ESOUI Media Guide](assets/README.md)

### Developer & Maintainer Docs

- [Contributing & Test Setup](CONTRIBUTING.md)
- [Agent & Architecture Contracts](AGENTS.md)
- [Maintainer Packaging, Deploy & Releases](docs/maintainer.md)
- [LuaLS / FlatBadger ESO API Stubs](docs/eso-lua-api.md)
- [ESO Loot Scenarios Coverage Matrix](docs/loot-scenarios.md)

## 💬 Support & License

If you run into a bug or have an idea for an improvement, feel free to open an issue on GitHub!

- **Bug Reports & Feature Requests:** [GitHub Issues](https://github.com/MrBasa/ESO-Addons/issues)
- **Support / Tips:** [GitHub Sponsors](https://github.com/sponsors/MrBasa) · [Ko-fi](https://ko-fi.com/mrbasa)
- **License:** MIT — see [LICENSE](LICENSE).
