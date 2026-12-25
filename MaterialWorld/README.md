<p align="right">
  <a href="https://github.com/sponsors/MrBasa"><img src="https://img.shields.io/badge/Sponsor-GitHub-313244?style=flat-square&logo=githubsponsors&logoColor=f5c2e7" alt="GitHub Sponsors" /></a>
  <a href="https://ko-fi.com/mrbasa"><img src="https://img.shields.io/badge/Support-Ko--fi-313244?style=flat-square&logo=ko-fi&logoColor=f38ba8" alt="Ko-fi" /></a>
</p>

# ⛏️ Material World

I wrote **Material World** because I wanted a straightforward way to see what crafting materials, surveys, hireling deliveries, and master writs I actually pulled in after daily writs or a farming run — without cluttering the results with things I bought from vendors or guild traders.

It quietly keeps a rolling 1–7 day history (3 days by default, configurable in Settings) and lets you open a clean, resizable table anytime from the icon in your **Inventory** or **Craft Bag** footer bar, a custom keybind, or `/mw`. You can filter by day, character, or source (`Writ`, `Hireling`, `World`), toggle between per-character rows (**Full**) and stacked totals (**Summary**), and optionally see NPC vendor, Tamriel Trade Centre, or Master Merchant values if you have **LibPrice** installed.

---

## 📸 Screenshots

![Material World Full view showing daily gathered materials, filters, and LibPrice values](../assets/MaterialWorld/01-full-view.png)

![Material World Summary view stacking identical items across characters](../assets/MaterialWorld/02-summary-view.png)

![Material World optional quick settings under Settings → Add-Ons](../assets/MaterialWorld/03-lam-settings.png)

![Quick-launch Material World icon button in the Inventory and Craft Bag footer bar](../assets/MaterialWorld/04-inventory-footer-button.png)

---

## ✨ What It Does

- **World, Writ & Hireling Tracking:** Logs overland materials, survey caches, daily-writ coffer contents (including Lazy Writ Crafter auto-open), and hireling mail via `LibLootTracker` — skipping vendor purchases, guild-store buys, and player mail.
- **Full & Summary Views:** Switch between per-character entries (**Full**) and stacked cross-character totals (**Summary**) with separate sortable **Unit** and **Total** gold columns.
- **Quick Access:** Open from the footer icon button inside your **Inventory** and **Craft Bag** (toggleable in Settings), set a keybind under **Controls → Keybindings → Material World**, or type `/mw` (`/materialworld`).
- **Filtering & Sorting:** Filter by daily-reset day (1–7 day configurable retention, default 3), character, or source (`Writ`, `Hireling`, `World`), and click any column header to sort.
- **Compact Storage:** Compresses history via `LibDataEncode` under `MaterialWorldSaved` so your SavedVariables stay tiny.

## ⌨️ Slash Commands & Keybinds

| Trigger | Action |
| :--- | :--- |
| Inventory / Craft Bag footer icon | Toggle the Material World window *(toggleable in Settings)* |
| **Controls → Keybindings → Material World** | Bind any key to toggle Material World |
| `/materialworld` *(or `/mw`)* | Toggle the Material World window |

## 📦 Required & Optional Libraries

Make sure you install required libraries via **Minion** / **ESOUI** (I don't bundle third-party libraries inside the zip):

- **Required:** `LibDataEncode`, `LibLootTracker` (`>=10400`)
- **Optional:** `LibAddonMenu-2.0` (`>=38`), `LibPrice`, `LibDebugLogger`

## 💬 Feedback & Support

If you run into a bug or have an idea for an improvement, feel free to open an issue on GitHub!

- **Source:** [github.com/MrBasa/ESO-Addons](https://github.com/MrBasa/ESO-Addons)
- **Bug Reports & Feature Requests:** [GitHub Issues](https://github.com/MrBasa/ESO-Addons/issues)
- **Support / Tips:** [GitHub Sponsors](https://github.com/sponsors/MrBasa) · [Ko-fi](https://ko-fi.com/mrbasa)

## 📄 License

MIT — see `LICENSE`.
