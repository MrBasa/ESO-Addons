LTT = LTT or {}
LTT.name = "BasaTools"
LTT.version = "2.0.0"
LTT.addOnVersion = 2000
LTT.Enabled = true
LTT.ChatOutputEnabled = true
LTT.SessionLogText = {}
LTT.TableRows = {}

LTT.SortConfig = {
    column = "time",
    ascending = false,
}

local saved = nil
local boundPanel = nil
local panelBound = false
local listTypesReady = false
local sortHeaderGroup = nil
local currentView = "log"
local callbacksRegistered = false

local HEADER_SPECS = {
    { child = "Item", key = "item", label = "Item", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "Qty", key = "qty", label = "Qty", align = TEXT_ALIGN_RIGHT, dir = ZO_SORT_ORDER_DOWN },
    { child = "Cat", key = "cat", label = "Cat", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "SourceName", key = "sourceName", label = "From", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "SourceType", key = "sourceType", label = "Source", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "Time", key = "time", label = "Time", align = TEXT_ALIGN_RIGHT, dir = ZO_SORT_ORDER_DOWN },
}

local SORT_KEYS = {
    time = true,
    cat = true,
    sourceType = true,
    subSourceType = true,
    sourceName = true,
    qty = true,
    stolen = true,
    item = true,
}

local themeListenerBound = false

local SOURCE_COLORS = nil
local DEFAULT_ROW_COLOR = { 0.88, 0.85, 0.76 }
local STOLEN_TREASURE_COLOR = { 0.95, 0.30, 0.30 }
local STOLEN_OWNED_COLOR = { 1.0, 0.45, 0.40 }
local STOLEN_OTHER_COLOR = { 0.88, 0.35, 0.45 }

local function InitSourceColors()
    if SOURCE_COLORS then return end
    local ST = LibLootTracker and LibLootTracker.SOURCE_TYPE
    if not ST then return end
    SOURCE_COLORS = {
        [ST.CONTAINER] = { 0.93, 0.86, 0.55 },
        [ST.QUEST_REWARD] = { 0.93, 0.86, 0.55 },
        [ST.MAIL] = { 0.72, 0.68, 0.98 },
        [ST.RESOURCE_NODE] = { 0.35, 0.85, 0.35 },
        [ST.FISHING] = { 0.35, 0.85, 0.35 },
        [ST.WORLD_LOOT] = { 0.88, 0.85, 0.76 },
        [ST.TREASURE] = { 1.0, 0.68, 0.28 },
        [ST.PICKPOCKET] = STOLEN_OTHER_COLOR,
        [ST.CORPSE] = { 0.86, 0.58, 0.62 },
        [ST.UNKNOWN] = { 0.65, 0.65, 0.65 },
    }
end

function LTT.GetSourceColor(sourceType, subSourceType, isStolen)
    InitSourceColors()
    local ST = LibLootTracker and LibLootTracker.SOURCE_TYPE
    local SST = LibLootTracker and LibLootTracker.SUB_SOURCE_TYPE
    if isStolen then
        if ST and sourceType == ST.TREASURE then
            return STOLEN_TREASURE_COLOR[1], STOLEN_TREASURE_COLOR[2], STOLEN_TREASURE_COLOR[3]
        end
        if SST and subSourceType == SST.OWNED_CONTAINER then
            return STOLEN_OWNED_COLOR[1], STOLEN_OWNED_COLOR[2], STOLEN_OWNED_COLOR[3]
        end
        return STOLEN_OTHER_COLOR[1], STOLEN_OTHER_COLOR[2], STOLEN_OTHER_COLOR[3]
    end
    if SST and subSourceType == SST.HIRELING_MAIL then
        return 0.55, 0.82, 0.98
    end
    if SST and subSourceType == SST.WORLD_CONTAINER then
        return 0.88, 0.85, 0.76
    end
    local c = SOURCE_COLORS and SOURCE_COLORS[sourceType]
    if c then
        return c[1], c[2], c[3]
    end
    return DEFAULT_ROW_COLOR[1], DEFAULT_ROW_COLOR[2], DEFAULT_ROW_COLOR[3]
end

local function Child(parent, name)
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

