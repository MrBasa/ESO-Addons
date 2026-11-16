local LIB_NAME = "LibLootTracker"
local LIB_VERSION = "1.2.4"
local LIB_ADDON_VERSION = 10204

if LibLootTracker and (LibLootTracker.addOnVersion or 0) >= LIB_ADDON_VERSION then
    return
end

local lib = (ZO_CallbackObject and ZO_CallbackObject.New) and ZO_CallbackObject:New() or {}
LibLootTracker = lib

lib.name = LIB_NAME
lib.version = LIB_VERSION
lib.addOnVersion = LIB_ADDON_VERSION
lib.debugMode = false

-- =========================================================================
-- PUBLIC EVENTS & ENUMS
-- =========================================================================
lib.EVENT = {
    LOOT_RECEIVED = "OnLootReceived",
    DEBUG = "OnDebug",
}

lib.SOURCE_CATEGORY = {
    CORPSE = "Corpse",
    WORLD_CONTAINER = "World Container",
    OWNED_CONTAINER = "Owned Container",
    TREASURE = "Treasure",
    RESOURCE_NODE = "Resource Node",
    SURVEY_NODE = "Survey Node",
    QUEST_REWARD = "Quest Reward",
    MAIL = "Mail",
    HIRELING_MAIL = "Hireling Mail",
    PLAYER_MAIL = "Player Mail",
    GUILD_STORE_PURCHASE = "Guild Store Purchase",
    RETURNED_MAIL = "Returned Mail",
    SYSTEM_MAIL = "System Mail",
    DAILY_WRIT_REWARD = "Daily Writ Reward",
    INVENTORY_COFFER = "Inventory Coffer",
    FISHING = "Fishing",
    PICKPOCKET = "Pickpocket",
    UNKNOWN = "Unknown Source",
    WORLD_LOOT = "World Loot",
}

lib.ITEM_CATEGORY = {
    MATERIAL = "Material",
    MASTER_WRIT = "Master Writ",
    SURVEY_REPORT = "Survey Report",
    CONTAINER = "Container",
    GLYPH = "Glyph",
    GEAR = "Gear",
    CONSUMABLE = "Consumable",
    RECIPE = "Recipe",
    FURNISHING = "Furnishing",
    TREASURE = "Treasure",
    TRASH = "Trash",
    MOTIF = "Motif",
    TROPHY = "Trophy",
    MISC = "Misc",
    CURRENCY = "Currency",
    UNCLASSIFIED = "Unclassified",
}

lib.L = lib.L or {}

-- =========================================================================
-- INTERNAL STATE & DEBUG HOOK
-- =========================================================================
local state = {
    expectedLoot = {},
    mailMetaCache = {},
    pendingMailStrictMatches = {},
    pendingBulkMailTake = nil,
    lockedInteractTarget = nil,
    lastReticleTarget = nil,
    lastLootTarget = nil,
    pendingFishUse = nil,
    pendingDeconstruct = nil,
    pendingFilletCraft = nil,
    pendingQuestDialog = nil,
    pendingQuestReward = nil,
    mailboxOpen = false,
    initialized = false,
}
lib._state = state

function lib:SetDebugMode(enabled)
    self.debugMode = enabled == true
end

function lib:IsDebugMode()
    return self.debugMode == true
end

function lib:Debug(msg)
    if self.debugMode and self.FireCallbacks then
        self:FireCallbacks(lib.EVENT.DEBUG, tostring(msg))
    end
end

local function EmitDebug(msg)
    lib:Debug(msg)
end

-- =========================================================================
-- CLASSIFICATION ENGINES
-- =========================================================================
local ITEM_TYPE_TO_CATEGORY = {}
local function AddItemCategoryTypes(category, ...)
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if t ~= nil then ITEM_TYPE_TO_CATEGORY[t] = category end
    end
end

local function InitItemCategories()
    if next(ITEM_TYPE_TO_CATEGORY) ~= nil then return end
    local IC = lib.ITEM_CATEGORY
    AddItemCategoryTypes(IC.MATERIAL,
        ITEMTYPE_INGREDIENT, ITEMTYPE_RAW_MATERIAL,
        ITEMTYPE_STYLE_MATERIAL, ITEMTYPE_ARMOR_TRAIT, ITEMTYPE_WEAPON_TRAIT,
        ITEMTYPE_POTION_BASE, ITEMTYPE_POISON_BASE, ITEMTYPE_ENCHANTING_RUNE_POTENCY,
        ITEMTYPE_ENCHANTING_RUNE_ASPECT, ITEMTYPE_ENCHANTING_RUNE_ESSENCE, ITEMTYPE_REAGENT,
        ITEMTYPE_FURNISHING_MATERIAL, ITEMTYPE_BLACKSMITHING_BOOSTER,
        ITEMTYPE_WOODWORKING_BOOSTER, ITEMTYPE_CLOTHIER_BOOSTER,
        ITEMTYPE_JEWELRYCRAFTING_BOOSTER, ITEMTYPE_JEWELRYCRAFTING_MATERIAL,
        ITEMTYPE_JEWELRYCRAFTING_RAW_MATERIAL, ITEMTYPE_JEWELRY_RAW_TRAIT,
        ITEMTYPE_JEWELRY_TRAIT, ITEMTYPE_BLACKSMITHING_MATERIAL, ITEMTYPE_BLACKSMITHING_RAW_MATERIAL,
        ITEMTYPE_CLOTHIER_MATERIAL, ITEMTYPE_CLOTHIER_RAW_MATERIAL, ITEMTYPE_WOODWORKING_MATERIAL,
        ITEMTYPE_WOODWORKING_RAW_MATERIAL, ITEMTYPE_SPICE, ITEMTYPE_FLAVORING,
        ITEMTYPE_SCRIBING_INK, ITEMTYPE_JEWELRYCRAFTING_RAW_BOOSTER, ITEMTYPE_ARMOR_BOOSTER,
        ITEMTYPE_WEAPON_BOOSTER, ITEMTYPE_ENCHANTMENT_BOOSTER
    )
    AddItemCategoryTypes(IC.CONTAINER, ITEMTYPE_CONTAINER, ITEMTYPE_CONTAINER_STACKABLE, ITEMTYPE_CONTAINER_CURRENCY)
    AddItemCategoryTypes(IC.GLYPH, ITEMTYPE_GLYPH_ARMOR, ITEMTYPE_GLYPH_JEWELRY, ITEMTYPE_GLYPH_WEAPON)
    AddItemCategoryTypes(IC.GEAR, ITEMTYPE_ARMOR, ITEMTYPE_WEAPON)
    AddItemCategoryTypes(IC.CONSUMABLE, ITEMTYPE_POTION, ITEMTYPE_POISON, ITEMTYPE_FOOD, ITEMTYPE_DRINK)
    AddItemCategoryTypes(IC.RECIPE, ITEMTYPE_RECIPE)
    AddItemCategoryTypes(IC.FURNISHING, ITEMTYPE_FURNISHING)
    AddItemCategoryTypes(IC.TREASURE, ITEMTYPE_TREASURE)
    AddItemCategoryTypes(IC.TRASH, ITEMTYPE_TRASH)
    AddItemCategoryTypes(IC.MOTIF, ITEMTYPE_RACIAL_STYLE_MOTIF)
    AddItemCategoryTypes(IC.MISC,
        ITEMTYPE_LOCKPICK, ITEMTYPE_TOOL, ITEMTYPE_SOUL_GEM,
        ITEMTYPE_LURE, ITEMTYPE_FISH, ITEMTYPE_SIEGE,
        ITEMTYPE_AVA_REPAIR, ITEMTYPE_GROUP_REPAIR, ITEMTYPE_CROWN_REPAIR
    )
