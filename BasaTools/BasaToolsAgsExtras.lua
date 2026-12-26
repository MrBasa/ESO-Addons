local FILTER_ID_CHAR_KNOWLEDGE = 196
local ICON_UNKNOWN = "EsoUI/Art/Campaign/overview_indexIcon_bonus_%s.dds"
local ICON_KNOWN = "EsoUI/Art/Journal/journal_tabIcon_loreLibrary_%s.dds"

BasaTools = BasaTools or {}
BasaTools.AgsExtras = BasaTools.AgsExtras or {}

local AgsExtras = BasaTools.AgsExtras

AgsExtras.STATE_UNKNOWN_ANY = 1
AgsExtras.STATE_KNOWN_ALL = 2

local saved = nil
local agsRegistered = false
local autoFetchHooked = false

local function TweaksTable()
    if not saved then
        return nil
    end
    if type(saved.uiTweaks) ~= "table" then
        saved.uiTweaks = {}
    end
    return saved.uiTweaks
end

function AgsExtras.IsKnowledgeFilterEnabled()
    local tweaks = TweaksTable()
    return tweaks and tweaks.agsCharKnowledgeFilter and true or false
end

function AgsExtras.IsAutoFetchEnabled()
    local tweaks = TweaksTable()
    return tweaks and tweaks.agsAutoFetchFiltered and true or false
end

function AgsExtras.IsAgsAvailable()
    local ags = rawget(_G, "AwesomeGuildStore")
    return type(ags) == "table"
        and type(ags.GetAPIVersion) == "function"
        and ags.GetAPIVersion() == 4
end

function AgsExtras.IsLckAvailable()
    local lck = rawget(_G, "LibCharacterKnowledge")
    return type(lck) == "table"
        and type(lck.GetItemCategory) == "function"
        and type(lck.GetItemKnowledgeList) == "function"
end

function AgsExtras.IsKnowledgeFilterAvailable()
    return AgsExtras.IsAgsAvailable() and AgsExtras.IsLckAvailable()
end

--- Classify a learnable item link using LibCharacterKnowledge tracking settings.
--- Returns:
---   STATE_UNKNOWN_ANY (1) if at least one tracked character needs to learn it
---   STATE_KNOWN_ALL   (2) if tracked by at least one character and all know it
---   nil                   if not a learnable item or untracked by all characters
function AgsExtras.ClassifyItemKnowledge(itemLink)
    if type(itemLink) ~= "string" or itemLink == "" then
        return nil
    end
    local lck = rawget(_G, "LibCharacterKnowledge")
    if type(lck) ~= "table"
        or type(lck.GetItemCategory) ~= "function"
        or type(lck.GetItemKnowledgeList) ~= "function"
    then
        return nil
    end
    local noneCategory = lck.ITEM_CATEGORY_NONE or 0
    local category = lck.GetItemCategory(itemLink)
    if not category or category == noneCategory then
        return nil
    end

    local characters = lck.GetItemKnowledgeList(itemLink)
    if type(characters) ~= "table" or #characters == 0 then
        return nil
    end

    local unknownConst = lck.KNOWLEDGE_UNKNOWN
    local knownConst = lck.KNOWLEDGE_KNOWN
    local hasKnown = false
    for i = 1, #characters do
        local entry = characters[i]
        if type(entry) == "table" then
            if entry.knowledge == unknownConst then
                return AgsExtras.STATE_UNKNOWN_ANY
            elseif entry.knowledge == knownConst then
                hasKnown = true
            end
        end
    end

    if hasKnown then
        return AgsExtras.STATE_KNOWN_ALL
    end
    return nil
end

local function ResolveResultItemLink(result)
    if type(result) ~= "table" then
        return nil
    end
    if type(result.itemLink) == "string" and result.itemLink ~= "" then
        return result.itemLink
    end
    local getLink = rawget(_G, "GetTradingHouseSearchResultItemLink")
    if type(getLink) == "function" then
        local index = result.itemUniqueId or result.slotIndex
        if index ~= nil then
            return getLink(index)
        end
    end
    return nil
end

local function CreateCharKnowledgeFilterClass(AGS)
    local FilterBase = AGS.class.FilterBase
    local MultiChoiceFilterBase = AGS.class.MultiChoiceFilterBase
    local CharKnowledgeFilter = MultiChoiceFilterBase:Subclass()

    function CharKnowledgeFilter:New(...)
        return MultiChoiceFilterBase.New(self, ...)
    end

    function CharKnowledgeFilter:Initialize()
        MultiChoiceFilterBase.Initialize(self, FILTER_ID_CHAR_KNOWLEDGE, FilterBase.GROUP_LOCAL, "Character Knowledge", {
            {
                id = AgsExtras.STATE_UNKNOWN_ANY,
                label = "Unknown by Any Tracked Character",
                icon = ICON_UNKNOWN,
            },
            {
                id = AgsExtras.STATE_KNOWN_ALL,
                label = "Known by All Tracked Characters",
                icon = ICON_KNOWN,
            },
        })
    end

    function CharKnowledgeFilter:CanFilter()
        return AgsExtras.IsKnowledgeFilterEnabled()
    end

    function CharKnowledgeFilter:FilterLocalResult(itemData)
        if not AgsExtras.IsKnowledgeFilterEnabled() then
            return true
        end
        local itemLink = ResolveResultItemLink(itemData)
        local state = AgsExtras.ClassifyItemKnowledge(itemLink)
        if not state then
            return false
        end
        local value = self.valueById[state]
        return (value ~= nil and self.localSelection[value]) and true or false
    end

    return CharKnowledgeFilter
