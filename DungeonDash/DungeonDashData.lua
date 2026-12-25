-- Built-in catalog of ESO 4-person group dungeon speedrun durations (in minutes)
-- and optional Veteran speedrun achievement IDs.
-- Keyed by normalized (lowercase) English zone name so it matches GetZoneNameById()
-- without relying on fragile hardcoded zoneId guesses.
--
-- Source of truth for updates: UESP Group Dungeons / Trials pages
-- (https://en.uesp.net/wiki/Online:Group_Dungeons) and the in-game Achievement Journal.
-- When achievementId is nil, DungeonDash.lua falls back to scanning the in-game
-- Achievement Journal for the zone's speedrun achievement.

DungeonDash = DungeonDash or {}

local function NormalizeName(name)
    if type(name) ~= "string" then
        return ""
    end
    local clean = name
    if type(zo_strformat) == "function" then
        clean = zo_strformat("<<1>>", clean)
    end
    clean = string.gsub(clean, "%^.*$", "")
    clean = string.gsub(clean, "^%s+", "")
    clean = string.gsub(clean, "%s+$", "")
    return string.lower(clean)
end

local function Entry(minutes, achievementId)
    return { minutes = minutes, achievementId = achievementId }
end

-- Official Veteran speedrun achievement time limits (minutes) and optional achievementId.
local DUNGEONS_BY_NAME = {
    -- Base-game dungeons (20 minutes)
    ["banished cells i"] = Entry(20),
    ["the banished cells i"] = Entry(20),
    ["banished cells ii"] = Entry(20),
    ["the banished cells ii"] = Entry(20),
    ["fungal grotto i"] = Entry(20),
    ["fungal grotto ii"] = Entry(20),
    ["spindleclutch i"] = Entry(20),
    ["spindleclutch ii"] = Entry(20),
    ["darkshade caverns i"] = Entry(20),
    ["darkshade caverns ii"] = Entry(20),
    ["elden hollow i"] = Entry(20),
    ["elden hollow ii"] = Entry(20),
    ["wayrest sewers i"] = Entry(20),
    ["wayrest sewers ii"] = Entry(20),
    ["arx corinium"] = Entry(20),
    ["city of ash i"] = Entry(20),
    ["city of ash ii"] = Entry(30),
    ["crypt of hearts i"] = Entry(20),
    ["crypt of hearts ii"] = Entry(30),
    ["direfrost keep"] = Entry(20),
    ["tempest island"] = Entry(20),
    ["volenfell"] = Entry(20),
    ["blackheart haven"] = Entry(20),
    ["blessed crucible"] = Entry(20),
    ["selene's web"] = Entry(20),
    ["vaults of madness"] = Entry(20),

    -- Imperial City
    ["imperial city prison"] = Entry(45),
    ["white-gold tower"] = Entry(30),

    -- Shadows of the Hist
    ["cradle of shadows"] = Entry(30),
    ["ruins of mazzatun"] = Entry(30),

    -- Horns of the Reach
    ["bloodroot forge"] = Entry(30),
    ["falkreath hold"] = Entry(30),

    -- Dragon Bones
    ["fang lair"] = Entry(30),
    ["scalecaller peak"] = Entry(30),

    -- Wolfhunter
    ["march of sacrifices"] = Entry(30),
    ["moon hunter keep"] = Entry(30),

    -- Wrathstone
    ["depths of malatar"] = Entry(30),
    ["frostvault"] = Entry(30),

    -- Scalebreaker
    ["lair of maarselok"] = Entry(35),
    ["moongrave fane"] = Entry(30),

    -- Harrowstorm
    ["icereach"] = Entry(30),
    ["unhallowed grave"] = Entry(30),

    -- Stonethorn
    ["castle thorn"] = Entry(30),
    ["stone garden"] = Entry(25),

    -- Flames of Ambition
    ["black drake villa"] = Entry(25),
    ["the cauldron"] = Entry(35),
    ["cauldron"] = Entry(35),

    -- Waking Flame
    ["red petal bastion"] = Entry(25),
    ["the dread cellar"] = Entry(25),
    ["dread cellar"] = Entry(25),

    -- Ascending Tide
    ["coral aerie"] = Entry(25),
    ["shipwright's regret"] = Entry(25),

    -- Lost Depths
    ["earthen root enclave"] = Entry(25),
    ["graven deep"] = Entry(25),

    -- Scribes of Fate
    ["bal sunnar"] = Entry(30),
    ["scrivener's hall"] = Entry(30),

    -- Scions of Ithelia
    ["bedlam veil"] = Entry(30),
    ["oathsworn pit"] = Entry(25),

    -- Fallen Banners (Update 45)
    ["exiled redoubt"] = Entry(25),
    ["lep seclusa"] = Entry(25),

    -- Feast of Shadows (Update 47)
    ["naj-caldeesh"] = Entry(30),
    ["black gem foundry"] = Entry(30),
}

-- Optional numeric zoneId overrides if needed in addition to name matching.
local DUNGEONS_BY_ZONE_ID = {}

DungeonDash.Catalog = {
    byName = DUNGEONS_BY_NAME,
    byZoneId = DUNGEONS_BY_ZONE_ID,
    NormalizeName = NormalizeName,
}

--- Look up built-in speedrun duration (minutes) and optional achievementId for a dungeon.
--- @param zoneId integer|nil
--- @param zoneName string|nil
--- @return number|nil, integer|nil
function DungeonDash.LookupCatalog(zoneId, zoneName)
    local entry = nil
    if type(zoneId) == "number" and DUNGEONS_BY_ZONE_ID[zoneId] then
        entry = DUNGEONS_BY_ZONE_ID[zoneId]
    else
        local key = NormalizeName(zoneName)
        if key ~= "" then
            local aliases = DungeonDash.L and DungeonDash.L.DUNGEON_NAMES
            if type(aliases) == "table" and aliases[key] then
                key = aliases[key]
            end
            entry = DUNGEONS_BY_NAME[key]
        end
    end
    if type(entry) == "table" then
        return entry.minutes, entry.achievementId
    end
    if type(entry) == "number" then
        return entry, nil
    end
    return nil, nil
end