end
InitItemCategories()

local function IsCallable(fn)
    if type(fn) == "function" then return true end
    if type(fn) == "table" then
        local mt = getmetatable(fn)
        return mt and type(mt.__call) == "function"
    end
    return false
end

local function GetCleanName(itemLinkOrName)
    if type(itemLinkOrName) ~= "string" then return "Unknown" end
    local name = GetItemLinkName(itemLinkOrName)
    if name and name ~= "" then return zo_strformat("<<t:1>>", name) end
    local linkMatch = itemLinkOrName:match("|H.-|h(.-)|h")
    if linkMatch then return zo_strformat("<<t:1>>", linkMatch) end
    name = itemLinkOrName:gsub("|H.-|h", ""):gsub("|H[^|]*$", ""):gsub("|h", "")
    if name == "" then name = "Unknown Item" end
    return zo_strformat("<<t:1>>", name)
end

local function ClassifyItem(itemLink)
    if not itemLink or itemLink == "" then return nil, nil, nil end
    InitItemCategories()
    local itemType, specializedItemType = GetItemLinkItemType(itemLink)
    if (not specializedItemType or specializedItemType == 0) and IsCallable(GetItemLinkSpecializedItemType) then
        specializedItemType = GetItemLinkSpecializedItemType(itemLink)
    end
    if not itemType or itemType == 0 then return nil, itemType, specializedItemType end
    if itemType == ITEMTYPE_MASTER_WRIT or specializedItemType == SPECIALIZED_ITEMTYPE_MASTER_WRIT then
        return lib.ITEM_CATEGORY.MASTER_WRIT, itemType, specializedItemType
    end
    if itemType == ITEMTYPE_TROPHY then
        local cat = (specializedItemType == SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT)
            and lib.ITEM_CATEGORY.SURVEY_REPORT or lib.ITEM_CATEGORY.TROPHY
        return cat, itemType, specializedItemType
    end
    return ITEM_TYPE_TO_CATEGORY[itemType], itemType, specializedItemType
end

local function ResolveItemCategory(itemLink, itemId, cleanName)
    local itemCategory, itemType, specType = ClassifyItem(itemLink)
    local resolvedId = itemId
    if (not resolvedId or resolvedId == 0) and type(itemLink) == "string" and itemLink ~= "" then
        resolvedId = GetItemLinkItemId(itemLink)
    end
    if not itemCategory and type(resolvedId) == "number" and resolvedId > 0 then
        local fallbackLink = string.format("|H1:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h", resolvedId)
        itemCategory, itemType, specType = ClassifyItem(fallbackLink)
    end
    if not itemCategory then
        EmitDebug(string.format("Unclassified item: name=%s id=%s itemType=%s specType=%s link=%s",
            tostring(cleanName), tostring(resolvedId), tostring(itemType), tostring(specType), tostring(itemLink)))
        itemCategory = string.format("%s (ID: %s)", lib.ITEM_CATEGORY.UNCLASSIFIED, tostring(resolvedId))
    end
    return itemCategory, itemType, specType, resolvedId
end

local function GetLocalizedActionLower(stringId)
    if IsCallable(GetString) and stringId then
        local str = GetString(stringId)
        if type(str) == "string" and str ~= "" then
            return string.lower(str)
        end
    end
    return nil
end

local function MatchesAnyPattern(lowerText, patterns)
    if not lowerText or lowerText == "" or type(patterns) ~= "table" then
        return false
    end
    for _, pat in ipairs(patterns) do
        if string.find(lowerText, pat) then
            return true
        end
    end
    return false
end

local function ClassifyWorldSource(name, interactType, action, isOwnedOrStolen, additionalInteractInfo, isDeadUnit, isLockpick)
    local lowerName = string.lower(name or "")
    local lowerAction = string.lower(action or "")
    local sourceName = (name and name ~= "") and name or "Unknown"
    local isStealing = (isOwnedOrStolen == true) or (lowerAction == "steal" or lowerAction == "steal from")
        or (lowerAction ~= "" and (lowerAction == GetLocalizedActionLower(SI_GAMECAMERAACTIONTYPE19) or lowerAction == GetLocalizedActionLower(SI_GAMECAMERAACTIONTYPE20)))

    if interactType == INTERACTION_PICKPOCKET then
        return lib.SOURCE_CATEGORY.PICKPOCKET, sourceName
    end

    if additionalInteractInfo == ADDITIONAL_INTERACT_INFO_FISHING_NODE or interactType == INTERACTION_FISH or lowerAction == "fish" then
        return lib.SOURCE_CATEGORY.FISHING, sourceName
    end

    if isDeadUnit == true then
        return lib.SOURCE_CATEGORY.CORPSE, sourceName
    end

    if interactType == INTERACTION_TREASURE_MAP
        or isLockpick == true
        or (ADDITIONAL_INTERACT_INFO_LOCKED and additionalInteractInfo == ADDITIONAL_INTERACT_INFO_LOCKED) then
        return lib.SOURCE_CATEGORY.TREASURE, sourceName
    end

    local worldRules = lib.L and lib.L.WORLD_SOURCE_RULES
    if type(worldRules) == "table" then
        for _, rule in ipairs(worldRules) do
            if MatchesAnyPattern(lowerName, rule.match) then
                if isStealing and rule.stealCat then return rule.stealCat, sourceName end
                return rule.cat, sourceName
            end
        end
    end

    local harvestAction = GetLocalizedActionLower(SI_GAMECAMERAACTIONTYPE3)
    if interactType == INTERACTION_HARVEST or lowerAction == "mine" or lowerAction == "collect" or lowerAction == "cut"
        or lowerAction == "harvest" or (harvestAction and lowerAction == harvestAction) then
        if string.find(lowerName, "rich ") or string.find(lowerName, "lush ") then
            return lib.SOURCE_CATEGORY.SURVEY_NODE, sourceName
        end
        return lib.SOURCE_CATEGORY.RESOURCE_NODE, sourceName
    end
    if isStealing then return lib.SOURCE_CATEGORY.OWNED_CONTAINER, sourceName end
    local searchAction = GetLocalizedActionLower(SI_GAMECAMERAACTIONTYPE1)
    if lowerAction == "search" or (searchAction and lowerAction == searchAction) then
        return lib.SOURCE_CATEGORY.WORLD_CONTAINER, sourceName
    end
    return lib.SOURCE_CATEGORY.WORLD_LOOT, sourceName
end

local function ClassifyMail(mailId)
    local sender, _, subject, _, _, fromSystem, _, returned = GetMailItemInfo(mailId)
    local lowerSub = string.lower(subject or "")
    local lowerSender = string.lower(tostring(sender) or "")
    local sourceName = (subject and subject ~= "") and subject or "No Subject"
    local L = lib.L or {}

    if returned or MatchesAnyPattern(lowerSub, L.MAIL_RETURNED_KEYWORDS) then
        return lib.SOURCE_CATEGORY.RETURNED_MAIL, sourceName
    elseif not fromSystem then
        return lib.SOURCE_CATEGORY.PLAYER_MAIL, tostring(sender)
    elseif MatchesAnyPattern(lowerSub, L.MAIL_GUILD_STORE_KEYWORDS) then
        return lib.SOURCE_CATEGORY.GUILD_STORE_PURCHASE, sourceName
    elseif MatchesAnyPattern(lowerSub, L.MAIL_HIRELING_SUBJECT_PATTERNS) or MatchesAnyPattern(lowerSender, L.MAIL_HIRELING_SENDERS) then
        return lib.SOURCE_CATEGORY.HIRELING_MAIL, (sender and sender ~= "" and tostring(sender)) or sourceName
    else
        return lib.SOURCE_CATEGORY.SYSTEM_MAIL, sourceName
    end
