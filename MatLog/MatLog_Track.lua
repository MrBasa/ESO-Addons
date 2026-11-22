-- MatLog loot consumer (powered by LibLootTracker).
local C = MatLog.C
local S = MatLog._

function MatLog.MapLibLootKind(payload)
    if type(payload) ~= "table" or not LibLootTracker then
        return nil
    end
    local IC = LibLootTracker.ITEM_CATEGORY
    local cat = payload.itemCategory
    if cat == IC.MATERIAL then
        return "material"
    end
    if cat == IC.SURVEY_REPORT then
        return "survey"
    end
    if cat == IC.MASTER_WRIT then
        return "writ"
    end
    -- Unknown Writs and Unknown Surveys are stackable container items in ESO, so
    -- LibLootTracker categorizes them as Container (or Unclassified if itemType is 0).
    if cat == IC.CONTAINER
        or (type(cat) == "string" and IC.UNCLASSIFIED and string.sub(cat, 1, #IC.UNCLASSIFIED) == IC.UNCLASSIFIED)
    then
        local kind = MatLog.ClassifyLink(payload.itemLink, payload.itemName)
        if kind == "survey" or kind == "writ" then
            return kind
        end
    end
    return nil
end

function MatLog.MapLibLootSource(sourceType, subSourceType)
    if not LibLootTracker then
        return nil
    end
    local ST = LibLootTracker.SOURCE_TYPE
    local SST = LibLootTracker.SUB_SOURCE_TYPE
    if subSourceType == SST.HIRELING_MAIL then
        return C.SOURCE_HIRELING
    end
    if subSourceType == SST.DAILY_WRIT_REWARD then
        return C.SOURCE_WRIT
    end
    if sourceType == ST.MAIL then
        return nil
    end
    return C.SOURCE_WORLD
end

function MatLog.OnLibLootReceived(payload)
    if not S.listenersOn or type(payload) ~= "table" then
        return
    end
    local kind = MatLog.MapLibLootKind(payload)
    if not kind then
        return
    end
    local source = MatLog.MapLibLootSource(payload.sourceType, payload.subSourceType)
    if not source then
        return
    end
    if MatLog.AddItem(payload.itemLink, payload.quantity, payload.itemName, source, kind, payload.itemId) then
        MatLog.RefreshIfShown()
    end
end

function MatLog.UnregisterListeners()
    if LibLootTracker and LibLootTracker.UnregisterCallback then
        LibLootTracker:UnregisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, MatLog.OnLibLootReceived)
    end
    EVENT_MANAGER:UnregisterForEvent(C.EVENT_PREFIX .. "Activated", EVENT_PLAYER_ACTIVATED)
    S.listenersOn = false
end

function MatLog.RegisterListeners()
    if S.listenersOn then
        return
    end
    if LibLootTracker and LibLootTracker.RegisterCallback then
        LibLootTracker:RegisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, MatLog.OnLibLootReceived)
    end
    EVENT_MANAGER:RegisterForEvent(C.EVENT_PREFIX .. "Activated", EVENT_PLAYER_ACTIVATED, function()
        MatLog.PruneOldDays()
    end)
    S.listenersOn = true
end

function MatLog.SetEnabled(enabled)
    if enabled then
        MatLog.RegisterListeners()
        MatLog.PruneOldDays()
    else
        MatLog.UnregisterListeners()
    end
end
