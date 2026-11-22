# SpeedRun

Dungeon & Trial speedrun timer, or general-purpose countdown/stopwatch HUD (hosted in **BasaTools**).

## Dungeon Catalog Source of Truth

The built-in 4-person Veteran dungeon catalog lives in [SpeedRunData.lua](SpeedRunData.lua) (`DUNGEONS_BY_NAME`), and Trial time limits are read from `GetRaidTargetTime()` in-game.

When adding or updating dungeons as new ESO DLCs are released, use the following as the source of truth:
1. **UESP Group Dungeons & Trials Pages**:
   - <https://en.uesp.net/wiki/Online:Group_Dungeons>
   - <https://en.uesp.net/wiki/Online:Trials>
2. **In-Game ESO Achievement Journal**:
   - Verify the exact Veteran speedrun `achievementId` and official time limit (in minutes).
   - If `achievementId` is omitted (`nil`) in `SpeedRunData.lua`, `SpeedRun` falls back to scanning the in-game Achievement Journal for the zone's speedrun achievement.

## Localization

Strings and matching keywords live in `lang/en.lua` (loaded first) and `lang/$(language).lua` (optional per-language overrides) via `SpeedRun.L`.
