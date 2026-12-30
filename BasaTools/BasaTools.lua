local ADDON_NAME = "BasaTools"

BasaTools = BasaTools or {}

local saved = nil
local registeredTabs = {}
local outputLines = {}
local tanethHooked = false
local tanethCapturing = false
local tanethCapturedErrors = {}
local outputChromeBound = false
local winTopLevelRegistered = false
local helpTopLevelRegistered = false
local hoveredTabId = nil
local sidebarChrome = { toolsHeader = nil, addonsSep = nil, addonsHeader = nil }

local WIN_MIN_W, WIN_MIN_H = 840, 500
local WIN_MAX_W, WIN_MAX_H = 1600, 1100
local WIN_DEFAULT_W, WIN_DEFAULT_H = 860, 660
local TAB_GAP = 4
local TAB_HEIGHT = 30
local SIDEBAR_X = 12
local SIDEBAR_Y = 58
local SIDEBAR_W = 176
local PANEL_LEFT = 214
local PANEL_TOP = 58
local BUTTONS_PANEL_H = 42
local COMPACT_PANEL_H = 40

local COL_OK = { 0.35, 0.85, 0.35 }
local COL_INFO = { 0.55, 0.82, 0.98 }
local COL_BAD = { 1, 0.45, 0.45 }
local COL_WARN = { 1, 0.52, 0.35 }
local COL_HEADER = { 0.93, 0.86, 0.55 }

local function RGB(c)
    return c[1], c[2], c[3]
end

local function Child(parent, name)
    return BasaTools.Child(parent, name)
end

local function GetLogger()
    return BasaTools.GetLogger(ADDON_NAME)
end

local function ChatSystem(msg)
    if CHAT_ROUTER and type(CHAT_ROUTER.AddSystemMessage) == "function" then
        CHAT_ROUTER:AddSystemMessage(msg)
    elseif type(d) == "function" then
        d(msg)
    end
end