end

--- Return true when the active AGS search has at least one non-default filter
--- (any filter beyond Sort Order, or a non-default Category/Subcategory).
function AgsExtras.HasActiveSearchFilters(searchManager, agsOverride)
    if type(searchManager) ~= "table" then
        return false
    end
    local activeSearch = (type(searchManager.GetActiveSearch) == "function" and searchManager:GetActiveSearch())
        or searchManager.activeSearch
    if type(activeSearch) ~= "table" or type(activeSearch.GetFilterState) ~= "function" then
        return false
    end
    local filterState = activeSearch:GetFilterState()
    if type(filterState) ~= "table" then
        return false
    end

    local ags = agsOverride or rawget(_G, "AwesomeGuildStore")
    local filterIds = ags and ags.data and ags.data.FILTER_ID or {}
    local sortId = filterIds.SORT_ORDER or 0
    local categoryId = filterIds.CATEGORY_FILTER or 1
    local defaultCatId = ags and ags.data and ags.data.DEFAULT_CATEGORY_ID
    local defaultSubId = defaultCatId and ags.data.DEFAULT_SUB_CATEGORY_ID and ags.data.DEFAULT_SUB_CATEGORY_ID[defaultCatId]

    local valuesById = filterState.valuesById
    if type(valuesById) == "table" then
        for id in pairs(valuesById) do
            if id ~= sortId and id ~= categoryId then
                return true
            end
        end
    end

    if type(filterState.GetSubcategory) == "function" then
        local sub = filterState:GetSubcategory()
        if type(sub) == "table" and defaultSubId ~= nil and sub.id ~= nil and sub.id ~= defaultSubId then
            return true
        end
    end

    return false
end

local function HookAutoFetch(ags)
    if autoFetchHooked then
        return
    end
    local sm = ags and ags.internal and ags.internal.tradingHouse and ags.internal.tradingHouse.searchManager
    if type(sm) ~= "table" or type(sm.IsResultCountBelowAutoSearchThreshold) ~= "function" then
        return
    end
    autoFetchHooked = true
    local originalFn = sm.IsResultCountBelowAutoSearchThreshold
    sm.IsResultCountBelowAutoSearchThreshold = function(self, resultCount)
        if originalFn(self, resultCount) then
            return true
        end
        if AgsExtras.IsAutoFetchEnabled() and AgsExtras.HasActiveSearchFilters(self, ags) then
            return true
        end
        return false
    end
end

function AgsExtras.RefreshTradingHouse()
    local ags = rawget(_G, "AwesomeGuildStore")
    local sm = ags and ags.internal and ags.internal.tradingHouse and ags.internal.tradingHouse.searchManager
    if sm then
        if type(sm.UpdateAttachedFilters) == "function" then
            pcall(sm.UpdateAttachedFilters, sm)
        end
        if type(sm.RequestFilterUpdate) == "function" then
            pcall(sm.RequestFilterUpdate, sm)
        end
    end
end

function AgsExtras.RegisterWithAGS()
    if agsRegistered or not AgsExtras.IsAgsAvailable() then
        return
    end
    local ags = rawget(_G, "AwesomeGuildStore")
    if type(ags.RegisterCallback) ~= "function" or type(ags.callback) ~= "table" then
        return
    end
    agsRegistered = true

    if ags.callback.AFTER_FILTER_SETUP then
        ags:RegisterCallback(ags.callback.AFTER_FILTER_SETUP, function()
            if AgsExtras.IsLckAvailable()
                and type(ags.RegisterFilter) == "function"
                and type(ags.RegisterFilterFragment) == "function"
                and ags.class
                and ags.class.MultiChoiceFilterBase
                and ags.class.MultiButtonFilterFragment
            then
                local CharKnowledgeFilter = CreateCharKnowledgeFilterClass(ags)
                ags:RegisterFilter(CharKnowledgeFilter:New())
                ags:RegisterFilterFragment(ags.class.MultiButtonFilterFragment:New(FILTER_ID_CHAR_KNOWLEDGE))
            end
        end)
    end

    if ags.callback.AFTER_INITIAL_SETUP then
        ags:RegisterCallback(ags.callback.AFTER_INITIAL_SETUP, function()
            HookAutoFetch(ags)
        end)
    end
end

function AgsExtras.Initialize(savedVars)
    saved = savedVars
    local tweaks = TweaksTable()
    if tweaks then
        if tweaks.agsCharKnowledgeFilter == nil then
            tweaks.agsCharKnowledgeFilter = true
        end
        if tweaks.agsAutoFetchFiltered == nil then
            tweaks.agsAutoFetchFiltered = true
        end
    end
    AgsExtras.RegisterWithAGS()
end

AgsExtras._test = {
    SnapshotState = function()
        return {
            saved = saved,
            agsRegistered = agsRegistered,
            autoFetchHooked = autoFetchHooked,
        }
    end,
    RestoreState = function(snap)
        saved = snap.saved
        agsRegistered = snap.agsRegistered
        autoFetchHooked = snap.autoFetchHooked
    end,
    CreateCharKnowledgeFilterClass = CreateCharKnowledgeFilterClass,
    HookAutoFetch = HookAutoFetch,
}