end

local function EmitLoot(sourceCategory, sourceName, itemName, quantity, itemCategory, isStolen, rawLink, extra)
    if not lib.FireCallbacks then return end
    local payload = {
        sourceCategory = sourceCategory,
        sourceName = sourceName,
        itemName = itemName,
        itemLink = rawLink,
        itemId = extra and extra.itemId or nil,
        quantity = quantity,
        itemCategory = itemCategory,
        itemType = extra and extra.itemType or nil,
        specializedItemType = extra and extra.specializedItemType or nil,
        lootType = extra and extra.lootType or nil,
        isStolen = isStolen == true,
        bagId = extra and extra.bagId or nil,
        slotIndex = extra and extra.slotIndex or nil,
        timestampMs = GetGameTimeMilliseconds(),
    }
    lib:FireCallbacks(lib.EVENT.LOOT_RECEIVED, payload)
end

local function EmitResolvedItemLoot(sourceCategory, sourceName, rawLink, quantity, isStolen, bagId, slotIndex)
    local cleanName = GetCleanName(rawLink)
    local category, itemType, specType, itemId = ResolveItemCategory(rawLink, nil, cleanName)
    EmitLoot(sourceCategory, sourceName, cleanName, quantity, category, isStolen, rawLink, {
        itemType = itemType,
        specializedItemType = specType,
        itemId = itemId,
        lootType = LOOT_TYPE_ITEM,
        bagId = bagId,
        slotIndex = slotIndex,
    })
    return cleanName
end

-- =========================================================================
-- EVENT PIPELINE & HOOKS
-- =========================================================================
local function ReadReticleTarget()
    local actionName, interactableName, _, isOwned, additionalInteractInfo, _, _, isCriminalInteract = GetGameCameraInteractableActionInfo()
    local cleanName = (interactableName and interactableName ~= "") and zo_strformat("<<t:1>>", interactableName) or ""
    local noneInteraction = INTERACTION_NONE or 0
    local interactType = IsCallable(GetInteractionType) and GetInteractionType() or noneInteraction
    local isDeadUnit = (IsCallable(DoesUnitExist) and DoesUnitExist("reticleover") and IsCallable(IsUnitDead) and IsUnitDead("reticleover")) == true
    return {
        name = cleanName,
        action = actionName,
        interactType = interactType,
        isOwned = (isOwned == true) or (isCriminalInteract == true),
        additionalInteractInfo = additionalInteractInfo or 0,
        isDeadUnit = isDeadUnit,
        time = GetGameTimeMilliseconds(),
    }
end

local function CaptureInteractTarget(fallbackName, isLockpick)
    local t = ReadReticleTarget()
    local noneInteraction = INTERACTION_NONE or 0
    if t.name == "" and fallbackName and fallbackName ~= "" then
        t.name = zo_strformat("<<t:1>>", fallbackName)
    end
    if t.name == "" and state.lastReticleTarget then
        t.name = state.lastReticleTarget.name
        t.action = t.action or state.lastReticleTarget.action
        t.isOwned = t.isOwned or state.lastReticleTarget.isOwned
        t.isDeadUnit = t.isDeadUnit or (state.lastReticleTarget.isDeadUnit == true)
        if t.additionalInteractInfo == 0 then
            t.additionalInteractInfo = state.lastReticleTarget.additionalInteractInfo
        end
        if not t.interactType or t.interactType == noneInteraction then
            t.interactType = state.lastReticleTarget.interactType
        end
    end
    if t.name ~= "" then
        t.action = t.action or "Loot"
        t.isLockpick = isLockpick or false
        state.lockedInteractTarget = t
        state.lastLootTarget = nil
        return true
    end
    return false
end

local function OnReticleTargetChanged()
    local t = ReadReticleTarget()
    if t.name ~= "" then
        t.action = t.action or "Loot"
        state.lastReticleTarget = t
    end
end

local function OnBeginLockpick()
    CaptureInteractTarget(nil, true)
    EmitDebug(string.format("EVENT_BEGIN_LOCKPICK: locked=%s action=%s",
        state.lockedInteractTarget and tostring(state.lockedInteractTarget.name) or "<nil>",
        state.lockedInteractTarget and tostring(state.lockedInteractTarget.action) or "<nil>"))
end

local function OnLockpickSuccess()
    if state.lockedInteractTarget then
        state.lockedInteractTarget.time = GetGameTimeMilliseconds()
    else
        CaptureInteractTarget(nil, true)
    end
    EmitDebug(string.format("EVENT_LOCKPICK_SUCCESS: refreshed locked=%s",
        state.lockedInteractTarget and tostring(state.lockedInteractTarget.name) or "<nil>"))
end

local function OnClientInteractResult(eventCode, result, interactTargetName)
    if interactTargetName and interactTargetName ~= "" then
        local captured = CaptureInteractTarget(interactTargetName, false)
        if captured then
            EmitDebug(string.format("ClientInteractResult(%s): target=%s locked=%s action=%s",
                tostring(result), tostring(interactTargetName),
                state.lockedInteractTarget and tostring(state.lockedInteractTarget.name) or "<nil>",
                state.lockedInteractTarget and tostring(state.lockedInteractTarget.action) or "<nil>"))
        end
    end
end

local function SetupInteractionHook()
    -- GameCameraInteractStart is @private (secure keybind only); do not touch/hook it from addon code.
    -- Both GAME_CAMERA_INTERACT and GAMEPAD_JUMP_OR_INTERACT call INTERACTIVE_WHEEL_MANAGER:StartInteraction(ZO_INTERACTIVE_WHEEL_TYPE_FISHING)
    -- on <Down> right before GameCameraInteractStart().
    if INTERACTIVE_WHEEL_MANAGER and IsCallable(INTERACTIVE_WHEEL_MANAGER.StartInteraction) then
        ZO_PreHook(INTERACTIVE_WHEEL_MANAGER, "StartInteraction", function(_, interactiveWheelType)
            if interactiveWheelType == ZO_INTERACTIVE_WHEEL_TYPE_FISHING then
                CaptureInteractTarget(nil, false)
            end
            return false
        end)
    end
end

-- STRICT CORRELATION MAIL ENGINE
local function UpdateMailCache(mailId)
    local mailIdKey = zo_getSafeId64Key(mailId)
    local _, _, _, _, _, _, _, _, numAttachments = GetMailItemInfo(mailId)

    if numAttachments and numAttachments > 0 then
        local attachments = {}
        for i = 1, numAttachments do
            local link = GetAttachedItemLink(mailId, i)
            local icon, qty = GetAttachedItemInfo(mailId, i)
            table.insert(attachments, { link = link, icon = icon, qty = qty or 1 })
        end

        local sourceCat, sourceName = ClassifyMail(mailId)
        state.mailMetaCache[mailIdKey] = {
            sourceCat = sourceCat,
            sourceName = sourceName,
            attachments = attachments,
        }
        return true
    end
    return false
end

local function CacheInboxMails()
    local mailId = GetNextMailId()
    local cachedNew = 0
    while mailId do
        local mailIdKey = zo_getSafeId64Key(mailId)
        if not state.mailMetaCache[mailIdKey] and UpdateMailCache(mailId) then
            cachedNew = cachedNew + 1
        end
        mailId = GetNextMailId(mailId)
    end
    if cachedNew > 0 then
        EmitDebug(string.format("Mail InboxScan: cached %d new mails with attachments.", cachedNew))
    end
end

