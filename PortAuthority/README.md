<p align="right">
  <a href="https://github.com/sponsors/MrBasa"><img src="https://img.shields.io/badge/Sponsor-GitHub-313244?style=flat-square&logo=githubsponsors&logoColor=f5c2e7" alt="GitHub Sponsors" /></a>
  <a href="https://ko-fi.com/mrbasa"><img src="https://img.shields.io/badge/Support-Ko--fi-313244?style=flat-square&logo=ko-fi&logoColor=f38ba8" alt="Ko-fi" /></a>
</p>

# 🗺️ Port Authority

I built **Port Authority** so I wouldn't have to scroll through the World Map every time I wanted to jump to a crafting hub, guild hall, or one of my houses. It pins your favorite wayshrines, your own homes (with Inside or Outside arrival), and other players' houses right to the top of the World Map **Locations** tab, along with optional short notes and gold star badges on the map.

I also added a one-click **Travel to Quest Objective** entry that jumps to the closest discovered wayshrine for your active quest — or ports straight into a Group Dungeon or Trial when your objective is inside one, or outside your nearest owned house if that's closer.

Just right-click any wayshrine, house pin, or housing link (in Chat, Mail, Guild MOTD, or Guild About Us) to save it. Favorites are saved account-wide, and any wayshrine an alt hasn't discovered yet simply shows up dimmed.

---

## 📸 Screenshots

![Port Authority favorites at the top of the World Map Locations tab](../assets/PortAuthority/01-locations-tab.png)

![Gold star badges and right-click context menu on the World Map](../assets/PortAuthority/02-map-stars-context-menu.png)

![Add/Edit Favorite dialog with optional note and Inside/Outside arrival](../assets/PortAuthority/03-house-arrival-dialog.png)

![Port Authority settings panel and reorderable favorites list](../assets/PortAuthority/04-settings-favorites-list.png)

---

## ✨ What It Does

- **World Map & Housing Links:** Right-click any wayshrine or player house pin on the World Map — or any housing link in Chat, Mail, Guild MOTD, or Guild About Us — to bookmark it with an optional short note.
- **Locations Tab Integration:** Adds a **Favorite Wayshrines & Houses** section at the top of the World Map **Locations** tab, with a small gear icon that jumps straight to Settings.
- **Map Star Badges:** Displays a gold star overlay on favorited wayshrine and owned house pins (you can turn this off in Settings).
- **Inside / Outside Arrival:** Pick **Inside** or **Outside** arrival when saving or editing your own houses, or right-click a Locations entry to override for a single jump.
- **Travel to Quest Objective:** Optional built-in entry that travels to the nearest discovered wayshrine, directly into a Group Dungeon / Trial instance when the objective is inside one, or outside your nearest owned house if closer.
- **Reorder & Sort:** Move favorites up/down (Shift-click to jump to top/bottom), click **Sort A-Z**, or let recently used favorites float to the top automatically.
- **Account-Wide Favorites:** Stored under `PortAuthoritySaved` and shared across all your characters.

## ⌨️ Slash Commands

| Command | Action |
| :--- | :--- |
| `/portauthority` | Open Port Authority settings & favorites list |
| `/portauth` | Alias for `/portauthority` |

## 📦 Required Libraries

Make sure you have these installed via **Minion** / **ESOUI** (I don't bundle third-party libraries inside the zip):

- **LibAddonMenu-2.0** (`>=38`)
- **LibCustomMenu**

## 💬 Feedback & Support

If you run into a bug or have a suggestion, let me know on GitHub!

- **Source:** [github.com/MrBasa/ESO-Addons](https://github.com/MrBasa/ESO-Addons)
- **Bug Reports & Feature Requests:** [GitHub Issues](https://github.com/MrBasa/ESO-Addons/issues)
- **Support / Tips:** [GitHub Sponsors](https://github.com/sponsors/MrBasa) · [Ko-fi](https://ko-fi.com/mrbasa)

## 📄 License

MIT — see `LICENSE`.
