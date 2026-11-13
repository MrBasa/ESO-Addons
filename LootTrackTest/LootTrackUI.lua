LTT = LTT or {}
LTT.SessionLogText = {}
LTT.TableRows = {}

LTT.SortConfig = {
    column = "time",
    ascending = false
}

local function Colorize(text, hex)
    return string.format("|c%s%s|r", hex, text)
end

function LTT.AddLog(sourceCategory, sourceName, itemName, quantity, itemCategory, isStolen, rawLink)
    local stolenTag = isStolen and "[Stolen] " or ""
    local timestamp = GetTimeString()

    -- Colored Chat Output (Using CHAT_ROUTER exclusively to prevent pipe eating)
    local chatMsg = string.format("%s %s | Source: %s %s | Item: %s%sx %s",
        Colorize("[LTT]", "00FFFF"),
        Colorize(itemCategory, "FFA500"),
        Colorize("[" .. sourceCategory .. "]", "FFFF00"),
        sourceName,
        stolenTag,
        Colorize(tostring(quantity), "00FF00"),
        Colorize(itemName, "00FF00")
    )

    if CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
        CHAT_ROUTER:AddSystemMessage(chatMsg)
    end

    local plainMsg = string.format("[%s] [LTT] %s | Source: [%s] %s | Item: %s%sx %s | LINK: %s", timestamp, itemCategory,
        sourceCategory, sourceName, stolenTag, quantity, itemName, tostring(rawLink))
    table.insert(LTT.SessionLogText, plainMsg)

    table.insert(LTT.TableRows, {
        time = timestamp,
        cat = itemCategory,
        sourceType = sourceCategory,
        sourceName = sourceName,
        item = string.format("%s%sx %s", stolenTag, quantity, itemName),
        rawTime = GetGameTimeMilliseconds()
    })

    if LTT.UI and not LTT.UI:IsHidden() then
        LTT.RefreshLogView()
        LTT.RefreshTableView()
    end
end

function LTT.AddDebugLog(msg)
    local timestamp = GetTimeString()
    local line = string.format("[%s] [LTT Debug] %s", timestamp, tostring(msg))
    table.insert(LTT.SessionLogText, line)

    if LTT.UI and not LTT.UI:IsHidden() then
        LTT.RefreshLogView()
    end
end

function LTT.RefreshLogView()
    if not LTT.UI or not LTT.UI.EditBox then return end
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

    -- Reverse so lines display chronologically (oldest -> newest)
    local ordered = {}
    for i = #lines, 1, -1 do
        table.insert(ordered, lines[i])
    end

    LTT.UI.EditBox:SetText(table.concat(ordered, "\n"))
end

local function SortTableData()
    local col = LTT.SortConfig.column
    local asc = LTT.SortConfig.ascending

    table.sort(LTT.TableRows, function(a, b)
        local valA = a[col]
        local valB = b[col]

        if col == "time" then
            valA = a.rawTime
            valB = b.rawTime
        end

        if valA == valB then return false end
        if asc then
            return valA < valB
        else
            return valA > valB
        end
    end)
end

function LTT.RefreshTableView()
    if not LTT.UI or not LTT.UI.ListControl then return end
    local list = LTT.UI.ListControl

    SortTableData()

    ZO_ScrollList_Clear(list)
    local scrollData = ZO_ScrollList_GetDataList(list)

    for i = 1, #LTT.TableRows do
        local row = LTT.TableRows[i]
        row._rowIndex = i
        table.insert(scrollData, ZO_ScrollList_CreateDataEntry(1, row))
    end

    ZO_ScrollList_Commit(list)
end