local function Colorize(text, hex)
    return string.format("|c%s%s|r", hex, text)
end

local function EscapePipes(text)
    return (tostring(text or ""):gsub("|", "||"))
end

local function ResolveItemIcon(rawLink, itemCategory)
    if type(rawLink) == "string" and rawLink ~= "" and type(GetItemLinkIcon) == "function" then
        local tex = GetItemLinkIcon(rawLink)
        if type(tex) == "string" and tex ~= "" then
            return tex
        end
    end
    if LibLootTracker and LibLootTracker.ITEM_CATEGORY and itemCategory == LibLootTracker.ITEM_CATEGORY.CURRENCY then
        return "EsoUI/Art/Currency/currency_gold.dds"
    end
    return "EsoUI/Art/Icons/icon_missing.dds"
end

local function GetLogEdit()
    if not boundPanel then return nil end
    local logPane = Child(boundPanel, "LogPane")
    local backdrop = Child(logPane, "Backdrop")
    return Child(backdrop, "Edit")
end

local function GetTableControls()
    if not boundPanel then return nil, nil end
    local tablePane = Child(boundPanel, "TablePane")
    local backdrop = Child(tablePane, "ListBackdrop")
    return Child(backdrop, "List"), Child(backdrop, "Headers")
end

local function HideTooltip()
    if ItemTooltip and type(ClearTooltip) == "function" then
        ClearTooltip(ItemTooltip)
    end
end

local function IsValidItemLink(link)
    return type(link) == "string" and link:match("^|H%d+:[^|]+|h") ~= nil
end

local function ShowItemTooltip(control, link)
    if not control or not IsValidItemLink(link) or not ItemTooltip then
        return
    end
    if type(InitializeTooltip) == "function" then
        InitializeTooltip(ItemTooltip, control, LEFT, 0, 0, RIGHT)
    end
    if ItemTooltip.SetLink then
        ItemTooltip:SetLink(link)
    end
end
LTT.ShowItemTooltip = ShowItemTooltip

function LTT.Debug(msg)
    if LTT.ChatOutputEnabled and CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
        CHAT_ROUTER:AddSystemMessage("|cFF00FF[LTT Debug]|r " .. tostring(msg))
    end
    LTT.AddDebugLog(msg)
end

local MAX_SESSION_LOG_LINES = 2000

local function AppendSessionLogLine(line)
    table.insert(LTT.SessionLogText, line)
    if #LTT.SessionLogText > MAX_SESSION_LOG_LINES then
        table.remove(LTT.SessionLogText, 1)
    end
end

function LTT.AddLog(sourceType, subSourceType, sourceName, itemName, quantity, itemCategory, isStolen, rawLink)
    local stolenTag = isStolen and "[Stolen] " or ""
    local timestamp = GetTimeString()
    local sub = (subSourceType and subSourceType ~= "") and subSourceType or sourceType
    local sourceLabel = (sub ~= sourceType) and string.format("%s/%s", tostring(sourceType), tostring(sub)) or tostring(sourceType)

    -- Colored Chat Output (avoid bare single '|' separators; unescaped '|' corrupts subsequent |c color codes in chat)
    if LTT.ChatOutputEnabled and CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
        local itemText = string.format("%sx %s", tostring(quantity), EscapePipes(itemName))
        local chatMsg = string.format("%s %s - Source: %s %s - Item: %s%s",
            Colorize("[LTT]", "00FFFF"),
            Colorize(EscapePipes(itemCategory), "FFA500"),
            Colorize("[" .. EscapePipes(sourceLabel) .. "]", "FFFF00"),
            EscapePipes(sourceName),
            stolenTag,
            Colorize(itemText, "00FF00")
        )
        CHAT_ROUTER:AddSystemMessage(chatMsg)
    end

    local plainMsg = string.format("[%s] [LTT] %s | Source: [%s] %s | Item: %s%sx %s | LINK: %s", timestamp, itemCategory,
        sourceLabel, sourceName, stolenTag, quantity, itemName, tostring(rawLink))
    AppendSessionLogLine(plainMsg)

    table.insert(LTT.TableRows, {
        time = timestamp,
        cat = itemCategory,
        sourceType = sourceType,
        subSourceType = sub,
        sourceName = sourceName,
        qty = tonumber(quantity) or 0,
        isStolen = isStolen == true,
        item = tostring(itemName or ""),
        itemLink = type(rawLink) == "string" and rawLink or "",
        icon = ResolveItemIcon(rawLink, itemCategory),
        rawTime = GetGameTimeMilliseconds(),
    })

    if boundPanel and not boundPanel:IsHidden() then
        if currentView == "log" then
            LTT.RefreshLogView()
        else
            LTT.RefreshTableView()
        end
    end
