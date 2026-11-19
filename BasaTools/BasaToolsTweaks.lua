local ADDON_NAME = "BasaTools"
local OVERLAY_CHILD = "BasaToolsGv"
local HUD_TEXTURE = "BasaTools/textures/hud.dds"

-- ---------------------------------------------------------------------------
-- Granny's Eel Pie (U50) WritWorthy map injection — DISABLED pending removal.
-- WritWorthy 7.6.2 (2026-11-08) resolves provisioning recipe item ids via
-- LibCharacterKnowledge.GetSourceItemIdFromResultItem and builds the inventory
-- list after LCK init, so the hand-maintained FOODDRINK_TO_RECIPE table (and
-- this overlay) should no longer be needed. Confirm Granny's Eel Pie mat cost /
-- g/v / auto-craft in-game, then delete this block entirely.
-- ---------------------------------------------------------------------------
-- local EEL_PIE_FOOD_ID = 225205
-- local EEL_PIE_RECIPE_ID = 225208
-- local RED_LICHEN_ID = 225210
-- local RED_LICHEN_LINK = "|H0:item:225210:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h"
-- -- Fallback when LibPrice has no sale yet (approx PC-NA avg; LibPrice wins when present).
-- local RED_LICHEN_FALLBACK_GOLD = 3900

BasaTools = BasaTools or {}
BasaTools.Tweaks = BasaTools.Tweaks or {}

local Tweaks = BasaTools.Tweaks
local saved = nil
local overlayHooked = {}
local hudFragment = nil
-- local eelPieMapInjected = false

local INVENTORY_LISTS = {
    "ZO_PlayerInventoryList",
    "ZO_PlayerBankBackpack",
    "ZO_GuildBankBackpack",
    "ZO_HouseBankBackpack",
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

-- local function SeedRedLichenPrice(ww)
--     if type(ww.FALLBACK_PRICE) == "table" then
--         ww.FALLBACK_PRICE["red lichen"] = RED_LICHEN_FALLBACK_GOLD
--         ww.FALLBACK_PRICE[RED_LICHEN_ID] = RED_LICHEN_FALLBACK_GOLD
--     end
--     if type(ww.LINK) == "table" and ww.LINK["red lichen"] == nil then
--         ww.LINK["red lichen"] = RED_LICHEN_LINK
--     end
-- end

-- local function ApplyGrannyEelPieWrits()
--     local tweaks = TweaksTable()
--     local enable = tweaks and tweaks.grannyEelPieWrits and true or false
--     local ww = rawget(_G, "WritWorthy")
--     if type(ww) ~= "table" or type(ww.Provisioning) ~= "table" then
--         return
--     end
--     local map = ww.Provisioning.FOODDRINK_TO_RECIPE_ITEM_ID
--     if type(map) ~= "table" then
--         return
--     end
--     if enable then
--         if map[EEL_PIE_FOOD_ID] == nil then
--             map[EEL_PIE_FOOD_ID] = EEL_PIE_RECIPE_ID
--             eelPieMapInjected = true
--         end
--         SeedRedLichenPrice(ww)
--     elseif eelPieMapInjected and map[EEL_PIE_FOOD_ID] == EEL_PIE_RECIPE_ID then
--         map[EEL_PIE_FOOD_ID] = nil
--         eelPieMapInjected = false
--     end
-- end

-- local function EelPieTooltip()
--     if WritWorthyReady() then
--         return "Teach WritWorthy Granny's Eel Pie (food 225205 → recipe 225208) so mat cost, g/v, and auto-craft work. Seeds a Red Lichen fallback price when LibPrice has none. Lazy Writ already resolves this recipe dynamically."
--     end
--     return "Requires WritWorthy. Enable WritWorthy to add Granny's Eel Pie master-writ support."
-- end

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

local function RestoreHudPos()
    local icon = GetHudIcon()
    if not icon or not saved then
        return
    end
    local pos = saved.iconPos
    local x = 40
    local y = 200
    if type(pos) == "table" then
        if type(pos.x) == "number" then
            x = pos.x
        end
        if type(pos.y) == "number" then
            y = pos.y
        end
    end
    if icon.ClearAnchors then
        icon:ClearAnchors()
    end
    icon:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, x, y)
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

