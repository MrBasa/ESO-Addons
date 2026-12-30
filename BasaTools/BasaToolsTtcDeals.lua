local ADDON_NAME = "BasaTools"
local ROW_LABEL_CHILD = "BasaToolsTtcDeal"
local FILTER_ID_TTC_DEAL = 195
local SORT_ID_TTC_DEAL = 195
local QUALITY_BUTTON_ICON = "AwesomeGuildStore/images/buttons/qualitybutton_%s.dds"
local BUTTON_SIZE = 36
local BUTTON_OFFSET_X = -5
local BUTTON_OFFSET_Y = 2

BasaTools = BasaTools or {}
BasaTools.TtcDeals = BasaTools.TtcDeals or {}

local TtcDeals = BasaTools.TtcDeals

TtcDeals.TIER_OVERPRICED = 1
TtcDeals.TIER_OK = 2
TtcDeals.TIER_REASONABLE = 3
TtcDeals.TIER_GOOD = 4
TtcDeals.TIER_GREAT = 5
TtcDeals.TIER_BUY_IT_NOW = 6

TtcDeals.TIERS = {
    { id = 1, label = "Overpriced (< -5%)", shortLabel = "Overpriced", r = 0.98, g = 0.25, b = 0.25, hex = "FA4040" },
    { id = 2, label = "OK (-5% to +10%)", shortLabel = "OK", r = 0.92, g = 0.92, b = 0.92, hex = "EBEBEB" },
    { id = 3, label = "Reasonable (+10% to +25%)", shortLabel = "Reasonable", r = 0.18, g = 0.77, b = 0.05, hex = "2DC50E" },
    { id = 4, label = "Good (+25% to +40%)", shortLabel = "Good", r = 0.23, g = 0.57, b = 1.00, hex = "3A92FF" },
    { id = 5, label = "Great (+40% to +60%)", shortLabel = "Great", r = 0.63, g = 0.18, b = 0.97, hex = "A02EF7" },
    { id = 6, label = "Buy It Now (+60%+)", shortLabel = "Buy It Now", r = 0.93, g = 0.78, b = 0.29, hex = "EEC84B" },
}

TtcDeals.SOURCES = {
    { id = "suggested", label = "TTC Suggested (fallback Avg)" },
    { id = "saleAvg", label = "TTC Sale Average" },
    { id = "avg", label = "TTC Listing Average" },
}

local saved = nil
local agsRegistered = false
local rowsHooked = false

local function TweaksTable()
    if not saved then
        return nil
    end
    if type(saved.uiTweaks) ~= "table" then
        saved.uiTweaks = {}
    end
    return saved.uiTweaks
end

function TtcDeals.IsEnabled()
    local tweaks = TweaksTable()
    if not tweaks then
        return false
    end
    return tweaks.ttcDealRating and true or false
end

function TtcDeals.GetPriceSource()
    local tweaks = TweaksTable()
    local src = tweaks and tweaks.ttcDealSource
    if src == "suggested" or src == "saleAvg" or src == "avg" then
        return src
    end
    return "suggested"
end

function TtcDeals.GetSourceLabel(sourceId)
    for i = 1, #TtcDeals.SOURCES do
        if TtcDeals.SOURCES[i].id == sourceId then
            return TtcDeals.SOURCES[i].label
        end
    end
    return TtcDeals.SOURCES[1].label
end

function TtcDeals.IsAvailable()
    local ags = rawget(_G, "AwesomeGuildStore")
    local ttc = rawget(_G, "TamrielTradeCentrePrice")
    return type(ags) == "table"
        and type(ags.GetAPIVersion) == "function"
        and ags.GetAPIVersion() == 4
        and type(ttc) == "table"
        and type(ttc.GetPriceInfo) == "function"
end

function TtcDeals.ResolveBaselinePrice(priceInfo, source)
    if type(priceInfo) ~= "table" then
        return nil
    end
    local function positive(v)
        if type(v) == "number" and v > 0 then
            return v
        end
        return nil
    end
    if source == "saleAvg" then
        return positive(priceInfo.SaleAvg) or positive(priceInfo.SuggestedPrice) or positive(priceInfo.Avg)
    elseif source == "avg" then
        return positive(priceInfo.Avg)
    end
    return positive(priceInfo.SuggestedPrice) or positive(priceInfo.SaleAvg) or positive(priceInfo.Avg)
