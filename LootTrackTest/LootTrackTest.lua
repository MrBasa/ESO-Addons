local LTT = {
    name = "LootTrackTest",
    ExpectedLoot = {}, -- The Predictive Queue
    LockedInteractTarget = nil -- The locked-in target when 'E' is pressed
}

-- =========================================================================
-- DEBUG LOGGER (Custom Tab Router)
-- =========================================================================
local function Log(sourceCategory, itemName, quantity, itemCategory)
    local msg = string.format("[LTT] %s | Source: [%s] | Item: %sx %s", itemCategory, sourceCategory, quantity, itemName)
    local foundTab = false

    if CHAT_SYSTEM and CHAT_SYSTEM.primaryContainer and CHAT_SYSTEM.primaryContainer.windows then
        for i = 1, #CHAT_SYSTEM.primaryContainer.windows do
            local window = CHAT_SYSTEM.primaryContainer.windows[i]
            if window and window.name == "LootTrack" then
                window.buffer:AddMessage(msg, 1, 1, 1, 1)
                foundTab = true
                break
            end
        end
    end

    if not foundTab then
        CHAT_ROUTER:AddSystemMessage(msg)
    end
end

-- =========================================================================
-- CLASSIFICATION ENGINES
-- =========================================================================
local materialTypes = {}
local function InitMaterialTypes()
    local validTypes = {
        ITEMTYPE_INGREDIENT, ITEMTYPE_CRAFTING_MATERIAL, ITEMTYPE_RAW_MATERIAL,
        ITEMTYPE_STYLE_MATERIAL, ITEMTYPE_ARMOR_TRAIT, ITEMTYPE_WEAPON_TRAIT,
        ITEMTYPE_POTION_BASE, ITEMTYPE_POISON_BASE, ITEMTYPE_ENCHANTING_RUNE_POTENCY,
        ITEMTYPE_ENCHANTING_RUNE_ASPECT, ITEMTYPE_ENCHANTING_RUNE_ESSENCE, ITEMTYPE_REAGENT,
        ITEMTYPE_FURNISHING_MATERIAL, ITEMTYPE_BLACKSMITHING_BOOSTER,
        ITEMTYPE_WOODWORKING_BOOSTER, ITEMTYPE_CLOTHIER_BOOSTER,
        ITEMTYPE_JEWELRYCRAFTING_BOOSTER, ITEMTYPE_JEWELRYCRAFTING_MATERIAL,
        ITEMTYPE_JEWELRYCRAFTING_RAW_MATERIAL
    }
    for _, t in ipairs(validTypes) do
        if t ~= nil then materialTypes[t] = true end
    end
end
InitMaterialTypes()

-- Safely extract item name from either a raw string or an item link
local function GetCleanName(itemLinkOrName)
    local name = GetItemLinkName(itemLinkOrName)
    if not name or name == "" then name = itemLinkOrName end
    -- Fallback strip if API hands us raw link data without tags
    name = name:gsub("|H.-|h(.-)|h", "%1")
    return zo_strformat("<<t:1>>", name)
end

local function ClassifyItem(itemLink)
    if not itemLink or itemLink == "" then return nil end
    local itemType, specializedItemType = GetItemLinkItemType(itemLink)

    if not itemType or itemType == 0 then return nil end

    if itemType == ITEMTYPE_MASTER_WRIT then return "Master Writ" end
    if itemType == ITEMTYPE_TROPHY and specializedItemType == SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT then return "Survey Report" end
    if materialTypes[itemType] then return "Material" end

    return nil
end

local function ClassifyWorldSource(name, interactType, action)
    local lowerName = string.lower(name or "")
    local lowerAction = string.lower(action or "")

    if string.find(lowerName, "heavy sack") then return "Heavy Sack" end
    if string.find(lowerName, "thieves trove") then return "Thieves Trove" end
    if string.find(lowerName, "dirt mound") or string.find(lowerName, "buried treasure") then return "Treasure Map Chest" end
    if string.find(lowerName, "chest") or string.find(lowerName, "safebox") or string.find(lowerName, "strongbox") then return "World Chest" end
    if string.find(lowerName, "rich ") or string.find(lowerName, "lush ") then return "Survey Node" end

    local containers = {"barrel", "crate", "basket", "urn", "cupboard", "backpack", "wardrobe", "desk", "nightstand", "cabinet", "trunk", "keg", "sack", "box"}
    for _, container in ipairs(containers) do
        if string.find(lowerName, container) then return "World Container" end
    end

    if interactType == INTERACTION_HARVEST or lowerAction == "mine" or lowerAction == "collect" or lowerAction == "cut" or lowerAction == "harvest" then
        return "Resource Node"
    end

    if name == "" then return "World Object (Unnamed)" end
    return "World Object: " .. zo_strformat("<<t:1>>", name)
end

-- =========================================================================
-- EVENT PIPELINE
-- =========================================================================

-- 1. INTERACTION KEY HOOK (Replaces Reticle Scanning)
local function SetupInteractionHook()
    local interactionManager = INTERACTIVE_WHEEL_MANAGER or FISHING_MANAGER
    if interactionManager and type(interactionManager.StartInteraction) == "function" then
        ZO_PreHook(interactionManager, "StartInteraction", function(...)
            local actionName, interactableName, _, _, _, _, _, _, interactionType = GetGameCameraInteractableActionInfo()

            local cleanName = ""
            if interactableName and interactableName ~= "" then
                cleanName = zo_strformat("<<t:1>>", interactableName)
            end

            LTT.LockedInteractTarget = {
                name = cleanName,
                action = actionName or "Loot",
                interactType = interactionType or 0,
                time = GetGameTimeMilliseconds()
            }
            return false -- Continue standard interaction
        end)
    end
