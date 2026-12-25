-- Offline ESOLua fallbacks for C-side ESO globals/enums.
-- Every assignment uses `or` so live in-game `/taneth` runs never overwrite real client globals.
if not Taneth then return end

local function SetDefault(name, value)
    if _G[name] == nil then
        _G[name] = value
    end
end

-- Bag & Mail constants
SetDefault("BAG_BACKPACK", 1)
SetDefault("BAG_VIRTUAL", 5)
SetDefault("LINK_STYLE_DEFAULT", 0)
SetDefault("LOOT_TYPE_ITEM", 1)
SetDefault("LOOT_TYPE_QUEST_ITEM", 2)
SetDefault("MAIL_CATEGORY_PLAYER_MAIL", 0)
SetDefault("MAIL_CATEGORY_SYSTEM_MAIL", 1)

-- Interaction & Target constants
SetDefault("INTERACTION_NONE", 0)
SetDefault("INTERACT_TARGET_TYPE_OBJECT", 1)
SetDefault("INTERACT_TARGET_TYPE_ITEM", 2)
SetDefault("INTERACT_TARGET_TYPE_FIXTURE", 5)
SetDefault("INTERACT_TARGET_TYPE_AOE_LOOT", 6)
SetDefault("INTERACTION_FISH", 24)
SetDefault("INTERACTION_HARVEST", 28)
SetDefault("INTERACTION_PICKPOCKET", 33)
SetDefault("INTERACTION_TREASURE_MAP", 39)
SetDefault("ADDITIONAL_INTERACT_INFO_LOCKED", 1)
SetDefault("ADDITIONAL_INTERACT_INFO_FISHING_NODE", 3)

-- ItemType & SpecializedItemType constants (from .shared/eso-api/library/globals.lua)
SetDefault("ITEMTYPE_ARMOR", 2)
SetDefault("ITEMTYPE_FOOD", 4)
SetDefault("ITEMTYPE_TROPHY", 5)
SetDefault("ITEMTYPE_POTION", 7)
SetDefault("ITEMTYPE_RACIAL_STYLE_MOTIF", 8)
SetDefault("ITEMTYPE_TOOL", 9)
SetDefault("ITEMTYPE_INGREDIENT", 10)
SetDefault("ITEMTYPE_DRINK", 12)
SetDefault("ITEMTYPE_COSTUME", 13)
SetDefault("ITEMTYPE_DISGUISE", 14)
SetDefault("ITEMTYPE_TABARD", 15)
SetDefault("ITEMTYPE_LURE", 16)
SetDefault("ITEMTYPE_CONTAINER", 18)
SetDefault("ITEMTYPE_SOUL_GEM", 19)
SetDefault("ITEMTYPE_GLYPH_WEAPON", 20)
SetDefault("ITEMTYPE_GLYPH_ARMOR", 21)
SetDefault("ITEMTYPE_LOCKPICK", 22)
SetDefault("ITEMTYPE_RECIPE", 29)
SetDefault("ITEMTYPE_POISON", 30)
SetDefault("ITEMTYPE_REAGENT", 31)
SetDefault("ITEMTYPE_COLLECTIBLE", 34)
SetDefault("ITEMTYPE_BLACKSMITHING_RAW_MATERIAL", 35)
SetDefault("ITEMTYPE_TRASH", 48)
SetDefault("ITEMTYPE_MOUNT", 50)
SetDefault("ITEMTYPE_TREASURE", 56)
SetDefault("ITEMTYPE_CROWN_ITEM", 57)
SetDefault("ITEMTYPE_DYE_STAMP", 59)
SetDefault("ITEMTYPE_MASTER_WRIT", 60)
SetDefault("ITEMTYPE_FURNISHING", 61)
SetDefault("ITEMTYPE_RECALL_STONE", 69)
SetDefault("ITEMTYPE_CONTAINER_CURRENCY", 70)
SetDefault("ITEMTYPE_CRAFTED_ABILITY", 72)
SetDefault("ITEMTYPE_CRAFTED_ABILITY_SCRIPT", 73)
SetDefault("ITEMTYPE_CONTAINER_STACKABLE", 75)
SetDefault("ITEMTYPE_CONSUMABLE_ABILITY", 76)
SetDefault("SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT", 101)
SetDefault("SPECIALIZED_ITEMTYPE_MASTER_WRIT", 2750)