local function BindCheck(control, label, tooltip, getFn, setFn)
    BasaTools.BindCheck(control, label, tooltip, getFn, setFn)
end

local function OverlayTooltip()
    if WritWorthyReady() then
        return "Show crafting-mat gold per writ voucher on sealed master writs in inventory. Does not replace the sell-price column."
    end
    return "Requires WritWorthy. Enable WritWorthy to show mat-cost gold per voucher on sealed master writs."
end

local function WidenCheckLabel(control)
    local tipLabel = control and (control.label or Child(control, "Label"))
    if tipLabel and tipLabel.SetWidth then
        tipLabel:SetWidth(640)
    end
    if tipLabel and tipLabel.SetWrapMode and TEXT_WRAP_MODE_ELLIPSIS then
        tipLabel:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)
    end
end

function Tweaks.BindPanel(panel)
    if not panel then
        local win = BasaTools.GetWindow and BasaTools.GetWindow()
        panel = Child(win, "PanelUITweaks")
    end
    if not panel then
        return
    end
    local tweaks = TweaksTable()
    if not tweaks then
        return
    end

    local intro = Child(panel, "Intro")
    if intro and intro.SetText then
        intro:SetText("Options below are saved for the whole account.")
    end

    BindCheck(
        Child(panel, "CheckOverlay"),
        "Show gold per voucher on sealed master writs in inventory",
        OverlayTooltip(),
        function()
            return tweaks.writVoucherOverlay and true or false
        end,
        function(checked)
            tweaks.writVoucherOverlay = checked and true or false
            Tweaks.ApplyOverlay()
        end
    )
    WidenCheckLabel(Child(panel, "CheckOverlay"))
    -- Granny's Eel Pie checkbox: hidden until the commented tweak above is deleted.
    -- WritWorthy 7.6.2 should cover this natively; remove CheckEelPie from XML then.
    local eelPieCheck = Child(panel, "CheckEelPie")
    if eelPieCheck and eelPieCheck.SetHidden then
        eelPieCheck:SetHidden(true)
    end
    -- BindCheck(
    --     Child(panel, "CheckEelPie"),
    --     "Enable Granny's Eel Pie for WritWorthy master writs",
    --     EelPieTooltip(),
    --     function()
    --         return tweaks.grannyEelPieWrits and true or false
    --     end,
    --     function(checked)
    --         tweaks.grannyEelPieWrits = checked and true or false
    --         ApplyGrannyEelPieWrits()
    --         Tweaks.ApplyOverlay()
    --     end
    -- )
    -- WidenCheckLabel(Child(panel, "CheckEelPie"))
    BindCheck(
        Child(panel, "CheckIcon"),
        "Show a movable HUD icon to open this window",
        "Click the HUD icon to toggle BasaTools (same as /basatools). Drag to reposition.",
        function()
            return tweaks.floatingIcon and true or false
        end,
        function(checked)
            tweaks.floatingIcon = checked and true or false
            Tweaks.ApplyHudIcon()
        end
    )
    WidenCheckLabel(Child(panel, "CheckIcon"))
    BindCheck(
        Child(panel, "CheckCursor"),
        "Switch to free cursor when BasaTools opens",
        "Automatically enter free cursor (UI) mode when BasaTools is shown, and return to targeting/look mode when closed.",
        function()
            return tweaks.freeCursorOnShow and true or false
        end,
        function(checked)
            tweaks.freeCursorOnShow = checked and true or false
        end
    )
    WidenCheckLabel(Child(panel, "CheckCursor"))
    Tweaks.BindSoundTester(panel)
end

local soundCategories = nil
local soundCategoryOrder = nil
local selectedSoundCategory = "Suggested (SpeedRun)"
local selectedSoundKey = nil
local soundTesterBound = false