end

-- 2. MAIL HOOKS
local function ParseMailForQueue(mailId)
    local _, _, subject, _, _, _, sender, _, numAttachments = GetMailItemInfo(mailId)
    if not numAttachments or numAttachments == 0 then return end

    local sourceName = "Mail"
    local lowerSub = string.lower(subject or "")
    local lowerSender = string.lower(sender or "")

    if string.find(lowerSub, "raw material") or string.find(lowerSub, "hireling") or string.find(lowerSub, "correspondence") or lowerSender == "pacrooti" or lowerSender == "gavin" or lowerSender == "madame firilanya" then
        sourceName = "Hireling Mail"
    else
        sourceName = "Mail: " .. (subject or "Unknown")
    end

    for i = 1, numAttachments do
        local link = GetAttachedItemLink(mailId, i)
        local cleanName = GetCleanName(link)
        local category = ClassifyItem(link)

        if not LTT.ExpectedLoot[cleanName] then LTT.ExpectedLoot[cleanName] = {} end
        table.insert(LTT.ExpectedLoot[cleanName], { source = sourceName, category = category, time = GetGameTimeMilliseconds() })
    end
end

local function SetupMailHooks()
    local function HookMailEvent(mailId)
        ParseMailForQueue(mailId)
        return false
    end
    ZO_PreHook("TakeMailAttachedItems", HookMailEvent)
    ZO_PreHook("ZO_MailInboxShared_TakeAll", HookMailEvent)
end

-- 3. COFFER HOOK (Inventory Queue)
local function OnLootUpdated()
    local targetName, targetType, actionName = GetLootTargetInfo()
    local cleanTarget = zo_strformat("<<t:1>>", targetName)
    local interactType = GetInteractionType()
    local source = "Unknown"

    if targetType == INTERACT_TARGET_TYPE_ITEM then
        source = "Inventory Container: " .. cleanTarget
        local lowerTarget = string.lower(cleanTarget)
        if string.find(lowerTarget, "crate") or string.find(lowerTarget, "coffer") or string.find(lowerTarget, "satchel") or string.find(lowerTarget, "case") or string.find(lowerTarget, "vessel") or string.find(lowerTarget, "pack") then
            source = "Daily Writ Reward"
        end
    elseif targetType == INTERACT_TARGET_TYPE_OBJECT then
        source = ClassifyWorldSource(cleanTarget, interactType, actionName)
    end

    for i = 1, GetNumLootItems() do
        local lootId, itemName, _, quantity = GetLootItemInfo(i)
        local cleanName = GetCleanName(GetLootItemLink(lootId, 0))
        local itemLink = GetLootItemLink(lootId, 0)
        local category = ClassifyItem(itemLink)

        if not LTT.ExpectedLoot[cleanName] then LTT.ExpectedLoot[cleanName] = {} end
        table.insert(LTT.ExpectedLoot[cleanName], { source = source, category = category, time = GetGameTimeMilliseconds() })
    end
end

-- 4. MASTER LOOT ROUTER
local function OnLootReceived(eventCode, receivedBy, itemName, quantity, itemSound, lootType, lootedBySelf, isPickpocket, questItemIcon, itemId, isStolen)
    if not lootedBySelf then return end

    local cleanItemName = GetCleanName(itemName)
    local sourceCategory = nil
    local itemCategory = nil

    -- STEP A: Check the Predictive Queue (Mails & Coffers & UI Loots)
    local expectedQueue = LTT.ExpectedLoot[cleanItemName]
    if expectedQueue and #expectedQueue > 0 then
        for i, expected in ipairs(expectedQueue) do
            if GetGameTimeMilliseconds() - expected.time < 5000 then
                sourceCategory = expected.source
                itemCategory = expected.category
                table.remove(expectedQueue, i)
                break
            end
        end
    end

    -- STEP B: Classify item directly if not queued
    if not itemCategory then
        itemCategory = ClassifyItem(itemName)

        -- Fallback: API didn't provide a valid link in `itemName`, construct one
        if not itemCategory and type(itemId) == "number" and itemId > 0 then
            local fallbackLink = string.format("|H1:item:%d:30:1:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h", itemId)
            itemCategory = ClassifyItem(fallbackLink)
        end

        if not itemCategory then
            itemCategory = string.format("Unclassified (ID: %s)", tostring(itemId))
        end
    end

    -- STEP C: Fallback to the Locked 'Interact' Target
    if not sourceCategory then
        if LTT.LockedInteractTarget and (GetGameTimeMilliseconds() - LTT.LockedInteractTarget.time < 3000) then
            sourceCategory = ClassifyWorldSource(LTT.LockedInteractTarget.name, LTT.LockedInteractTarget.interactType, LTT.LockedInteractTarget.action)
        else
            sourceCategory = "Unknown World Loot"
        end
    end

    Log(sourceCategory, cleanItemName, quantity, itemCategory)
end

-- =========================================================================
-- INITIALIZATION
-- =========================================================================
local function OnAddOnLoaded(eventCode, addonName)
    if addonName ~= LTT.name then return end
    EVENT_MANAGER:UnregisterForEvent(LTT.name, EVENT_ADD_ON_LOADED)

    SetupMailHooks()
    SetupInteractionHook()
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_LootUpdated", EVENT_LOOT_UPDATED, OnLootUpdated)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_LootReceived", EVENT_LOOT_RECEIVED, OnLootReceived)

    zo_callLater(function()
        Log("System", "Addon Loaded. Interaction Hook Active.", 1, "Init")
    end, 2000)
end

EVENT_MANAGER:RegisterForEvent(LTT.name, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
