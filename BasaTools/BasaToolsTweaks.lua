local ADDON_NAME = "BasaTools"
local OVERLAY_CHILD = "BasaToolsGv"
local HUD_TEXTURE = "BasaTools/textures/hud.dds"
local HUD_DEFAULT_X = 80
local HUD_DEFAULT_Y = 180

BasaTools = BasaTools or {}
BasaTools.Tweaks = BasaTools.Tweaks or {}

local Tweaks = BasaTools.Tweaks
local saved = nil
local overlayHooked = {}
local hudFragment = nil
local panelState = nil
local themeListenerBound = false

local INVENTORY_LISTS = {
    "ZO_PlayerInventoryList",
    "ZO_PlayerBankBackpack",
    "ZO_GuildBankBackpack",
    "ZO_HouseBankBackpack",
}

local THEME_SWATCH_SPECS = {
    { key = "surface", label = "Surface" },
    { key = "card", label = "Card" },
    { key = "border", label = "Border" },
    { key = "accent", label = "Accent" },
    { key = "header", label = "Header" },
    { key = "guildTag", label = "Guild" },
}

local function Child(parent, name)
    if BasaTools.Child then
        return BasaTools.Child(parent, name)
    end
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

local function TweaksTable()
    if not saved then
        return nil
    end
    if type(saved.uiTweaks) ~= "table" then
        saved.uiTweaks = {}
    end
    return saved.uiTweaks
end

local function WritWorthyReady()
    local ww = rawget(_G, "WritWorthy")
    return type(ww) == "table" and type(ww.GetMatCost) == "function" and type(ww.ToVoucherCount) == "function"
end

local function FormatGoldPerVoucher(gold)
    if type(gold) ~= "number" then
        return ""
    end
    local n = zo_round(gold)
    if type(ZO_CommaDelimitNumber) == "function" then
        return ZO_CommaDelimitNumber(n) .. " g/v"
    end
    return tostring(n) .. " g/v"
end

local function EnsureGvLabel(row)
    local label = Child(row, OVERLAY_CHILD)
    if label then
        return label
    end
    if not WINDOW_MANAGER or not WINDOW_MANAGER.CreateControl then
        return nil
    end
    label = WINDOW_MANAGER:CreateControl(row:GetName() .. OVERLAY_CHILD, row, CT_LABEL)
    label:SetFont("ZoFontGameSmall")
    label:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
    label:SetVerticalAlignment(TEXT_ALIGN_CENTER)
    label:SetDimensions(96, 18)
    label:SetDrawTier(DT_HIGH)
    label:SetHidden(true)
    local valueControl = Child(row, "SellPriceText") or Child(row, "SellPrice")
    if valueControl then
        label:SetAnchor(RIGHT, valueControl, LEFT, -6, 0)
    else
        label:SetAnchor(RIGHT, row, RIGHT, -80, 0)
    end
    return label
end

local function ClearGvLabel(row)
    local label = Child(row, OVERLAY_CHILD)
    if label then
        label:SetText("")
        label:SetHidden(true)
    end
end

local function OverlayRow(control, data)
    local tweaks = TweaksTable()
    if not tweaks or not tweaks.writVoucherOverlay then
        if control then
            ClearGvLabel(control)
        end
        return
    end
    if not control or type(data) ~= "table" then
        return
    end
    if not WritWorthyReady() then
        ClearGvLabel(control)
        return
    end
    local bagId, slotIndex = data.bagId, data.slotIndex
    if bagId == nil or slotIndex == nil or type(GetItemLink) ~= "function" then
        ClearGvLabel(control)
        return
    end
    local link = GetItemLink(bagId, slotIndex)
    if type(link) ~= "string" or link == "" then
        ClearGvLabel(control)
        return
    end
    if GetItemLinkItemType(link) ~= ITEMTYPE_MASTER_WRIT then
        ClearGvLabel(control)
        return
    end
    local vouchers = WritWorthy.ToVoucherCount(link)
    if type(vouchers) ~= "number" or vouchers <= 0 then
        ClearGvLabel(control)
        return
    end
    local matGold = WritWorthy.GetMatCost(link)
    if type(matGold) ~= "number" then
        ClearGvLabel(control)
        return
    end
    local label = EnsureGvLabel(control)
    if not label then
        return
    end
    label:SetText(FormatGoldPerVoucher(matGold / vouchers))
    label:SetHidden(false)
end

local function TryHookInventoryLists()
    if type(SecurePostHook) ~= "function" or type(ZO_ScrollList_GetDataTypeTable) ~= "function" then
        return
    end
    for i = 1, #INVENTORY_LISTS do
        local name = INVENTORY_LISTS[i]
        if not overlayHooked[name] then
            local list = rawget(_G, name)
            if list then
                local dataType = ZO_ScrollList_GetDataTypeTable(list, 1)
                if dataType and dataType.setupCallback then
                    SecurePostHook(dataType, "setupCallback", OverlayRow)
                    overlayHooked[name] = true
                end
            end
        end
    end
end

local function GetHudIcon()
    return rawget(_G, "BasaToolsHudIcon")
end

local function SaveHudPos()
    local icon = GetHudIcon()
    if not icon or not saved then
        return
    end
    if type(saved.iconPos) ~= "table" then
        saved.iconPos = {}
    end
    saved.iconPos.x = icon:GetLeft()
    saved.iconPos.y = icon:GetTop()
end