end

function LTT.AddDebugLog(msg)
    local timestamp = GetTimeString()
    local line = string.format("[%s] [LTT Debug] %s", timestamp, tostring(msg))
    AppendSessionLogLine(line)

    if boundPanel and not boundPanel:IsHidden() and currentView == "log" then
        LTT.RefreshLogView()
    end
end

function LTT.RefreshLogView()
    local editBox = GetLogEdit()
    if not editBox then return end
    local lines = {}
    local totalBytes = 0
    local maxBytes = 35000
    local minIdx = math.max(1, #LTT.SessionLogText - 1000)

    for i = #LTT.SessionLogText, minIdx, -1 do
        local line = LTT.SessionLogText[i]
        local nextBytes = totalBytes + #line + 1
        if nextBytes > maxBytes and #lines > 0 then
            break
        end
        totalBytes = nextBytes
        table.insert(lines, line)
    end

    local ordered = {}
    for i = #lines, 1, -1 do
        table.insert(ordered, lines[i])
    end

    editBox:SetText(table.concat(ordered, "\n"))
end

local function SortTableData()
    local col = LTT.SortConfig.column
    local asc = LTT.SortConfig.ascending

    table.sort(LTT.TableRows, function(a, b)
        local valA = a[col]
        local valB = b[col]

        if col == "time" then
            valA = a.rawTime or 0
            valB = b.rawTime or 0
        elseif col == "qty" then
            valA = tonumber(a.qty) or 0
            valB = tonumber(b.qty) or 0
        elseif col == "stolen" then
            valA = a.isStolen and 1 or 0
            valB = b.isStolen and 1 or 0
        else
            valA = string.lower(tostring(valA or ""))
            valB = string.lower(tostring(valB or ""))
        end

        if valA == valB then
            return (a.rawTime or 0) < (b.rawTime or 0)
        end
        if asc then
            return valA < valB
        end
        return valA > valB
    end)
end

local function SetRowLabel(control, childName, text, r, g, b)
    local lbl = Child(control, childName)
    if lbl then
        lbl:SetText(text)
        lbl:SetColor(r, g, b, 1)
    end
end

local function ApplyTabButtonState(btn, active)
    if not btn then
        return
    end
    local lbl = Child(btn, "Label")
    local line = Child(btn, "Underline")
    local t = BasaTools and BasaTools.GetTheme and BasaTools.GetTheme() or nil
    local ar, ag, ab = 1, 0.41, 0.71
    if t and BasaTools.HexToRGB then
        ar, ag, ab = BasaTools.HexToRGB(t.accent)
    end
    if lbl and lbl.SetColor then
        if active then
            lbl:SetColor(1, 1, 1, 1)
        else
            lbl:SetColor(0.56, 0.58, 0.67, 1)
        end
    end
    if line and line.SetColor then
        line:SetColor(ar, ag, ab, active and 1 or 0)
    end
end

local function UpdateTabChrome()
    if not boundPanel then
        return
    end
    local tabLog = Child(boundPanel, "TabLog")
    local tabTable = Child(boundPanel, "TabTable")
    local tableLbl = Child(tabTable, "Label")
    if tableLbl and tableLbl.SetText then
        tableLbl:SetText(string.format("Data Table (%d)", #LTT.TableRows))
    end
    ApplyTabButtonState(tabLog, currentView == "log")
    ApplyTabButtonState(tabTable, currentView == "table")
end

local function ApplyLootTrackTheme()
    if not boundPanel or not BasaTools or not BasaTools.ApplyBackdropStyle then
        return
    end
    local t = BasaTools.GetTheme and BasaTools.GetTheme() or nil
    local logPane = Child(boundPanel, "LogPane")
    BasaTools.ApplyBackdropStyle(Child(logPane, "Backdrop"), "card", t)
    local tablePane = Child(boundPanel, "TablePane")
    local listBd = Child(tablePane, "ListBackdrop")
    BasaTools.ApplyBackdropStyle(listBd, "card", t)
    local tabDiv = Child(boundPanel, "TabDivider")
    local hdrDiv = Child(listBd, "HeaderDivider")
    if t and BasaTools.HexToRGB then
        local br, bg, bb = BasaTools.HexToRGB(t.border)
        if tabDiv and tabDiv.SetColor then tabDiv:SetColor(br, bg, bb, 0.70) end
        if hdrDiv and hdrDiv.SetColor then hdrDiv:SetColor(br, bg, bb, 0.70) end
    end
    UpdateTabChrome()
end

local function SetupRowCallback(control, data)
    local icon = Child(control, "Icon")
    local stolenIcon = Child(control, "StolenIcon")
    local highlight = Child(control, "Highlight")
    local divider = Child(control, "RowDivider")

    if divider then
        if divider.SetColor then divider:SetColor(1, 1, 1, 0.10) end
        if divider.SetAlpha then divider:SetAlpha(0.10) end
        divider:SetHidden(false)
    end
    if highlight and highlight.SetAlpha then
        highlight:SetAlpha(0)
    end
    if stolenIcon then
        if data.isStolen then
            if stolenIcon.SetColor then stolenIcon:SetColor(0.98, 0.36, 0.36, 1) end
            stolenIcon:SetHidden(false)
            if stolenIcon.SetMouseEnabled then stolenIcon:SetMouseEnabled(true) end
            if stolenIcon.SetHandler then
                stolenIcon:SetHandler("OnMouseEnter", function(self)
                    if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                        ZO_Tooltips_ShowTextTooltip(self, TOP, "Stolen item")
                    end
                end)
                stolenIcon:SetHandler("OnMouseExit", function()
                    if type(ZO_Tooltips_HideTextTooltip) == "function" then
                        ZO_Tooltips_HideTextTooltip()
                    end
                end)
            end
        else
            stolenIcon:SetHidden(true)
        end
    end
    if icon then
        if type(data.icon) == "string" and data.icon ~= "" then
            icon:SetTexture(data.icon)
            icon:SetHidden(false)
        else
            icon:SetHidden(true)
        end
    end
    local r, g, b = LTT.GetSourceColor(data.sourceType, data.subSourceType, data.isStolen)
    SetRowLabel(control, "Time", data.time or "", r, g, b)
    SetRowLabel(control, "Cat", data.cat or "", r, g, b)
    SetRowLabel(control, "SourceType", data.sourceType or "", r, g, b)
    SetRowLabel(control, "SourceName", data.sourceName or "", r, g, b)
    SetRowLabel(control, "Qty", tostring(data.qty or ""), r, g, b)
    SetRowLabel(control, "Item", data.item or "", r, g, b)

    if control.SetHandler then
        control:SetHandler("OnMouseEnter", function(self)
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0.08) end
            ShowItemTooltip(self, data.itemLink)
        end)
        control:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0) end
            HideTooltip()
        end)
    end
    local function BindCellTooltip(childName)
        local cell = Child(control, childName)
        if not cell or not cell.SetHandler then
            return
        end
        if cell.SetMouseEnabled then
            cell:SetMouseEnabled(true)
        end
        cell:SetHandler("OnMouseEnter", function(self)
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0.08) end
            if self.WasTruncated and self:WasTruncated() and self.GetText then
                local text = self:GetText()
                if type(text) == "string" and text ~= "" and type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    ZO_Tooltips_ShowTextTooltip(self, TOP, text)
                    return
                end
            end
            ShowItemTooltip(control, data.itemLink)
        end)
        cell:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0) end
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
            HideTooltip()
        end)
    end
    BindCellTooltip("Time")
    BindCellTooltip("Cat")
    BindCellTooltip("SourceType")
    BindCellTooltip("SourceName")
    BindCellTooltip("Item")
