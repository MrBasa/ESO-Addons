# DungeonDash

Veteran 4-person dungeon and Trial speedrun countdown HUD for ESO — plus a general-purpose countdown timer and stopwatch outside instances.

## Features

- **Automatic Speedrun Detection:** Arms on entry to eligible Veteran dungeons and Trials, starts when any group member enters combat (or when a Trial begins), and resumes cleanly across `/reloadui`.
- **Clickable Achievement Status:** Shows the zone's speedrun achievement link with a completion status icon (red X while incomplete, green checkmark when earned).
- **Color Gradient & Warning Pulse:** Shifts smoothly from Green → Yellow (at your Warning Threshold) → Red, pulses the HUD border during the warning window, and counts up negatively (`-MM:SS`) after expiration.
- **Audio Cues:** Optional start, warning, and expiration sounds.
- **General Timer & Stopwatch:** Start a countdown or stopwatch anywhere outside eligible instances.
- **Preview & Reposition:** Toggle HUD Preview from Settings to unlock, drag, test opacity, or reset the HUD position.

## Slash Commands

| Command | Action |
| :--- | :--- |
| `/dungeondash` *(or `/ddash`)* | Open DungeonDash settings |
| `/dungeondash reset` | Re-arm the timer (waiting for combat) |
| `/dungeondash stop` | Stop and hide the timer HUD |
| `/dungeondash start [minutes]` | Start a stopwatch or countdown outside instances |
| `/dungeondash <minutes>` | Shorthand to start a countdown outside instances |
| `/dungeondash help` | Print command usage to chat |

## Dependencies

- **LibAddonMenu-2.0** (`>=38`)

## Dungeon Catalog Source of Truth

The built-in 4-person Veteran dungeon catalog lives in [DungeonDashData.lua](DungeonDashData.lua) (`DUNGEONS_BY_NAME`), and Trial time limits are read from `GetRaidTargetTime()` in-game.

When adding or updating dungeons for new ESO DLCs:
1. Check [UESP Group Dungeons](https://en.uesp.net/wiki/Online:Group_Dungeons) and [UESP Trials](https://en.uesp.net/wiki/Online:Trials).
2. Verify the exact Veteran speedrun `achievementId` and official time limit (minutes) in the in-game Achievement Journal.
3. If `achievementId` is `nil`, DungeonDash falls back to scanning the Achievement Journal automatically.

## Localization

Strings and matching keywords live in `lang/en.lua` (loaded first) and `lang/$(language).lua` (optional per-language overrides) via `DungeonDash.L`.

## License

MIT — see `LICENSE`.