end

function TtcDeals.ClassifyMargin(margin)
    if type(margin) ~= "number" then
        return nil
    end
    if margin >= 60 then
        return TtcDeals.TIER_BUY_IT_NOW
    elseif margin >= 40 then
        return TtcDeals.TIER_GREAT
    elseif margin >= 25 then
        return TtcDeals.TIER_GOOD
    elseif margin >= 10 then
        return TtcDeals.TIER_REASONABLE
    elseif margin >= -5 then
        return TtcDeals.TIER_OK
    end
    return TtcDeals.TIER_OVERPRICED
end

function TtcDeals.GetTierInfo(tier)
    if type(tier) ~= "number" then
        return nil
    end
    return TtcDeals.TIERS[tier]
end

function TtcDeals.FormatMargin(margin)
    if type(margin) ~= "number" then
        return ""
    end
    local rounded
    if margin >= 0 then
        rounded = math.floor(margin + 0.5)
    else
        rounded = math.ceil(margin - 0.5)
    end
    if rounded == 0 then
        return "0%"
    elseif rounded > 0 then
        return "+" .. tostring(rounded) .. "%"
    end
    return tostring(rounded) .. "%"
end

function TtcDeals.EvaluateListing(itemLink, purchasePrice, stackCount, source)
    if type(itemLink) ~= "string" or itemLink == "" then
        return nil, nil, nil, nil
    end
    if type(purchasePrice) ~= "number" or purchasePrice < 0 then
        return nil, nil, nil, nil
    end
    local count = (type(stackCount) == "number" and stackCount > 0) and stackCount or 1
    local ttc = rawget(_G, "TamrielTradeCentrePrice")
    if type(ttc) ~= "table" or type(ttc.GetPriceInfo) ~= "function" then
        return nil, nil, nil, nil
    end
    local priceInfo = ttc:GetPriceInfo(itemLink)
    local baseline = TtcDeals.ResolveBaselinePrice(priceInfo, source or TtcDeals.GetPriceSource())
    if not baseline then
        return nil, nil, nil, nil
    end
    local unitPrice = purchasePrice / count
    local profit = (baseline - unitPrice) * count
    local margin = ((baseline - unitPrice) / baseline) * 100
    local tier = TtcDeals.ClassifyMargin(margin)
    return tier, margin, profit, baseline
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

local function RestoreTimeRemainingAnchor(rowControl)
    if not rowControl or type(rowControl.GetNamedChild) ~= "function" then
        return
    end
    local timeRemaining = rowControl:GetNamedChild("TimeRemaining")
    local orig = timeRemaining and timeRemaining._basaOrigAnchor
    if timeRemaining and orig and timeRemaining.ClearAnchors and timeRemaining.SetAnchor then
        timeRemaining:ClearAnchors()
        timeRemaining:SetAnchor(orig.point, orig.relTo, orig.relPoint, orig.offsX, orig.offsY)
    end
end

local function ShiftTimeRemainingAnchor(rowControl)
    if not rowControl or type(rowControl.GetNamedChild) ~= "function" then
        return nil
    end
    local timeRemaining = rowControl:GetNamedChild("TimeRemaining")
    if not timeRemaining then
        return nil
    end
    if not timeRemaining._basaOrigAnchor and type(timeRemaining.GetAnchor) == "function" then
        local valid, point, relTo, relPoint, offsX, offsY = timeRemaining:GetAnchor(0)
        if valid and point ~= nil then
            timeRemaining._basaOrigAnchor = {
                point = point,
                relTo = relTo,
                relPoint = relPoint,
                offsX = offsX or 0,
                offsY = offsY or 0,
            }
        end
    end
    local orig = timeRemaining._basaOrigAnchor
    if orig and timeRemaining.ClearAnchors and timeRemaining.SetAnchor then
        timeRemaining:ClearAnchors()
        timeRemaining:SetAnchor(orig.point, orig.relTo, orig.relPoint, orig.offsX, orig.offsY - 9)
    end
    return timeRemaining
end