end
LTT.SetupRow = SetupRowCallback

local function EnsureListTypes(list)
    if listTypesReady or not list or type(ZO_ScrollList_AddDataType) ~= "function" then
        return
    end
    ZO_ScrollList_AddDataType(list, 1, "LootTrackRow", 28, SetupRowCallback)
    listTypesReady = true
end

function LTT.RefreshTableView()
    local list = GetTableControls()
    if not list or type(ZO_ScrollList_Clear) ~= "function" then return end
    EnsureListTypes(list)
    SortTableData()

    ZO_ScrollList_Clear(list)
    local scrollData = ZO_ScrollList_GetDataList(list)

    for i = 1, #LTT.TableRows do
        local row = LTT.TableRows[i]
        table.insert(scrollData, ZO_ScrollList_CreateDataEntry(1, row))
    end

    ZO_ScrollList_Commit(list)
    UpdateTabChrome()
end

local function OnSortHeaderClicked(key, order)
    if type(key) ~= "string" or not SORT_KEYS[key] then
        return
    end
    LTT.SortConfig.column = key
    LTT.SortConfig.ascending = (order == ZO_SORT_ORDER_UP)
    if saved then
        saved.sortKey = LTT.SortConfig.column
        saved.sortAsc = LTT.SortConfig.ascending
    end
    LTT.RefreshTableView()