local function ReportMissingOptionals()
    -- Standalone add-ons (PortAuthority, DungeonDash, MaterialWorld)
    -- are completely optional and dynamically hosted when installed.
    -- Log only optional crafting/debugging enhancers that are absent.
    local missing = {}
    if type(rawget(_G, "WritWorthy")) ~= "table" then
        missing[#missing + 1] = "WritWorthy (g/v overlay unavailable)"
    end
    if type(rawget(_G, "LibPrice")) ~= "table" then
        missing[#missing + 1] = "LibPrice (pricing blank)"
    end
    if #missing == 0 then
        return
    end
    GetLogger():Info("optional missing: " .. table.concat(missing, ", "))
end

local function GetWindow()
    return rawget(_G, "BasaToolsWindow")
end

local function GetOutputBackdrop()
    return Child(GetWindow(), "OutputBackdrop")
end

local function GetOutputEdit()
    return Child(GetOutputBackdrop(), "Edit")
end

local function SpecAvailable(spec)
    if type(spec.available) == "function" then
        return spec.available() and true or false
    end
    return true
end

local function FindSpec(id)
    for i = 1, #registeredTabs do
        if registeredTabs[i].id == id then
            return registeredTabs[i]
        end
    end
    return nil
end

local function CurrentSpec()
    return FindSpec(saved and saved.lastTab)
end

function BasaTools.RegisterTab(spec)
    if type(spec) ~= "table" or type(spec.id) ~= "string" or spec.id == "" then
        return
    end
    for i = 1, #registeredTabs do
        if registeredTabs[i].id == spec.id then
            registeredTabs[i] = spec
            return
        end
    end
    registeredTabs[#registeredTabs + 1] = spec
end

function BasaTools.GetSaved()
    return saved
end

function BasaTools.GetWindow()
    return GetWindow()
end

--- Convert |H…|hName|h item links to plain names, then strip leftover pipe markup.
--- Color is re-applied with |c via ColorizeLine for the selectable EditBox
--- (ALLOW_MARKUP_TYPE_COLOR_ONLY). Help labels use the plain string + SetColor.
local function SanitizeForPanel(text)
    return BasaTools.SanitizeMarkup(text, { stripItemLinks = true, editBoxStrict = true })
end

local function InterfaceRGB(textColor, fallback)
    if type(GetInterfaceColor) == "function" and textColor then
        local r, g, b = GetInterfaceColor(INTERFACE_COLOR_TYPE_TEXT_COLORS, textColor)
        if r then
            return r, g, b
        end
    end
    if fallback then
        return fallback[1], fallback[2], fallback[3]
    end
    return 0.9, 0.9, 0.85
end

local function InferColor(text)
    local t = string.lower(text or "")
    if string.find(t, "error", 1, true) or string.find(t, "not loaded", 1, true) or string.find(t, "failed", 1, true) then
        return COL_BAD[1], COL_BAD[2], COL_BAD[3]
    end
    if string.find(t, "warning", 1, true) or string.find(t, "auto-craft is on", 1, true)
        or string.find(t, "auto-craft is still on", 1, true) or string.find(t, "expertise", 1, true)
    then
        return COL_WARN[1], COL_WARN[2], COL_WARN[3]
    end
    if string.match(text, "^Complete") then
        return COL_OK[1], COL_OK[2], COL_OK[3]
    end
    if string.match(text, "^Improve") then
        return COL_INFO[1], COL_INFO[2], COL_INFO[3]
    end
    if string.match(text, "^Unmatched") then
        return COL_BAD[1], COL_BAD[2], COL_BAD[3]
    end
    if string.match(text, "^Orphans") then
        return COL_WARN[1], COL_WARN[2], COL_WARN[3]
    end
    if string.match(text, "^WritMatch") or string.match(text, "^SalesRank") or string.match(text, "^BasaTools") then
        return COL_HEADER[1], COL_HEADER[2], COL_HEADER[3]
    end
    return InterfaceRGB(INTERFACE_TEXT_COLOR_NORMAL, { 0.9, 0.9, 0.85 })
end

local function ColorizeLine(text, r, g, b)
    return BasaTools.ColorizeLine(text, r, g, b)
end

local function ConfigureOutputEdit(edit)
    if not edit then
        return
    end
    if edit.SetMaxInputChars then
        edit:SetMaxInputChars(50000)
    end
    if edit.SetAllowMarkupType then
        if ALLOW_MARKUP_TYPE_COLOR_ONLY then
            edit:SetAllowMarkupType(ALLOW_MARKUP_TYPE_COLOR_ONLY)
        elseif ALLOW_MARKUP_TYPE_ALL then
            edit:SetAllowMarkupType(ALLOW_MARKUP_TYPE_ALL)
        elseif ALLOW_MARKUP_TYPE_NONE then
            edit:SetAllowMarkupType(ALLOW_MARKUP_TYPE_NONE)
        end
    end
    if edit.SetMultiLine then
        edit:SetMultiLine(true)
    end
    if edit.SetEditEnabled then
        edit:SetEditEnabled(false)
    end
    if edit.SetMouseEnabled then
        edit:SetMouseEnabled(true)
    end
end

local function RefreshOutputEdit()
    local edit = GetOutputEdit()
    if not edit then
        return
    end
    ConfigureOutputEdit(edit)
    edit:SetText(table.concat(outputLines, "\n"))
    if edit.SetCursorPosition then
        edit:SetCursorPosition(0)
    end
end

function BasaTools.ClearOutput()
    outputLines = {}
    RefreshOutputEdit()
end

function BasaTools.AppendLine(msg, r, g, b)
    local text = SanitizeForPanel(msg)
    if r == nil or g == nil or b == nil then
        r, g, b = InferColor(text)
    end
    outputLines[#outputLines + 1] = ColorizeLine(text, r, g, b)
    RefreshOutputEdit()
end

function BasaTools.IsShown()
    local win = GetWindow()
    return win and win.IsHidden and not win:IsHidden()
end

local function ToolSink(msg, r, g, b)
    BasaTools.AppendLine(msg, r, g, b)
end

local function BindSinks()
    if WritMatch and type(WritMatch.SetOutputSink) == "function" then
        WritMatch.SetOutputSink(ToolSink)
    end
    local sr = rawget(_G, "SalesRank")
    if sr and type(sr.SetOutputSink) == "function" then
        sr.SetOutputSink(ToolSink)
    end
end

local function UnbindSinks()
    local wm = rawget(_G, "WritMatch")
    if wm and type(wm.SetOutputSink) == "function" then
        wm.SetOutputSink(nil)
    end
    local sr = rawget(_G, "SalesRank")
    if sr and type(sr.SetOutputSink) == "function" then
        sr.SetOutputSink(nil)
    end
end

local function SetControlHidden(control, hidden)
    if control and control.SetHidden then
        control:SetHidden(hidden)
    end
end

local function SetLabelInterfaceColor(label, textColor)
    if not label or not label.SetColor then
        return
    end
    local r, g, b = InterfaceRGB(textColor, COL_HEADER)
    label:SetColor(r, g, b, 1)
end

local ApplyTabVisuals

local function ApplyWindowTheme(theme)
    local t = theme or (BasaTools.GetTheme and BasaTools.GetTheme())
    if not t then
        return
    end
    local ar, ag, ab = BasaTools.HexToRGB(t.accent)
    local cr, cg, cb = BasaTools.HexToRGB(t.card)
    local br, bg, bb = BasaTools.HexToRGB(t.border)
    local hr, hg, hb = BasaTools.HexToRGB(t.header)

    local win = GetWindow()
    if win then
        BasaTools.ApplyBackdropStyle(Child(win, "BG"), "window", t)
        BasaTools.ApplyBackdropStyle(GetOutputBackdrop(), "card", t)
        local topAccent = Child(win, "TopAccent")
        if topAccent and topAccent.SetColor then
            topAccent:SetColor(ar, ag, ab, 1)
        end
        local title = Child(win, "Title")
        if title and title.SetColor then
            title:SetColor(ar, ag, ab, 1)
        end
        local hDiv = Child(win, "HeaderDivider")
        if hDiv and hDiv.SetColor then
            hDiv:SetColor(br, bg, bb, 0.80)
        end
        local sDiv = Child(win, "SidebarDivider")
        if sDiv and sDiv.SetColor then
            sDiv:SetColor(br, bg, bb, 0.65)
        end
        local grip = Child(win, "ResizeGrip")
        if grip then
            for i = 1, 3 do
                local bar = Child(grip, "Bar" .. i)
                if bar and bar.SetColor then
                    bar:SetColor(hr, hg, hb, 0.55)
                end
            end
        end
    end

    if sidebarChrome.addonsSep and sidebarChrome.addonsSep.SetColor then
        sidebarChrome.addonsSep:SetColor(br, bg, bb, 0.65)
    end

    local popup = rawget(_G, "BasaToolsHelpPopup")
    if popup then
        BasaTools.ApplyBackdropStyle(Child(popup, "BG"), "window", t)
        BasaTools.ApplyBackdropStyle(Child(popup, "BodyBackdrop"), "card", t)
        BasaTools.ApplyBackdropStyle(Child(popup, "SlashBackdrop"), "card", t)
        local pAccent = Child(popup, "TopAccent")
        if pAccent and pAccent.SetColor then
            pAccent:SetColor(ar, ag, ab, 1)
        end
        local pDiv = Child(popup, "Divider")
        if pDiv and pDiv.SetColor then
            pDiv:SetColor(br, bg, bb, 0.80)
        end
        local pSlash = Child(popup, "SlashHeader")
        if pSlash and pSlash.SetColor then
            pSlash:SetColor(hr, hg, hb, 1)
        end
        local pGrip = Child(popup, "ResizeGrip")
        if pGrip then
            for i = 1, 3 do
                local bar = Child(pGrip, "Bar" .. i)
                if bar and bar.SetColor then
                    bar:SetColor(hr, hg, hb, 0.55)
                end
            end
        end
    end

    ApplyTabVisuals(saved and saved.lastTab, hoveredTabId)
    local _ = cr; _ = cg; _ = cb
end

ApplyTabVisuals = function(selected, hoverId)
    hoveredTabId = hoverId
    local t = BasaTools.GetTheme and BasaTools.GetTheme() or nil
    local ar, ag, ab = 1, 0.41, 0.71
    local cr, cg, cb = 0.08, 0.09, 0.14
    if t then
        ar, ag, ab = BasaTools.HexToRGB(t.accent)
        cr, cg, cb = BasaTools.HexToRGB(t.card)
    end
    for i = 1, #registeredTabs do
        local spec = registeredTabs[i]
        local tab = spec.tabControl
        if tab then
            local label = Child(tab, "Label")
            local icon = Child(tab, "Icon")
            local activeBg = Child(tab, "ActiveBG")
            local accentBar = Child(tab, "AccentBar")
            local isSelected = spec.id == selected
            local isHover = spec.id == hoverId and not isSelected
            if activeBg and activeBg.SetColor then
                if isSelected then
                    activeBg:SetColor(
                        cr * 0.82 + ar * 0.18,
                        cg * 0.82 + ag * 0.18,
                        cb * 0.82 + ab * 0.18,
                        0.90
                    )
                elseif isHover then
                    activeBg:SetColor(1, 1, 1, 0.06)
                else
                    activeBg:SetColor(0, 0, 0, 0)
                end
            end
            if accentBar and accentBar.SetColor then
                if isSelected then
                    accentBar:SetColor(ar, ag, ab, 1)
                else
                    accentBar:SetColor(ar, ag, ab, 0)
                end
            end
            if label then
                if isSelected then
                    if label.SetColor then
                        label:SetColor(1, 1, 1, 1)
                    end
                elseif isHover then
                    SetLabelInterfaceColor(label, INTERFACE_TEXT_COLOR_HIGHLIGHT)
                elseif label.SetColor then
                    label:SetColor(0.66, 0.70, 0.79, 1)
                end
            end
            if icon and icon.SetColor then
                if isSelected or isHover then
                    icon:SetColor(1, 1, 1, 1)
                else
                    icon:SetColor(0.60, 0.63, 0.70, 1)
                end
            end
        end
    end
end

local function FitTabWidth(tab, spec)
    local label = Child(tab, "Label")
    local title = (spec and spec.title) or ""
    if label then
        if label.SetText then
            label:SetText(title)
        end
        if label.SetDimensions then
            label:SetDimensions(SIDEBAR_W - 36, 26)
        end
    end
    tab:SetDimensions(SIDEBAR_W, TAB_HEIGHT)
    return SIDEBAR_W
end

local function RaiseHeaderChrome()
    local win = GetWindow()
    if not win then
        return
    end
    local runTests = Child(win, "RunTests")
    if runTests then
        local hasTaneth = type(rawget(_G, "Taneth")) == "table"
        SetControlHidden(runTests, not hasTaneth)
        if runTests.SetEnabled then
            runTests:SetEnabled(true)
        end
        if runTests.SetMouseEnabled then
            runTests:SetMouseEnabled(true)
        end
    end
    local helpIcon = Child(win, "HelpIcon")
    if helpIcon then
        helpIcon:SetDrawTier(DT_HIGH)
        helpIcon:SetDrawLayer(DL_OVERLAY)
        helpIcon:SetDrawLevel(100)
        helpIcon:SetMouseEnabled(true)
    end
    local close = Child(win, "Close")
    if close then
        close:SetDimensions(32, 32)
        if close.SetHitInsets then
            close:SetHitInsets(-8, -8, 8, 8)
        end
        close:SetDrawTier(DT_HIGH)
        close:SetDrawLayer(DL_OVERLAY)
        close:SetDrawLevel(100)
        close:SetMouseEnabled(true)
    end
    local closeHit = Child(win, "CloseHit")
    if closeHit then
        closeHit:SetDrawTier(DT_HIGH)
        closeHit:SetDrawLayer(DL_OVERLAY)
        closeHit:SetDrawLevel(90)
        closeHit:SetMouseEnabled(true)
        if closeHit.SetAlpha then
            closeHit:SetAlpha(0)
        end
    end
end

local function EnsureSidebarChrome(win)
    local wm = rawget(_G, "WINDOW_MANAGER")
    if not win or not wm or type(wm.CreateControl) ~= "function" then
        return
    end
    if sidebarChrome.owner ~= win then
        sidebarChrome = { owner = win, toolsHeader = nil, addonsSep = nil, addonsHeader = nil }
    end
    local winName = win:GetName()
    if not sidebarChrome.toolsHeader then
        local lbl = wm:CreateControl(winName .. "NavToolsLabel", win, CT_LABEL)
        if lbl then
            if lbl.SetFont then lbl:SetFont("ZoFontGameSmall") end
            if lbl.SetColor then lbl:SetColor(0.56, 0.58, 0.67, 1) end
            if lbl.SetText then lbl:SetText("TOOLS") end
            if lbl.SetDimensions then lbl:SetDimensions(SIDEBAR_W, 16) end
            sidebarChrome.toolsHeader = lbl
        end
    end
    if not sidebarChrome.addonsSep then
        local sep = wm:CreateControl(winName .. "NavAddonsSep", win, CT_TEXTURE)
        if sep then
            local t = BasaTools.GetTheme and BasaTools.GetTheme() or nil
            local br, bg, bb = 0.20, 0.23, 0.32
            if t then br, bg, bb = BasaTools.HexToRGB(t.border) end
            if sep.SetColor then sep:SetColor(br, bg, bb, 0.65) end
            if sep.SetDimensions then sep:SetDimensions(SIDEBAR_W - 12, 1) end
            sidebarChrome.addonsSep = sep
        end
    end
    if not sidebarChrome.addonsHeader then
        local lbl = wm:CreateControl(winName .. "NavAddonsLabel", win, CT_LABEL)
        if lbl then
            if lbl.SetFont then lbl:SetFont("ZoFontGameSmall") end
            if lbl.SetColor then lbl:SetColor(0.56, 0.58, 0.67, 1) end
            if lbl.SetText then lbl:SetText("ADD-ONS") end
            if lbl.SetDimensions then lbl:SetDimensions(SIDEBAR_W, 16) end
            sidebarChrome.addonsHeader = lbl
        end
    end
end

local function LayoutTabs()
    local win = GetWindow()
    if not win then
        return
    end
    EnsureSidebarChrome(win)

    local tools = {}
    local addons = {}
    for i = 1, #registeredTabs do
        local spec = registeredTabs[i]
        local ready = SpecAvailable(spec)
        SetControlHidden(spec.tabControl, not ready)
        if ready and spec.tabControl then
            if spec.group == "addon" then
                addons[#addons + 1] = spec
            else
                tools[#tools + 1] = spec
            end
        end
    end

    local y = SIDEBAR_Y
    if sidebarChrome.toolsHeader then
        SetControlHidden(sidebarChrome.toolsHeader, #tools == 0)
        if #tools > 0 then
            sidebarChrome.toolsHeader:ClearAnchors()
            sidebarChrome.toolsHeader:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_X + 8, y)
            y = y + 18
        end
    end
    for i = 1, #tools do
        local spec = tools[i]
        local tab = spec.tabControl
        FitTabWidth(tab, spec)
        if tab.ClearAnchors then
            tab:ClearAnchors()
        end
        tab:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_X, y)
        y = y + TAB_HEIGHT + TAB_GAP
    end

    if sidebarChrome.addonsSep then
        SetControlHidden(sidebarChrome.addonsSep, #addons == 0)
    end
    if sidebarChrome.addonsHeader then
        SetControlHidden(sidebarChrome.addonsHeader, #addons == 0)
    end
    if #addons > 0 then
        if #tools > 0 then
            y = y + 8
        end
        if sidebarChrome.addonsSep then
            sidebarChrome.addonsSep:ClearAnchors()
            sidebarChrome.addonsSep:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_X + 6, y)
            y = y + 9
        end
        if sidebarChrome.addonsHeader then
            sidebarChrome.addonsHeader:ClearAnchors()
            sidebarChrome.addonsHeader:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_X + 8, y)
            y = y + 18
        end
        for i = 1, #addons do
            local spec = addons[i]
            local tab = spec.tabControl
            FitTabWidth(tab, spec)
            if tab.ClearAnchors then
                tab:ClearAnchors()
            end
            tab:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_X, y)
            y = y + TAB_HEIGHT + TAB_GAP
        end
    end
    RaiseHeaderChrome()
end

local function FirstAvailableId()
    for i = 1, #registeredTabs do
        if SpecAvailable(registeredTabs[i]) then
            return registeredTabs[i].id
        end
    end
    return nil
end

local function BuildTabs()
    local win = GetWindow()
    if not win or not WINDOW_MANAGER or not WINDOW_MANAGER.CreateControlFromVirtual then
        return
    end
    local winName = win:GetName()
    for i = 1, #registeredTabs do
        local spec = registeredTabs[i]
        if SpecAvailable(spec) then
            local tabSuffix = "Tab" .. spec.id
            local tabName = winName .. tabSuffix
            local tab = spec.tabControl or Child(win, tabSuffix) or rawget(_G, tabName)
            if not tab then
                tab = WINDOW_MANAGER:CreateControlFromVirtual(tabName, win, "BasaToolsTab")
            end
            spec.tabControl = tab
            if tab and not spec.tabBound then
                spec.tabBound = true
                local icon = Child(tab, "Icon")
                local label = Child(tab, "Label")
                if icon and icon.SetTexture and spec.texture then
                    icon:SetTexture(spec.texture)
                end
                if label and label.SetText then
                    label:SetText(spec.title or spec.id)
                end
                if tab.SetHandler then
                    tab:SetHandler("OnMouseUp", function(_, button, upInside)
                        if upInside and button == MOUSE_BUTTON_INDEX_LEFT then
                            BasaTools.SetTab(spec.id)
                        end
                    end)
                    tab:SetHandler("OnMouseEnter", function()
                        ApplyTabVisuals(saved and saved.lastTab, spec.id)
                        ZO_Tooltips_ShowTextTooltip(tab, BOTTOM, spec.tooltip or spec.title or spec.id)
                    end)
                    tab:SetHandler("OnMouseExit", function()
                        ZO_Tooltips_HideTextTooltip()
                        ApplyTabVisuals(saved and saved.lastTab, nil)
                    end)
                end
            end

            local panelSuffix = "Panel" .. spec.id
            local panelName = winName .. panelSuffix
            local template = spec.panelTemplate or "BasaToolsWritMatchPanel"
            local panel = spec.panelControl or Child(win, panelSuffix) or rawget(_G, panelName)
            if not panel then
                panel = WINDOW_MANAGER:CreateControlFromVirtual(panelName, win, template)
            end
            spec.panelControl = panel
            if panel then
                if not spec.panelAnchored then
                    spec.panelAnchored = true
                    panel:SetHidden(true)
                    if spec.fillPanel then
                        panel:ClearAnchors()
                        panel:SetAnchor(TOPLEFT, win, TOPLEFT, PANEL_LEFT, PANEL_TOP)
                        panel:SetAnchor(BOTTOMRIGHT, win, BOTTOMRIGHT, -20, -20)
                    else
                        local height = spec.usesOutput and BUTTONS_PANEL_H or COMPACT_PANEL_H
                        panel:ClearAnchors()
                        panel:SetAnchor(TOPLEFT, win, TOPLEFT, PANEL_LEFT, PANEL_TOP)
                        panel:SetAnchor(TOPRIGHT, win, TOPRIGHT, -20, PANEL_TOP)
                        panel:SetHeight(height)
                    end
                end
                if not spec.panelBuilt and type(spec.buildPanel) == "function" then
                    spec.panelBuilt = true
                    local ok, err = pcall(spec.buildPanel, panel)
                    if not ok then
                        GetLogger():Error("Tab '%s' failed to build: %s", tostring(spec.id), tostring(err))
                        if type(d) == "function" then
                            d(string.format("[BasaTools] Tab '%s' failed to build: %s", tostring(spec.id), tostring(err)))
                        end
                    end
                end
            end
        end
    end
end

local function ShowOutputChrome(show)
    local win = GetWindow()
    SetControlHidden(Child(win, "OutputLabel"), not show)
    SetControlHidden(Child(win, "ClearOutput"), not show)
    SetControlHidden(GetOutputBackdrop(), not show)
end

function BasaTools.ForceShowOutput()
    ShowOutputChrome(true)
end

local function RefreshTabs()
    local win = GetWindow()
    if not win then
        return
    end
    BuildTabs()
    LayoutTabs()

    local tab = saved and saved.lastTab
    local spec = FindSpec(tab)
    if not spec or not SpecAvailable(spec) then
        tab = FirstAvailableId()
        spec = FindSpec(tab)
    end
    if saved and tab then
        saved.lastTab = tab
    end

    for i = 1, #registeredTabs do
        local s = registeredTabs[i]
        SetControlHidden(s.panelControl, s.id ~= tab)
    end

    local showOutput = spec and spec.usesOutput and true or false
    ShowOutputChrome(showOutput)
    ApplyTabVisuals(tab, nil)

    if spec and spec.panelControl and type(spec.onShown) == "function" then
        spec.onShown(spec.panelControl)
    end
end

function BasaTools.SetTab(tabName)
    local spec = FindSpec(tabName)
    if not spec or not SpecAvailable(spec) then
        return
    end
    if saved then
        saved.lastTab = tabName
    end
    RefreshTabs()
end

function BasaTools.Show()
    local win = GetWindow()
    if not win then
        return
    end
    ConfigureOutputEdit(GetOutputEdit())
    RefreshTabs()
    BindSinks()
    local sm = rawget(_G, "SCENE_MANAGER")
    if winTopLevelRegistered and sm and type(sm.ShowTopLevel) == "function" then
        local wasInUI = (type(IsGameCameraUIModeActive) == "function") and IsGameCameraUIModeActive() or false
        local wantFreeCursor = saved and saved.uiTweaks and saved.uiTweaks.freeCursorOnShow and true or false
        sm:ShowTopLevel(win)
        if not wasInUI and not wantFreeCursor and type(SetGameCameraUIMode) == "function" then
            SetGameCameraUIMode(false)
        end
    else
        win:SetHidden(false)
    end
    if win.BringWindowToTop then
        win:BringWindowToTop()
    end
end

function BasaTools.Hide()
    local win = GetWindow()
    if win then
        local sm = rawget(_G, "SCENE_MANAGER")
        if winTopLevelRegistered and sm and type(sm.HideTopLevel) == "function" then
            sm:HideTopLevel(win)
        else
            win:SetHidden(true)
        end
    end
    UnbindSinks()
end

function BasaTools.Toggle()
    if BasaTools.IsShown() then
        BasaTools.Hide()
    else
        BasaTools.Show()
    end
end

local OUR_TANETH_SUITES = {
    "LibLootTracker",
    "BasaTools LootTrack",
    "BasaTools WritMatch",
    "BasaTools SalesRank",
    "BasaTools TtcDeals",
    "BasaTools AgsExtras",
    "BasaTools GuildTarget",
    "BasaTools Core",
    "PortAuthority",
    "DungeonDash",
    "MaterialWorld",
}

local function BuildSlashCommands()
    local cmds = {
        { cmd = "/basatools", desc = "Toggle the BasaTools window." },
    }
    if type(rawget(_G, "LibLazyCrafting")) == "table" then
        cmds[#cmds + 1] = { cmd = "/writmatch [queues, crafts, kick, orphans]", desc = "Reconcile sealed writs or manage LibLazyCrafting queues." }
    end
    if type(rawget(_G, "LibLootTracker")) == "table" then
        cmds[#cmds + 1] = { cmd = "/ltt  |  /loottrack", desc = "Open the LootTrack debug log and data table." }
    end
    if type(rawget(_G, "LibHistoire")) == "table" then
        cmds[#cmds + 1] = { cmd = "/salesrank  |  /srank [week|lastweek|7d|30d]", desc = "Calculate guild trader sales totals & rank from LibHistoire." }
    end
    if type(rawget(_G, "PortAuthority")) == "table" then
        cmds[#cmds + 1] = { cmd = "/portauthority  |  /portauth", desc = "Open Port Authority settings & favorites list." }
    end
    if type(rawget(_G, "DungeonDash")) == "table" then
        cmds[#cmds + 1] = { cmd = "/dungeondash  |  /ddash [minutes|reset|stop]", desc = "Open Dungeon Dash settings or control the speedrun / general timer." }
    end
    if type(rawget(_G, "MaterialWorld")) == "table" then
        cmds[#cmds + 1] = { cmd = "/materialworld  |  /mw", desc = "Toggle Material World material & writ tracker." }
    end
    if type(rawget(_G, "Taneth")) == "table" then
        cmds[#cmds + 1] = {
            cmd = "/bttest [suite|all]",
            desc = string.format("Run our %d Taneth suites (or a named suite / all) and save results.", #OUR_TANETH_SUITES),
        }
    end
    return cmds
end

local function FormatHelpPopupText(spec, tabName)
    local lines = {}
    local function AddHeader(text)
        lines[#lines + 1] = BasaTools.ColorizeLine(text, COL_HEADER[1], COL_HEADER[2], COL_HEADER[3])
    end
    local function AddBody(text)
        lines[#lines + 1] = BasaTools.ColorizeLine(SanitizeForPanel(text), 0.88, 0.88, 0.84)
    end
    local function AddRow(action, slash, effect)
        local left = BasaTools.ColorizeLine(SanitizeForPanel(action or ""), COL_INFO[1], COL_INFO[2], COL_INFO[3])
        local mid = (slash and slash ~= "") and (" (" .. BasaTools.ColorizeLine(SanitizeForPanel(slash), COL_OK[1], COL_OK[2], COL_OK[3]) .. ")") or ""
        local right = BasaTools.ColorizeLine(SanitizeForPanel(effect or ""), 0.86, 0.86, 0.82)
        lines[#lines + 1] = left .. mid .. " — " .. right
    end

    local handled = false
    if spec and type(spec.getHelp) == "function" then
        local custom = spec.getHelp()
        if type(custom) == "string" and custom ~= "" then
            AddHeader((spec.title or spec.id) .. " Overview")
            for line in string.gmatch(custom, "[^\n]+") do
                AddBody(line)
            end
            handled = true
        end
    end

    local tool = rawget(_G, (spec and spec.id) or tabName or "")
    if not handled and tool and type(tool.GetHelpEntries) == "function" then
        local entries = tool.GetHelpEntries()
        if type(entries) == "table" then
            if type(entries.intro) == "table" then
                for i = 1, #entries.intro do
                    local item = entries.intro[i]
                    local text = type(item) == "table" and item.text or item
                    if i == 1 then
                        AddHeader(SanitizeForPanel(text))
                    else
                        AddBody(text)
                    end
                end
            end
            if type(entries.rows) == "table" and #entries.rows > 0 then
                lines[#lines + 1] = ""
                AddHeader("Actions")
                for i = 1, #entries.rows do
                    local row = entries.rows[i]
                    AddRow(row.action, row.slash, row.effect)
                end
            end
            handled = true
        end
    end

    if not handled and tool and type(tool.GetHelpText) == "function" then
        local help = tool.GetHelpText()
        if type(help) == "string" and help ~= "" then
            AddHeader((spec and spec.title or tabName or "Help"))
            for line in string.gmatch(help, "[^\n]+") do
                AddBody(line)
            end
            handled = true
        end
    end

    if not handled then
        AddHeader((spec and (spec.title or spec.id)) or "BasaTools")
        AddBody((spec and spec.tooltip) or "No additional help text available for this tab.")
    end

    return table.concat(lines, "\n")
end

local popupSlashListReady = false
local popupResizeBound = false

local function ResizeHelpPopupBody(popup)
    if not popup or not popup.GetHeight then
        return
    end
    local body = Child(popup, "BodyBackdrop")
    if body and body.SetHeight then
        local totalH = popup:GetHeight() or 500
        local bodyH = math.max(120, math.min(totalH - 180, math.floor((totalH - 110) * 0.52)))
        body:SetHeight(bodyH)
    end
end

local function BindHelpPopupResize(popup)
    if popupResizeBound or not popup then
        return
    end
    if saved and type(saved.helpPopupWidth) == "number" and type(saved.helpPopupHeight) == "number" and popup.SetDimensions then
        local w = math.max(500, math.min(1400, saved.helpPopupWidth))
        local h = math.max(360, math.min(1000, saved.helpPopupHeight))
        popup:SetDimensions(w, h)
    end
    ResizeHelpPopupBody(popup)
    if popup.SetHandler then
        popup:SetHandler("OnResizeStop", function(control)
            if saved then
                saved.helpPopupWidth = control:GetWidth()
                saved.helpPopupHeight = control:GetHeight()
            end
            ResizeHelpPopupBody(control)
            local slashBackdrop = Child(control, "SlashBackdrop")
            local list = Child(slashBackdrop, "SlashList") or Child(control, "SlashList")
            if list and type(ZO_ScrollList_Commit) == "function" then
                ZO_ScrollList_Commit(list)
            end
        end)
    end
    popupResizeBound = true
end

local function RefreshPopupSlashList(popup)
    local slashBackdrop = Child(popup, "SlashBackdrop")
    local list = Child(slashBackdrop, "SlashList") or Child(popup, "SlashList")
    if not list then
        return
    end
    if not popupSlashListReady and type(ZO_ScrollList_AddDataType) == "function" then
        ZO_ScrollList_AddDataType(list, 1, "BasaToolsHelpSlashRow", 24, function(control, data)
            local cmd = Child(control, "Cmd")
            local desc = Child(control, "Desc")
            if cmd then
                cmd:SetText(data.cmd or "")
                cmd:SetColor(COL_INFO[1], COL_INFO[2], COL_INFO[3], 1)
                if BasaTools.BindTruncatedTooltip then
                    BasaTools.BindTruncatedTooltip(cmd)
                end
            end
            if desc then
                desc:SetText(data.desc or "")
                desc:SetColor(0.86, 0.86, 0.82, 1)
                if BasaTools.BindTruncatedTooltip then
                    BasaTools.BindTruncatedTooltip(desc)
                end
            end
        end)
        popupSlashListReady = true
    end
    if BasaTools.CommitScrollList then
        BasaTools.CommitScrollList(list, BuildSlashCommands(), 1, true)
    end
end

function BasaTools.HideHelp()
    local popup = rawget(_G, "BasaToolsHelpPopup")
    if not popup then
        return
    end
    local sm = rawget(_G, "SCENE_MANAGER")
    if helpTopLevelRegistered and sm and type(sm.HideTopLevel) == "function" then
        sm:HideTopLevel(popup)
    else
        popup:SetHidden(true)
    end
end

function BasaTools.ShowHelp(tabName)
    local spec = FindSpec(tabName) or CurrentSpec()
    local popup = rawget(_G, "BasaToolsHelpPopup")
    if popup then
        BindHelpPopupResize(popup)
        ApplyWindowTheme()
        local title = Child(popup, "Title")
        if title and title.SetText then
            local label = (spec and (spec.title or spec.id)) or tabName or "BasaTools"
            title:SetText(label .. " — Help")
        end
        local edit = Child(Child(popup, "BodyBackdrop"), "Edit")
        if edit then
            if edit.SetAllowMarkupType and ALLOW_MARKUP_TYPE_COLOR_ONLY then
                edit:SetAllowMarkupType(ALLOW_MARKUP_TYPE_COLOR_ONLY)
            end
            if edit.SetText then
                edit:SetText(FormatHelpPopupText(spec, tabName))
            end
            if edit.SetCursorPosition then
                edit:SetCursorPosition(0)
            end
        end
        RefreshPopupSlashList(popup)
        local sm = rawget(_G, "SCENE_MANAGER")
        if helpTopLevelRegistered and sm and type(sm.ShowTopLevel) == "function" then
            sm:ShowTopLevel(popup)
        else
            popup:SetHidden(false)
        end
        if popup.BringWindowToTop then
            popup:BringWindowToTop()
        end
        return
    end
    if spec and type(spec.onHelp) == "function" then
        spec.onHelp(spec.panelControl)
    end
end

function BasaTools_HelpIconEnter(ctrl)
    if not ctrl or type(ZO_Tooltips_ShowTextTooltip) ~= "function" then
        return
    end
    local spec = CurrentSpec()
    local title = (spec and (spec.title or spec.id)) or "BasaTools"
    local tip = (spec and spec.tooltip) or ""
    local msg = title .. (tip ~= "" and (": " .. tip) or "") .. "\nClick to open detailed help & slash commands."
    ZO_Tooltips_ShowTextTooltip(ctrl, BOTTOM, msg)
end

function BasaTools.RunWritMatch(op)
    if not (WritMatch and type(WritMatch.Run) == "function") then
        BasaTools.ClearOutput()
        BasaTools.AppendLine("WritMatch is not loaded.", RGB(COL_BAD))
        return
    end
    BasaTools.ClearOutput()
    BindSinks()
    ShowOutputChrome(true)
    WritMatch.Run(op)
end

function BasaTools.RunSalesRank(period)
    local sr = rawget(_G, "SalesRank")
    if not (sr and type(sr.Run) == "function") then
        BasaTools.ClearOutput()
        BasaTools.AppendLine("SalesRank is not loaded.", RGB(COL_BAD))
        return
    end
    BindSinks()
    sr.Run(period)
end

function BasaTools_SalesRankToggleCopy()
    local sr = rawget(_G, "SalesRank")
    if sr and type(sr.ToggleCopyView) == "function" then
        sr.ToggleCopyView()
    end
end

function BasaTools_SetTab(tabName)
    BasaTools.SetTab(tabName)
end

function BasaTools_ShowHelp(tabName)
    BasaTools.ShowHelp(tabName)
end

function BasaTools_RunWritMatch(op)
    BasaTools.RunWritMatch(op)
end

function BasaTools_RunSalesRank(period)
    BasaTools.RunSalesRank(period)
end

function BasaTools_ClearOutput()
    BasaTools.ClearOutput()
end

local function BindOutputChrome()
    if outputChromeBound then
        return
    end
    ConfigureOutputEdit(GetOutputEdit())
    outputChromeBound = true
end

local function ClampWindowGeom(w, h, left, top)
    local root = rawget(_G, "GuiRoot")
    local maxScreenW, maxScreenH = WIN_MAX_W, WIN_MAX_H
    if root and type(root.GetDimensions) == "function" then
        local rw, rh = root:GetDimensions()
        if type(rw) == "number" and rw > 0 and type(rh) == "number" and rh > 0 then
            maxScreenW = math.min(WIN_MAX_W, rw)
            maxScreenH = math.min(WIN_MAX_H, rh)
        end
    end
    w = math.max(WIN_MIN_W, math.min(maxScreenW, w or WIN_DEFAULT_W))
    h = math.max(WIN_MIN_H, math.min(maxScreenH, h or WIN_DEFAULT_H))
    if type(left) == "number" and type(top) == "number" then
        if root and type(root.GetDimensions) == "function" then
            local rw, rh = root:GetDimensions()
            if type(rw) == "number" and rw > 0 and type(rh) == "number" and rh > 0 then
                left = math.max(0, math.min(left, math.max(0, rw - w)))
                top = math.max(0, math.min(top, math.max(0, rh - h)))
            end
        end
    end
    return w, h, left, top
end

local function ApplyWindowSize()
    local win = GetWindow()
    if not win then
        return
    end
    if win.SetResizeHandleSize then
        win:SetResizeHandleSize(16)
    end
    if win.SetDimensionConstraints then
        win:SetDimensionConstraints(WIN_MIN_W, WIN_MIN_H, WIN_MAX_W, WIN_MAX_H)
    end
    local w, h, left, top = ClampWindowGeom(
        saved and saved.width or WIN_DEFAULT_W,
        saved and saved.height or WIN_DEFAULT_H,
        saved and saved.left,
        saved and saved.top
    )
    if win.SetDimensions then
        win:SetDimensions(w, h)
    end
    if type(left) == "number" and type(top) == "number" and win.ClearAnchors and win.SetAnchor then
        win:ClearAnchors()
        win:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, left, top)
    end
end

local function BindWindowResize()
    local win = GetWindow()
    if not win or not win.SetHandler then
        return
    end
    win:SetHandler("OnMoveStop", function(control)
        if saved then
            saved.left = control:GetLeft()
            saved.top = control:GetTop()
        end
    end)
    win:SetHandler("OnResizeStop", function(control)
        if saved then
            saved.width = control:GetWidth()
            saved.height = control:GetHeight()
            saved.left = control:GetLeft()
            saved.top = control:GetTop()
        end
        local spec = CurrentSpec()
        if spec and type(spec.onResize) == "function" then
            spec.onResize(spec.panelControl)
        end
    end)
end

local function StripColors(text)
    if type(text) ~= "string" then
        return ""
    end
    local s = string.gsub(text, "|c%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end

local function PrintChat(msg)
    local chatRouter = rawget(_G, "CHAT_ROUTER")
    if type(chatRouter) == "table" and type(chatRouter.AddSystemMessage) == "function" then
        chatRouter:AddSystemMessage(msg)
    elseif type(d) == "function" then
        d(msg)
    end
end

local function RecordTanethDebugMessage(message)
    if tanethCapturing and type(message) == "string" then
        local clean = StripColors(message)
        if #clean > 1800 then
            clean = string.sub(clean, 1, 1800) .. "... (truncated)"
        end
        tanethCapturedErrors[#tanethCapturedErrors + 1] = clean
    end
end

local function HandleTanethResultDialog(name)
    if name ~= "Taneth_Result" then
        return
    end
    tanethCapturing = false
    local capturedErrors = tanethCapturedErrors
    tanethCapturedErrors = {}

    local dialogs = rawget(_G, "ESO_Dialogs")
    local dialog = dialogs and dialogs[name]
    local rawText = dialog and dialog.mainText and dialog.mainText.text
    if type(rawText) ~= "string" then
        return
    end

    local cleanText = StripColors(rawText)
    local lines = {}
    for line in string.gmatch(cleanText .. "\n", "([^\n]*)\n") do
        lines[#lines + 1] = string.gsub(line, "%s+$", "")
    end

    local ts = (type(GetTimeStamp) == "function" and GetTimeStamp()) or 0
    local dt = ""
    if type(GetDateStringFromTimestamp) == "function" and type(GetTimeString) == "function" then
        dt = GetDateStringFromTimestamp(ts) .. " " .. GetTimeString()
    end

    if type(saved) == "table" then
        saved.tanethLastRun = {
            timestamp = ts,
            dateTime = dt,
            summary = cleanText,
            lines = lines,
            errors = capturedErrors,
        }
    end

    local logger = GetLogger()
    for i = 1, #lines do
        if lines[i] ~= "" then
            logger:Info("[Taneth] " .. lines[i])
        end
    end
    for i = 1, #capturedErrors do
        logger:Warn("[Taneth Error] " .. capturedErrors[i])
    end

    local currentSuite = nil
    local failedSuite = false
    local suiteCount = 0
    for i = 1, #lines do
        local line = lines[i]
        local okName = string.match(line, "^Results for suite '([^']+)':$")
        local failName = string.match(line, "^Failed to run suite '([^']+)':$")
        if okName then
            currentSuite = okName
            failedSuite = false
        elseif failName then
            currentSuite = failName
            failedSuite = true
            suiteCount = suiteCount + 1
        elseif failedSuite and line ~= "" then
            PrintChat(string.format("|cFF69B4[BasaTools]|r |cFF6655%s|r: %s", currentSuite or "Suite", line))
            failedSuite = false
        else
            local _, _, failures, errors = string.match(line, "^(%d+) successes / (%d+) pending / (%d+) failures / (%d+) errors")
            if failures and errors then
                local color = (tonumber(failures) == 0 and tonumber(errors) == 0) and "|c59D959" or "|cFF6655"
                PrintChat(string.format("|cFF69B4[BasaTools]|r %s%s|r: %s", color, currentSuite or "Suite", line))
                suiteCount = suiteCount + 1
            end
        end
    end

    PrintChat(string.format(
        "|cFF69B4[BasaTools]|r Taneth complete (%d suite(s)) — saved to BasaToolsSaved.tanethLastRun. Run /reloadui to flush to disk.",
        suiteCount
    ))
end

local TANETH_SUITE_REQUIREMENTS = {
    ["LibLootTracker"] = "LibLootTracker",
    ["BasaTools LootTrack"] = "LibLootTracker",
    ["PortAuthority"] = "PortAuthority",
    ["DungeonDash"] = "DungeonDash",
    ["MaterialWorld"] = "MaterialWorld",
}

local function GetAvailableTanethSuites()
    local available = {}
    for i = 1, #OUR_TANETH_SUITES do
        local suite = OUR_TANETH_SUITES[i]
        local reqGlobal = TANETH_SUITE_REQUIREMENTS[suite]
        if not reqGlobal or type(rawget(_G, reqGlobal)) == "table" then
            available[#available + 1] = suite
        end
    end
    return available
end

function BasaTools.RunTests(arg)
    local taneth = rawget(_G, "Taneth")
    if type(taneth) ~= "table" then
        PrintChat("|cFF69B4[BasaTools]|r Taneth is not loaded. Deploy with --with-tests to run unit tests.")
        return false
    end
    local trimmed = string.gsub(tostring(arg or ""), "^%s*(.-)%s*$", "%1")
    if trimmed == "" then
        local suites = GetAvailableTanethSuites()
        PrintChat(string.format("|cFF69B4[BasaTools]|r Running %d add-on Taneth suites...", #suites))
        taneth:RunTestSuites(suites)
        return true
    elseif string.lower(trimmed) == "all" then
        PrintChat("|cFF69B4[BasaTools]|r Running all registered Taneth suites...")
        taneth:RunAll()
        return true
    else
        PrintChat("|cFF69B4[BasaTools]|r Running Taneth suite '" .. trimmed .. "'...")
        taneth:RunTestSuite(trimmed)
        return true
    end
end

function BasaTools_RunTests(arg)
    return BasaTools.RunTests(arg)
end

local function InstallTanethRecorder()
    if tanethHooked then
        return
    end
    local taneth = rawget(_G, "Taneth")
    if type(taneth) ~= "table" then
        return
    end
    if type(taneth.IsExternal) == "function" and taneth.IsExternal() then
        return
    end
    if type(ZO_PreHook) ~= "function" then
        return
    end
    tanethHooked = true

    local function BeginCapture()
        tanethCapturedErrors = {}
        tanethCapturing = true
    end

    if type(taneth.RunAll) == "function" then
        ZO_PreHook(taneth, "RunAll", BeginCapture)
    end
    if type(taneth.RunTestSuite) == "function" then
        ZO_PreHook(taneth, "RunTestSuite", BeginCapture)
    end
    if type(taneth.RunTestSuites) == "function" then
        ZO_PreHook(taneth, "RunTestSuites", BeginCapture)
    end

    local chatRouter = rawget(_G, "CHAT_ROUTER")
    if type(chatRouter) == "table" and type(chatRouter.AddDebugMessage) == "function" then
        ZO_PreHook(chatRouter, "AddDebugMessage", function(_, message)
            RecordTanethDebugMessage(message)
        end)
    end

    if type(rawget(_G, "ZO_Dialogs_ShowPlatformDialog")) == "function" then
        ZO_PreHook("ZO_Dialogs_ShowPlatformDialog", function(name)
            HandleTanethResultDialog(name)
        end)
    end

    if SLASH_COMMANDS then
        SLASH_COMMANDS["/bttest"] = function(arg)
            BasaTools.RunTests(arg)
        end
    end
end

local function Initialize()
    local defaults = {
        lastTab = "UITweaks",
        width = WIN_DEFAULT_W,
        height = WIN_DEFAULT_H,
        theme = {
            preset = "basa-pink-slate",
            colors = {},
            opacity = nil,
        },
        uiTweaks = {
            writVoucherOverlay = false,
            floatingIcon = false,
            freeCursorOnShow = false,
        },
        iconPos = { x = 80, y = 180 },
        lootTrack = {
            enabled = true,
            chatOutput = true,
            view = "log",
            sortKey = "time",
            sortAsc = false,
        },
    }
    local profile = nil
    if type(GetWorldName) == "function" then
        local world = GetWorldName()
        if type(world) == "string" and world ~= "" then
            profile = world
        end
    end
    local displayName = nil
    if type(GetDisplayName) == "function" then
        local name = GetDisplayName()
        if type(name) == "string" and name ~= "" then
            displayName = name
        end
    end
    if ZO_SavedVars and type(ZO_SavedVars.NewAccountWide) == "function" and type(GetDisplayName) == "function" then
        saved = ZO_SavedVars:NewAccountWide("BasaToolsSaved", 2, nil, defaults, profile, displayName)
    else
        saved = defaults
    end

    for i = 1, #registeredTabs do
        local spec = registeredTabs[i]
        if type(spec.onInit) == "function" then
            spec.onInit(saved)
        end
    end

    local win = GetWindow()
    local sm = rawget(_G, "SCENE_MANAGER")
    if win then
        if sm and type(sm.RegisterTopLevel) == "function" and not winTopLevelRegistered then
            sm:RegisterTopLevel(win, false)
            winTopLevelRegistered = true
        end
        ApplyWindowSize()
        BindWindowResize()
        RaiseHeaderChrome()
        BindOutputChrome()
        ApplyWindowTheme()
        if BasaTools.RegisterThemeListener then
            BasaTools.RegisterThemeListener(ApplyWindowTheme)
        end
        if win.SetHandler then
            local enteredFreeCursor = false
            local function IsDescendantOf(ctrl, ancestor)
                while ctrl do
                    if ctrl == ancestor then
                        return true
                    end
                    ctrl = ctrl.GetParent and ctrl:GetParent() or nil
                end
                return false
            end
            win:SetHandler("OnShow", function()
                enteredFreeCursor = false
                if not winTopLevelRegistered
                    and saved and saved.uiTweaks and saved.uiTweaks.freeCursorOnShow
                    and type(SetGameCameraUIMode) == "function"
                    and (type(IsGameCameraUIModeActive) ~= "function" or not IsGameCameraUIModeActive()) then
                    SetGameCameraUIMode(true)
                    enteredFreeCursor = true
                end
                BindSinks()
                RefreshTabs()
                BindOutputChrome()
                ApplyWindowTheme()
            end)
            win:SetHandler("OnHide", function()
                UnbindSinks()
                if WINDOW_MANAGER and WINDOW_MANAGER.GetFocusControl then
                    local focusCtrl = WINDOW_MANAGER:GetFocusControl()
                    if focusCtrl and IsDescendantOf(focusCtrl, win) and focusCtrl.LoseFocus then
                        focusCtrl:LoseFocus()
                    end
                end
                if enteredFreeCursor then
                    enteredFreeCursor = false
                    if not winTopLevelRegistered then
                        local hudActive = (HUD_SCENE and HUD_SCENE.IsShowing and HUD_SCENE:IsShowing())
                            or (SCENE_MANAGER and SCENE_MANAGER.IsShowing and SCENE_MANAGER:IsShowing("hud"))
                        if hudActive and type(SetGameCameraUIMode) == "function" then
                            SetGameCameraUIMode(false)
                        end
                    end
                end
            end)
        end
        RefreshTabs()
    end

    local popup = rawget(_G, "BasaToolsHelpPopup")
    if popup and sm and type(sm.RegisterTopLevel) == "function" and not helpTopLevelRegistered then
        sm:RegisterTopLevel(popup, false)
        helpTopLevelRegistered = true
    end

    if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent and rawget(_G, "EVENT_SCREEN_RESIZED") ~= nil then
        EVENT_MANAGER:RegisterForEvent(ADDON_NAME .. "WinResize", EVENT_SCREEN_RESIZED, function()
            ApplyWindowSize()
        end)
    end

    if SLASH_COMMANDS then
        SLASH_COMMANDS["/basatools"] = function()
            BasaTools.Toggle()
        end
    end

    if type(ZO_CreateStringId) == "function" then
        ZO_CreateStringId(
            "SI_BINDING_CATEGORY_BASATOOLS",
            string.format("|c%sBasaTools|r", BasaTools.BRAND_COLOR_HEX or "FF69B4")
        )
        ZO_CreateStringId("SI_BINDING_NAME_BASATOOLS_TOGGLE", "Toggle BasaTools")
    end

    if type(BasaTools.ApplyBrandTitleStyling) == "function" then
        BasaTools.ApplyBrandTitleStyling()
    end

    InstallTanethRecorder()
    ReportMissingOptionals()
    GetLogger():Info("loaded")
end

BasaTools._test = {
    BuildTabs = BuildTabs,
    RefreshTabs = RefreshTabs,
    LayoutTabs = LayoutTabs,
    InferColor = InferColor,
    SanitizeForPanel = SanitizeForPanel,
    FormatHelpPopupText = FormatHelpPopupText,
    BuildSlashCommands = BuildSlashCommands,
    StripColors = StripColors,
    RecordTanethDebugMessage = RecordTanethDebugMessage,
    HandleTanethResultDialog = HandleTanethResultDialog,
    GetOurTanethSuites = function()
        return OUR_TANETH_SUITES
    end,
    GetAvailableTanethSuites = GetAvailableTanethSuites,
    GetTanethCaptureState = function()
        return tanethCapturing, tanethCapturedErrors
    end,
    SetTanethCaptureState = function(capturing, errors)
        tanethCapturing = capturing and true or false
        tanethCapturedErrors = errors or {}
    end,
    SetSaved = function(s)
        saved = s
    end,
    SetRegisteredTabs = function(t)
        registeredTabs = t
    end,
    GetRegisteredTabs = function()
        return registeredTabs
    end,
    ApplyWindowTheme = ApplyWindowTheme,
    ClampWindowGeom = ClampWindowGeom,
    SetTopLevelRegistered = function(winReg, helpReg)
        winTopLevelRegistered = winReg and true or false
        helpTopLevelRegistered = helpReg and true or false
    end,
    SnapshotState = function()
        return {
            saved = saved,
            registeredTabs = registeredTabs,
            outputLines = outputLines,
            tanethCapturing = tanethCapturing,
            tanethCapturedErrors = tanethCapturedErrors,
            winTopLevelRegistered = winTopLevelRegistered,
            helpTopLevelRegistered = helpTopLevelRegistered,
            sidebarChrome = sidebarChrome,
            hoveredTabId = hoveredTabId,
        }
    end,
    RestoreState = function(snap)
        saved = snap.saved
        registeredTabs = snap.registeredTabs
        outputLines = snap.outputLines
        tanethCapturing = snap.tanethCapturing
        tanethCapturedErrors = snap.tanethCapturedErrors
        winTopLevelRegistered = snap.winTopLevelRegistered or false
        helpTopLevelRegistered = snap.helpTopLevelRegistered or false
        sidebarChrome = snap.sidebarChrome or { toolsHeader = nil, addonsSep = nil, addonsHeader = nil }
        hoveredTabId = snap.hoveredTabId
    end,
}

if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, function(_, addonName)
        if addonName == ADDON_NAME then
            Initialize()
            EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)
        end
    end)
end