local function ClearDealLabel(rowControl)
    if not rowControl or type(rowControl.GetNamedChild) ~= "function" then
        return
    end
    local label = rowControl:GetNamedChild(ROW_LABEL_CHILD)
    if label then
        label:SetText("")
        label:SetHidden(true)
    end
    RestoreTimeRemainingAnchor(rowControl)
end

local function EnsureDealLabel(rowControl)
    local label = rowControl:GetNamedChild(ROW_LABEL_CHILD)
    if label then
        return label
    end
    if not rowControl.CreateControl then
        return nil
    end
    local controlName = rowControl:GetName() .. ROW_LABEL_CHILD
    label = rowControl:CreateControl(controlName, CT_LABEL)
    label:SetFont("ZoFontWinT2")
    if label.SetMouseEnabled then
        label:SetMouseEnabled(false)
    end
    label:SetHidden(true)

    local timeRemaining = rowControl:GetNamedChild("TimeRemaining")
    if timeRemaining then
        if timeRemaining.GetHorizontalAlignment and label.SetHorizontalAlignment then
            local align = timeRemaining:GetHorizontalAlignment()
            if align ~= nil then
                label:SetHorizontalAlignment(align)
            end
        end
        label:SetAnchor(TOPLEFT, timeRemaining, BOTTOMLEFT, 0, 0)
        label:SetAnchor(TOPRIGHT, timeRemaining, BOTTOMRIGHT, 0, 0)
    else
        label:SetAnchor(LEFT, rowControl, LEFT, 410, 10)
    end
    return label
end

function TtcDeals.DecorateRow(rowControl, result)
    if not rowControl then
        return
    end
    if not TtcDeals.IsEnabled() or type(result) ~= "table" or result.purchased or result.soldout then
        ClearDealLabel(rowControl)
        return
    end
    local itemLink = ResolveResultItemLink(result)
    local stackCount = result.stackCount
    if (type(stackCount) ~= "number" or stackCount <= 0) and type(result.GetStackCount) == "function" then
        stackCount = result:GetStackCount()
    end
    local tier, margin = TtcDeals.EvaluateListing(itemLink, result.purchasePrice, stackCount)
    if not tier or margin == nil then
        ClearDealLabel(rowControl)
        return
    end
    local label = EnsureDealLabel(rowControl)
    if not label then
        return
    end
    ShiftTimeRemainingAnchor(rowControl)
    local info = TtcDeals.GetTierInfo(tier)
    label:SetText(TtcDeals.FormatMargin(margin))
    if info and label.SetColor then
        label:SetColor(info.r, info.g, info.b, 1)
    end
    label:SetHidden(false)
end

local function HookTradingHouseRows()
    if rowsHooked then
        return
    end
    local th = rawget(_G, "TRADING_HOUSE")
    local list = th and th.searchResultsList
    if not list or type(ZO_ScrollList_GetDataTypeTable) ~= "function" then
        return
    end
    local dataType = ZO_ScrollList_GetDataTypeTable(list, 1)
    if not dataType or not dataType.setupCallback then
        return
    end
    if type(SecurePostHook) == "function" then
        SecurePostHook(dataType, "setupCallback", function(rowControl, result)
            TtcDeals.DecorateRow(rowControl, result)
        end)
        rowsHooked = true
    end
end

local function MakeColorDef(tier)
    local colorDef = rawget(_G, "ZO_ColorDef")
    if type(colorDef) == "table" and type(colorDef.New) == "function" then
        return colorDef:New(tier.r, tier.g, tier.b, 1)
    end
    return {
        UnpackRGBA = function()
            return tier.r, tier.g, tier.b, 1
        end,
        Colorize = function(_, text)
            return "|c" .. tier.hex .. tostring(text) .. "|r"
        end,
    }
end