end

local function BindSortHeaders()
    if sortHeaderGroup then return end
    local _, headers = GetTableControls()
    if not headers or type(ZO_SortHeader_Initialize) ~= "function" or type(ZO_SortHeaderGroup) ~= "table" then
        return
    end
    for i = 1, #HEADER_SPECS do
        local spec = HEADER_SPECS[i]
        local control = Child(headers, spec.child)
        if control then
            ZO_SortHeader_Initialize(control, spec.label, spec.key, spec.dir, spec.align, "ZoFontGameBold")
        end
    end
    sortHeaderGroup = ZO_SortHeaderGroup:New(headers, true)
    local clicked = ZO_SortHeaderGroup.HEADER_CLICKED or "HeaderClicked"
    sortHeaderGroup:RegisterCallback(clicked, OnSortHeaderClicked)
    if sortHeaderGroup.AddHeadersFromContainer then
        sortHeaderGroup:AddHeadersFromContainer()
    else
        for i = 1, #HEADER_SPECS do
            local control = Child(headers, HEADER_SPECS[i].child)
            if control then
                sortHeaderGroup:AddHeader(control)
            end
        end
    end
    local suppress = ZO_SortHeaderGroup.SUPPRESS_CALLBACKS
    if sortHeaderGroup.SelectHeaderByKey then
        local order = LTT.SortConfig.ascending and ZO_SORT_ORDER_UP or ZO_SORT_ORDER_DOWN
        sortHeaderGroup:SelectHeaderByKey(LTT.SortConfig.column, suppress, true, order)
    end
end

function LTT.SetView(view)
    currentView = (view == "table") and "table" or "log"
    if saved then
        saved.view = currentView
    end
    if not boundPanel then return end
    local logPane = Child(boundPanel, "LogPane")
    local tablePane = Child(boundPanel, "TablePane")
    if logPane then logPane:SetHidden(currentView ~= "log") end
    if tablePane then tablePane:SetHidden(currentView ~= "table") end
    UpdateTabChrome()
    if currentView == "log" then
        LTT.RefreshLogView()
    else
        LTT.RefreshTableView()
    end
end

function LTT.Clear()
    LTT.SessionLogText = {}
    LTT.TableRows = {}
    LTT.RefreshLogView()
    LTT.RefreshTableView()
end

function LTT.GetHelpEntries()
    return {
        intro = {
            { text = "LootTrack v" .. LTT.version .. " (LibLootTracker v" .. (LibLootTracker and tostring(LibLootTracker.version) or "?") .. ")" },
            { text = "Live diagnostic trace and sortable table for every event emitted by LibLootTracker." },
            { text = "Stolen items display a dedicated red hand icon before the item name so long names truncate cleanly without overlap." },
        },
        rows = {
            { action = "Open Tab", slash = "/ltt  |  /loottrack", effect = "Open LootTrack raw log & sortable data table" },
        },
    }
