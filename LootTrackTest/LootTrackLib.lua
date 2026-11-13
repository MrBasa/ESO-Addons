LTT = LTT or {}
LTT.name = "LootTrackTest"
LTT.version = "1.2.0"
LTT.addOnVersion = 1200
LTT.ExpectedLoot = {}
LTT.MailMetaCache = {}
LTT.PendingMailStrictMatches = {} -- The new high-accuracy correlation queue
LTT.PendingBulkMailTake = nil
LTT.LockedInteractTarget = nil
LTT.LastReticleTarget = nil
LTT.LastLootTarget = nil
LTT.MailboxOpen = false

-- Debug settings
LTT.DebugMode = true
function LTT.Debug(msg)
    if LTT.DebugMode then
        if CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
            CHAT_ROUTER:AddSystemMessage("|cFF00FF[LTT Debug]|r " .. tostring(msg))
        end
        if LTT.AddDebugLog then
            LTT.AddDebugLog(msg)
        end
    end
end

-- =========================================================================
-- CONSTANTS & ENUMS
-- =========================================================================
LTT.Constants = {
    SourceCategory = {
        CORPSE = "Corpse",
        WORLD_CONTAINER = "World Container",
        OWNED_CONTAINER = "Owned Container",
        CHEST = "Chest",
        RESOURCE_NODE = "Resource Node",
        SURVEY_NODE = "Survey Node",
        HEAVY_SACK = "Heavy Sack",
        TREASURE_MAP = "Treasure Map",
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
        WORLD_LOOT = "World Loot"
    },
    ItemCategory = {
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
        UNCLASSIFIED = "Unclassified"
    }
}

LTT.WorldSourceRules = {
    { match = { "heavy sack" },                                                                                                                                    cat = LTT.Constants.SourceCategory.HEAVY_SACK },
    { match = { "thieves trove", "chest", "safebox", "strongbox" },                                                                                                cat = LTT.Constants.SourceCategory.CHEST,           stealCat = LTT.Constants.SourceCategory.OWNED_CONTAINER },
    { match = { "dirt mound", "buried treasure" },                                                                                                                 cat = LTT.Constants.SourceCategory.TREASURE_MAP },
    { match = { "barrel", "crate", "basket", "urn", "cupboard", "backpack", "wardrobe", "desk", "nightstand", "cabinet", "trunk", "keg", "sack", "box", "drawers" }, cat = LTT.Constants.SourceCategory.WORLD_CONTAINER, stealCat = LTT.Constants.SourceCategory.OWNED_CONTAINER },
}

-- =========================================================================
-- CLASSIFICATION ENGINES
-- =========================================================================
local materialTypes = {}
local function AddMaterialTypes(...)
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if t ~= nil then materialTypes[t] = true end
    end
end