local function ClampHudCoords(x, y, icon)
    local root = rawget(_G, "GuiRoot")
    if root and type(root.GetDimensions) == "function" then
        local rootW, rootH = root:GetDimensions()
        if type(rootW) == "number" and rootW > 0 and type(rootH) == "number" and rootH > 0 then
            local iconW, iconH = 48, 48
            if icon and type(icon.GetDimensions) == "function" then
                local w, h = icon:GetDimensions()
                if type(w) == "number" and w > 0 then iconW = w end
                if type(h) == "number" and h > 0 then iconH = h end
            end
            local maxX = math.max(0, rootW - iconW)
            local maxY = math.max(0, rootH - iconH)
            x = math.max(0, math.min(x, maxX))
            y = math.max(0, math.min(y, maxY))
        end
    end
    return x, y
end

local function RestoreHudPos()
    local icon = GetHudIcon()
    if not icon or not saved then
        return
    end
    local pos = saved.iconPos
    local x = HUD_DEFAULT_X
    local y = HUD_DEFAULT_Y
    if type(pos) == "table" then
        if type(pos.x) == "number" then
            x = pos.x
        end
        if type(pos.y) == "number" then
            y = pos.y
        end
    end
    x, y = ClampHudCoords(x, y, icon)
    if type(saved.iconPos) == "table" then
        saved.iconPos.x = x
        saved.iconPos.y = y
    end
    if icon.ClearAnchors then
        icon:ClearAnchors()
    end
    icon:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, x, y)
end

function Tweaks.ResetHudPos()
    if saved then
        saved.iconPos = { x = HUD_DEFAULT_X, y = HUD_DEFAULT_Y }
    end
    Tweaks.ApplyHudIcon()
end

function BasaTools_TweaksResetHudIcon()
    Tweaks.ResetHudPos()
end

local function EnsureHudFragment()
    local icon = GetHudIcon()
    if not icon then
        return nil
    end
    if hudFragment then
        return hudFragment
    end
    if not ZO_SimpleSceneFragment or type(ZO_SimpleSceneFragment.New) ~= "function" then
        return nil
    end
    hudFragment = ZO_SimpleSceneFragment:New(icon)
    return hudFragment
end

local function SetHudFragmentEnabled(enable)
    local fragment = EnsureHudFragment()
    local icon = GetHudIcon()
    if icon then
        icon:SetHidden(not enable)
        local tex = Child(icon, "Icon")
        if tex and tex.SetTexture then
            tex:SetTexture(HUD_TEXTURE)
        end
    end
    if not fragment then
        return
    end
    local scenes = { HUD_SCENE, HUD_UI_SCENE }
    for i = 1, #scenes do
        local scene = scenes[i]
        if scene then
            if enable then
                if scene.AddFragment then
                    scene:AddFragment(fragment)
                end
            elseif scene.RemoveFragment then
                scene:RemoveFragment(fragment)
            end
        end
    end
end

function Tweaks.ApplyHudIcon()
    local tweaks = TweaksTable()
    local enable = tweaks and tweaks.floatingIcon and true or false
    local icon = GetHudIcon()
    if enable then
        RestoreHudPos()
        if icon and icon.SetHandler then
            icon:SetHandler("OnMouseUp", function(_, button, upInside)
                if upInside and button == MOUSE_BUTTON_INDEX_LEFT then
                    BasaTools.Toggle()
                end
            end)
            icon:SetHandler("OnMoveStop", function()
                SaveHudPos()
            end)
            icon:SetHandler("OnMouseEnter", function()
                ZO_Tooltips_ShowTextTooltip(icon, BOTTOM, "BasaTools — click to toggle (/basatools)")
            end)
            icon:SetHandler("OnMouseExit", function()
                ZO_Tooltips_HideTextTooltip()
            end)
        end
    end
    SetHudFragmentEnabled(enable)
end

function Tweaks.ApplyOverlay()
    TryHookInventoryLists()
end

local function AgsCharKnowledgeTooltip()
    local extras = BasaTools.AgsExtras
    if extras and type(extras.IsKnowledgeFilterAvailable) == "function" and extras.IsKnowledgeFilterAvailable() then
        return "Add a Character Knowledge filter to AwesomeGuildStore that respects your LibCharacterKnowledge tracking settings (shows recipes, furnishing plans, motifs, and scribing scripts needed by any eligible character)."
    end
    return "Requires AwesomeGuildStore and LibCharacterKnowledge (bundled with Character Knowledge)."
end

local function AgsAutoFetchTooltip()
    local extras = BasaTools.AgsExtras
    if extras and type(extras.IsAgsAvailable) == "function" and extras.IsAgsAvailable() then
        return "When any AwesomeGuildStore filter or category is active, automatically keep fetching result pages until the end instead of stopping at 20 items with Show More Results."
    end
    return "Requires AwesomeGuildStore."
end

local function TtcDealsTooltip()
    local deals = BasaTools.TtcDeals
    if deals and type(deals.IsAvailable) == "function" and deals.IsAvailable() then
        return "Show color-coded TTC deal % on guild store listings and add the TTC Deal Range filter and Deal Percent (TTC) sort order to AwesomeGuildStore."
    end
    return "Requires AwesomeGuildStore and TamrielTradeCentre. Enable both to show TTC deal ratings and filters in guild stores."
end

local function OverlayTooltip()
    if WritWorthyReady() then
        return "Show crafting-mat gold per writ voucher on sealed master writs in inventory. Does not replace the sell-price column."
    end
    return "Requires WritWorthy. Enable WritWorthy to show mat-cost gold per voucher on sealed master writs."