local function SetupRowCallback(control, data, scrollList)
    local bg = control:GetNamedChild("BG")
    local dataIndex = data._rowIndex or (control.dataEntry and control.dataEntry.dataIndex) or 1
    if bg and bg.SetColor then
        if dataIndex % 2 == 0 then
            bg:SetColor(1, 1, 1, 0.05)
        else
            bg:SetColor(0, 0, 0, 0)
        end
    end

    control:GetNamedChild("Time"):SetText(data.time or "")
    control:GetNamedChild("Cat"):SetText(data.cat or "")
    control:GetNamedChild("SourceType"):SetText(data.sourceType or "")
    control:GetNamedChild("SourceName"):SetText(data.sourceName or "")
    control:GetNamedChild("Item"):SetText(data.item or "")
end

local function BuildUI()
    local tlw = WINDOW_MANAGER:CreateTopLevelWindow("LootTrackTestUI")
    tlw:SetDimensions(900, 550)
    tlw:SetAnchor(CENTER, GuiRoot, CENTER, 0, 0)
    tlw:SetHidden(true)
    tlw:SetMouseEnabled(true)
    tlw:SetMovable(true)
    tlw:SetClampedToScreen(true)

    local bg = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)BG", tlw, "ZO_DefaultBackdrop")
    bg:SetAnchorFill()

    local closeBtn = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)Close", tlw, "ZO_CloseButton")
    closeBtn:SetAnchor(TOPRIGHT, tlw, TOPRIGHT, -10, 10)
    closeBtn:SetHandler("OnClicked", function() tlw:SetHidden(true) end)

    local title = WINDOW_MANAGER:CreateControl("$(parent)Title", tlw, CT_LABEL)
    title:SetFont("ZoFontHeader3")
    title:SetText("LootTrack Debug View")
    title:SetAnchor(TOPLEFT, tlw, TOPLEFT, 15, 15)

    -- Container assignments
    local logContainer = WINDOW_MANAGER:CreateControl("$(parent)LogContainer", tlw, CT_CONTROL)
    logContainer:SetAnchor(TOPLEFT, title, BOTTOMLEFT, 0, 40)
    logContainer:SetAnchor(BOTTOMRIGHT, tlw, BOTTOMRIGHT, -15, -15)

    local tableContainer = WINDOW_MANAGER:CreateControl("$(parent)TableContainer", tlw, CT_CONTROL)
    tableContainer:SetAnchor(TOPLEFT, title, BOTTOMLEFT, 0, 40)
    tableContainer:SetAnchor(BOTTOMRIGHT, tlw, BOTTOMRIGHT, -15, -15)
    tableContainer:SetHidden(true)

    -- TABS
    local tabLogBtn = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)TabLog", tlw, "ZO_DefaultButton")
    tabLogBtn:SetWidth(150)
    tabLogBtn:SetText("Raw Text Log")
    tabLogBtn:SetAnchor(TOPLEFT, title, BOTTOMLEFT, 0, 5)
    tabLogBtn:SetHandler("OnClicked", function()
        logContainer:SetHidden(false)
        tableContainer:SetHidden(true)
    end)

    local tabTableBtn = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)TabTable", tlw, "ZO_DefaultButton")
    tabTableBtn:SetWidth(150)
    tabTableBtn:SetText("Data Table")
    tabTableBtn:SetAnchor(LEFT, tabLogBtn, RIGHT, 10, 0)
    tabTableBtn:SetHandler("OnClicked", function()
        logContainer:SetHidden(true)
        tableContainer:SetHidden(false)
    end)

    local clearBtn = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)ClearLog", tlw, "ZO_DefaultButton")
    clearBtn:SetWidth(100)
    clearBtn:SetText("Clear")
    clearBtn:SetAnchor(TOPRIGHT, closeBtn, TOPLEFT, -10, 0)
    clearBtn:SetHandler("OnClicked", function()
        LTT.SessionLogText = {}
        LTT.TableRows = {}
        LTT.RefreshLogView()
        LTT.RefreshTableView()
    end)

    -- Log View Setup
    local scrollBg = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)ScrollBG", logContainer,
        "ZO_MultiLineEditBackdrop_Keyboard")
    scrollBg:SetAnchorFill()
    local editBox = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)Edit", scrollBg,
        "ZO_DefaultEditMultiLineForBackdrop")
    editBox:SetMaxInputChars(60000)
    editBox:SetFont("ZoFontGame")

    -- Table View Setup (True ZO_ScrollList)
    local tableHeaders = WINDOW_MANAGER:CreateControl("$(parent)Headers", tableContainer, CT_CONTROL)
    tableHeaders:SetDimensions(850, 25)
    tableHeaders:SetAnchor(TOPLEFT, tableContainer, TOPLEFT, 0, 0)

    local function CreateSortHeader(name, parent, text, width, sortKey, anchorCtrl, offsetX)
        local btn = WINDOW_MANAGER:CreateControl(name, parent, CT_BUTTON)
        btn:SetFont("ZoFontGameBold")
        btn:SetNormalFontColor(0.7, 0.7, 0.6, 1)
        btn:SetPressedFontColor(1, 1, 1, 1)
        btn:SetMouseOverFontColor(0.9, 0.9, 0.8, 1)
        btn:SetDimensions(width, 25)
        btn:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
        btn:SetText(text)

        if anchorCtrl then
            btn:SetAnchor(LEFT, anchorCtrl, RIGHT, offsetX, 0)
        else
            btn:SetAnchor(LEFT, parent, LEFT, offsetX, 0)
        end

        btn:SetHandler("OnClicked", function()
            if LTT.SortConfig.column == sortKey then
                LTT.SortConfig.ascending = not LTT.SortConfig.ascending
            else
                LTT.SortConfig.column = sortKey
                LTT.SortConfig.ascending = true
            end
            LTT.RefreshTableView()
        end)

        return btn
    end

    local hTime = CreateSortHeader("$(parent)HTime", tableHeaders, "Time", 80, "time", nil, 5)
    local hCat = CreateSortHeader("$(parent)HCat", tableHeaders, "Category", 120, "cat", hTime, 5)
    local hType = CreateSortHeader("$(parent)HType", tableHeaders, "Source Type", 140, "sourceType", hCat, 5)
    local hName = CreateSortHeader("$(parent)HName", tableHeaders, "Source Name", 200, "sourceName", hType, 5)
    local hItem = CreateSortHeader("$(parent)HItem", tableHeaders, "Item", 280, "item", hName, 5)

    local headerDivider = WINDOW_MANAGER:CreateControl("$(parent)Divider", tableHeaders, CT_TEXTURE)
    headerDivider:SetAnchor(BOTTOMLEFT, tableHeaders, BOTTOMLEFT, 0, 0)
    headerDivider:SetAnchor(BOTTOMRIGHT, tableHeaders, BOTTOMRIGHT, 0, 0)
    headerDivider:SetHeight(2)
    headerDivider:SetColor(1, 1, 1, 0.2)

    local listControl = WINDOW_MANAGER:CreateControlFromVirtual("$(parent)List", tableContainer, "ZO_ScrollList")
    listControl:SetAnchor(TOPLEFT, tableHeaders, BOTTOMLEFT, 0, 5)
    listControl:SetAnchor(BOTTOMRIGHT, tableContainer, BOTTOMRIGHT, 0, 0)

    ZO_ScrollList_AddDataType(listControl, 1, "LTT_DataRowTemplate", 30, SetupRowCallback)

    LTT.UI = tlw
    LTT.UI.EditBox = editBox
    LTT.UI.ListControl = listControl
end

local function ToggleLogWindow()
    if not LTT.UI then BuildUI() end
    if LTT.UI:IsHidden() then
        LTT.RefreshLogView()
        LTT.RefreshTableView()
        LTT.UI:SetHidden(false)
    else
        LTT.UI:SetHidden(true)
    end
end

if SLASH_COMMANDS then
    SLASH_COMMANDS["/ltt"] = ToggleLogWindow
    SLASH_COMMANDS["/loottrack"] = ToggleLogWindow
end