local SUGGESTED_SPEEDRUN_SOUNDS = {
    "QUEST_OBJECTIVE_STARTED",
    "BATTLEGROUND_COUNTDOWN_FINISH",
    "BATTLEGROUND_ONE_MINUTE_WARNING",
    "BATTLEGROUND_INACTIVITY_WARNING",
    "QUEST_STEP_FAILED",
    "BATTLEGROUND_MATCH_LOST",
}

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

    local suggested = {}
    for i = 1, #SUGGESTED_SPEEDRUN_SOUNDS do
        local key = SUGGESTED_SPEEDRUN_SOUNDS[i]
        if type(soundsTbl) == "table" and type(soundsTbl[key]) == "string" then
            suggested[#suggested + 1] = key
        end
    end
    if #suggested > 0 then
        soundCategories["Suggested (SpeedRun)"] = suggested
        soundCategoryOrder[#soundCategoryOrder + 1] = "Suggested (SpeedRun)"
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

local function PopulateSoundDrop(panel, catName)
    local soundCtrl = Child(panel, "SoundDrop")
    if not soundCtrl or type(ZO_ComboBox_ObjectFromContainer) ~= "function" then
        return
    end
    local combo = ZO_ComboBox_ObjectFromContainer(soundCtrl)
    if not combo then
        return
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

function Tweaks.BindSoundTester(panel)
    if soundTesterBound or not panel then
        return
    end
    local catCtrl = Child(panel, "SoundCatDrop")
    if not catCtrl or type(ZO_ComboBox_ObjectFromContainer) ~= "function" then
        return
    end
    BuildSoundCategories()
    local catCombo = ZO_ComboBox_ObjectFromContainer(catCtrl)
    if not catCombo then
        return
    end
    if catCombo.SetSortsItems then
        catCombo:SetSortsItems(false)
    end
    catCombo:ClearItems()
    if not soundCategories[selectedSoundCategory] and soundCategoryOrder[1] then
        selectedSoundCategory = soundCategoryOrder[1]
    end
    for i = 1, #soundCategoryOrder do
        local cat = soundCategoryOrder[i]
        local entry = catCombo:CreateItemEntry(cat, function()
            selectedSoundCategory = cat
            PopulateSoundDrop(panel, cat)
        end)
        catCombo:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
    end
    if selectedSoundCategory then
        catCombo:SetSelectedItem(selectedSoundCategory)
        PopulateSoundDrop(panel, selectedSoundCategory)
    end
    soundTesterBound = true
end

function BasaTools_TweaksPlaySound()
    local soundsTbl = rawget(_G, "SOUNDS")
    if type(soundsTbl) == "table" and selectedSoundKey and soundsTbl[selectedSoundKey] and type(PlaySound) == "function" then
        PlaySound(soundsTbl[selectedSoundKey])
    end
end

function Tweaks.OnPanelShown(panel)
    Tweaks.BindPanel(panel)
end

function Tweaks.Initialize(savedVars)
    saved = savedVars
    local tweaks = TweaksTable()
    if tweaks then
        if tweaks.writVoucherOverlay == nil then
            tweaks.writVoucherOverlay = false
        end
        -- Keep the saved key for one release so we do not thrash SavedVars; force off
        -- so a previously enabled toggle cannot re-inject into WritWorthy.
        tweaks.grannyEelPieWrits = false
        if tweaks.floatingIcon == nil then
            tweaks.floatingIcon = false
        end
        if tweaks.freeCursorOnShow == nil then
            tweaks.freeCursorOnShow = false
        end
    end
    -- ApplyGrannyEelPieWrits() -- disabled; remove when WritWorthy 7.6.2 support is confirmed
    Tweaks.ApplyOverlay()
    Tweaks.ApplyHudIcon()
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "Tweaks", EVENT_PLAYER_ACTIVATED, function()
        -- ApplyGrannyEelPieWrits()
        TryHookInventoryLists()
        EVENT_MANAGER:UnregisterForEvent(ADDON_NAME .. "Tweaks", EVENT_PLAYER_ACTIVATED)
    end)
end

BasaTools.RegisterTab({
    id = "UITweaks",
    title = "Tweaks",
    tooltip = "Inventory overlay and HUD icon.",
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
    onInit = function(savedVars)
        Tweaks.Initialize(savedVars)
    end,
})
