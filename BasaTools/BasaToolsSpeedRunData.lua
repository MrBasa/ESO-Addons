-- Built-in catalog of ESO 4-person group dungeon speedrun durations (in minutes).
-- Keyed by normalized (lowercase) English zone name so it matches GetZoneNameById()
-- without relying on fragile hardcoded zoneId guesses. Custom per-zoneId overrides
-- are stored in BasaToolsSaved.speedRun.customDurations.

BasaTools = BasaTools or {}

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

-- Official Veteran speedrun achievement time limits (minutes).
local DUNGEONS_BY_NAME = {
    -- Base-game dungeons (20 minutes)
    ["banished cells i"] = 20,
    ["the banished cells i"] = 20,
    ["banished cells ii"] = 20,
    ["the banished cells ii"] = 20,
    ["fungal grotto i"] = 20,
    ["fungal grotto ii"] = 20,
    ["spindleclutch i"] = 20,
    ["spindleclutch ii"] = 20,
    ["darkshade caverns i"] = 20,
    ["darkshade caverns ii"] = 20,
    ["elden hollow i"] = 20,
    ["elden hollow ii"] = 20,
    ["wayrest sewers i"] = 20,
    ["wayrest sewers ii"] = 20,
    ["arx corinium"] = 20,
    ["city of ash i"] = 20,
    ["city of ash ii"] = 20,
    ["crypt of hearts i"] = 20,
    ["crypt of hearts ii"] = 20,
    ["direfrost keep"] = 20,
    ["tempest island"] = 20,
    ["volenfell"] = 20,
    ["blackheart haven"] = 20,
    ["blessed crucible"] = 20,
    ["selene's web"] = 20,
    ["vaults of madness"] = 20,

    -- Imperial City
    ["imperial city prison"] = 30,
    ["white-gold tower"] = 30,

    -- Shadows of the Hist
    ["cradle of shadows"] = 30,
    ["ruins of mazzatun"] = 30,

    -- Horns of the Reach
    ["bloodroot forge"] = 30,
    ["falkreath hold"] = 30,

    -- Dragon Bones
    ["fang lair"] = 30,
    ["scalecaller peak"] = 30,

    -- Wolfhunter
    ["march of sacrifices"] = 30,
    ["moon hunter keep"] = 30,

    -- Wrathstone
    ["depths of malatar"] = 30,
    ["frostvault"] = 30,

    -- Scalebreaker
    ["lair of maarselok"] = 30,
    ["moongrave fane"] = 30,

    -- Harrowstorm
    ["icereach"] = 30,
    ["unhallowed grave"] = 30,

    -- Stonethorn
    ["castle thorn"] = 30,
    ["stone garden"] = 30,

    -- Flames of Ambition
    ["black drake villa"] = 25,
    ["the cauldron"] = 30,
    ["cauldron"] = 30,

    -- Waking Flame
    ["red petal bastion"] = 30,
    ["the dread cellar"] = 30,
    ["dread cellar"] = 30,

    -- Ascending Tide
    ["coral aerie"] = 30,
    ["shipwright's regret"] = 30,

    -- Lost Depths
    ["earthen root enclave"] = 30,
    ["graven deep"] = 30,

    -- Scribes of Fate
    ["bal sunnar"] = 30,
    ["scrivener's hall"] = 30,

    -- Scions of Ithelia
    ["bedlam veil"] = 30,
    ["oathsworn pit"] = 30,

    -- Fallen Banners / U45+
    ["exiled redoubt"] = 30,
    ["lep seclusa"] = 30,
}

-- Optional numeric zoneId overrides if needed in addition to name matching.
local DUNGEONS_BY_ZONE_ID = {}

BasaTools.SpeedRunCatalog = {
    byName = DUNGEONS_BY_NAME,
    byZoneId = DUNGEONS_BY_ZONE_ID,
    NormalizeName = NormalizeName,
}

--- Look up built-in speedrun duration (minutes) for a dungeon.
--- @param zoneId integer|nil
--- @param zoneName string|nil
--- @return number|nil
function BasaTools.LookupSpeedRunCatalog(zoneId, zoneName)
    if type(zoneId) == "number" and DUNGEONS_BY_ZONE_ID[zoneId] then
        return DUNGEONS_BY_ZONE_ID[zoneId]
    end
    local key = NormalizeName(zoneName)
    if key ~= "" and DUNGEONS_BY_NAME[key] then
        return DUNGEONS_BY_NAME[key]
    end
    return nil
end