local function CreateDealFilterClass(AGS)
    local FilterBase = AGS.class.FilterBase
    local ValueRangeFilterBase = AGS.class.ValueRangeFilterBase
    local DealFilter = ValueRangeFilterBase:Subclass()

    function DealFilter:New(...)
        return ValueRangeFilterBase.New(self, ...)
    end

    function DealFilter:Initialize()
        local steps = {}
        local tierById = {}
        for i = 1, #TtcDeals.TIERS do
            local t = TtcDeals.TIERS[i]
            local color = MakeColorDef(t)
            local step = {
                id = t.id,
                label = t.label,
                shortLabel = t.shortLabel,
                color = color,
                colorizedLabel = color.Colorize and color:Colorize(t.shortLabel) or t.shortLabel,
            }
            steps[#steps + 1] = step
            tierById[t.id] = step
        end

        ValueRangeFilterBase.Initialize(self, FILTER_ID_TTC_DEAL, FilterBase.GROUP_SERVER, {
            label = "TTC Deal Range",
            min = TtcDeals.TIER_OVERPRICED,
            max = TtcDeals.TIER_BUY_IT_NOW,
            steps = steps,
            requiresStepConversion = true,
        })
        self.tierById = tierById
    end

    function DealFilter:CanFilter()
        return TtcDeals.IsEnabled()
    end

    function DealFilter:FilterLocalResult(result)
        if not TtcDeals.IsEnabled() then
            return true
        end
        local itemLink = ResolveResultItemLink(result)
        local stackCount = result.stackCount
        if (type(stackCount) ~= "number" or stackCount <= 0) and type(result.GetStackCount) == "function" then
            stackCount = result:GetStackCount()
        end
        local tier = TtcDeals.EvaluateListing(itemLink, result.purchasePrice, stackCount)
        if not tier then
            return false
        end
        return tier >= self.localMin and tier <= self.localMax
    end

    function DealFilter:GetTooltipText(min, max)
        if min ~= self.config.min or max ~= self.config.max then
            local out = {}
            for id = min, max do
                local step = self.tierById[id]
                if step then
                    out[#out + 1] = step.colorizedLabel
                end
            end
            return table.concat(out, ", ")
        end
        return ""
    end

    return DealFilter
end

local function CreateDealFilterFragmentClass(AGS)
    local ValueRangeFilterFragmentBase = AGS.class.ValueRangeFilterFragmentBase
    local SimpleIconButton = AGS.class.SimpleIconButton
    local DealFilterFragment = ValueRangeFilterFragmentBase:Subclass()

    function DealFilterFragment:New(...)
        return ValueRangeFilterFragmentBase.New(self, ...)
    end

    function DealFilterFragment:Initialize(filterId)
        ValueRangeFilterFragmentBase.Initialize(self, filterId)

        local filter = self.filter
        local container = self:GetContainer()
        local config = filter:GetConfig()
        self.steps = config.steps

        local function SetMinDeal(button, _, _, shift)
            local _, max = filter:GetValues()
            if not shift then
                max = button.value
            end
            filter:SetValues(button.value, max)
        end

        local function SetMaxDeal(button, _, _, shift)
            local min = filter:GetValues()
            if not shift then
                min = button.value
            end
            filter:SetValues(min, button.value)
        end

        local buttons = {}
        local width = container:GetWidth() - BUTTON_OFFSET_X * 2
        local valueCount = #config.steps
        local spacing = width / valueCount
        for i = 1, valueCount do
            local button = self:CreateButton(container, i, config.steps[i])
            button:SetAnchor(TOP, self.slider.control, BOTTOM, 0, BUTTON_OFFSET_Y, ANCHOR_CONSTRAINS_Y)
            button:SetAnchor(CENTER, container, LEFT, BUTTON_OFFSET_X + spacing * (i - 0.5), 0, ANCHOR_CONSTRAINS_X)
            button:SetClickHandler(MOUSE_BUTTON_INDEX_LEFT, SetMinDeal)
            button:SetClickHandler(MOUSE_BUTTON_INDEX_RIGHT, SetMaxDeal)
            buttons[#buttons + 1] = button
        end
        self.buttons = buttons
    end

    function DealFilterFragment:OnValueChanged(min, max)
        ValueRangeFilterFragmentBase.OnValueChanged(self, min, max)
        local buttons = self.buttons
        local isDefault = self:IsDefault(min, max)
        for i = 1, #buttons do
            local value = buttons[i].value
            local deselected = isDefault or value < min or value > max
            buttons[i]:SetState(not deselected, false)
        end
    end

    function DealFilterFragment:CreateButton(container, i, data)
        local control = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)Button", container, "AwesomeGuildStoreQualityButtonTemplate", i)
        local button = SimpleIconButton:New(control)
        button:SetSize(BUTTON_SIZE)
        button:SetTooltipText(data.label .. "\n|c9EA4BA(Left-click: select | Shift+Left / Right-click: min / max)|r")
        button:SetTextureTemplate(QUALITY_BUTTON_ICON)
        button.value = data.id
        local colorTex = control:GetNamedChild("Color")
        if colorTex and data.color then
            colorTex:SetColor(data.color:UnpackRGBA())
        end
        return button
    end

    function DealFilterFragment:SetEnabled(enabled)
        ValueRangeFilterFragmentBase.SetEnabled(self, enabled)
        local buttons = self.buttons
        for i = 1, #buttons do
            buttons[i]:SetEnabled(enabled)
        end
    end

    return DealFilterFragment
end

local function CreateDealSortOrderClass(AGS)
    local SortOrderBase = AGS.class.SortOrderBase
    local SortOrderTtcDeal = SortOrderBase:Subclass()

    function SortOrderTtcDeal:New(...)
        return SortOrderBase.New(self, ...)
    end

    function SortOrderTtcDeal:Initialize()
        SortOrderBase.Initialize(self, SORT_ID_TTC_DEAL, "Deal Percent (TTC)", function(a, b)
            local linkA = ResolveResultItemLink(a)
            local linkB = ResolveResultItemLink(b)
            local _, marginA = TtcDeals.EvaluateListing(linkA, a.purchasePrice, a.stackCount)
            local _, marginB = TtcDeals.EvaluateListing(linkB, b.purchasePrice, b.stackCount)

            marginA = marginA or -1e9
            marginB = marginB or -1e9
            if marginA == marginB then
                return 0
            end
            return marginA > marginB and -1 or 1
        end)
        self.useLocalDirection = true
    end

    return SortOrderTtcDeal
end

function TtcDeals.RefreshTradingHouse()
    local th = rawget(_G, "TRADING_HOUSE")
    local list = th and th.searchResultsList
    if list and type(ZO_ScrollList_RefreshVisible) == "function" then
        ZO_ScrollList_RefreshVisible(list)
    end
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

function TtcDeals.RegisterWithAGS()
    if agsRegistered or not TtcDeals.IsAvailable() then
        return
    end
    local ags = rawget(_G, "AwesomeGuildStore")
    if type(ags.RegisterCallback) ~= "function" or type(ags.callback) ~= "table" then
        return
    end
    agsRegistered = true

    if ags.callback.AFTER_FILTER_SETUP then
        ags:RegisterCallback(ags.callback.AFTER_FILTER_SETUP, function()
            local DealFilter = CreateDealFilterClass(ags)
            local DealFilterFragment = CreateDealFilterFragmentClass(ags)
            local DealSortOrder = CreateDealSortOrderClass(ags)
            if type(ags.RegisterSortOrder) == "function" then
                ags:RegisterSortOrder(DealSortOrder:New())
            end
            if type(ags.RegisterFilter) == "function" then
                ags:RegisterFilter(DealFilter:New())
            end
            if type(ags.RegisterFilterFragment) == "function" then
                ags:RegisterFilterFragment(DealFilterFragment:New(FILTER_ID_TTC_DEAL))
            end
        end)
    end

    if ags.callback.AFTER_INITIAL_SETUP then
        ags:RegisterCallback(ags.callback.AFTER_INITIAL_SETUP, function()
            HookTradingHouseRows()
        end)
    end
end

function TtcDeals.Initialize(savedVars)
    saved = savedVars
    local tweaks = TweaksTable()
    if tweaks then
        if tweaks.ttcDealRating == nil then
            tweaks.ttcDealRating = true
        end
        if tweaks.ttcDealSource ~= "suggested" and tweaks.ttcDealSource ~= "saleAvg" and tweaks.ttcDealSource ~= "avg" then
            tweaks.ttcDealSource = "suggested"
        end
    end
    TtcDeals.RegisterWithAGS()
end

TtcDeals._test = {
    SnapshotState = function()
        return {
            saved = saved,
            agsRegistered = agsRegistered,
            rowsHooked = rowsHooked,
        }
    end,
    RestoreState = function(snap)
        saved = snap.saved
        agsRegistered = snap.agsRegistered
        rowsHooked = snap.rowsHooked
    end,
    CreateDealFilterClass = CreateDealFilterClass,
    CreateDealSortOrderClass = CreateDealSortOrderClass,
}
