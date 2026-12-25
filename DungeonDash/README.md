<p align="right">
  <a href="https://github.com/sponsors/MrBasa"><img src="https://img.shields.io/badge/Sponsor-GitHub-313244?style=flat-square&logo=githubsponsors&logoColor=f5c2e7" alt="GitHub Sponsors" /></a>
  <a href="https://ko-fi.com/mrbasa"><img src="https://img.shields.io/badge/Support-Ko--fi-313244?style=flat-square&logo=ko-fi&logoColor=f38ba8" alt="Ko-fi" /></a>
</p>

# ⏱️ Dungeon Dash

I made **Dungeon Dash** because I wanted a clean, no-fuss speedrun countdown HUD for Veteran dungeons and Trials that stays out of the way until I actually need it. It arms automatically when you zone into an eligible Veteran 4-person dungeon or Trial (optionally only when you haven't earned the speedrun achievement yet) and starts the moment you or anyone in your group enters combat.

At a glance, the HUD shows a clickable speedrun achievement link with your completion status, shifts smoothly from green to yellow to red as time ticks down, pulses the border during your warning window, and plays optional audio cues. Outside dungeons, you can also use it as a simple general-purpose countdown timer or stopwatch.

---

## 📸 Screenshots

![Active Veteran dungeon speedrun HUD with achievement status icon and countdown](../assets/DungeonDash/01-hud-active-countdown.png)

![Dungeon Dash HUD in the warning window showing yellow/red gradient and pulsing glow](../assets/DungeonDash/02-hud-warning-pulse.png)

![Dungeon Dash settings panel with HUD Preview active](../assets/DungeonDash/03-settings-and-preview.png)

---

## ✨ What It Does

- **Automatic Speedrun Detection:** Arms when you enter an eligible Veteran dungeon or Trial, starts when any group member enters combat (or when a Trial begins), and resumes cleanly across `/reloadui`.
- **Clickable Achievement Status:** Displays the zone's speedrun achievement link with a red X while incomplete or a green checkmark once earned.
- **Color Gradient & Warning Pulse:** Transitions smoothly from Green → Yellow (at your Warning Threshold) → Red, pulses the HUD border during the warning window, and counts up negatively (`-MM:SS`) if time runs out.
- **Audio Cues:** Optional sounds on start, warning threshold, and expiration.
- **General Timer & Stopwatch:** Start a countdown or stopwatch anywhere outside eligible instances.
- **Preview & Reposition:** Toggle HUD Preview in Settings to unlock, drag, test opacity, or reset the HUD position.
- **Future-Proof Dungeon Coverage:** Includes Veteran speedrun limits for base-game and DLC dungeons through Update 47 (*Feast of Shadows*), reads Trial limits straight from ESO, and parses minute limits from the Achievement Journal automatically for future DLCs.

## ⌨️ Slash Commands

| Command | Action |
| :--- | :--- |
| `/dungeondash` *(or `/ddash`)* | Open Dungeon Dash settings |
| `/dungeondash reset` | Re-arm the timer (waiting for combat) |
| `/dungeondash stop` | Stop and hide the timer HUD |
| `/dungeondash start [minutes]` | Start a stopwatch or countdown outside instances |
| `/dungeondash <minutes>` | Shorthand to start a countdown outside instances |
| `/dungeondash help` | Print command usage to chat |

## 📦 Required Libraries

Make sure you have this installed via **Minion** / **ESOUI** (I don't bundle third-party libraries inside the zip):

- **LibAddonMenu-2.0** (`>=38`)

## 📖 Dungeon Catalog & Localization

- My built-in 4-person Veteran dungeon catalog lives in [DungeonDashData.lua](DungeonDashData.lua) (`DUNGEONS_BY_NAME`), and Trial time limits come directly from `GetRaidTargetTime()`.
- If a newly released dungeon isn't in `DUNGEONS_BY_NAME` yet, Dungeon Dash falls back to scanning the in-game Achievement Journal and pulling the minute limit out of the description.
- Strings and matching keywords live in [lang/en.lua](lang/en.lua) (loaded first) and `lang/$(language).lua` (optional per-language overrides) via `DungeonDash.L`.

## 💬 Feedback & Support

If you spot an incorrect dungeon timer, hit a bug, or want to contribute a translation, feel free to open an issue or PR on GitHub!

- **Source:** [github.com/MrBasa/ESO-Addons](https://github.com/MrBasa/ESO-Addons)
- **Bug Reports & Feature Requests:** [GitHub Issues](https://github.com/MrBasa/ESO-Addons/issues)
- **Support / Tips:** [GitHub Sponsors](https://github.com/sponsors/MrBasa) · [Ko-fi](https://ko-fi.com/mrbasa)

## 📄 License

MIT — see `LICENSE`.