end

function LTT.ShowHelp()
    LTT.SetView("log")
    local editBox = GetLogEdit()
    if not editBox then return end
    local helpLines = {
        "LootTrack v" .. LTT.version .. " (LibLootTracker v" .. (LibLootTracker and tostring(LibLootTracker.version) or "?") .. ")",
        "",
        "Controls:",
        "  Enable Tracking - Toggle live LibLootTracker event capture on/off.",
        "  Chat Output     - Mirror [LTT] and [LTT Debug] lines to system chat.",
        "  Raw Text Log    - Copyable chronological trace of all loot & debug lines.",
        "  Data Table      - Sortable table with item icons, stolen icon, and tooltips.",
        "  Clear           - Wipe the current session log and table.",
        "",
        "Slash commands: /ltt or /loottrack opens this tab.",
    }
    editBox:SetText(table.concat(helpLines, "\n"))
end

function LTT_SetView(view)
    LTT.SetView(view)
end

function LTT_Clear()
    LTT.Clear()
end

local function OnLibLootReceived(payload)
    if not LTT.Enabled or type(payload) ~= "table" then return end
    LTT.AddLog(
        payload.sourceType,
        payload.subSourceType,
        payload.sourceName,
        payload.itemName,
        payload.quantity,
        payload.itemCategory,
        payload.isStolen,
        payload.itemLink
    )
end

local function OnLibDebug(msg)
    if not LTT.Enabled then return end
    LTT.Debug(msg)
end

function LTT.SetEnabled(enabled)
    LTT.Enabled = enabled and true or false
    if saved then
        saved.enabled = LTT.Enabled
    end
    if not LibLootTracker then return end
    if LTT.Enabled then
        LibLootTracker:SetDebugMode(true)
        if not callbacksRegistered then
            LibLootTracker:RegisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, OnLibLootReceived)
            LibLootTracker:RegisterCallback(LibLootTracker.EVENT.DEBUG, OnLibDebug)
            callbacksRegistered = true
        end
    else
        if callbacksRegistered then
            LibLootTracker:UnregisterCallback(LibLootTracker.EVENT.LOOT_RECEIVED, OnLibLootReceived)
            LibLootTracker:UnregisterCallback(LibLootTracker.EVENT.DEBUG, OnLibDebug)
            callbacksRegistered = false
        end
    end
end

local function BindChecks(panel)
    if not panel or not BasaTools or type(BasaTools.BindCheck) ~= "function" then
        return
    end
    BasaTools.BindCheck(
        Child(panel, "CheckEnable"),
        "Enable Tracking",
        "Capture LibLootTracker loot and debug events into LootTrack.",
        function()
            return LTT.Enabled
        end,
        function(checked)
            LTT.SetEnabled(checked)
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckChat"),
        "Chat Output",
        "Print [LTT] and [LTT Debug] lines to chat.",
        function()
            return LTT.ChatOutputEnabled
        end,
        function(checked)
            LTT.ChatOutputEnabled = checked and true or false
            if saved then
                saved.chatOutput = LTT.ChatOutputEnabled
            end
        end
    )
end

function LTT.BindPanel(panel)
    if panel then
        boundPanel = panel
    end
    if not boundPanel then return end
    panelBound = true
    BindChecks(boundPanel)
    BindSortHeaders()
    ApplyLootTrackTheme()
    if not themeListenerBound and BasaTools and BasaTools.RegisterThemeListener then
        themeListenerBound = true
        BasaTools.RegisterThemeListener(ApplyLootTrackTheme)
    end
    LTT.SetView(currentView)
end

function LTT.OnPanelShown(panel)
    if not panelBound then
        LTT.BindPanel(panel)
    else
        BindChecks(panel or boundPanel)
        LTT.SetView(currentView)
    end
end

function LTT.OnPanelResized(panel)
    if panel then
        boundPanel = panel
    end
    if currentView ~= "table" then return end
    local list = GetTableControls()
    if not list then return end
    if type(ZO_ScrollList_SetHeight) == "function" and list.GetHeight then
        ZO_ScrollList_SetHeight(list, list:GetHeight())
    end
    if type(ZO_ScrollList_Commit) == "function" then
        ZO_ScrollList_Commit(list)
    end