local function OnMailTakeSuccess(eventCode, mailId)
    local mailIdKey = zo_getSafeId64Key(mailId)
    local meta = state.mailMetaCache[mailIdKey]

    if meta then
        for _, att in ipairs(meta.attachments) do
            if att.link and att.link ~= "" then
                EmitResolvedItemLoot(meta.sourceCat, meta.sourceName, att.link, att.qty, false)
            else
                table.insert(state.pendingMailStrictMatches, {
                    icon = att.icon,
                    qty = att.qty,
                    sourceCat = meta.sourceCat,
                    sourceName = meta.sourceName,
                    time = GetGameTimeMilliseconds(),
                })
                EmitDebug(string.format("Mail strict match queued [#%d]: qty=%s icon=%s src=[%s] %s",
                    #state.pendingMailStrictMatches, tostring(att.qty), tostring(att.icon),
                    tostring(meta.sourceCat), tostring(meta.sourceName)))
            end
        end
        state.mailMetaCache[mailIdKey] = nil
    else
        local sender, _, subject, _, _, _, _, _, numAtt = GetMailItemInfo(mailId)
        EmitDebug(string.format("Mail CACHE MISS (key=%s): sender=%s subject=%s numAtt=%s",
            tostring(mailIdKey), tostring(sender), tostring(subject), tostring(numAtt)))
    end
end

local function PrepareBulkMailTake(category)
    local mailId = GetNextMailId()
    local mailCount = 0
    local catCounts = {}
    local uniqueCat = nil
    local uniqueSender = nil
    local sameSender = true

    while mailId do
        local sender, _, _, _, _, fromSystem, _, _, numAtt = GetMailItemInfo(mailId)
        local matchesCategory = false
        if category == MAIL_CATEGORY_SYSTEM_MAIL then
            matchesCategory = (fromSystem == true)
        elseif category == MAIL_CATEGORY_PLAYER_MAIL then
            matchesCategory = (not fromSystem)
        else
            matchesCategory = true
        end

        if matchesCategory and numAtt and numAtt > 0 then
            local sCat, sName = ClassifyMail(mailId)
            mailCount = mailCount + 1
            catCounts[sCat] = (catCounts[sCat] or 0) + 1
            if not uniqueCat then
                uniqueCat = sCat
            elseif uniqueCat ~= sCat then
                uniqueCat = "MIXED"
            end

            local label = (sName and sName ~= "") and sName or tostring(sender or "")
            if uniqueSender == nil then
                uniqueSender = label
            elseif uniqueSender ~= label then
                sameSender = false
            end
        end
        mailId = GetNextMailId(mailId)
    end

    if mailCount == 0 then
        state.pendingBulkMailTake = nil
        EmitDebug(string.format("PrepareBulkMailTake(cat=%s): 0 attachable mails found", tostring(category)))
        return
    end

    local resolvedCat = uniqueCat
    if resolvedCat == "MIXED" or not resolvedCat then
        if category == MAIL_CATEGORY_PLAYER_MAIL then
            resolvedCat = lib.SOURCE_CATEGORY.PLAYER_MAIL
        else
            resolvedCat = lib.SOURCE_CATEGORY.MAIL
        end
    end

    local resolvedName
    if mailCount == 1 and uniqueSender and uniqueSender ~= "" then
        resolvedName = uniqueSender
    elseif sameSender and uniqueSender and uniqueSender ~= "" then
        resolvedName = string.format("%s (%d Mails)", uniqueSender, mailCount)
    elseif uniqueCat ~= "MIXED" then
        resolvedName = string.format("Take All (%d Mails)", mailCount)
    else
        local parts = {}
        for k, v in pairs(catCounts) do
            table.insert(parts, string.format("%d %s", v, k))
        end
        table.sort(parts)
        resolvedName = string.format("Take All (%s)", table.concat(parts, ", "))
    end

    state.pendingBulkMailTake = {
        category = category,
        sourceCat = resolvedCat,
        sourceName = resolvedName,
        mailCount = mailCount,
        loggedCount = 0,
        active = true,
        time = GetGameTimeMilliseconds(),
    }
    EmitDebug(string.format("PrepareBulkMailTake(cat=%s): active -> [%s] %s (mails=%d)",
        tostring(category), tostring(resolvedCat), tostring(resolvedName), mailCount))
end