-- Minimal C-side functions if running outside ESO
if type(_G.GetTimeString) ~= "function" then
    _G.GetTimeString = function() return "12:00:00" end
end
if type(_G.GetAPIVersion) ~= "function" then
    _G.GetAPIVersion = function() return 101051 end
end
if type(_G.LocalizeString) ~= "function" then
    _G.LocalizeString = function(formatString, ...)
        local args = { ... }
        if type(formatString) ~= "string" then return tostring(formatString or "") end
        if formatString == "<<t:1>>" or formatString == "<<1>>" then
            return tostring(args[1] or "")
        end
        return (formatString:gsub("<<[^:>]+:(%d+)>>", function(idx)
            return tostring(args[tonumber(idx)] or "")
        end):gsub("<<(%d+)>>", function(idx)
            return tostring(args[tonumber(idx)] or "")
        end))
    end
end
if type(_G.GetInteractionType) ~= "function" then
    _G.GetInteractionType = function() return 0 end
end
if type(_G.GetGameCameraInteractableActionInfo) ~= "function" then
    _G.GetGameCameraInteractableActionInfo = function() return nil, nil, false, false, 0, nil, nil, false end
end
if type(_G.GetLootTargetInfo) ~= "function" then
    _G.GetLootTargetInfo = function() return "", 0, "", false end
end
if type(_G.GetNumLootItems) ~= "function" then
    _G.GetNumLootItems = function() return 0 end
end
if type(_G.GetLootItemInfo) ~= "function" then
    _G.GetLootItemInfo = function() return 0, "", "", 0 end
end
if type(_G.GetLootItemLink) ~= "function" then
    _G.GetLootItemLink = function() return "" end
end
if type(_G.GetItemLinkName) ~= "function" then
    _G.GetItemLinkName = function(link)
        if type(link) ~= "string" then return "" end
        return link:match("|H.-|h%[(.-)%]|h") or link:match("|H.-|h(.-)|h") or ""
    end
end
if type(_G.GetItemLinkItemType) ~= "function" then
    _G.GetItemLinkItemType = function() return 0, 0 end
end
if type(_G.GetItemLinkSpecializedItemType) ~= "function" then
    _G.GetItemLinkSpecializedItemType = function() return 0 end
end
if type(_G.GetItemLinkItemId) ~= "function" then
    _G.GetItemLinkItemId = function(link)
        if type(link) ~= "string" then return 0 end
        return tonumber(link:match("|H%d+:item:(%d+):")) or 0
    end
end
if type(_G.GetItemLinkIcon) ~= "function" then
    _G.GetItemLinkIcon = function() return "/esoui/art/icons/icon_missing.dds" end
end
if type(_G.GetItemLink) ~= "function" then
    _G.GetItemLink = function() return "" end
end
if type(_G.GetSlotStackSize) ~= "function" then
    _G.GetSlotStackSize = function() return 0, 0 end
end
if type(_G.GetNextMailId) ~= "function" then
    _G.GetNextMailId = function() return nil end
end
if type(_G.GetMailItemInfo) ~= "function" then
    _G.GetMailItemInfo = function() return "", "", "", "", false, false, false, false, 0 end
end
if type(_G.GetAttachedItemLink) ~= "function" then
    _G.GetAttachedItemLink = function() return "" end
end
if type(_G.GetAttachedItemInfo) ~= "function" then
    _G.GetAttachedItemInfo = function() return "/esoui/art/icons/icon_missing.dds", 0 end
end

-- Re-register item categories now that fallback ITEMTYPE_* constants exist offline
if LibLootTracker and LibLootTracker.Internal and LibLootTracker.Internal.InitMaterialTypes then
    LibLootTracker.Internal.InitMaterialTypes()
end