end

local function ToggleLootTrackTab()
    if BasaTools and type(BasaTools.Show) == "function" and type(BasaTools.SetTab) == "function" then
        BasaTools.Show()
        BasaTools.SetTab("LootTrackTest")
    end
end

if SLASH_COMMANDS then
    SLASH_COMMANDS["/ltt"] = ToggleLootTrackTab
    SLASH_COMMANDS["/loottrack"] = ToggleLootTrackTab
end

local function LootTrackSavedTable(rootSaved)
    if type(rootSaved) ~= "table" then
        return nil
    end
    if type(rootSaved.lootTrack) ~= "table" then
        rootSaved.lootTrack = {
            enabled = true,
            chatOutput = true,
            view = "log",
            sortKey = "time",
            sortAsc = false,
        }
    end
    return rootSaved.lootTrack
end

function LTT.Initialize(rootSaved)
    saved = LootTrackSavedTable(rootSaved)
    if saved then
        LTT.Enabled = saved.enabled ~= false
        LTT.ChatOutputEnabled = saved.chatOutput ~= false
        currentView = (saved.view == "table") and "table" or "log"
        if type(saved.sortKey) == "string" and SORT_KEYS[saved.sortKey] then
            LTT.SortConfig.column = saved.sortKey
        end
        if saved.sortAsc ~= nil then
            LTT.SortConfig.ascending = saved.sortAsc and true or false
        end
    end

    if type(rawget(_G, "LibLootTracker")) ~= "table" then
        return
    end

    LTT.SetEnabled(LTT.Enabled)

    if type(zo_callLater) == "function" then
        zo_callLater(function()
            if not LTT.Enabled then return end
            local apiVer = type(GetAPIVersion) == "function" and tostring(GetAPIVersion()) or "unknown"
            LTT.Debug(string.format("Startup: %s v%s (AddOnVersion %d, API %s, LibLootTracker v%s)",
                LTT.name, LTT.version, LTT.addOnVersion, apiVer,
                LibLootTracker and tostring(LibLootTracker.version) or "missing"))
            if LTT.ChatOutputEnabled and CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
                CHAT_ROUTER:AddSystemMessage(string.format("|c00FFFF[LTT]|r v%s Addon Loaded & Router Active.", LTT.version))
            end
        end, 2000)
    end
end

LTT._test = {
    SnapshotPanel = function()
        return {
            boundPanel = boundPanel,
            currentView = currentView,
            saved = saved,
            callbacksRegistered = callbacksRegistered,
        }
    end,
    RestorePanel = function(snap)
        if type(snap) ~= "table" then return end
        boundPanel = snap.boundPanel
        currentView = snap.currentView
        saved = snap.saved
        if snap.callbacksRegistered ~= nil then
            callbacksRegistered = snap.callbacksRegistered
        end
    end,
}

BasaTools = BasaTools or {}
if type(BasaTools.RegisterTab) == "function" then
    BasaTools.RegisterTab({
        id = "LootTrackTest",
        title = "LootTrack",
        tooltip = "Live LibLootTracker debug log and loot table.",
        texture = "EsoUI/Art/Journal/journal_tabIcon_cadwell_up.dds",
        panelTemplate = "LootTrackTestPanel",
        usesOutput = false,
        fillPanel = true,
        available = function()
            return type(rawget(_G, "LibLootTracker")) == "table"
        end,
        onInit = function(rootSaved)
            LTT.Initialize(rootSaved)
        end,
        buildPanel = function(panel)
            LTT.BindPanel(panel)
        end,
        onShown = function(panel)
            LTT.OnPanelShown(panel)
        end,
        onResize = function(panel)
            LTT.OnPanelResized(panel)
        end,
        onHelp = function()
            LTT.ShowHelp()
        end,
        getHelp = function()
            local e = LTT.GetHelpEntries()
            local lines = {}
            for i = 1, #e.intro do
                lines[#lines + 1] = e.intro[i].text
            end
            return table.concat(lines, "\n")
        end,
    })
end