local function OnInventoryUpdate(eventCode, bagId, slotIndex, isNewItem, itemSoundCategory, inventoryUpdateReason,
                                 stackCountChange)
    if not state.pendingBulkMailTake and #state.pendingMailStrictMatches == 0 and not state.pendingFishUse then
        return
    end

    local now = GetGameTimeMilliseconds()
    local linkStyle = LINK_STYLE_DEFAULT or 0

    for i = #state.pendingMailStrictMatches, 1, -1 do
        local age = now - state.pendingMailStrictMatches[i].time
        if age > 10000 then
            local expired = state.pendingMailStrictMatches[i]
            EmitDebug(string.format("Expired strict mail match (age=%dms): qty=%s icon=%s src=[%s] %s",
                age, tostring(expired.qty), tostring(expired.icon),
                tostring(expired.sourceCat), tostring(expired.sourceName)))
            table.remove(state.pendingMailStrictMatches, i)
        end
    end

    if state.pendingBulkMailTake and state.pendingBulkMailTake.active and (now - state.pendingBulkMailTake.time > 10000) then
        EmitDebug(string.format("Expired bulk mail take (logged=%d items)", state.pendingBulkMailTake.loggedCount))
        state.pendingBulkMailTake = nil
    end

    if state.pendingFishUse and (now - state.pendingFishUse.time > 3000) then
        state.pendingFishUse = nil
    end

    -- 1. Bulk Take All (TakeAllMailAttachmentsInCategory) handling
    if state.pendingBulkMailTake and state.pendingBulkMailTake.active then
        if bagId == BAG_BACKPACK or bagId == BAG_VIRTUAL then
            local qty = (type(stackCountChange) == "number" and stackCountChange > 0) and stackCountChange or nil
            if not qty and bagId == BAG_BACKPACK and isNewItem and IsCallable(GetSlotStackSize) then
                local slotStack = GetSlotStackSize(bagId, slotIndex)
                qty = (type(slotStack) == "number" and slotStack > 0) and slotStack or 1
            end

            if qty then
                local link = GetItemLink(bagId, slotIndex, linkStyle)
                if link and link ~= "" then
                    state.pendingBulkMailTake.time = now
                    state.pendingBulkMailTake.loggedCount = state.pendingBulkMailTake.loggedCount + 1
                    EmitResolvedItemLoot(state.pendingBulkMailTake.sourceCat, state.pendingBulkMailTake.sourceName,
                        link, qty, false, bagId, slotIndex)
                    return
                else
                    EmitDebug(string.format("BulkMail InvUpdate empty link: bag=%s slot=%s qty=%s",
                        tostring(bagId), tostring(slotIndex), tostring(qty)))
                end
            elseif (stackCountChange and stackCountChange ~= 0) or isNewItem then
                EmitDebug(string.format("BulkMail InvUpdate ignored: bag=%s slot=%s isNew=%s delta=%s reason=%s",
                    tostring(bagId), tostring(slotIndex), tostring(isNewItem),
                    tostring(stackCountChange), tostring(inventoryUpdateReason)))
            end
        end
        return
    end

    -- 2. Single-Mail Strict Match fallback & 3. Single Fish Fillet (Use action in inventory)
    local isValidBag = (bagId == BAG_BACKPACK or bagId == BAG_VIRTUAL)
    if #state.pendingMailStrictMatches == 0 then
        local defaultReason = INVENTORY_UPDATE_REASON_DEFAULT or 0
        if state.pendingFishUse and not state.pendingFilletCraft and isValidBag
            and type(stackCountChange) == "number" and stackCountChange > 0
            and (inventoryUpdateReason == nil or inventoryUpdateReason == defaultReason)
        then
            local link = GetItemLink(bagId, slotIndex, linkStyle)
            if link and link ~= "" then
                local cleanName = EmitResolvedItemLoot(lib.SOURCE_CATEGORY.FISHING, "Fillet (Inventory)",
                    link, stackCountChange, false, bagId, slotIndex)
                EmitDebug(string.format("FilletUse: %dx %s -> [%s] Fillet (Inventory)",
                    stackCountChange, tostring(cleanName), tostring(lib.SOURCE_CATEGORY.FISHING)))
            end
        end
        return
    end

    if stackCountChange and stackCountChange > 0 and isValidBag then
        local link = GetItemLink(bagId, slotIndex, linkStyle)
        if not link or link == "" then
            EmitDebug(string.format("InvUpdate w/ %d pending: empty link (bag=%s slot=%s delta=%s)",
                #state.pendingMailStrictMatches, tostring(bagId), tostring(slotIndex), tostring(stackCountChange)))
            return
        end

        local icon = GetItemLinkIcon(link)
        local qty = stackCountChange

        for i, pending in ipairs(state.pendingMailStrictMatches) do
            if pending.icon == icon and pending.qty == qty then
                EmitDebug(string.format("Strict mail match HIT [#%d]: qty=%s icon=%s link=%s (remaining=%d)",
                    i, tostring(qty), tostring(icon), link, #state.pendingMailStrictMatches - 1))
                EmitResolvedItemLoot(pending.sourceCat, pending.sourceName, link, qty, false, bagId, slotIndex)
                table.remove(state.pendingMailStrictMatches, i)
                return
            end
        end

        EmitDebug(string.format("Strict mail match MISS: inv(bag=%s slot=%s qty=%s icon=%s link=%s) vs %d pending:",
            tostring(bagId), tostring(slotIndex), tostring(qty), tostring(icon), link, #state.pendingMailStrictMatches))
        for i, pending in ipairs(state.pendingMailStrictMatches) do
            EmitDebug(string.format("  pending[%d]: qty=%s icon=%s src=[%s] %s",
                i, tostring(pending.qty), tostring(pending.icon), tostring(pending.sourceCat), tostring(pending.sourceName)))
        end
    elseif (stackCountChange and stackCountChange ~= 0) or isNewItem then
        EmitDebug(string.format("InvUpdate ignored w/ %d pending: bag=%s slot=%s isNew=%s delta=%s reason=%s",
            #state.pendingMailStrictMatches, tostring(bagId), tostring(slotIndex), tostring(isNewItem),
            tostring(stackCountChange), tostring(inventoryUpdateReason)))
    end
end

local function ClassifyInventoryContainer(name)
    local lowerName = string.lower(name or "")
    local L = lib.L or {}
    if MatchesAnyPattern(lowerName, L.INVENTORY_CONTAINER_TREASURE_KEYWORDS) then
        return lib.SOURCE_CATEGORY.TREASURE
    end
    if MatchesAnyPattern(lowerName, L.INVENTORY_CONTAINER_WRIT_KEYWORDS) then
        return lib.SOURCE_CATEGORY.DAILY_WRIT_REWARD
    end
    return lib.SOURCE_CATEGORY.INVENTORY_COFFER
end

local function UpdateLastLootTarget()
    local targetName, targetType, actionName, isOwned = GetLootTargetInfo()
    if targetName and targetName ~= "" then
        local noneInteraction = INTERACTION_NONE or 0
        local isDeadUnit = (targetType == INTERACT_TARGET_TYPE_AOE_LOOT)
            or (state.lockedInteractTarget and state.lockedInteractTarget.isDeadUnit == true)
            or false
        state.lastLootTarget = {
            name = zo_strformat("<<t:1>>", targetName),
            type = targetType,
            action = actionName,
            isOwned = (isOwned == true),
            interactType = IsCallable(GetInteractionType) and GetInteractionType() or noneInteraction,
            isDeadUnit = isDeadUnit,
            time = GetGameTimeMilliseconds(),
        }
        if targetType == INTERACT_TARGET_TYPE_ITEM then
            state.lockedInteractTarget = nil
        end
    end
end

local function SnapshotCurrentLootWindow(caller)
    UpdateLastLootTarget()
    local numItems = IsCallable(GetNumLootItems) and GetNumLootItems() or 0
    if numItems <= 0 then return end

    local targetName, targetType, actionName, isOwned = GetLootTargetInfo()
    local cleanTarget = (targetName and targetName ~= "") and zo_strformat("<<t:1>>", targetName) or ""
    local noneInteraction = INTERACTION_NONE or 0
    local interactType = IsCallable(GetInteractionType) and GetInteractionType() or noneInteraction
    local additionalInteractInfo = 0
    local ownedFlag = (isOwned == true)
    local isDeadUnit = (targetType == INTERACT_TARGET_TYPE_AOE_LOOT)
        or (state.lockedInteractTarget and (GetGameTimeMilliseconds() - state.lockedInteractTarget.time < 6000) and state.lockedInteractTarget.isDeadUnit == true)
        or false
    local isLockpick = (state.lockedInteractTarget and (GetGameTimeMilliseconds() - state.lockedInteractTarget.time < 6000) and state.lockedInteractTarget.isLockpick == true) or false
    local sourceCat = lib.SOURCE_CATEGORY.UNKNOWN
    local sourceName = cleanTarget
    local now = GetGameTimeMilliseconds()

    if cleanTarget == "" and state.lockedInteractTarget and (now - state.lockedInteractTarget.time < 6000) then
        cleanTarget = state.lockedInteractTarget.name
        actionName = actionName or state.lockedInteractTarget.action
        interactType = (interactType and interactType ~= noneInteraction) and interactType or state.lockedInteractTarget.interactType
        ownedFlag = ownedFlag or (state.lockedInteractTarget.isOwned == true)
        additionalInteractInfo = state.lockedInteractTarget.additionalInteractInfo or 0
        isDeadUnit = isDeadUnit or (state.lockedInteractTarget.isDeadUnit == true)
        sourceName = cleanTarget
    elseif cleanTarget == "" and state.lastReticleTarget and (now - state.lastReticleTarget.time < 2500) then
        cleanTarget = state.lastReticleTarget.name
        actionName = actionName or state.lastReticleTarget.action
        interactType = (interactType and interactType ~= noneInteraction) and interactType or state.lastReticleTarget.interactType
        ownedFlag = ownedFlag or (state.lastReticleTarget.isOwned == true)
        additionalInteractInfo = state.lastReticleTarget.additionalInteractInfo or 0
        isDeadUnit = isDeadUnit or (state.lastReticleTarget.isDeadUnit == true)
        sourceName = cleanTarget
    end

    if targetType == INTERACT_TARGET_TYPE_ITEM then
        sourceCat = ClassifyInventoryContainer(cleanTarget)
    elseif targetType == INTERACT_TARGET_TYPE_OBJECT or targetType == INTERACT_TARGET_TYPE_FIXTURE or targetType == INTERACT_TARGET_TYPE_AOE_LOOT or cleanTarget ~= "" then
        sourceCat, sourceName = ClassifyWorldSource(cleanTarget, interactType, actionName, ownedFlag, additionalInteractInfo, isDeadUnit, isLockpick)
    end

    EmitDebug(string.format("%s: target=%s type=%s action=%s owned=%s interact=%s items=%d -> [%s] %s",
        tostring(caller or "LootSnapshot"), tostring(cleanTarget), tostring(targetType), tostring(actionName),
        tostring(ownedFlag), tostring(interactType), numItems, tostring(sourceCat), tostring(sourceName)))

    local linkStyle = LINK_STYLE_DEFAULT or 0
    for i = 1, numItems do
        local lootId, itemName = GetLootItemInfo(i)
        local itemLink = GetLootItemLink(lootId, linkStyle)
        local keySource = (itemLink and itemLink ~= "") and itemLink or itemName
        local cleanName = GetCleanName(keySource)
        local category, itemType, specType = ClassifyItem(itemLink)
        if not state.expectedLoot[cleanName] then state.expectedLoot[cleanName] = {} end
        local alreadyQueued = false
        for _, entry in ipairs(state.expectedLoot[cleanName]) do
            if entry.lootId == lootId and (now - entry.time < 5000) then
                alreadyQueued = true
                break
            end
        end
        if not alreadyQueued then
            table.insert(state.expectedLoot[cleanName], {
                lootId = lootId,
                sourceCat = sourceCat,
                sourceName = sourceName,
                category = category,
                itemType = itemType,
                specializedItemType = specType,
                rawLink = itemLink,
                time = now,
            })
        end
    end
end

local function PreHookGlobal(fnName, handler)
    if type(_G[fnName]) == "function" then
        ZO_PreHook(fnName, handler)
    end
end

local function SetupAutoLootHooks()
    PreHookGlobal("LootAll", function()
        SnapshotCurrentLootWindow("LootAll")
        return false
    end)
    PreHookGlobal("LootItem", function()
        SnapshotCurrentLootWindow("LootItem")
        return false
    end)
    PreHookGlobal("TakeMailAttachedItems", function(mailId)
        UpdateMailCache(mailId)
        return false
    end)
    PreHookGlobal("TakeMailAttachments", function(mailId)
        UpdateMailCache(mailId)
        return false
    end)
    PreHookGlobal("ZO_MailInboxShared_TakeAll", function(mailId)
        UpdateMailCache(mailId)
        return false
    end)
    PreHookGlobal("TakeAllMailAttachmentsInCategory", function(category)
        PrepareBulkMailTake(category)
        return false
    end)
    PreHookGlobal("CompleteQuest", function()
        local now = GetGameTimeMilliseconds()
        local dialog = state.pendingQuestDialog
        local npcName = (state.lockedInteractTarget and (now - state.lockedInteractTarget.time < 60000) and state.lockedInteractTarget.name)
            or (state.lastReticleTarget and state.lastReticleTarget.name)
            or nil
        local sourceName = (dialog and dialog.questName and dialog.questName ~= "" and dialog.questName)
            or (dialog and dialog.npcName and dialog.npcName ~= "" and dialog.npcName)
            or npcName
            or "Quest"
        state.pendingQuestReward = {
            sourceName = sourceName,
            time = now,
        }
        EmitDebug("CompleteQuest hook: armed QuestReward -> " .. tostring(sourceName))
        return false
    end)
end

local function SetupFilletHooks()
    PreHookGlobal("PrepareDeconstructMessage", function()
        state.pendingDeconstruct = { hasFish = false, fishCount = 0 }
        return false
    end)
    PreHookGlobal("AddItemToDeconstructMessage", function(bagId, slotIndex, quantity)
        local fishType = ITEMTYPE_FISH or 54
        if IsCallable(GetItemType) and GetItemType(bagId, slotIndex) == fishType then
            if not state.pendingDeconstruct then
                state.pendingDeconstruct = { hasFish = false, fishCount = 0 }
            end
            state.pendingDeconstruct.hasFish = true
            state.pendingDeconstruct.fishCount = state.pendingDeconstruct.fishCount + (tonumber(quantity) or 1)
        end
        return false
    end)
    PreHookGlobal("SendDeconstructMessage", function()
        if state.pendingDeconstruct and state.pendingDeconstruct.hasFish then
            state.pendingFilletCraft = {
                fishCount = state.pendingDeconstruct.fishCount,
                time = GetGameTimeMilliseconds(),
            }
            EmitDebug(string.format("SendDeconstructMessage: fish fillet craft queued (fish=%d)",
                state.pendingFilletCraft.fishCount))
        end
        state.pendingDeconstruct = nil
        return false
    end)
end

local function OnInventoryItemUsed(eventCode, itemSoundCategory)
    local fishSound = ITEM_SOUND_CATEGORY_FISH or 43
    if itemSoundCategory == fishSound then
        state.pendingFishUse = { time = GetGameTimeMilliseconds() }
        EmitDebug("InventoryItemUsed: fish fillet pending")
    end
end

local function OnCraftStarted(eventCode, craftSkill)
    state.pendingFishUse = nil
    if state.pendingFilletCraft then
        state.pendingFilletCraft.time = GetGameTimeMilliseconds()
    end
end

local function OnCraftCompleted(eventCode, craftSkill)
    if not state.pendingFilletCraft then return end
    local pending = state.pendingFilletCraft
    state.pendingFilletCraft = nil

    if GetGameTimeMilliseconds() - pending.time > 10000 then
        return
    end
    local provType = CRAFTING_TYPE_PROVISIONING or 5
    if craftSkill and craftSkill ~= provType then
        return
    end

    local numItemsGained = IsCallable(GetNumLastCraftingResultItemsAndPenalty) and GetNumLastCraftingResultItemsAndPenalty() or 0
    if numItemsGained <= 0 then
        return
    end

    local sourceName = string.format("Fillet (%d Fish)", pending.fishCount or 1)
    local linkStyle = LINK_STYLE_DEFAULT or 0

    for i = 1, numItemsGained do
        local name, _, stack = GetLastCraftingResultItemInfo(i)
        local itemLink = IsCallable(GetLastCraftingResultItemLink) and GetLastCraftingResultItemLink(i, linkStyle) or ""
        local keySource = (itemLink and itemLink ~= "") and itemLink or name
        local qty = (type(stack) == "number" and stack > 0) and stack or 1
        local cleanName = EmitResolvedItemLoot(lib.SOURCE_CATEGORY.FISHING, sourceName, keySource, qty, false)
        EmitDebug(string.format("FilletCraft: %dx %s -> [%s] %s",
            qty, tostring(cleanName), tostring(lib.SOURCE_CATEGORY.FISHING), sourceName))
    end
end

local function OnQuestCompleteDialog(eventCode, journalIndex)
    local now = GetGameTimeMilliseconds()
    local questName = (journalIndex and IsCallable(GetJournalQuestName)) and GetJournalQuestName(journalIndex) or nil
    local npcName = (state.lockedInteractTarget and state.lockedInteractTarget.name)
        or (state.lastReticleTarget and state.lastReticleTarget.name)
        or nil
    state.pendingQuestDialog = {
        questName = (questName and questName ~= "") and zo_strformat("<<t:1>>", questName) or nil,
        npcName = (npcName and npcName ~= "") and npcName or nil,
        time = now,
    }
    EmitDebug(string.format("QuestCompleteDialog: quest=%s npc=%s",
        tostring(state.pendingQuestDialog.questName), tostring(state.pendingQuestDialog.npcName)))
end

local function OnQuestComplete(eventCode, questName)
    local now = GetGameTimeMilliseconds()
    local dialog = state.pendingQuestDialog
    state.pendingQuestDialog = nil

    local cleanQuest = (questName and questName ~= "") and zo_strformat("<<t:1>>", questName) or nil
    local sourceName = cleanQuest
        or (dialog and dialog.questName)
        or (dialog and dialog.npcName)
        or (state.pendingQuestReward and state.pendingQuestReward.sourceName)
        or "Quest"

    state.pendingQuestReward = {
        sourceName = sourceName,
        time = now,
    }
    EmitDebug("QuestComplete: armed QuestReward -> " .. tostring(sourceName))
end

local function OnLootUpdated()
    SnapshotCurrentLootWindow("LootUpdated")
end

-- =========================================================================
-- MASTER LOOT ROUTER
-- =========================================================================
local lootCurrencyReasons = {}
local function InitLootCurrencyReasons()
    local reasons = {
        CURRENCY_CHANGE_REASON_LOOT or 0,
        CURRENCY_CHANGE_REASON_LOOT_STOLEN or 62,
        CURRENCY_CHANGE_REASON_PICKPOCKET or 59,
        CURRENCY_CHANGE_REASON_LOOT_CURRENCY_CONTAINER or 76,
        CURRENCY_CHANGE_REASON_KILL or 13,
        CURRENCY_CHANGE_REASON_QUESTREWARD or 4,
    }
    for i = 1, #reasons do
        lootCurrencyReasons[reasons[i]] = true
    end
end
InitLootCurrencyReasons()

local function ApplyPickpocketOverride(sourceCat, sourceName, sourceBranch)
    if not sourceName or sourceName == "" then
        sourceName = (state.lastReticleTarget and state.lastReticleTarget.name) or "Unknown"
    end
    return lib.SOURCE_CATEGORY.PICKPOCKET, sourceName, (sourceBranch or "Direct") .. "+Pickpocket"
end

local function ResolveLootSource(isStolen, isPickpocket)
    local now = GetGameTimeMilliseconds()
    local sourceCat = nil
    local sourceName = nil
    local sourceBranch = nil

    local hasFreshLocked = state.lockedInteractTarget and (now - state.lockedInteractTarget.time < 6000)
    if state.lastLootTarget and state.lastLootTarget.type == INTERACT_TARGET_TYPE_ITEM and (now - state.lastLootTarget.time < 3000) and (not hasFreshLocked or state.lastLootTarget.time >= state.lockedInteractTarget.time) then
        sourceName = state.lastLootTarget.name
        sourceCat = ClassifyInventoryContainer(sourceName)
        sourceBranch = "LastLootTarget(Item)"
    end

    if not sourceCat and not isStolen and not isPickpocket and state.pendingQuestReward and (now - state.pendingQuestReward.time < 5000) then
        sourceCat = lib.SOURCE_CATEGORY.QUEST_REWARD
        sourceName = state.pendingQuestReward.sourceName or "Quest"
        sourceBranch = "QuestReward"
    end

    if not sourceCat and hasFreshLocked then
        sourceCat, sourceName = ClassifyWorldSource(state.lockedInteractTarget.name, state.lockedInteractTarget.interactType,
            state.lockedInteractTarget.action, state.lockedInteractTarget.isOwned or isStolen,
            state.lockedInteractTarget.additionalInteractInfo, state.lockedInteractTarget.isDeadUnit,
            state.lockedInteractTarget.isLockpick)
        sourceBranch = "LockedInteract"
    end

    if not sourceCat and state.lastLootTarget and (now - state.lastLootTarget.time < 3000) then
        sourceName = state.lastLootTarget.name
        if state.lastLootTarget.type == INTERACT_TARGET_TYPE_ITEM then
            sourceCat = ClassifyInventoryContainer(sourceName)
        else
            sourceCat, sourceName = ClassifyWorldSource(sourceName, state.lastLootTarget.interactType or (INTERACTION_NONE or 0),
                state.lastLootTarget.action, state.lastLootTarget.isOwned or isStolen, nil, state.lastLootTarget.isDeadUnit)
        end
        sourceBranch = "LastLootTarget"
    end

    if not sourceCat and state.lastReticleTarget and (now - state.lastReticleTarget.time < 3000) then
        sourceCat, sourceName = ClassifyWorldSource(state.lastReticleTarget.name, state.lastReticleTarget.interactType,
            state.lastReticleTarget.action, state.lastReticleTarget.isOwned or isStolen,
            state.lastReticleTarget.additionalInteractInfo, state.lastReticleTarget.isDeadUnit)
        sourceBranch = "LastReticle"
    end

    if isPickpocket then
        sourceCat, sourceName, sourceBranch = ApplyPickpocketOverride(sourceCat, sourceName, sourceBranch)
    end

    if not sourceCat then
        sourceCat = isStolen and lib.SOURCE_CATEGORY.OWNED_CONTAINER or lib.SOURCE_CATEGORY.UNKNOWN
        sourceName = "Unknown"
        sourceBranch = "Fallback"
    end

    return sourceCat, sourceName, sourceBranch
end

local function OnCurrencyUpdate(eventCode, currencyType, currencyLocation, newAmount, oldAmount, reason,
                                reasonSupplementaryInfo)
    local charLoc = CURRENCY_LOCATION_CHARACTER or 0
    local acctLoc = CURRENCY_LOCATION_ACCOUNT or 3
    if currencyLocation ~= charLoc and currencyLocation ~= acctLoc then
        return
    end
    if type(newAmount) ~= "number" or type(oldAmount) ~= "number" or newAmount <= oldAmount then
        return
    end
    if not lootCurrencyReasons[reason] then
        return
    end

    local delta = newAmount - oldAmount
    local stolenReason = CURRENCY_CHANGE_REASON_LOOT_STOLEN or 62
    local pickpocketReason = CURRENCY_CHANGE_REASON_PICKPOCKET or 59
    local questReason = CURRENCY_CHANGE_REASON_QUESTREWARD or 4
    local isStolen = (reason == stolenReason) or (reason == pickpocketReason)
    local isPickpocket = (reason == pickpocketReason)
    local currencyName = IsCallable(GetCurrencyName) and GetCurrencyName(currencyType, delta == 1, false) or nil
    local cleanName = (currencyName and currencyName ~= "") and zo_strformat("<<t:1>>", currencyName) or "Gold"
    local sourceCat, sourceName, sourceBranch
    if reason == questReason then
        sourceCat = lib.SOURCE_CATEGORY.QUEST_REWARD
        sourceName = (state.pendingQuestReward and (GetGameTimeMilliseconds() - state.pendingQuestReward.time < 5000) and state.pendingQuestReward.sourceName)
            or (state.pendingQuestDialog and state.pendingQuestDialog.questName)
            or "Quest"
        sourceBranch = "QuestReward"
    else
        sourceCat, sourceName, sourceBranch = ResolveLootSource(isStolen, isPickpocket)
    end

    EmitDebug(string.format("CurrencyLoot(%s): type=%s reason=%s delta=%d stolen=%s -> [%s] %s",
        tostring(sourceBranch), tostring(currencyType), tostring(reason), delta, tostring(isStolen),
        tostring(sourceCat), tostring(sourceName)))

    EmitLoot(sourceCat, sourceName, cleanName, delta, lib.ITEM_CATEGORY.CURRENCY, isStolen, "", {
        lootType = LOOT_TYPE_CURRENCY or 3,
    })
end

local function OnLootReceived(eventCode, receivedBy, itemName, quantity, itemSound, lootType, lootedBySelf, isPickpocket,
                              questItemIcon, itemId, isStolen)
    if not lootedBySelf then return end

    if #state.pendingMailStrictMatches > 0 then
        EmitDebug(string.format("OnLootReceived w/ %d pending mail matches: item=%s qty=%s itemId=%s lootType=%s",
            #state.pendingMailStrictMatches, tostring(itemName), tostring(quantity), tostring(itemId), tostring(lootType)))
    end

    local cleanItemName = GetCleanName(itemName)
    local rawItemLink = itemName
    local sourceCat = nil
    local sourceName = nil
    local sourceBranch = nil
    local itemCategory = nil
    local itemType = nil
    local specType = nil
    local resolvedId = itemId
    local now = GetGameTimeMilliseconds()

    local expectedQueue = state.expectedLoot[cleanItemName]
    if expectedQueue and #expectedQueue > 0 then
        for i = #expectedQueue, 1, -1 do
            if now - expectedQueue[i].time >= 5000 then
                table.remove(expectedQueue, i)
            end
        end
        if #expectedQueue > 0 then
            local expected = table.remove(expectedQueue, 1)
            sourceCat = expected.sourceCat
            sourceName = expected.sourceName
            itemCategory = expected.category
            itemType = expected.itemType
            specType = expected.specializedItemType
            sourceBranch = "ExpectedLoot"
            if not rawItemLink or rawItemLink == "" then rawItemLink = expected.rawLink end
            if isStolen and sourceCat == lib.SOURCE_CATEGORY.WORLD_CONTAINER then
                sourceCat = lib.SOURCE_CATEGORY.OWNED_CONTAINER
            end
        end
    end

    if not sourceCat then
        sourceCat, sourceName, sourceBranch = ResolveLootSource(isStolen, isPickpocket)
    elseif isPickpocket then
        sourceCat, sourceName, sourceBranch = ApplyPickpocketOverride(sourceCat, sourceName, sourceBranch)
    end

    if not itemCategory then
        itemCategory, itemType, specType, resolvedId = ResolveItemCategory(rawItemLink, itemId, cleanItemName)
    elseif (not resolvedId or resolvedId == 0) and type(rawItemLink) == "string" and rawItemLink ~= "" then
        resolvedId = GetItemLinkItemId(rawItemLink)
    end

    -- Promote overland gathering insects/critters (Torchbug, Butterfly, Fleshfly, etc.) from World Loot to Resource Node.
    if sourceCat == lib.SOURCE_CATEGORY.WORLD_LOOT and sourceName ~= "Unknown" and not isStolen
        and (itemType == ITEMTYPE_REAGENT or itemType == ITEMTYPE_LURE) then
        sourceCat = lib.SOURCE_CATEGORY.RESOURCE_NODE
    end

    EmitDebug(string.format("LootResolved(%s): item=%s stolen=%s -> [%s] %s",
        tostring(sourceBranch), tostring(cleanItemName), tostring(isStolen), tostring(sourceCat), tostring(sourceName)))

    EmitLoot(sourceCat, sourceName, cleanItemName, quantity, itemCategory, isStolen, rawItemLink, {
        itemType = itemType,
        specializedItemType = specType,
        itemId = resolvedId,
        lootType = lootType,
    })
end

local function OnAddOnLoaded(eventCode, addonName)
    if addonName ~= LIB_NAME or state.initialized then return end
    state.initialized = true
    EVENT_MANAGER:UnregisterForEvent(LIB_NAME, EVENT_ADD_ON_LOADED)

    InitItemCategories()
    SetupAutoLootHooks()
    SetupFilletHooks()
    SetupInteractionHook()

    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_Reticle", EVENT_RETICLE_TARGET_CHANGED, OnReticleTargetChanged)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_BeginLockpick", EVENT_BEGIN_LOCKPICK, OnBeginLockpick)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_LockpickSuccess", EVENT_LOCKPICK_SUCCESS, OnLockpickSuccess)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_ClientInteract", EVENT_CLIENT_INTERACT_RESULT, OnClientInteractResult)

    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailOpen", EVENT_MAIL_OPEN_MAILBOX, function()
        state.mailboxOpen = true
    end)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailClose", EVENT_MAIL_CLOSE_MAILBOX, function()
        state.mailboxOpen = false
        state.pendingBulkMailTake = nil
    end)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_InboxUpdate", EVENT_MAIL_INBOX_UPDATE, CacheInboxMails)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailReadable", EVENT_MAIL_READABLE, function(_, mailId)
        UpdateMailCache(mailId)
    end)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_InvUpdate", EVENT_INVENTORY_SINGLE_SLOT_UPDATE, OnInventoryUpdate)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailSuccess", EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS, OnMailTakeSuccess)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailTakeAllResp",
        EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE,
        function(_, result, category, headersRemoved)
            local logged = state.pendingBulkMailTake and state.pendingBulkMailTake.loggedCount or 0
            EmitDebug(string.format("Mail BulkTake Done: result=%s cat=%s removed=%s logged=%d",
                tostring(result), tostring(category), tostring(headersRemoved), logged))
            state.pendingBulkMailTake = nil
        end)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_MailRemoved", EVENT_MAIL_REMOVED, function(_, mailId)
        local mailIdKey = zo_getSafeId64Key(mailId)
        state.mailMetaCache[mailIdKey] = nil
    end)

    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_LootUpdated", EVENT_LOOT_UPDATED, OnLootUpdated)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_LootReceived", EVENT_LOOT_RECEIVED, OnLootReceived)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_CurrencyUpdate", EVENT_CURRENCY_UPDATE, OnCurrencyUpdate)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_ItemUsed", EVENT_INVENTORY_ITEM_USED, OnInventoryItemUsed)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_CraftStarted", EVENT_CRAFT_STARTED, OnCraftStarted)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_CraftCompleted", EVENT_CRAFT_COMPLETED, OnCraftCompleted)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_QuestCompleteDialog", EVENT_QUEST_COMPLETE_DIALOG, OnQuestCompleteDialog)
    EVENT_MANAGER:RegisterForEvent(LIB_NAME .. "_QuestComplete", EVENT_QUEST_COMPLETE, OnQuestComplete)

    zo_callLater(function()
        CacheInboxMails()
        local apiVer = IsCallable(GetAPIVersion) and tostring(GetAPIVersion()) or "unknown"
        EmitDebug(string.format("Startup: %s v%s (AddOnVersion %d, API %s)",
            LIB_NAME, LIB_VERSION, LIB_ADDON_VERSION, apiVer))
    end, 2000)
