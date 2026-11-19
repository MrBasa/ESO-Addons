**TL;DR:** **No**, `EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE` only fires when you enter via the Activity Finder (Dungeon Finder). ESO has no universal "dungeon complete" event for pre-made groups that walk or teleport in manually. To detect completion reliably regardless of how you entered, you must track boss deaths (`EVENT_UNIT_DEATH_STATE_CHANGED` on `"boss1"`–`"boss6"`) and match them against a lookup table of each dungeon's final boss(es) by `zoneId`.

---

### 1. How `EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE` Behaves

`EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE` is strictly tied to the Looking For Group (LFG) subsystem:

* **Dungeon Finder runs:** When a queued group kills the final boss, the server completes the LFG session (`GetCurrentLFGActivityId() > 0`), fires `EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE`, and triggers the center-screen "Activity Complete" banner.
* **Manual / pre-made runs:** If your group teleports directly to the dungeon via the map/wayshrine or walks through the entrance portal, `GetCurrentLFGActivityId()` returns `0` and `EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE` **will never fire**.

---

### 2. Reliable Detection Method (Boss Death + Zone Lookup)

Because the ESO API does not flag which encounter is the "final" boss of an instance, standard dungeon-tracking addons combine `EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE` (as a fast path for LFG runs) with a `zoneId` lookup table that checks for final boss deaths.

Whenever you enter a boss fight, ESO assigns active bosses to unit tags `"boss1"` through `"boss6"` and fires `EVENT_BOSSES_CHANGED`. When a boss dies, `EVENT_UNIT_DEATH_STATE_CHANGED` fires with `isDead == true`.

```lua
local MyAddon = {
    name = "MyDungeonTracker",
    dungeonCompleted = false,
}

-- Map zoneId -> table of final boss names (normalized) required to complete the dungeon
local FINAL_BOSSES = {
    [380] = { ["High Kinlord Rilis"] = true }, -- The Banished Cells I
    [935] = { ["High Kinlord Rilis"] = true }, -- The Banished Cells II
    [144] = { ["Sadals"] = true },             -- Fungal Grotto I (example)
    [131] = {                                  -- Wayrest Sewers II (multi-boss final fight)
        ["Allene Pellingare"] = true,
        ["Varaine Pellingare"] = true,
    },
}

local function OnDungeonCompleted(source)
    if MyAddon.dungeonCompleted then return end
    MyAddon.dungeonCompleted = true
    d(string.format("[%s] Dungeon completed! (Detected via %s)", MyAddon.name, source))
end

local function CheckFinalBossesDead(zoneId)
    local requiredBosses = FINAL_BOSSES[zoneId]
    if not requiredBosses then return false end

    local matchedAny = false
    for i = 1, 6 do
        local unitTag = "boss" .. i
        if DoesUnitExist(unitTag) then
            -- Strip gender/grammar tags like ^M or ^F
            local bossName = zo_strformat("<<1>>", GetUnitName(unitTag))
            if requiredBosses[bossName] then
                matchedAny = true
                if not IsUnitDead(unitTag) then
                    return false -- At least one required final boss is still alive
                end
            end
        end
    end

    return matchedAny
end

local function OnUnitDeathStateChanged(_, unitTag, isDead)
    if not isDead or MyAddon.dungeonCompleted then return end
    if not string.find(unitTag, "^boss%d$") then return end
    if not IsUnitInDungeon("player") then return end

    local zoneId = GetZoneId(GetUnitZoneIndex("player"))
    if CheckFinalBossesDead(zoneId) then
        OnDungeonCompleted("Final Boss Death")
    end
end

local function OnActivityComplete()
    if IsUnitInDungeon("player") then
        OnDungeonCompleted("Activity Finder")
    end
end

local function OnPlayerActivated()
    -- Reset completion flag when entering a new zone/instance
    MyAddon.dungeonCompleted = false
end

EVENT_MANAGER:RegisterForEvent(MyAddon.name, EVENT_UNIT_DEATH_STATE_CHANGED, OnUnitDeathStateChanged)
EVENT_MANAGER:RegisterForEvent(MyAddon.name, EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE, OnActivityComplete)
EVENT_MANAGER:RegisterForEvent(MyAddon.name, EVENT_PLAYER_ACTIVATED, OnPlayerActivated)

```

---

### 3. Key Edge Cases & Alternatives to Keep in Mind

* **Multi-Boss Final Encounters:** Several dungeons end with two or three simultaneous bosses (e.g., *Wayrest Sewers II*, *Crypt of Hearts II*, *Ruins of Mazzatun* adds/bosses, or *Earthen Root Enclave* secret/final phases). Looping across `"boss1"` through `"boss6"` and verifying `IsUnitDead(unitTag)` for every matching boss ensures you don't fire completion prematurely when the first twin dies.
* **Client Localization:** Hardcoding English boss strings will fail on German, French, Spanish, or Japanese clients. A common workaround is reading the final criterion of each dungeon's Normal "Vanquisher" achievement via `GetAchievementCriterion(achievementId, GetAchievementNumCriteria(achievementId))`, which returns the localized boss name directly from the game client.
* **Why Other Events Fall Short Alone:**
* `EVENT_ACHIEVEMENT_UPDATED`: Fires when the dungeon's Vanquisher/Conqueror achievement unlocks, which only works **once per account**—it won't trigger on repeat runs.
* `EVENT_QUEST_ADVANCED` / `EVENT_QUEST_CONDITION_COUNTER_CHANGED`: Works if the player has the daily Undaunted Pledge or first-time story quest active, but fails if nobody in the group has the quest.