local function InitMaterialTypes()
    AddMaterialTypes(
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
end
InitMaterialTypes()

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
    if not itemLink or itemLink == "" then return nil end
    local itemType, specializedItemType = GetItemLinkItemType(itemLink)
    if (not specializedItemType or specializedItemType == 0) and IsCallable(GetItemLinkSpecializedItemType) then
        specializedItemType = GetItemLinkSpecializedItemType(itemLink)
    end
    if not itemType or itemType == 0 then return nil end
    if itemType == ITEMTYPE_MASTER_WRIT then return LTT.Constants.ItemCategory.MASTER_WRIT end
    if itemType == ITEMTYPE_CONTAINER or itemType == ITEMTYPE_CONTAINER_STACKABLE or itemType == ITEMTYPE_CONTAINER_CURRENCY then
        return LTT.Constants.ItemCategory.CONTAINER
    end
    if itemType == ITEMTYPE_TROPHY then
        if specializedItemType == SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT then
            return LTT.Constants.ItemCategory.SURVEY_REPORT
        end
        return LTT.Constants.ItemCategory.TROPHY
    end
    if materialTypes[itemType] then return LTT.Constants.ItemCategory.MATERIAL end
    if itemType == ITEMTYPE_GLYPH_ARMOR or itemType == ITEMTYPE_GLYPH_JEWELRY or itemType == ITEMTYPE_GLYPH_WEAPON then
        return LTT.Constants.ItemCategory.GLYPH
    end
    if itemType == ITEMTYPE_ARMOR or itemType == ITEMTYPE_WEAPON then return LTT.Constants.ItemCategory.GEAR end
    if itemType == ITEMTYPE_POTION or itemType == ITEMTYPE_POISON or itemType == ITEMTYPE_FOOD or itemType == ITEMTYPE_DRINK then
        return LTT.Constants.ItemCategory.CONSUMABLE
    end
    if itemType == ITEMTYPE_RECIPE then return LTT.Constants.ItemCategory.RECIPE end
    if itemType == ITEMTYPE_FURNISHING then return LTT.Constants.ItemCategory.FURNISHING end
    if itemType == ITEMTYPE_TREASURE then return LTT.Constants.ItemCategory.TREASURE end
    if itemType == ITEMTYPE_TRASH then return LTT.Constants.ItemCategory.TRASH end
    if itemType == ITEMTYPE_RACIAL_STYLE_MOTIF then return LTT.Constants.ItemCategory.MOTIF end
    if itemType == ITEMTYPE_LOCKPICK or itemType == ITEMTYPE_TOOL or itemType == ITEMTYPE_SOUL_GEM
        or itemType == ITEMTYPE_LURE or itemType == ITEMTYPE_FISH or itemType == ITEMTYPE_SIEGE
        or itemType == ITEMTYPE_AVA_REPAIR or itemType == ITEMTYPE_GROUP_REPAIR or itemType == ITEMTYPE_CROWN_REPAIR then
        return LTT.Constants.ItemCategory.MISC
    end
    return nil, itemType, specializedItemType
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
        LTT.Debug(string.format("Unclassified item: name=%s id=%s itemType=%s specType=%s link=%s",
            tostring(cleanName), tostring(resolvedId), tostring(itemType), tostring(specType), tostring(itemLink)))
        itemCategory = string.format("%s (ID: %s)", LTT.Constants.ItemCategory.UNCLASSIFIED, tostring(resolvedId))
    end
    return itemCategory
end

local function ClassifyWorldSource(name, interactType, action, isOwnedOrStolen, additionalInteractInfo)
    local lowerName = string.lower(name or "")
    local lowerAction = string.lower(action or "")
    local sourceName = (name and name ~= "") and name or "Unknown"
    local isStealing = (isOwnedOrStolen == true) or (lowerAction == "steal" or lowerAction == "steal from")

    if additionalInteractInfo == ADDITIONAL_INTERACT_INFO_FISHING_NODE or interactType == INTERACTION_FISH or lowerAction == "fish" then
        return LTT.Constants.SourceCategory.FISHING, sourceName
    end

    for _, rule in ipairs(LTT.WorldSourceRules) do
        for _, matchStr in ipairs(rule.match) do
            if string.find(lowerName, matchStr) then
                if isStealing and rule.stealCat then return rule.stealCat, sourceName end
                return rule.cat, sourceName
            end
        end
    end

    if interactType == INTERACTION_HARVEST or lowerAction == "mine" or lowerAction == "collect" or lowerAction == "cut" or lowerAction == "harvest" then
        if string.find(lowerName, "rich ") or string.find(lowerName, "lush ") then
            return LTT.Constants.SourceCategory.SURVEY_NODE, sourceName
        end
        return LTT.Constants.SourceCategory.RESOURCE_NODE, sourceName
    end
    if lowerAction == "loot" then return LTT.Constants.SourceCategory.CORPSE, sourceName end
    if isStealing then return LTT.Constants.SourceCategory.OWNED_CONTAINER, sourceName end
    return LTT.Constants.SourceCategory.WORLD_LOOT, sourceName
end

local function ClassifyMail(mailId)
    local sender, _, subject, _, _, fromSystem, _, returned = GetMailItemInfo(mailId)
    local lowerSub = string.lower(subject or "")
    local lowerSender = string.lower(tostring(sender) or "")
    local sourceName = (subject and subject ~= "") and subject or "No Subject"

    if returned or string.find(lowerSub, "returned") or string.find(lowerSub, "expired") or string.find(lowerSub, "canceled") then
        return LTT.Constants.SourceCategory.RETURNED_MAIL, sourceName
    elseif not fromSystem then
        return LTT.Constants.SourceCategory.PLAYER_MAIL, tostring(sender)
    elseif string.find(lowerSub, "purchased") or string.find(lowerSub, "bought") then
        return LTT.Constants.SourceCategory.GUILD_STORE_PURCHASE, sourceName
    elseif string.find(lowerSub, "raw .*material") or string.find(lowerSub, "hireling") or string.find(lowerSub, "correspondence") or string.find(lowerSender, "pacrooti") or string.find(lowerSender, "gavin") or string.find(lowerSender, "madame firilanya") then
        return LTT.Constants.SourceCategory.HIRELING_MAIL, (sender and sender ~= "" and tostring(sender)) or sourceName
    else
        return LTT.Constants.SourceCategory.SYSTEM_MAIL, sourceName
    end
end

-- =========================================================================
-- EVENT PIPELINE & HOOKS
-- =========================================================================
local function CaptureInteractTarget(fallbackName, isLockpick)
    local actionName, interactableName, _, isOwned, additionalInteractInfo, _, _, isCriminalInteract = GetGameCameraInteractableActionInfo()
    local cleanName = (interactableName and interactableName ~= "") and zo_strformat("<<t:1>>", interactableName) or ""
    local ownedOrCriminal = (isOwned == true) or (isCriminalInteract == true)
    local interactType = IsCallable(GetInteractionType) and GetInteractionType() or 0
    if cleanName == "" and fallbackName and fallbackName ~= "" then
        cleanName = zo_strformat("<<t:1>>", fallbackName)
    end
    if cleanName == "" and LTT.LastReticleTarget then
        cleanName = LTT.LastReticleTarget.name
        actionName = actionName or LTT.LastReticleTarget.action
        ownedOrCriminal = ownedOrCriminal or LTT.LastReticleTarget.isOwned
        additionalInteractInfo = additionalInteractInfo or LTT.LastReticleTarget.additionalInteractInfo
        interactType = (interactType and interactType ~= 0) and interactType or LTT.LastReticleTarget.interactType
    end
    if cleanName ~= "" then
        LTT.LockedInteractTarget = {
            name = cleanName,
            action = actionName or "Loot",
            interactType = interactType or 0,
            isOwned = ownedOrCriminal,
            additionalInteractInfo = additionalInteractInfo or 0,
            isLockpick = isLockpick or false,
            time = GetGameTimeMilliseconds()
        }
        return true
    end
    return false
end

local function OnReticleTargetChanged()
    local actionName, interactableName, _, isOwned, additionalInteractInfo, _, _, isCriminalInteract = GetGameCameraInteractableActionInfo()
    if interactableName and interactableName ~= "" then
        LTT.LastReticleTarget = {
            name = zo_strformat("<<t:1>>", interactableName),
            action = actionName or "Loot",
            interactType = IsCallable(GetInteractionType) and GetInteractionType() or 0,
            isOwned = (isOwned == true) or (isCriminalInteract == true),
            additionalInteractInfo = additionalInteractInfo or 0,
            time = GetGameTimeMilliseconds()
        }
    end
end

local function OnBeginLockpick()
    CaptureInteractTarget(nil, true)
    LTT.Debug(string.format("EVENT_BEGIN_LOCKPICK: locked=%s action=%s",
        LTT.LockedInteractTarget and tostring(LTT.LockedInteractTarget.name) or "<nil>",
        LTT.LockedInteractTarget and tostring(LTT.LockedInteractTarget.action) or "<nil>"))
end

local function OnLockpickSuccess()
    if LTT.LockedInteractTarget then
        LTT.LockedInteractTarget.time = GetGameTimeMilliseconds()
    else
        CaptureInteractTarget(nil, true)
    end
    LTT.Debug(string.format("EVENT_LOCKPICK_SUCCESS: refreshed locked=%s",
        LTT.LockedInteractTarget and tostring(LTT.LockedInteractTarget.name) or "<nil>"))
end

local function OnClientInteractResult(eventCode, result, interactTargetName)
    if interactTargetName and interactTargetName ~= "" then
        local captured = CaptureInteractTarget(interactTargetName, false)
        if captured then
            LTT.Debug(string.format("ClientInteractResult(%s): target=%s locked=%s action=%s",
                tostring(result), tostring(interactTargetName),
                LTT.LockedInteractTarget and tostring(LTT.LockedInteractTarget.name) or "<nil>",
                LTT.LockedInteractTarget and tostring(LTT.LockedInteractTarget.action) or "<nil>"))
        end
    end
end

local function SetupInteractionHook()
    if type(GameCameraInteractStart) == "function" then
        ZO_PreHook("GameCameraInteractStart", function()
            CaptureInteractTarget(nil, false)
            return false
        end)
    end
    if INTERACTIVE_WHEEL_MANAGER and type(INTERACTIVE_WHEEL_MANAGER.StartInteraction) == "function" then
        ZO_PreHook(INTERACTIVE_WHEEL_MANAGER, "StartInteraction", function(_, interactiveWheelType)
            if interactiveWheelType == ZO_INTERACTIVE_WHEEL_TYPE_FISHING then
                CaptureInteractTarget(nil, false)
            end
            return false
        end)
    end
end

-- STRICT CORRELATION MAIL ENGINE
local function UpdateMailCache(mailId, reason)
    local mailIdKey = zo_getSafeId64Key(mailId)
    local sender, _, subject, _, _, fromSystem, _, returned, numAttachments = GetMailItemInfo(mailId)
    local tag = reason or "Unknown"

    if numAttachments and numAttachments > 0 then
        local attachments = {}
        for i = 1, numAttachments do
            local link = GetAttachedItemLink(mailId, i)
            local icon, qty = GetAttachedItemInfo(mailId, i)
            if not qty then qty = 1 end
            table.insert(attachments, { link = link, icon = icon, qty = qty })
        end

        local sourceCat, sourceName = ClassifyMail(mailId)
        LTT.MailMetaCache[mailIdKey] = {
            sourceCat = sourceCat,
            sourceName = sourceName,
            attachments = attachments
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
        if not LTT.MailMetaCache[mailIdKey] then
            if UpdateMailCache(mailId, "InboxScan") then
                cachedNew = cachedNew + 1
            end
        end
        mailId = GetNextMailId(mailId)
    end
    if cachedNew > 0 then
        LTT.Debug(string.format("Mail InboxScan: cached %d new mails with attachments.", cachedNew))
    end
end

local function OnMailTakeSuccess(eventCode, mailId)
    local mailIdKey = zo_getSafeId64Key(mailId)
    local meta = LTT.MailMetaCache[mailIdKey]

    if meta then
        for _, att in ipairs(meta.attachments) do
            if att.link and att.link ~= "" then
                -- Link was loaded! Log directly.
                local cleanName = GetCleanName(att.link)
                local category = ResolveItemCategory(att.link, nil, cleanName)
                if LTT.AddLog then
                    LTT.AddLog(meta.sourceCat, meta.sourceName, cleanName, att.qty, category, false, att.link)
                end
            else
                -- Link missing! Enqueue Strict Handshake Match.
                table.insert(LTT.PendingMailStrictMatches, {
                    icon = att.icon,
                    qty = att.qty,
                    sourceCat = meta.sourceCat,
                    sourceName = meta.sourceName,
                    time = GetGameTimeMilliseconds()
                })
                LTT.Debug(string.format("Mail strict match queued [#%d]: qty=%s icon=%s src=[%s] %s",
                    #LTT.PendingMailStrictMatches, tostring(att.qty), tostring(att.icon),
                    tostring(meta.sourceCat), tostring(meta.sourceName)))
            end
        end
        LTT.MailMetaCache[mailIdKey] = nil
    else
        local sender, _, subject, _, _, _, _, _, numAtt = GetMailItemInfo(mailId)
        LTT.Debug(string.format("Mail CACHE MISS (key=%s): sender=%s subject=%s numAtt=%s",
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
        LTT.PendingBulkMailTake = nil
        LTT.Debug(string.format("PrepareBulkMailTake(cat=%s): 0 attachable mails found", tostring(category)))
        return
    end

    local resolvedCat = uniqueCat
    if resolvedCat == "MIXED" or not resolvedCat then
        if category == MAIL_CATEGORY_PLAYER_MAIL then
            resolvedCat = LTT.Constants.SourceCategory.PLAYER_MAIL
        else
            resolvedCat = LTT.Constants.SourceCategory.MAIL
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

    LTT.PendingBulkMailTake = {
        category = category,
        sourceCat = resolvedCat,
        sourceName = resolvedName,
        mailCount = mailCount,
        loggedCount = 0,
        active = true,
        time = GetGameTimeMilliseconds()
    }
    LTT.Debug(string.format("PrepareBulkMailTake(cat=%s): active -> [%s] %s (mails=%d)",
        tostring(category), tostring(resolvedCat), tostring(resolvedName), mailCount))
end

local function OnInventoryUpdate(eventCode, bagId, slotIndex, isNewItem, itemSoundCategory, inventoryUpdateReason,
                                 stackCountChange)
    local now = GetGameTimeMilliseconds()

    -- Garbage collect stale strict matches (> 10s old)
    for i = #LTT.PendingMailStrictMatches, 1, -1 do
        local age = now - LTT.PendingMailStrictMatches[i].time
        if age > 10000 then
            local expired = LTT.PendingMailStrictMatches[i]
            LTT.Debug(string.format("Expired strict mail match (age=%dms): qty=%s icon=%s src=[%s] %s",
                age, tostring(expired.qty), tostring(expired.icon),
                tostring(expired.sourceCat), tostring(expired.sourceName)))
            table.remove(LTT.PendingMailStrictMatches, i)
        end
    end

    -- Expire stale bulk Take All state (> 10s since last update)
    if LTT.PendingBulkMailTake and LTT.PendingBulkMailTake.active and (now - LTT.PendingBulkMailTake.time > 10000) then
        LTT.Debug(string.format("Expired bulk mail take (logged=%d items)", LTT.PendingBulkMailTake.loggedCount))
        LTT.PendingBulkMailTake = nil
    end

    -- 1. Bulk Take All (TakeAllMailAttachmentsInCategory) handling
    if LTT.PendingBulkMailTake and LTT.PendingBulkMailTake.active then
        if bagId == BAG_BACKPACK or bagId == BAG_VIRTUAL then
            local qty = (type(stackCountChange) == "number" and stackCountChange > 0) and stackCountChange or nil
            if not qty and bagId == BAG_BACKPACK and isNewItem and IsCallable(GetSlotStackSize) then
                local slotStack = GetSlotStackSize(bagId, slotIndex)
                qty = (type(slotStack) == "number" and slotStack > 0) and slotStack or 1
            end

            if qty then
                local link = GetItemLink(bagId, slotIndex)
                if link and link ~= "" then
                    LTT.PendingBulkMailTake.time = now
                    LTT.PendingBulkMailTake.loggedCount = LTT.PendingBulkMailTake.loggedCount + 1
                    local cleanName = GetCleanName(link)
                    local category = ResolveItemCategory(link, nil, cleanName)
                    if LTT.AddLog then
                        LTT.AddLog(LTT.PendingBulkMailTake.sourceCat, LTT.PendingBulkMailTake.sourceName,
                            cleanName, qty, category, false, link)
                    end
                    return
                else
                    LTT.Debug(string.format("BulkMail InvUpdate empty link: bag=%s slot=%s qty=%s",
                        tostring(bagId), tostring(slotIndex), tostring(qty)))
                end
            elseif (stackCountChange and stackCountChange ~= 0) or isNewItem then
                LTT.Debug(string.format("BulkMail InvUpdate ignored: bag=%s slot=%s isNew=%s delta=%s reason=%s",
                    tostring(bagId), tostring(slotIndex), tostring(isNewItem),
                    tostring(stackCountChange), tostring(inventoryUpdateReason)))
            end
        end
        return
    end

    -- 2. Single-Mail Strict Match fallback (for mails whose link wasn't loaded at OnMailTakeSuccess)
    if #LTT.PendingMailStrictMatches == 0 then return end

    if stackCountChange and stackCountChange > 0 and (bagId == BAG_BACKPACK or bagId == BAG_VIRTUAL) then
        local link = GetItemLink(bagId, slotIndex)
        if not link or link == "" then
            LTT.Debug(string.format("InvUpdate w/ %d pending: empty link (bag=%s slot=%s delta=%s)",
                #LTT.PendingMailStrictMatches, tostring(bagId), tostring(slotIndex), tostring(stackCountChange)))
            return
        end

        local icon = GetItemLinkIcon(link)
        local qty = stackCountChange

        -- Check Strict Correlation (Icon & Quantity must match exactly)
        for i, pending in ipairs(LTT.PendingMailStrictMatches) do
            if pending.icon == icon and pending.qty == qty then
                local cleanName = GetCleanName(link)
                local category = ResolveItemCategory(link, nil, cleanName)

                LTT.Debug(string.format("Strict mail match HIT [#%d]: qty=%s icon=%s link=%s (remaining=%d)",
                    i, tostring(qty), tostring(icon), link, #LTT.PendingMailStrictMatches - 1))

                if LTT.AddLog then
                    LTT.AddLog(pending.sourceCat, pending.sourceName, cleanName, qty, category, false, link)
                end

                table.remove(LTT.PendingMailStrictMatches, i)
                return -- Stop processing! This item belongs to the Mail queue.
            end
        end

        LTT.Debug(string.format("Strict mail match MISS: inv(bag=%s slot=%s qty=%s icon=%s link=%s) vs %d pending:",
            tostring(bagId), tostring(slotIndex), tostring(qty), tostring(icon), link, #LTT.PendingMailStrictMatches))
        for i, pending in ipairs(LTT.PendingMailStrictMatches) do
            LTT.Debug(string.format("  pending[%d]: qty=%s icon=%s src=[%s] %s",
                i, tostring(pending.qty), tostring(pending.icon), tostring(pending.sourceCat), tostring(pending.sourceName)))
        end
    elseif (stackCountChange and stackCountChange ~= 0) or isNewItem then
        LTT.Debug(string.format("InvUpdate ignored w/ %d pending: bag=%s slot=%s isNew=%s delta=%s reason=%s",
            #LTT.PendingMailStrictMatches, tostring(bagId), tostring(slotIndex), tostring(isNewItem),
            tostring(stackCountChange), tostring(inventoryUpdateReason)))
    end
end

local function UpdateLastLootTarget()
    local targetName, targetType, actionName, isOwned = GetLootTargetInfo()
    if targetName and targetName ~= "" then
        LTT.LastLootTarget = {
            name = zo_strformat("<<t:1>>", targetName),
            type = targetType,
            action = actionName,
            isOwned = (isOwned == true),
            interactType = IsCallable(GetInteractionType) and GetInteractionType() or 0,
            time = GetGameTimeMilliseconds()
        }
    end
end

local function SetupAutoLootHooks()
    ZO_PreHook("LootAll", function()
        UpdateLastLootTarget(); return false
    end)
    ZO_PreHook("LootItem", function()
        UpdateLastLootTarget(); return false
    end)
    ZO_PreHook("TakeMailAttachedItems", function(mailId)
        UpdateMailCache(mailId, "TakeMailAttachedItems")
        return false
    end)
    ZO_PreHook("TakeMailAttachments", function(mailId, deleteOnClaim)
        UpdateMailCache(mailId, "TakeMailAttachments")
        return false
    end)
    if type(ZO_MailInboxShared_TakeAll) == "function" then
        ZO_PreHook("ZO_MailInboxShared_TakeAll", function(mailId)
            UpdateMailCache(mailId, "SharedTakeAll")
            return false
        end)
    end
    ZO_PreHook("TakeAllMailAttachmentsInCategory", function(category)
        PrepareBulkMailTake(category)
        return false
    end)
end

local function OnLootUpdated()
    UpdateLastLootTarget()
    local targetName, targetType, actionName, isOwned = GetLootTargetInfo()
    local cleanTarget = (targetName and targetName ~= "") and zo_strformat("<<t:1>>", targetName) or ""
    local interactType = IsCallable(GetInteractionType) and GetInteractionType() or 0
    local additionalInteractInfo = 0
    local ownedFlag = (isOwned == true)
    local sourceCat = LTT.Constants.SourceCategory.UNKNOWN
    local sourceName = cleanTarget
    local now = GetGameTimeMilliseconds()

    if cleanTarget == "" and LTT.LockedInteractTarget and (now - LTT.LockedInteractTarget.time < 6000) then
        cleanTarget = LTT.LockedInteractTarget.name
        actionName = actionName or LTT.LockedInteractTarget.action
        interactType = (interactType and interactType ~= 0) and interactType or LTT.LockedInteractTarget.interactType
        ownedFlag = ownedFlag or (LTT.LockedInteractTarget.isOwned == true)
        additionalInteractInfo = LTT.LockedInteractTarget.additionalInteractInfo or 0
        sourceName = cleanTarget
    elseif cleanTarget == "" and LTT.LastReticleTarget and (now - LTT.LastReticleTarget.time < 2500) then
        cleanTarget = LTT.LastReticleTarget.name
        actionName = actionName or LTT.LastReticleTarget.action
        interactType = (interactType and interactType ~= 0) and interactType or LTT.LastReticleTarget.interactType
        ownedFlag = ownedFlag or (LTT.LastReticleTarget.isOwned == true)
        additionalInteractInfo = LTT.LastReticleTarget.additionalInteractInfo or 0
        sourceName = cleanTarget
    end

    if targetType == INTERACT_TARGET_TYPE_ITEM then
        sourceCat = LTT.Constants.SourceCategory.INVENTORY_COFFER
        local lowerTarget = string.lower(cleanTarget)
        if string.find(lowerTarget, "crate") or string.find(lowerTarget, "coffer") or string.find(lowerTarget, "satchel") or string.find(lowerTarget, "case") or string.find(lowerTarget, "vessel") or string.find(lowerTarget, "pack") or string.find(lowerTarget, "shipment") or string.find(lowerTarget, "reward") then
            sourceCat = LTT.Constants.SourceCategory.DAILY_WRIT_REWARD
        end
    elseif targetType == INTERACT_TARGET_TYPE_OBJECT or targetType == INTERACT_TARGET_TYPE_FIXTURE or targetType == INTERACT_TARGET_TYPE_AOE_LOOT or cleanTarget ~= "" then
        sourceCat, sourceName = ClassifyWorldSource(cleanTarget, interactType, actionName, ownedFlag, additionalInteractInfo)
    end

    local numItems = GetNumLootItems()
    if numItems > 0 then
        LTT.Debug(string.format("LootUpdated: target=%s type=%s action=%s owned=%s interact=%s items=%d -> [%s] %s",
            tostring(cleanTarget), tostring(targetType), tostring(actionName), tostring(ownedFlag),
            tostring(interactType), numItems, tostring(sourceCat), tostring(sourceName)))
    end

    for i = 1, numItems do
        local lootId, itemName = GetLootItemInfo(i)
        local itemLink = GetLootItemLink(lootId, 0)
        local keySource = (itemLink and itemLink ~= "") and itemLink or itemName
        local cleanName = GetCleanName(keySource)
        local category = ClassifyItem(itemLink)
        if not LTT.ExpectedLoot[cleanName] then LTT.ExpectedLoot[cleanName] = {} end
        table.insert(LTT.ExpectedLoot[cleanName],
            { sourceCat = sourceCat, sourceName = sourceName, category = category, rawLink = itemLink, time = now })
    end
end

-- =========================================================================
-- MASTER LOOT ROUTER
-- =========================================================================
local function OnLootReceived(eventCode, receivedBy, itemName, quantity, itemSound, lootType, lootedBySelf, isPickpocket,
                              questItemIcon, itemId, isStolen)
    if not lootedBySelf then return end

    if #LTT.PendingMailStrictMatches > 0 then
        LTT.Debug(string.format("OnLootReceived w/ %d pending mail matches: item=%s qty=%s itemId=%s lootType=%s",
            #LTT.PendingMailStrictMatches, tostring(itemName), tostring(quantity), tostring(itemId), tostring(lootType)))
    end

    local cleanItemName = GetCleanName(itemName)
    local rawItemLink = itemName
    local sourceCat = nil
    local sourceName = nil
    local sourceBranch = nil
    local itemCategory = nil
    local now = GetGameTimeMilliseconds()

    local expectedQueue = LTT.ExpectedLoot[cleanItemName]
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
            sourceBranch = "ExpectedLoot"
            if not rawItemLink or rawItemLink == "" then rawItemLink = expected.rawLink end
            if isStolen and (sourceCat == LTT.Constants.SourceCategory.WORLD_CONTAINER or sourceCat == LTT.Constants.SourceCategory.CHEST) then
                sourceCat = LTT.Constants.SourceCategory.OWNED_CONTAINER
            end
        end
    end

    if not sourceCat and LTT.LockedInteractTarget and (now - LTT.LockedInteractTarget.time < 6000) then
        sourceCat, sourceName = ClassifyWorldSource(LTT.LockedInteractTarget.name, LTT.LockedInteractTarget.interactType,
            LTT.LockedInteractTarget.action, LTT.LockedInteractTarget.isOwned or isStolen,
            LTT.LockedInteractTarget.additionalInteractInfo)
        sourceBranch = "LockedInteract"
    end

    if not sourceCat and LTT.LastLootTarget and (now - LTT.LastLootTarget.time < 3000) then
        sourceName = LTT.LastLootTarget.name
        if LTT.LastLootTarget.type == INTERACT_TARGET_TYPE_ITEM then
            sourceCat = LTT.Constants.SourceCategory.INVENTORY_COFFER
            local lowerName = string.lower(sourceName)
            if string.find(lowerName, "crate") or string.find(lowerName, "coffer") or string.find(lowerName, "satchel") or string.find(lowerName, "case") or string.find(lowerName, "vessel") or string.find(lowerName, "pack") or string.find(lowerName, "shipment") or string.find(lowerName, "reward") then
                sourceCat = LTT.Constants.SourceCategory.DAILY_WRIT_REWARD
            end
        else
            sourceCat, sourceName = ClassifyWorldSource(sourceName, LTT.LastLootTarget.interactType or 0,
                LTT.LastLootTarget.action, LTT.LastLootTarget.isOwned or isStolen)
        end
        sourceBranch = "LastLootTarget"
    end

    if not sourceCat and LTT.LastReticleTarget and (now - LTT.LastReticleTarget.time < 3000) then
        sourceCat, sourceName = ClassifyWorldSource(LTT.LastReticleTarget.name, LTT.LastReticleTarget.interactType,
            LTT.LastReticleTarget.action, LTT.LastReticleTarget.isOwned or isStolen,
            LTT.LastReticleTarget.additionalInteractInfo)
        sourceBranch = "LastReticle"
    end

    if isPickpocket then
        sourceCat = LTT.Constants.SourceCategory.PICKPOCKET
        if not sourceName or sourceName == "" then
            sourceName = (LTT.LastReticleTarget and LTT.LastReticleTarget.name) or "Unknown"
        end
        sourceBranch = (sourceBranch or "Direct") .. "+Pickpocket"
    end

    if not itemCategory then
        itemCategory = ResolveItemCategory(rawItemLink, itemId, cleanItemName)
    end

    if not sourceCat then
        sourceCat = isStolen and LTT.Constants.SourceCategory.OWNED_CONTAINER or LTT.Constants.SourceCategory.WORLD_LOOT
        sourceName = "Unknown"
        sourceBranch = "Fallback"
    end

    LTT.Debug(string.format("LootResolved(%s): item=%s stolen=%s -> [%s] %s",
        tostring(sourceBranch), tostring(cleanItemName), tostring(isStolen), tostring(sourceCat), tostring(sourceName)))

    if LTT.AddLog then
        LTT.AddLog(sourceCat, sourceName, cleanItemName, quantity, itemCategory, isStolen, rawItemLink)
    end
end

local function OnAddOnLoaded(eventCode, addonName)
    if addonName ~= LTT.name then return end
    EVENT_MANAGER:UnregisterForEvent(LTT.name, EVENT_ADD_ON_LOADED)

    SetupAutoLootHooks()
    SetupInteractionHook()

    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_Reticle", EVENT_RETICLE_TARGET_CHANGED, OnReticleTargetChanged)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_BeginLockpick", EVENT_BEGIN_LOCKPICK, OnBeginLockpick)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_LockpickSuccess", EVENT_LOCKPICK_SUCCESS, OnLockpickSuccess)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_ClientInteract", EVENT_CLIENT_INTERACT_RESULT, OnClientInteractResult)

    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailOpen", EVENT_MAIL_OPEN_MAILBOX, function()
        LTT.MailboxOpen = true
    end)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailClose", EVENT_MAIL_CLOSE_MAILBOX, function()
        LTT.MailboxOpen = false
        LTT.PendingBulkMailTake = nil
    end)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_InboxUpdate", EVENT_MAIL_INBOX_UPDATE, CacheInboxMails)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailReadable", EVENT_MAIL_READABLE,
        function(_, mailId)
            UpdateMailCache(mailId, "MailReadable")
        end)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_InvUpdate", EVENT_INVENTORY_SINGLE_SLOT_UPDATE, OnInventoryUpdate)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailSuccess", EVENT_MAIL_TAKE_ATTACHED_ITEM_SUCCESS, OnMailTakeSuccess)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailTakeAllResp",
        EVENT_MAIL_TAKE_ALL_ATTACHMENTS_IN_CATEGORY_RESPONSE,
        function(_, result, category, headersRemoved)
            local logged = LTT.PendingBulkMailTake and LTT.PendingBulkMailTake.loggedCount or 0
            LTT.Debug(string.format("Mail BulkTake Done: result=%s cat=%s removed=%s logged=%d",
                tostring(result), tostring(category), tostring(headersRemoved), logged))
            LTT.PendingBulkMailTake = nil
        end)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_MailRemoved", EVENT_MAIL_REMOVED,
        function(_, mailId)
            local mailIdKey = zo_getSafeId64Key(mailId)
            LTT.MailMetaCache[mailIdKey] = nil
        end)

    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_LootUpdated", EVENT_LOOT_UPDATED, OnLootUpdated)
    EVENT_MANAGER:RegisterForEvent(LTT.name .. "_LootReceived", EVENT_LOOT_RECEIVED, OnLootReceived)

    zo_callLater(function()
        CacheInboxMails()
        local apiVer = IsCallable(GetAPIVersion) and tostring(GetAPIVersion()) or "unknown"
        LTT.Debug(string.format("Startup: %s v%s (AddOnVersion %d, API %s)",
            LTT.name, LTT.version, LTT.addOnVersion, apiVer))
        if CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
            CHAT_ROUTER:AddSystemMessage(string.format("|c00FFFF[LTT]|r v%s Addon Loaded & Router Active.", LTT.version))
        end
    end, 2000)
end

function LTT.ResetState()
    LTT.ExpectedLoot = {}
    LTT.MailMetaCache = {}
    LTT.PendingMailStrictMatches = {}
    LTT.PendingBulkMailTake = nil
    LTT.LockedInteractTarget = nil
    LTT.LastReticleTarget = nil
    LTT.LastLootTarget = nil
    LTT.MailboxOpen = false
end

LTT.Internal = {
    InitMaterialTypes = InitMaterialTypes,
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
    UpdateMailCache = UpdateMailCache,
    CacheInboxMails = CacheInboxMails,
    OnMailTakeSuccess = OnMailTakeSuccess,
    PrepareBulkMailTake = PrepareBulkMailTake,
    OnInventoryUpdate = OnInventoryUpdate,
    UpdateLastLootTarget = UpdateLastLootTarget,
    OnLootUpdated = OnLootUpdated,
    OnLootReceived = OnLootReceived,
}

EVENT_MANAGER:RegisterForEvent(LTT.name, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