end

function lib.ResetState()
    InitItemCategories()
    state.expectedLoot = {}
    state.mailMetaCache = {}
    state.pendingMailStrictMatches = {}
    state.pendingBulkMailTake = nil
    state.lockedInteractTarget = nil
    state.lastReticleTarget = nil
    state.lastLootTarget = nil
    state.pendingFishUse = nil
    state.pendingDeconstruct = nil
    state.pendingFilletCraft = nil
    state.pendingQuestDialog = nil
    state.pendingQuestReward = nil
    state.mailboxOpen = false
end

lib.Internal = {
    InitMaterialTypes = InitItemCategories,
    GetCleanName = GetCleanName,
    ClassifyItem = ClassifyItem,
    ResolveItemCategory = ResolveItemCategory,
    ClassifyWorldSource = ClassifyWorldSource,
    ClassifyMail = ClassifyMail,
    CaptureInteractTarget = CaptureInteractTarget,
    OnReticleTargetChanged = OnReticleTargetChanged,
    OnBeginLockpick = OnBeginLockpick,
    OnLockpickSuccess = OnLockpickSuccess,
    OnClientInteractResult = OnClientInteractResult,
    SetupInteractionHook = SetupInteractionHook,
    UpdateMailCache = UpdateMailCache,
    CacheInboxMails = CacheInboxMails,
    OnMailTakeSuccess = OnMailTakeSuccess,
    PrepareBulkMailTake = PrepareBulkMailTake,
    OnInventoryUpdate = OnInventoryUpdate,
    UpdateLastLootTarget = UpdateLastLootTarget,
    SnapshotCurrentLootWindow = SnapshotCurrentLootWindow,
    OnLootUpdated = OnLootUpdated,
    OnCurrencyUpdate = OnCurrencyUpdate,
    OnLootReceived = OnLootReceived,
    SetupFilletHooks = SetupFilletHooks,
    OnInventoryItemUsed = OnInventoryItemUsed,
    OnCraftStarted = OnCraftStarted,
    OnCraftCompleted = OnCraftCompleted,
    OnQuestCompleteDialog = OnQuestCompleteDialog,
    OnQuestComplete = OnQuestComplete,
}

EVENT_MANAGER:RegisterForEvent(LIB_NAME, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