end

-- ---------------------------------------------------------------------------
-- Sound Tester
-- ---------------------------------------------------------------------------
local soundCategories = nil
local soundCategoryOrder = nil
local selectedSoundCategory = nil
local selectedSoundKey = nil

local function BuildSoundCategories()
    if soundCategories then
        return
    end
    soundCategories = {}
    soundCategoryOrder = {}
    local rawBuckets = {}
    local soundsTbl = rawget(_G, "SOUNDS")
    if type(soundsTbl) == "table" then
        for k, v in pairs(soundsTbl) do
            if type(k) == "string" and type(v) == "string" and v ~= "" then
                local prefix = string.match(k, "^([A-Z0-9]+)_") or "OTHER"
                if not rawBuckets[prefix] then
                    rawBuckets[prefix] = {}
                end
                rawBuckets[prefix][#rawBuckets[prefix] + 1] = k
            end
        end
    end

    local other = rawBuckets["OTHER"] or {}
    local prefixes = {}
    for prefix, list in pairs(rawBuckets) do
        if prefix ~= "OTHER" then
            if #list < 3 then
                for i = 1, #list do
                    other[#other + 1] = list[i]
                end
            else
                table.sort(list)
                soundCategories[prefix] = list
                prefixes[#prefixes + 1] = prefix
            end
        end
    end
    table.sort(prefixes)
    for i = 1, #prefixes do
        soundCategoryOrder[#soundCategoryOrder + 1] = prefixes[i]
    end
    if #other > 0 then
        table.sort(other)
        soundCategories["OTHER"] = other
        soundCategoryOrder[#soundCategoryOrder + 1] = "OTHER"
    end
end

local function PopulateSoundDrop(soundCtrl, catName)
    if not soundCtrl or type(ZO_ComboBox_ObjectFromContainer) ~= "function" then
        return
    end
    local combo = ZO_ComboBox_ObjectFromContainer(soundCtrl)
    if not combo then
        return
    end
    if combo.SetSortsItems then
        combo:SetSortsItems(false)
    end
    combo:ClearItems()
    local list = (soundCategories and soundCategories[catName]) or {}
    selectedSoundKey = list[1]
    for i = 1, #list do
        local key = list[i]
        local entry = combo:CreateItemEntry(key, function()
            selectedSoundKey = key
        end)
        combo:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
    end
    if selectedSoundKey then
        combo:SetSelectedItem(selectedSoundKey)
    end
end

function BasaTools_TweaksPlaySound()
    local soundsTbl = rawget(_G, "SOUNDS")
    if type(soundsTbl) == "table" and selectedSoundKey and soundsTbl[selectedSoundKey] and type(PlaySound) == "function" then
        PlaySound(soundsTbl[selectedSoundKey])
    end
end

-- ---------------------------------------------------------------------------
-- Scrollable Grouped Tweaks Panel Builder
-- ---------------------------------------------------------------------------
local function GetScrollChild(panel)
    if not panel then
        return nil, nil
    end
    local scrollContainer = Child(panel, "Scroll")
    if not scrollContainer then
        return nil, nil
    end
    local scroll = Child(scrollContainer, "Scroll")
    local scrollChild = scroll and Child(scroll, "Child") or Child(scrollContainer, "ScrollChild")
    if not scrollChild and scroll then
        scrollChild = Child(scroll, "ScrollChild")
    end
    return scrollContainer, scrollChild
end

local function BindTip(ctrl, text)
    if not ctrl or not text or not ctrl.SetHandler then
        return
    end
    ctrl:SetHandler("OnMouseEnter", function()
        if type(ZO_Tooltips_ShowTextTooltip) == "function" then
            ZO_Tooltips_ShowTextTooltip(ctrl, TOP, text)
        end
    end)
    ctrl:SetHandler("OnMouseExit", function()
        if type(ZO_Tooltips_HideTextTooltip) == "function" then
            ZO_Tooltips_HideTextTooltip()
        end
    end)
end

local function SetCheckLabelWidth(ctrl, maxW)
    local lbl = ctrl and (ctrl.label or Child(ctrl, "Label"))
    if lbl then
        if lbl.SetWidth then
            lbl:SetWidth(math.max(100, maxW))
        end
        if lbl.SetWrapMode and TEXT_WRAP_MODE_ELLIPSIS then
            lbl:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)
        end
    end
end

local function UpdateTtcBaselineEnabled(tweaks)
    if not panelState then
        return
    end
    local enabled = tweaks and tweaks.ttcDealRating and true or false
    local alpha = enabled and 1 or 0.45
    if panelState.ttcLabel and panelState.ttcLabel.SetAlpha then
        panelState.ttcLabel:SetAlpha(alpha)
    end
    if panelState.ttcDrop and panelState.ttcDrop.SetAlpha then
        panelState.ttcDrop:SetAlpha(alpha)
    end
    if panelState.ttcCombo and panelState.ttcCombo.SetEnabled then
        panelState.ttcCombo:SetEnabled(enabled)
    elseif panelState.ttcDrop and panelState.ttcDrop.SetMouseEnabled then
        panelState.ttcDrop:SetMouseEnabled(enabled)
    end
end

local function RefreshTweaksThemeVisuals()
    if not panelState or not BasaTools.GetTheme then
        return
    end
    local t = BasaTools.GetTheme()
    local hr, hg, hb = BasaTools.HexToRGB(t.header)
    local br, bg, bb = BasaTools.HexToRGB(t.border)

    for i = 1, #panelState.sections do
        local sec = panelState.sections[i]
        if sec.header and sec.header.SetColor then
            sec.header:SetColor(hr, hg, hb, 1)
        end
        if sec.line and sec.line.SetColor then
            sec.line:SetColor(br, bg, bb, 0.70)
        end
        if sec.card and BasaTools.ApplyBackdropStyle then
            BasaTools.ApplyBackdropStyle(sec.card, "card", t)
        end
    end

    if panelState.presetCombo and panelState.presetCombo.SetSelectedItem then
        panelState.presetCombo:SetSelectedItem(t.name)
    end
    for i = 1, #panelState.swatches do
        local sw = panelState.swatches[i]
        local sr, sg, sb = BasaTools.HexToRGB(t[sw.key])
        if sw.fill and sw.fill.SetColor then
            sw.fill:SetColor(sr, sg, sb, 1)
        end
        if sw.border and sw.border.SetColor then
            sw.border:SetColor(br, bg, bb, 0.90)
        end
    end
    if panelState.opacityVal and panelState.opacityVal.SetText then
        panelState.opacityVal:SetText(tostring(t.opacity) .. "%")
    end
    if panelState.opacitySlider and panelState.opacitySlider.SetValue then
        panelState.updatingOpacity = true
        panelState.opacitySlider:SetValue(t.opacity)
        panelState.updatingOpacity = false
    end
end

local function LayoutTweaksPanel()
    if not panelState or not panelState.panel or not panelState.scrollChild then
        return
    end
    local rawW = (panelState.panel.GetWidth and panelState.panel:GetWidth()) or 0
    local rawH = (panelState.panel.GetHeight and panelState.panel:GetHeight()) or 0
    local w = (rawW >= 240) and rawW or 600
    local sbW = rawget(_G, "ZO_SCROLL_BAR_WIDTH") or 16
    local contentW = math.max(240, w - sbW - 10)
    local innerW = math.max(200, contentW - 24)

    panelState.scrollChild:SetWidth(contentW)

    local y = 0
    for i = 1, #panelState.sections do
        local sec = panelState.sections[i]
        if i > 1 then
            y = y + 10
        end
        sec.header:ClearAnchors()
        sec.header:SetAnchor(TOPLEFT, panelState.scrollChild, TOPLEFT, 0, y)
        sec.header:SetHeight(20)
        local titleW = (sec.header.GetTextWidth and sec.header:GetTextWidth()) or 140
        if titleW < 80 then titleW = 140 end
        sec.line:ClearAnchors()
        sec.line:SetAnchor(LEFT, sec.header, LEFT, titleW + 10, 0)
        sec.line:SetAnchor(RIGHT, panelState.scrollChild, TOPRIGHT, 0, y + 10)
        sec.line:SetHeight(1)
        y = y + 24

        sec.card:ClearAnchors()
        sec.card:SetAnchor(TOPLEFT, panelState.scrollChild, TOPLEFT, 0, y)
        sec.card:SetWidth(contentW)
        sec.card:SetHeight(sec.bodyH)
        y = y + sec.bodyH

        if sec.onLayout then
            sec.onLayout(innerW, contentW)
        end
    end

    panelState.scrollChild:SetHeight(math.max(y + 12, rawH > 0 and rawH or 420))
    if type(ZO_Scroll_UpdateScrollBar) == "function" then
        ZO_Scroll_UpdateScrollBar(panelState.scrollContainer)
    end
end

local function BuildTweaksControls(panel)
    local wm = rawget(_G, "WINDOW_MANAGER")
    local scrollContainer, scrollChild = GetScrollChild(panel)
    if not wm or not scrollContainer or not scrollChild then
        return nil
    end

    local prefix = "BasaToolsTweaks_"
    local idx = 0
    local function NextName(suffix)
        idx = idx + 1
        return prefix .. suffix .. "_" .. tostring(idx)
    end

    local st = {
        panel = panel,
        scrollContainer = scrollContainer,
        scrollChild = scrollChild,
        sections = {},
        swatches = {},
        updatingOpacity = false,
    }

    local function AddSection(title, bodyH)
        local header = wm:CreateControl(NextName("SecHdr"), scrollChild, CT_LABEL)
        header:SetFont("ZoFontGameBold")
        header:SetText(title)
        local line = wm:CreateControl(NextName("SecLine"), scrollChild, CT_TEXTURE)
        line:SetHeight(1)
        local card = wm:CreateControl(NextName("SecCard"), scrollChild, CT_BACKDROP)
        if card.SetEdgeSize then card:SetEdgeSize(1) end
        local sec = { header = header, line = line, card = card, bodyH = bodyH }
        st.sections[#st.sections + 1] = sec
        return sec
    end

    local tweaks = TweaksTable()

    -- 1. Window & HUD
    local secHud = AddSection("Window & HUD", 72)
    local checkCursor = wm:CreateControlFromVirtual(NextName("CheckCursor"), secHud.card, "ZO_CheckButton")
    checkCursor:SetAnchor(TOPLEFT, secHud.card, TOPLEFT, 12, 10)
    BasaTools.BindCheck(
        checkCursor,
        "Switch to free cursor when BasaTools opens",
        "Automatically enter free cursor (UI) mode when BasaTools is shown, and return to look mode when closed.",
        function() return tweaks and tweaks.freeCursorOnShow and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.freeCursorOnShow = on end
        end
    )

    local checkIcon = wm:CreateControlFromVirtual(NextName("CheckIcon"), secHud.card, "ZO_CheckButton")
    checkIcon:SetAnchor(TOPLEFT, secHud.card, TOPLEFT, 12, 38)
    BasaTools.BindCheck(
        checkIcon,
        "Show movable floating HUD icon (default 80, 180)",
        "Click the HUD icon to toggle BasaTools (same as /basatools). Drag to reposition.",
        function() return tweaks and tweaks.floatingIcon and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.floatingIcon = on end
            Tweaks.ApplyHudIcon()
        end
    )

    local resetHudBtn = wm:CreateControlFromVirtual(NextName("ResetHudBtn"), secHud.card, "ZO_DefaultButton")
    resetHudBtn:SetDimensions(148, 26)
    resetHudBtn:SetText("Reset HUD Position")
    resetHudBtn:SetAnchor(TOPRIGHT, secHud.card, TOPRIGHT, -12, 35)
    resetHudBtn:SetHandler("OnClicked", function() Tweaks.ResetHudPos() end)
    BindTip(resetHudBtn, "Move the floating HUD icon back to its default on-screen position (80, 180).")

    secHud.onLayout = function(innerW)
        SetCheckLabelWidth(checkCursor, innerW - 28)
        SetCheckLabelWidth(checkIcon, innerW - 190)
    end

    -- 2. Appearance & Theme
    local secTheme = AddSection("Appearance & Theme", 126)
    local presetLbl = wm:CreateControl(NextName("PresetLbl"), secTheme.card, CT_LABEL)
    presetLbl:SetFont("ZoFontGame")
    presetLbl:SetText("Theme Preset")
    presetLbl:SetDimensions(120, 26)
    presetLbl:SetAnchor(TOPLEFT, secTheme.card, TOPLEFT, 12, 12)

    local presetDrop = wm:CreateControlFromVirtual(NextName("PresetDrop"), secTheme.card, "ZO_ComboBox")
    presetDrop:SetDimensions(200, 28)
    presetDrop:SetAnchor(TOPRIGHT, secTheme.card, TOPRIGHT, -104, 10)
    local presetCombo = type(ZO_ComboBox_ObjectFromContainer) == "function"
        and ZO_ComboBox_ObjectFromContainer(presetDrop)
        or nil
    if presetCombo then
        if presetCombo.SetSortsItems then presetCombo:SetSortsItems(false) end
        presetCombo:ClearItems()
        local presets = BasaTools.THEME_PRESETS or {}
        for i = 1, #presets do
            local p = presets[i]
            local entry = presetCombo:CreateItemEntry(p.name, function()
                BasaTools.SetThemePreset(p.id)
            end)
            presetCombo:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
        end
    end
    st.presetCombo = presetCombo

    local resetThemeBtn = wm:CreateControlFromVirtual(NextName("ResetThemeBtn"), secTheme.card, "ZO_DefaultButton")
    resetThemeBtn:SetDimensions(84, 26)
    resetThemeBtn:SetText("Reset")
    resetThemeBtn:SetAnchor(TOPRIGHT, secTheme.card, TOPRIGHT, -12, 11)
    resetThemeBtn:SetHandler("OnClicked", function() BasaTools.ResetTheme() end)
    BindTip(resetThemeBtn, "Clear custom color and opacity tweaks and restore the active preset.")

    local swatchRow = wm:CreateControl(NextName("SwatchRow"), secTheme.card, CT_CONTROL)
    swatchRow:SetHeight(28)
    swatchRow:SetAnchor(TOPLEFT, secTheme.card, TOPLEFT, 12, 48)
    swatchRow:SetAnchor(TOPRIGHT, secTheme.card, TOPRIGHT, -12, 48)

    for i = 1, #THEME_SWATCH_SPECS do
        local spec = THEME_SWATCH_SPECS[i]
        local holder = wm:CreateControl(NextName("Swatch_" .. spec.key), swatchRow, CT_CONTROL)
        holder:SetDimensions(78, 24)
        local btn = wm:CreateControl(NextName("SwatchBtn_" .. spec.key), holder, CT_BUTTON)
        btn:SetDimensions(22, 20)
        btn:SetAnchor(LEFT, holder, LEFT, 0, 0)
        btn:SetMouseEnabled(true)
        local border = wm:CreateControl(NextName("SwatchBrd_" .. spec.key), btn, CT_TEXTURE)
        border:SetAnchorFill()
        local fill = wm:CreateControl(NextName("SwatchFill_" .. spec.key), btn, CT_TEXTURE)
        fill:SetAnchor(TOPLEFT, btn, TOPLEFT, 1, 1)
        fill:SetAnchor(BOTTOMRIGHT, btn, BOTTOMRIGHT, -1, -1)
        local slbl = wm:CreateControl(NextName("SwatchLbl_" .. spec.key), holder, CT_LABEL)
        slbl:SetFont("ZoFontGameSmall")
        slbl:SetText(spec.label)
        slbl:SetAnchor(LEFT, btn, RIGHT, 5, 0)

        BindTip(btn, "Click to pick a custom " .. spec.label .. " color.")
        btn:SetHandler("OnClicked", function()
            local picker = rawget(_G, "COLOR_PICKER")
            local curTheme = BasaTools.GetTheme and BasaTools.GetTheme()
            if picker and type(picker.Show) == "function" and curTheme then
                local cr, cg, cb = BasaTools.HexToRGB(curTheme[spec.key])
                picker:Show(function(r, g, b)
                    BasaTools.SetThemeColor(spec.key, BasaTools.RGBToHex(r, g, b))
                end, cr, cg, cb, 1)
            end
        end)

        st.swatches[#st.swatches + 1] = { key = spec.key, holder = holder, fill = fill, border = border }
    end

    local opLbl = wm:CreateControl(NextName("OpacityLbl"), secTheme.card, CT_LABEL)
    opLbl:SetFont("ZoFontGame")
    opLbl:SetText("Surface Opacity")
    opLbl:SetAnchor(TOPLEFT, secTheme.card, TOPLEFT, 12, 88)

    local opVal = wm:CreateControl(NextName("OpacityVal"), secTheme.card, CT_LABEL)
    opVal:SetFont("ZoFontGame")
    opVal:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
    opVal:SetDimensions(48, 22)
    opVal:SetAnchor(TOPRIGHT, secTheme.card, TOPRIGHT, -12, 88)
    st.opacityVal = opVal

    local opSlider = wm:CreateControlFromVirtual(NextName("OpacitySlider"), secTheme.card, "ZO_Slider")
    opSlider:SetDimensions(180, 16)
    opSlider:SetAnchor(RIGHT, opVal, LEFT, -10, -1)
    if opSlider.SetMinMax then opSlider:SetMinMax(70, 100) end
    if opSlider.SetValueStep then opSlider:SetValueStep(1) end
    if opSlider.SetMouseEnabled then opSlider:SetMouseEnabled(true) end
    opSlider:SetHandler("OnValueChanged", function(_, value)
        if st.updatingOpacity then
            return
        end
        BasaTools.SetThemeOpacity(value)
    end)
    BindTip(opSlider, "Adjust window background opacity (70% - 100%).")
    st.opacitySlider = opSlider

    secTheme.onLayout = function(innerW)
        local count = #st.swatches
        local colW = math.floor(innerW / count)
        for i = 1, count do
            local h = st.swatches[i].holder
            h:ClearAnchors()
            h:SetAnchor(TOPLEFT, swatchRow, TOPLEFT, (i - 1) * colW, 2)
            h:SetWidth(colW)
        end
    end

    -- 3. Inventory & Writs
    local secInv = AddSection("Inventory & Writs", 44)
    local checkOverlay = wm:CreateControlFromVirtual(NextName("CheckOverlay"), secInv.card, "ZO_CheckButton")
    checkOverlay:SetAnchor(TOPLEFT, secInv.card, TOPLEFT, 12, 10)
    BasaTools.BindCheck(
        checkOverlay,
        "Show gold per voucher on sealed master writs in inventory",
        OverlayTooltip(),
        function() return tweaks and tweaks.writVoucherOverlay and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.writVoucherOverlay = on end
            Tweaks.ApplyOverlay()
        end
    )
    local wwStatus = wm:CreateControl(NextName("WwStatus"), secInv.card, CT_LABEL)
    wwStatus:SetFont("ZoFontGameSmall")
    wwStatus:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
    wwStatus:SetAnchor(TOPRIGHT, secInv.card, TOPRIGHT, -12, 13)
    if WritWorthyReady() then
        wwStatus:SetText("WritWorthy OK")
        wwStatus:SetColor(0.32, 0.84, 0.48, 1)
    else
        wwStatus:SetText("WritWorthy missing")
        wwStatus:SetColor(0.56, 0.58, 0.67, 1)
    end
    secInv.onLayout = function(innerW)
        SetCheckLabelWidth(checkOverlay, innerW - 140)
    end

    -- 4. Guild Store (AGS & TTC)
    local secGs = AddSection("Guild Store (AGS & TTC)", 132)
    local checkTtc = wm:CreateControlFromVirtual(NextName("CheckTtcDeals"), secGs.card, "ZO_CheckButton")
    checkTtc:SetAnchor(TOPLEFT, secGs.card, TOPLEFT, 12, 10)
    BasaTools.BindCheck(
        checkTtc,
        "Show TTC deal ratings and filter in AwesomeGuildStore",
        TtcDealsTooltip(),
        function() return tweaks and tweaks.ttcDealRating and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.ttcDealRating = on end
            UpdateTtcBaselineEnabled(tw)
            if BasaTools.TtcDeals and type(BasaTools.TtcDeals.RefreshTradingHouse) == "function" then
                BasaTools.TtcDeals.RefreshTradingHouse()
            end
        end
    )

    local ttcLabel = wm:CreateControl(NextName("TtcDealSourceLabel"), secGs.card, CT_LABEL)
    ttcLabel:SetFont("ZoFontGame")
    ttcLabel:SetText("Deal baseline:")
    ttcLabel:SetVerticalAlignment(TEXT_ALIGN_CENTER)
    ttcLabel:SetDimensions(115, 26)
    ttcLabel:SetAnchor(TOPLEFT, secGs.card, TOPLEFT, 36, 38)
    st.ttcLabel = ttcLabel

    local ttcDrop = wm:CreateControlFromVirtual(NextName("TtcDealSourceDrop"), secGs.card, "ZO_ComboBox")
    ttcDrop:SetDimensions(240, 28)
    ttcDrop:SetAnchor(TOPRIGHT, secGs.card, TOPRIGHT, -12, 37)
    st.ttcDrop = ttcDrop
    local deals = BasaTools.TtcDeals
    local ttcCombo = type(ZO_ComboBox_ObjectFromContainer) == "function"
        and ZO_ComboBox_ObjectFromContainer(ttcDrop)
        or nil
    st.ttcCombo = ttcCombo
    if ttcCombo and deals and type(deals.SOURCES) == "table" then
        if ttcCombo.SetSortsItems then ttcCombo:SetSortsItems(false) end
        ttcCombo:ClearItems()
        for i = 1, #deals.SOURCES do
            local src = deals.SOURCES[i]
            local entry = ttcCombo:CreateItemEntry(src.label, function()
                local tw = TweaksTable()
                if tw then tw.ttcDealSource = src.id end
                if type(deals.RefreshTradingHouse) == "function" then
                    deals.RefreshTradingHouse()
                end
            end)
            ttcCombo:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
        end
        local current = deals.GetPriceSource and deals.GetPriceSource() or "suggested"
        ttcCombo:SetSelectedItem(deals.GetSourceLabel(current))
    end

    local checkLck = wm:CreateControlFromVirtual(NextName("CheckAgsCharKnowledge"), secGs.card, "ZO_CheckButton")
    checkLck:SetAnchor(TOPLEFT, secGs.card, TOPLEFT, 12, 72)
    BasaTools.BindCheck(
        checkLck,
        "Add Character Knowledge filter to AwesomeGuildStore",
        AgsCharKnowledgeTooltip(),
        function() return tweaks and tweaks.agsCharKnowledgeFilter and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.agsCharKnowledgeFilter = on end
            if BasaTools.AgsExtras and type(BasaTools.AgsExtras.RefreshTradingHouse) == "function" then
                BasaTools.AgsExtras.RefreshTradingHouse()
            end
        end
    )

    local checkAuto = wm:CreateControlFromVirtual(NextName("CheckAgsAutoFetch"), secGs.card, "ZO_CheckButton")
    checkAuto:SetAnchor(TOPLEFT, secGs.card, TOPLEFT, 12, 100)
    BasaTools.BindCheck(
        checkAuto,
        "Auto-fetch all pages when an AGS filter is active",
        AgsAutoFetchTooltip(),
        function() return tweaks and tweaks.agsAutoFetchFiltered and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.agsAutoFetchFiltered = on end
        end
    )

    secGs.onLayout = function(innerW)
        SetCheckLabelWidth(checkTtc, innerW - 28)
        SetCheckLabelWidth(checkLck, innerW - 28)
        SetCheckLabelWidth(checkAuto, innerW - 28)
    end

    -- 5. Targeting / Social
    local secTarget = AddSection("Targeting / Social", 72)
    local checkGuild = wm:CreateControlFromVirtual(NextName("CheckGuildTarget"), secTarget.card, "ZO_CheckButton")
    checkGuild:SetAnchor(TOPLEFT, secTarget.card, TOPLEFT, 12, 10)
    BasaTools.BindCheck(
        checkGuild,
        "Show shared guild(s) on target frame for guildmates",
        "Display shared guild name(s) below the target frame when aiming at a player in any of your guilds (even without a tabard). Works with both ESO default and Bandits UI target frames.",
        function() return tweaks and tweaks.guildTargetTag and true or false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.guildTargetTag = on end
            if BasaTools.GuildTarget and type(BasaTools.GuildTarget.UpdateTarget) == "function" then
                BasaTools.GuildTarget.UpdateTarget()
            end
        end
    )

    local checkPill = wm:CreateControlFromVirtual(NextName("CheckGuildPill"), secTarget.card, "ZO_CheckButton")
    checkPill:SetAnchor(TOPLEFT, secTarget.card, TOPLEFT, 36, 38)
    BasaTools.BindCheck(
        checkPill,
        "Show subtle dark pill backdrop behind guild tag",
        "Add a dark translucent pill behind the shared guild tag for readability over bright zones.",
        function() return not tweaks or tweaks.guildTargetPill ~= false end,
        function(on)
            local tw = TweaksTable()
            if tw then tw.guildTargetPill = on end
            if BasaTools.GuildTarget and type(BasaTools.GuildTarget.UpdateTarget) == "function" then
                BasaTools.GuildTarget.UpdateTarget()
            end
        end
    )

    secTarget.onLayout = function(innerW)
        SetCheckLabelWidth(checkGuild, innerW - 28)
        SetCheckLabelWidth(checkPill, innerW - 52)
    end

    -- 6. Sound Tester
    local secSound = AddSection("Sound Tester", 52)
    BuildSoundCategories()
    local catDrop = wm:CreateControlFromVirtual(NextName("SoundCatDrop"), secSound.card, "ZO_ComboBox")
    catDrop:SetDimensions(155, 28)
    catDrop:SetAnchor(TOPLEFT, secSound.card, TOPLEFT, 12, 12)

    local soundDrop = wm:CreateControlFromVirtual(NextName("SoundDrop"), secSound.card, "ZO_ComboBox")
    soundDrop:SetHeight(28)
    soundDrop:SetAnchor(LEFT, catDrop, RIGHT, 8, 0)

    local playBtn = wm:CreateControlFromVirtual(NextName("PlaySound"), secSound.card, "ZO_DefaultButton")
    playBtn:SetDimensions(76, 26)
    playBtn:SetText("Play")
    playBtn:SetAnchor(TOPRIGHT, secSound.card, TOPRIGHT, -12, 13)
    playBtn:SetHandler("OnClicked", function() BasaTools_TweaksPlaySound() end)
    BindTip(playBtn, "Play the selected SOUNDS constant.")

    local catCombo = type(ZO_ComboBox_ObjectFromContainer) == "function"
        and ZO_ComboBox_ObjectFromContainer(catDrop)
        or nil
    if catCombo then
        if catCombo.SetSortsItems then catCombo:SetSortsItems(false) end
        catCombo:ClearItems()
        if not soundCategories[selectedSoundCategory] and soundCategoryOrder[1] then
            selectedSoundCategory = soundCategoryOrder[1]
        end
        for i = 1, #soundCategoryOrder do
            local cat = soundCategoryOrder[i]
            local entry = catCombo:CreateItemEntry(cat, function()
                selectedSoundCategory = cat
                PopulateSoundDrop(soundDrop, cat)
            end)
            catCombo:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
        end
        if selectedSoundCategory then
            catCombo:SetSelectedItem(selectedSoundCategory)
            PopulateSoundDrop(soundDrop, selectedSoundCategory)
        end
    end

    secSound.onLayout = function(innerW)
        local flexW = math.max(120, innerW - 155 - 76 - 16)
        soundDrop:SetWidth(flexW)
    end

    st.refreshChecks = function()
        local tw = TweaksTable()
        if not tw then return end
        local function sync(ctrl, val)
            if val then ZO_CheckButton_SetChecked(ctrl) else ZO_CheckButton_SetUnchecked(ctrl) end
        end
        sync(checkCursor, tw.freeCursorOnShow)
        sync(checkIcon, tw.floatingIcon)
        sync(checkOverlay, tw.writVoucherOverlay)
        sync(checkTtc, tw.ttcDealRating)
        sync(checkLck, tw.agsCharKnowledgeFilter)
        sync(checkAuto, tw.agsAutoFetchFiltered)
        sync(checkGuild, tw.guildTargetTag)
        sync(checkPill, tw.guildTargetPill ~= false)
        UpdateTtcBaselineEnabled(tw)
    end

    return st
end

function Tweaks.BindPanel(panel)
    if not panel then
        local win = BasaTools.GetWindow and BasaTools.GetWindow()
        panel = Child(win, "PanelUITweaks")
    end
    if not panel then
        return
    end
    if not panelState then
        panelState = BuildTweaksControls(panel)
    end
    if not panelState then
        return
    end
    if panelState.refreshChecks then
        panelState.refreshChecks()
    end
    RefreshTweaksThemeVisuals()
    LayoutTweaksPanel()

    if not themeListenerBound and BasaTools.RegisterThemeListener then
        themeListenerBound = true
        BasaTools.RegisterThemeListener(RefreshTweaksThemeVisuals)
    end
end

function Tweaks.OnPanelShown(panel)
    Tweaks.BindPanel(panel)
end

function Tweaks.OnPanelResize()
    LayoutTweaksPanel()
end

function Tweaks.Initialize(savedVars)
    saved = savedVars
    local tweaks = TweaksTable()
    if tweaks then
        if tweaks.writVoucherOverlay == nil then
            tweaks.writVoucherOverlay = false
        end
        if tweaks.floatingIcon == nil then
            tweaks.floatingIcon = false
        end
        if tweaks.freeCursorOnShow == nil then
            tweaks.freeCursorOnShow = false
        end
        if tweaks.guildTargetPill == nil then
            tweaks.guildTargetPill = true
        end
    end
    if BasaTools.TtcDeals and type(BasaTools.TtcDeals.Initialize) == "function" then
        BasaTools.TtcDeals.Initialize(savedVars)
    end
    if BasaTools.AgsExtras and type(BasaTools.AgsExtras.Initialize) == "function" then
        BasaTools.AgsExtras.Initialize(savedVars)
    end
    if BasaTools.GuildTarget and type(BasaTools.GuildTarget.Initialize) == "function" then
        BasaTools.GuildTarget.Initialize(savedVars)
    end
    Tweaks.ApplyOverlay()
    Tweaks.ApplyHudIcon()
    if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
        EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "Tweaks", EVENT_PLAYER_ACTIVATED, function()
            TryHookInventoryLists()
            RestoreHudPos()
            EVENT_MANAGER:UnregisterForEvent(ADDON_NAME .. "Tweaks", EVENT_PLAYER_ACTIVATED)
        end)
        if rawget(_G, "EVENT_SCREEN_RESIZED") ~= nil then
            EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "TweaksResize", EVENT_SCREEN_RESIZED, function()
                RestoreHudPos()
            end)
        end
    end
end

BasaTools.RegisterTab({
    id = "UITweaks",
    title = "Tweaks",
    tooltip = "Window, theme colors, inventory, AwesomeGuildStore, guild target tag, and sound tester.",
    texture = HUD_TEXTURE,
    panelTemplate = "BasaToolsTweaksPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        return true
    end,
    buildPanel = function(panel)
        Tweaks.BindPanel(panel)
    end,
    onShown = function(panel)
        Tweaks.OnPanelShown(panel)
    end,
    onResize = function()
        Tweaks.OnPanelResize()
    end,
    onInit = function(savedVars)
        Tweaks.Initialize(savedVars)
    end,
    getHelp = function()
        return table.concat({
            "Tweaks holds account-wide UI options for BasaTools, inventory overlays, AwesomeGuildStore, the shared-guild target tag, and the SOUNDS tester.",
            "Use Appearance & Theme to pick a preset, customize any of the 6 color tokens live via ESO's color picker, or adjust Surface Opacity (70% - 100%).",
            "The floating HUD icon resets to (80, 180) and clamps automatically when switching screen resolutions.",
        }, "\n")
    end,
})
