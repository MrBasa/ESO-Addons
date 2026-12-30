-- MaterialWorld UI: scroll list, filters, pricing.
local C = MaterialWorld.C
local S = MaterialWorld._

C.HEADER_SPECS = {
    { child = "Item", key = "item", label = "Item", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "Qty", key = "qty", label = "Qty", align = TEXT_ALIGN_RIGHT, dir = ZO_SORT_ORDER_UP },
    { child = "Category", key = "category", label = "Category", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "Character", key = "character", label = "Character", align = TEXT_ALIGN_LEFT, dir = ZO_SORT_ORDER_UP },
    { child = "Unit", key = "unit", label = "Unit", align = TEXT_ALIGN_RIGHT, dir = ZO_SORT_ORDER_DOWN },
    { child = "Total", key = "value", label = "Total", align = TEXT_ALIGN_RIGHT, dir = ZO_SORT_ORDER_DOWN },
}

function MaterialWorld.GetList()
    local panel = MaterialWorld.GetPanel()
    local backdrop = MaterialWorld.Child(panel, "ListBackdrop")
    return MaterialWorld.Child(backdrop, "List"), MaterialWorld.Child(panel, "Totals")
end

function MaterialWorld.GetHeaders()
    local panel = MaterialWorld.GetPanel()
    local backdrop = MaterialWorld.Child(panel, "ListBackdrop")
    return MaterialWorld.Child(backdrop, "Headers")
end

function MaterialWorld.SortOrderFromAsc(asc)
    if asc then
        return ZO_SORT_ORDER_UP
    end
    return ZO_SORT_ORDER_DOWN
end

function MaterialWorld.OnSortHeaderClicked(key, order)
    if type(key) ~= "string" or not C.SORT_KEYS[key] then
        return
    end
    if S.showingHelp then
        return
    end
    S.sortKey = key
    S.sortAsc = (order == ZO_SORT_ORDER_UP)
    if S.saved then
        S.saved.sortKey = S.sortKey
        S.saved.sortAsc = S.sortAsc
    end
    MaterialWorld.RefreshReport()
end

function MaterialWorld.BindSortHeaders()
    if S.sortHeaderGroup then
        return
    end
    local headers = MaterialWorld.GetHeaders()
    if not headers or type(ZO_SortHeader_Initialize) ~= "function" or type(ZO_SortHeaderGroup) ~= "table" then
        return
    end
    for i = 1, #C.HEADER_SPECS do
        local spec = C.HEADER_SPECS[i]
        local control = MaterialWorld.Child(headers, spec.child)
        if control then
            ZO_SortHeader_Initialize(control, spec.label, spec.key, spec.dir, spec.align, "ZoFontGameBold")
        end
    end
    S.sortHeaderGroup = ZO_SortHeaderGroup:New(headers, true)
    local clicked = ZO_SortHeaderGroup.HEADER_CLICKED or "HeaderClicked"
    S.sortHeaderGroup:RegisterCallback(clicked, MaterialWorld.OnSortHeaderClicked)
    if S.sortHeaderGroup.AddHeadersFromContainer then
        S.sortHeaderGroup:AddHeadersFromContainer()
    else
        for i = 1, #C.HEADER_SPECS do
            local control = MaterialWorld.Child(headers, C.HEADER_SPECS[i].child)
            if control then
                S.sortHeaderGroup:AddHeader(control)
            end
        end
    end
    local suppress = ZO_SortHeaderGroup.SUPPRESS_CALLBACKS
    if S.sortHeaderGroup.SelectHeaderByKey then
        S.sortHeaderGroup:SelectHeaderByKey(S.sortKey, suppress, true, MaterialWorld.SortOrderFromAsc(S.sortAsc))
    end
end

function MaterialWorld.RefreshHeaders()
    MaterialWorld.BindSortHeaders()
    local summary = S.saved and S.saved.view == "summary"
    local headers = MaterialWorld.GetHeaders()
    if headers then
        local charHdr = MaterialWorld.Child(headers, "Character")
        local catHdr = MaterialWorld.Child(headers, "Category")
        local unitHdr = MaterialWorld.Child(headers, "Unit")
        if S.sortHeaderGroup and S.sortHeaderGroup.SetHeaderHiddenForKey then
            S.sortHeaderGroup:SetHeaderHiddenForKey("character", summary and true or false)
        elseif charHdr and charHdr.SetHidden then
            charHdr:SetHidden(summary and true or false)
        end
        if catHdr and catHdr.ClearAnchors and catHdr.SetAnchor then
            local anchorTo = (summary and unitHdr) or charHdr
            if anchorTo then
                catHdr:ClearAnchors()
                catHdr:SetAnchor(RIGHT, anchorTo, LEFT, -6, 0)
            end
        end
    end
end

function MaterialWorld.SetHeadersVisible(visible)
    local panel = MaterialWorld.GetPanel()
    local backdrop = MaterialWorld.Child(panel, "ListBackdrop")
    local headers = MaterialWorld.Child(backdrop, "Headers")
    local list = MaterialWorld.Child(backdrop, "List")
    if headers then
        headers:SetHidden(not visible)
    end
    if list and list.ClearAnchors then
        list:ClearAnchors()
        local top = visible and 34 or 4
        list:SetAnchor(TOPLEFT, backdrop, TOPLEFT, 4, top)
        list:SetAnchor(BOTTOMRIGHT, backdrop, BOTTOMRIGHT, -4, -4)
    end
    if visible then
        MaterialWorld.RefreshHeaders()
    end
end

function MaterialWorld.HideTooltip()
    if ItemTooltip then
        ClearTooltip(ItemTooltip)
    end
end

function MaterialWorld.ShowItemTooltip(control, link)
    if not control or type(link) ~= "string" or link == "" or not ItemTooltip then
        return
    end
    InitializeTooltip(ItemTooltip, control, LEFT, 0, 0, RIGHT)
    if ItemTooltip.SetLink then
        ItemTooltip:SetLink(link)
    end
end

function MaterialWorld.SetupMaterialWorldRow(control, data)
    local icon = MaterialWorld.Child(control, "Icon")
    local highlight = MaterialWorld.Child(control, "Highlight")
    local item = MaterialWorld.Child(control, "Item")
    local qty = MaterialWorld.Child(control, "Qty")
    local category = MaterialWorld.Child(control, "Category")
    local character = MaterialWorld.Child(control, "Character")
    local valueUnit = MaterialWorld.Child(control, "Unit")
    local valueTotal = MaterialWorld.Child(control, "Total")
    local divider = MaterialWorld.Child(control, "RowDivider")
    if divider then
        if divider.SetColor then
            divider:SetColor(1, 1, 1, 0.10)
        end
        if divider.SetAlpha then
            divider:SetAlpha(0.10)
        end
        divider:SetHidden(false)
    end
    if highlight and highlight.SetAlpha then
        highlight:SetAlpha(0)
    end
    local r, g, b = data.r or 0.9, data.g or 0.9, data.b or 0.85
    if icon then
        if type(data.icon) == "string" and data.icon ~= "" then
            icon:SetTexture(data.icon)
            icon:SetHidden(false)
        else
            icon:SetHidden(true)
        end
    end
    if item then
        item:SetText(data.item or "")
        item:SetColor(r, g, b, 1)
    end
    if qty then
        qty:SetText(data.qty or "")
        qty:SetColor(r, g, b, 1)
    end
    if category then
        category:SetText(data.category or "")
        category:SetColor(r, g, b, 1)
        category:SetHidden(data.hideCategory and true or false)
        if category.ClearAnchors and category.SetAnchor then
            local anchorTo = (data.hideCharacter and valueUnit) or character
            if anchorTo then
                category:ClearAnchors()
                category:SetAnchor(RIGHT, anchorTo, LEFT, -6, 0)
            end
        end
    end
    if character then
        character:SetText(data.character or "")
        character:SetColor(r, g, b, 1)
        character:SetHidden(data.hideCharacter and true or false)
    end
    local hideValue = data.hideValue and true or false
    if valueTotal then
        local totalText = MaterialWorld.ColorGoldText(data.valueTotal, C.COL_GOLD_TOTAL)
        valueTotal:SetText(totalText)
        valueTotal:SetColor(C.COL_GOLD_TOTAL[1], C.COL_GOLD_TOTAL[2], C.COL_GOLD_TOTAL[3], 1)
        valueTotal:SetHidden(hideValue or totalText == "")
    end
    if valueUnit then
        local unitText = MaterialWorld.ColorGoldText(data.valueUnit, C.COL_GOLD_UNIT)
        valueUnit:SetText(unitText)
        valueUnit:SetColor(C.COL_GOLD_UNIT[1], C.COL_GOLD_UNIT[2], C.COL_GOLD_UNIT[3], 1)
        valueUnit:SetHidden(hideValue or unitText == "")
    end
    if control.SetHandler then
        control:SetHandler("OnMouseEnter", function(self)
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0.08) end
            MaterialWorld.ShowItemTooltip(self, data.link)
        end)
        control:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0) end
            MaterialWorld.HideTooltip()
        end)
    end
    local function BindCellTooltip(cell)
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
            MaterialWorld.ShowItemTooltip(control, data.link)
        end)
        cell:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then highlight:SetAlpha(0) end
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
            MaterialWorld.HideTooltip()
        end)
    end
    BindCellTooltip(item)
    BindCellTooltip(category)
    BindCellTooltip(character)
end

function MaterialWorld.SetupLineRow(control, data)
    local label = MaterialWorld.Child(control, "Line")
    if not label then
        return
    end
    label:SetText(data.text or "")
    label:SetColor(data.r or 0.9, data.g or 0.9, data.b or 0.85, 1)
end

function MaterialWorld.EnsureListTypes()
    if S.listTypesReady then
        return
    end
    local list = MaterialWorld.GetList()
    if not list or type(ZO_ScrollList_AddDataType) ~= "function" then
        return
    end
    ZO_ScrollList_AddDataType(list, 1, "MaterialWorldRow", 28, MaterialWorld.SetupMaterialWorldRow)
    ZO_ScrollList_AddDataType(list, 2, "MaterialWorldLineRow", 22, MaterialWorld.SetupLineRow)
    S.listTypesReady = true
end

function MaterialWorld.ItemIcon(link)
    if type(link) == "string" and link ~= "" and type(GetItemLinkIcon) == "function" then
        local tex = GetItemLinkIcon(link)
        if type(tex) == "string" and tex ~= "" then
            return tex
        end
    end
    return "EsoUI/Art/Icons/icon_missing.dds"
end

function MaterialWorld.CollectRows()
    local dayKey = S.selectedDayKey or MaterialWorld.CurrentDayKey()
    local summary = S.saved and S.saved.view == "summary"
    local rows = {}
    local stacked = {}
    local stackOrder = {}
    local totalValue = 0
    local priced = false
    local priceCache = {}

    local function cachedPrice(link)
        if type(link) ~= "string" or link == "" then
            return nil
        end
        if priceCache[link] ~= nil then
            local v = priceCache[link]
            if v == false then
                return nil
            end
            return v
        end
        local gold = MaterialWorld.PriceGold(link)
        priceCache[link] = gold or false
        return gold
    end

    local function wantChar(name)
        return S.selectedChar == "all" or S.selectedChar == name
    end

    local function wantCategory(source)
        return S.selectedCategory == "all" or S.selectedCategory == source
    end

    local function consider(charName, rowKey, entry)
        if type(entry) ~= "table" then
            return
        end
        local source = MaterialWorld.SourceFromKey(rowKey)
        if not wantCategory(source) then
            return
        end
        local kindName = MaterialWorld.KindName(entry.k)
        local link = MaterialWorld.RowLink(rowKey, entry)
        local color = summary and MaterialWorld.KindColor(kindName) or MaterialWorld.SourceColor(source)
        local unit = cachedPrice(link)
        local count = entry.c or 0
        local lineValue = nil
        if unit then
            lineValue = unit * count
            totalValue = totalValue + lineValue
            priced = true
        end
        local displayName = MaterialWorld.ItemName(link)
        if summary then
            local stackKey = tostring(MaterialWorld.ItemIdFromKey(rowKey) or rowKey)
            local slot = stacked[stackKey]
            if not slot then
                slot = {
                    link = link,
                    name = displayName,
                    count = 0,
                    category = kindName,
                    unit = unit,
                    icon = MaterialWorld.ItemIcon(link),
                    r = color[1],
                    g = color[2],
                    b = color[3],
                }
                stacked[stackKey] = slot
                stackOrder[#stackOrder + 1] = stackKey
            end
            slot.count = slot.count + count
            if unit then
                slot.unit = unit
            end
            if type(link) == "string" and link ~= "" then
                slot.link = link
            end
        else
            rows[#rows + 1] = {
                kind = "item",
                qty = tostring(count),
                qtyNum = count,
                item = displayName,
                category = C.SOURCE_LABEL[source] or "Hireling",
                character = charName,
                valueTotal = unit and MaterialWorld.FormatGold(lineValue) or "",
                valueUnit = unit and MaterialWorld.FormatGold(unit) or "",
                unitNum = unit or 0,
                valueNum = lineValue or 0,
                icon = MaterialWorld.ItemIcon(link),
                link = link,
                r = color[1],
                g = color[2],
                b = color[3],
            }
        end
    end

    local function ProcessDay(targetDayKey)
        local names, day = MaterialWorld.DayChars(targetDayKey)
        if type(day) ~= "table" then
            return
        end
        for i = 1, #names do
            local charName = names[i]
            if wantChar(charName) then
                local bucket = day[charName]
                if type(bucket) == "table" then
                    local keys = {}
                    for key in pairs(bucket) do
                        keys[#keys + 1] = key
                    end
                    table.sort(keys, function(a, b)
                        local la = MaterialWorld.RowLink(a)
                        local lb = MaterialWorld.RowLink(b)
                        local na = MaterialWorld.ItemName(la)
                        local nb = MaterialWorld.ItemName(lb)
                        return na < nb
                    end)
                    for k = 1, #keys do
                        consider(charName, keys[k], bucket[keys[k]])
                    end
                end
            end
        end
    end

    if dayKey == "all" then
        local dayKeys = MaterialWorld.SortedDayKeys()
        for dIdx = 1, #dayKeys do
            ProcessDay(dayKeys[dIdx])
        end
    else
        ProcessDay(dayKey)
    end

    if summary then
        -- Reuse unit prices already cached during consider (no second LibPrice pass).
        totalValue = 0
        priced = false
        for i = 1, #stackOrder do
            local entry = stacked[stackOrder[i]]
            local unit = entry.unit
            local count = entry.count or 0
            local lineValue = nil
            if unit then
                lineValue = unit * count
                totalValue = totalValue + lineValue
                priced = true
            end
            local displayName = entry.name or "Item"
            rows[#rows + 1] = {
                kind = "item",
                qty = tostring(count),
                qtyNum = count,
                item = displayName,
                category = C.KIND_LABEL[entry.category] or "",
                character = "",
                valueTotal = unit and MaterialWorld.FormatGold(lineValue) or "",
                valueUnit = unit and MaterialWorld.FormatGold(unit) or "",
                unitNum = unit or 0,
                valueNum = lineValue or 0,
                icon = entry.icon,
                link = entry.link,
                hideCharacter = true,
                r = entry.r,
                g = entry.g,
                b = entry.b,
            }
        end
    end

    table.sort(rows, function(a, b)
        local ka, kb
        if S.sortKey == "qty" then
            ka, kb = a.qtyNum or 0, b.qtyNum or 0
        elseif S.sortKey == "unit" then
            ka, kb = a.unitNum or 0, b.unitNum or 0
        elseif S.sortKey == "value" then
            ka, kb = a.valueNum or 0, b.valueNum or 0
        elseif S.sortKey == "category" then
            ka, kb = string.lower(a.category or ""), string.lower(b.category or "")
        elseif S.sortKey == "character" then
            ka, kb = string.lower(a.character or ""), string.lower(b.character or "")
        else
            ka, kb = string.lower(a.item or ""), string.lower(b.item or "")
        end
        if ka == kb then
            local ia, ib = string.lower(a.item or ""), string.lower(b.item or "")
            if ia ~= ib then
                return ia < ib
            end
            local ca, cb = string.lower(a.category or ""), string.lower(b.category or "")
            if ca ~= cb then
                return ca < cb
            end
            return (a.character or "") < (b.character or "")
        end
        if S.sortAsc then
            return ka < kb
        end
        return ka > kb
    end)

    return rows, { count = #rows, totalValue = totalValue, priced = priced, summary = summary }
end

function MaterialWorld.FillList(entries, lineMode, showHeaders)
    MaterialWorld.EnsureListTypes()
    MaterialWorld.SetHeadersVisible(showHeaders and true or false)
    local list, totalsLabel = MaterialWorld.GetList()
    if not list or not ZO_ScrollList_Clear then
        return
    end
    ZO_ScrollList_Clear(list)
    local scrollData = ZO_ScrollList_GetDataList(list)
    for i = 1, #entries do
        local e = entries[i]
        local rowType = lineMode and 2 or 1
        table.insert(scrollData, ZO_ScrollList_CreateDataEntry(rowType, e))
    end
    ZO_ScrollList_Commit(list)
    if type(ZO_ScrollList_ResetToTop) == "function" then
        ZO_ScrollList_ResetToTop(list)
    end
    return totalsLabel
end

function MaterialWorld.TotalsText(info)
    info = info or {}
    local parts = {}
    if info.summary then
        parts[#parts + 1] = string.format("%d stacked item(s)", info.count or 0)
        if info.priced then
            parts[#parts + 1] = "Total " .. MaterialWorld.FormatGold(info.totalValue)
        else
            local lib = rawget(_G, "LibPrice")
            if type(lib) ~= "table" then
                parts[#parts + 1] = "(LibPrice not loaded — values blank)"
            end
        end
    else
        parts[#parts + 1] = string.format("%d row(s)", info.count or 0)
        if info.priced then
            parts[#parts + 1] = "Total " .. MaterialWorld.FormatGold(info.totalValue)
        else
            local lib = rawget(_G, "LibPrice")
            if type(lib) ~= "table" then
                parts[#parts + 1] = "(LibPrice not loaded — values blank)"
            end
        end
    end
    return table.concat(parts, "   ·   ")
end

function MaterialWorld.UpdateFooter(info)
    local panel = MaterialWorld.GetPanel()
    if not panel then
        return
    end
    local totalsLabel = MaterialWorld.Child(panel, "Totals")
    local goldLabel = MaterialWorld.Child(panel, "TotalsGold")
    if not goldLabel then
        if totalsLabel and totalsLabel.SetText then
            totalsLabel:SetText(MaterialWorld.TotalsText(info))
        end
        return
    end
    info = info or {}
    local parts = {}
    if info.summary then
        parts[#parts + 1] = string.format("%d stacked item(s)", info.count or 0)
    else
        parts[#parts + 1] = string.format("%d row(s)", info.count or 0)
    end
    parts[#parts + 1] = MaterialWorld.FormatDayKey(S.selectedDayKey or MaterialWorld.CurrentDayKey())
    parts[#parts + 1] = (S.selectedChar == "all") and "All characters" or tostring(S.selectedChar)
    parts[#parts + 1] = (S.selectedCategory == "all") and "All categories" or (C.SOURCE_LABEL[S.selectedCategory] or tostring(S.selectedCategory))
    if not info.priced and type(rawget(_G, "LibPrice")) ~= "table" then
        parts[#parts + 1] = "(LibPrice missing)"
    end
    if totalsLabel and totalsLabel.SetText then
        totalsLabel:SetText(table.concat(parts, "  ·  "))
    end
    if goldLabel.SetText then
        if info.priced then
            goldLabel:SetText("Total: " .. MaterialWorld.FormatGold(info.totalValue))
        else
            goldLabel:SetText("")
        end
    end
end

local HELP_BODY_TEXT = table.concat({
    "Enable Tracking - record world loot, daily-writ coffer contents (including auto-loot by Lazy Writ Crafter), and hireling mail (single take or hireling-only Take All). Turning tracking off keeps existing rows until they age out.",
    "Summary - stack identical items across characters, sources, and days (hides the Character column so item names have extra room). Unchecked shows one row per item per character and source (Writ, Hireling, World).",
    "Filters - filter by Price source (when LibPrice is installed), Day (including All retained days), Character, and Category. History retention is configurable from 1-7 daily-reset days (default 3).",
    "Click any column header (Item, Qty, Category, Character, Unit, Total) to sort; click again to reverse. Hover truncated cells for full text. Click the gear icon for settings, or press Esc to close.",
}, "\n\n")

function MaterialWorld.ShowHelp()
    S.showingHelp = true
    local panel = MaterialWorld.GetPanel()
    local helpPane = panel and MaterialWorld.Child(panel, "HelpPane")
    local listBackdrop = panel and MaterialWorld.Child(panel, "ListBackdrop")
    if helpPane then
        local body = MaterialWorld.Child(helpPane, "Body")
        if body and body.SetText then
            body:SetText(HELP_BODY_TEXT)
        end
        if listBackdrop and listBackdrop.SetHidden then
            listBackdrop:SetHidden(true)
        end
        helpPane:SetHidden(false)
        local totalsLabel = MaterialWorld.Child(panel, "Totals")
        local goldLabel = MaterialWorld.Child(panel, "TotalsGold")
        if totalsLabel and totalsLabel.SetText then totalsLabel:SetText("Help") end
        if goldLabel and goldLabel.SetText then goldLabel:SetText("") end
        return
    end
    local lines = {
        { text = "Material World — materials, surveys, and master writs you gather.", r = C.COL_HEADER[1], g = C.COL_HEADER[2], b = C.COL_HEADER[3] },
        { text = HELP_BODY_TEXT },
    }
    local totalsLabel = MaterialWorld.FillList(lines, true, false)
    if totalsLabel then
        totalsLabel:SetText("Help")
    end
end

function MaterialWorld.HideHelp()
    S.showingHelp = false
    local panel = MaterialWorld.GetPanel()
    local helpPane = panel and MaterialWorld.Child(panel, "HelpPane")
    local listBackdrop = panel and MaterialWorld.Child(panel, "ListBackdrop")
    if helpPane and helpPane.SetHidden then
        helpPane:SetHidden(true)
    end
    if listBackdrop and listBackdrop.SetHidden then
        listBackdrop:SetHidden(false)
    end
    MaterialWorld.RefreshReport()
end

function MaterialWorld.ToggleHelp()
    if S.showingHelp then
        MaterialWorld.HideHelp()
    else
        MaterialWorld.ShowHelp()
    end
end

function MaterialWorld.SyncSummaryCheckbox()
    local panel = MaterialWorld.GetPanel()
    if not panel then
        return
    end
    local check = MaterialWorld.Child(panel, "CheckSummary")
    if not check then
        return
    end
    local isSummary = S.saved and S.saved.view == "summary"
    if isSummary and type(ZO_CheckButton_SetChecked) == "function" then
        ZO_CheckButton_SetChecked(check)
    elseif not isSummary and type(ZO_CheckButton_SetUnchecked) == "function" then
        ZO_CheckButton_SetUnchecked(check)
    end
end

function MaterialWorld.SetView(view)
    local nextView = (view == "summary") and "summary" or "full"
    if S.saved then
        S.saved.view = nextView
    end
    S.showingHelp = false
    local panel = MaterialWorld.GetPanel()
    local helpPane = panel and MaterialWorld.Child(panel, "HelpPane")
    local listBackdrop = panel and MaterialWorld.Child(panel, "ListBackdrop")
    if helpPane and helpPane.SetHidden then helpPane:SetHidden(true) end
    if listBackdrop and listBackdrop.SetHidden then listBackdrop:SetHidden(false) end
    MaterialWorld.SyncSummaryCheckbox()
    MaterialWorld.RefreshReport()
end

function MaterialWorld.ComboCallback(setter)
    return function(_combo, _text, choice)
        setter(choice and choice.value)
        S.showingHelp = false
        zo_callLater(function()
            MaterialWorld.RefreshFilterCombos()
            MaterialWorld.RefreshReport()
        end, 1)
    end
end

function MaterialWorld.RebuildCombo(combo, items, selectedValue, selectedText)
    if not combo then
        return
    end
    combo:ClearItems()
    for i = 1, #items do
        local item = items[i]
        local entry = combo:CreateItemEntry(item.text, MaterialWorld.ComboCallback(item.setter or function() end))
        entry.value = item.value
        combo:AddItem(entry)
        if item.value == selectedValue then
            combo:SetSelectedItem(item.text)
        end
    end
    if selectedText and combo.SetSelectedItem then
        combo:SetSelectedItem(selectedText)
    end
end

function MaterialWorld.RefreshFilterCombos()
    local panel = MaterialWorld.GetPanel()
    if not panel then
        return
    end
    local dayCombo = ZO_ComboBox_ObjectFromContainer(MaterialWorld.Child(panel, "DayDrop"))
    local charCombo = ZO_ComboBox_ObjectFromContainer(MaterialWorld.Child(panel, "CharDrop"))
    local categoryCombo = ZO_ComboBox_ObjectFromContainer(MaterialWorld.Child(panel, "CategoryDrop"))
    local dayKeys = MaterialWorld.SortedDayKeys()
    if not S.selectedDayKey then
        S.selectedDayKey = MaterialWorld.CurrentDayKey()
    end
    local dayItems = {
        {
            text = "All",
            value = "all",
            setter = function(value)
                S.selectedDayKey = value
                S.selectedChar = "all"
                if S.saved then
                    S.saved.dayKey = value
                    S.saved.char = "all"
                end
            end,
        },
    }
    for i = 1, #dayKeys do
        local key = dayKeys[i]
        dayItems[#dayItems + 1] = {
            text = MaterialWorld.FormatDayKey(key),
            value = key,
            setter = function(value)
                S.selectedDayKey = value
                S.selectedChar = "all"
                if S.saved then
                    S.saved.dayKey = value
                    S.saved.char = "all"
                end
            end,
        }
    end
    if dayCombo then
        dayCombo:SetSortsItems(false)
        MaterialWorld.RebuildCombo(dayCombo, dayItems, S.selectedDayKey)
        dayCombo:SetSelectedItem(MaterialWorld.FormatDayKey(S.selectedDayKey))
    end

    local names = MaterialWorld.DayChars(S.selectedDayKey or MaterialWorld.CurrentDayKey())
    local charItems = {
        {
            text = "All",
            value = "all",
            setter = function(value)
                S.selectedChar = value
                if S.saved then
                    S.saved.char = value
                end
            end,
        },
    }
    for i = 1, #names do
        charItems[#charItems + 1] = {
            text = names[i],
            value = names[i],
            setter = function(value)
                S.selectedChar = value
                if S.saved then
                    S.saved.char = value
                end
            end,
        }
    end
    if charCombo then
        charCombo:SetSortsItems(false)
        MaterialWorld.RebuildCombo(charCombo, charItems, S.selectedChar)
        if S.selectedChar == "all" then
            charCombo:SetSelectedItem("All")
        else
            charCombo:SetSelectedItem(S.selectedChar)
        end
    end

    local categoryItems = {
        {
            text = "All",
            value = "all",
            setter = function(value)
                S.selectedCategory = value
                if S.saved then
                    S.saved.category = value
                end
            end,
        },
    }
    local categoryOrder = { C.SOURCE_WRIT, C.SOURCE_HIRELING, C.SOURCE_WORLD }
    for i = 1, #categoryOrder do
        local value = categoryOrder[i]
        categoryItems[#categoryItems + 1] = {
            text = C.SOURCE_LABEL[value],
            value = value,
            setter = function(choice)
                S.selectedCategory = choice
                if S.saved then
                    S.saved.category = choice
                end
            end,
        }
    end
    if categoryCombo then
        categoryCombo:SetSortsItems(false)
        MaterialWorld.RebuildCombo(categoryCombo, categoryItems, S.selectedCategory)
        if S.selectedCategory == "all" then
            categoryCombo:SetSelectedItem("All")
        else
            categoryCombo:SetSelectedItem(C.SOURCE_LABEL[S.selectedCategory] or "All")
        end
    end
end

function MaterialWorld.BindPriceSourceCombo(panel)
    local combo = ZO_ComboBox_ObjectFromContainer(MaterialWorld.Child(panel, "PriceSourceDrop"))
    if not combo then
        return
    end
    local current = (S.saved and S.saved.priceSource) or "npc"
    local choices = {
        { text = "NPC vendor", value = "npc" },
        { text = "Tamriel Trade Centre", value = "ttc" },
        { text = "Master Merchant", value = "mm" },
    }
    combo:SetSortsItems(false)
    combo:ClearItems()
    for i = 1, #choices do
        local choice = choices[i]
        local entry = combo:CreateItemEntry(choice.text, function()
            if S.saved then
                S.saved.priceSource = choice.value
            end
            S.showingHelp = false
            MaterialWorld.RefreshReport()
        end)
        entry.value = choice.value
        combo:AddItem(entry)
        if choice.value == current then
            combo:SetSelectedItem(choice.text)
        end
    end
end

local function BindCheck(control, label, tooltip, getFn, setFn)
    if not control then
        return
    end
    if not S.boundChecks[control] then
        ZO_CheckButton_SetLabelText(control, label)
        ZO_CheckButton_SetToggleFunction(control, function(_, checked)
            local on = checked
            if on == nil then
                on = ZO_CheckButton_IsChecked(control)
            end
            setFn(on and true or false)
        end)
        if tooltip then
            local tipLabel = control.label or MaterialWorld.Child(control, "Label")
            local function AttachTip(target)
                if not target or not target.SetHandler then
                    return
                end
                target:SetHandler("OnMouseEnter", function()
                    if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                        ZO_Tooltips_ShowTextTooltip(target, TOP, tooltip)
                    end
                end)
                target:SetHandler("OnMouseExit", function()
                    if type(ZO_Tooltips_HideTextTooltip) == "function" then
                        ZO_Tooltips_HideTextTooltip()
                    end
                end)
            end
            AttachTip(control)
            if tipLabel and tipLabel ~= control then
                AttachTip(tipLabel)
            end
        end
        S.boundChecks[control] = true
    end
    if getFn() then
        ZO_CheckButton_SetChecked(control)
    else
        ZO_CheckButton_SetUnchecked(control)
    end
end

local function LayoutFlow(container, items, opts)
    if not container or type(items) ~= "table" or #items == 0 then
        return 0
    end
    opts = opts or {}
    local startX = opts.startX or 0
    local startY = opts.startY or 0
    local defaultGapX = opts.gapX or 8
    local rowGap = opts.rowGap or 8
    local defaultRowH = opts.rowHeight or 28
    local maxW = opts.maxWidth or (container.GetWidth and container:GetWidth()) or 600
    if maxW <= 0 then
        maxW = 600
    end

    local function EntryCtrl(entry)
        return type(entry) == "table" and entry.control or entry
    end
    local function EntryWidth(entry)
        local c = EntryCtrl(entry)
        if not c or not c.GetWidth then
            return 0
        end
        local w = c:GetWidth()
        if w <= 0 and c.GetTextWidth then
            w = c:GetTextWidth()
        end
        return w
    end

    local x = startX
    local y = startY
    local rowH = defaultRowH

    for i = 1, #items do
        local entry = items[i]
        local ctrl = EntryCtrl(entry)
        if ctrl then
            local w = EntryWidth(entry)
            local h = (ctrl.GetHeight and ctrl:GetHeight() > 0) and ctrl:GetHeight() or defaultRowH
            local gapX = (type(entry) == "table" and entry.gapX) or defaultGapX
            local offsetY = (type(entry) == "table" and entry.offsetY) or 0
            local groupW = w
            if type(entry) == "table" and entry.keepWithNext and items[i + 1] then
                groupW = w + gapX + EntryWidth(items[i + 1])
            end
            if x > startX and (x + groupW) > maxW then
                x = startX
                y = y + rowH + rowGap
                rowH = defaultRowH
            end
            if ctrl.ClearAnchors then
                ctrl:ClearAnchors()
            end
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, x, y + offsetY)
            if h > rowH then
                rowH = h
            end
            x = x + w + gapX
        end
    end

    return (y - startY) + rowH
end

function MaterialWorld.BindPanel(panel)
    if panel then
        S.boundPanel = panel
    end
    panel = MaterialWorld.GetPanel()
    if not panel then
        return
    end
    MaterialWorld.BindPriceSourceCombo(panel)
    S.panelBound = true
    BindCheck(
        MaterialWorld.Child(panel, "CheckEnable"),
        "Enable Tracking",
        "Record gathered materials, surveys, and master writs. Existing rows stay until they age out of your retention window.",
        function()
            return S.saved and S.saved.enabled ~= false
        end,
        function(checked)
            if S.saved then
                S.saved.enabled = checked and true or false
            end
            MaterialWorld.SetEnabled(checked)
            S.showingHelp = false
            MaterialWorld.RefreshReport()
        end
    )
    BindCheck(
        MaterialWorld.Child(panel, "CheckSummary"),
        "Summary",
        "Stack identical items across characters, sources, and days (hides the Character column). Unchecked shows one row per item per character and source.",
        function()
            return S.saved and S.saved.view == "summary"
        end,
        function(checked)
            MaterialWorld.SetView(checked and "summary" or "full")
        end
    )
    MaterialWorld.RefreshFilterCombos()
    MaterialWorld.RefreshHeaders()
end

function MaterialWorld.SortBy(key)
    if type(key) ~= "string" or not C.SORT_KEYS[key] then
        return
    end
    if S.showingHelp then
        return
    end
    if S.sortHeaderGroup and S.sortHeaderGroup.HeaderForKey and S.sortHeaderGroup.OnHeaderClicked then
        local header = S.sortHeaderGroup:HeaderForKey(key)
        if header then
            S.sortHeaderGroup:OnHeaderClicked(header)
            return
        end
    end
    if S.sortKey == key then
        S.sortAsc = not S.sortAsc
    else
        S.sortKey = key
        S.sortAsc = (key ~= "value")
    end
    if S.saved then
        S.saved.sortKey = S.sortKey
        S.saved.sortAsc = S.sortAsc
    end
    MaterialWorld.RefreshReport()
end

function MaterialWorld_SortBy(key)
    MaterialWorld.SortBy(key)
end

function MaterialWorld.LayoutPanel(panel)
    panel = panel or MaterialWorld.GetPanel()
    if not panel then
        return
    end
    local totalW = (panel.GetWidth and panel:GetWidth()) or 748
    if totalW < 300 then
        totalW = 748
    end
    local gap = 8
    local availW = totalW - gap * 3
    local cols = {
        { label = "PriceLabel", drop = "PriceSourceDrop", w = math.floor(availW * 0.25) },
        { label = "DayLabel", drop = "DayDrop", w = math.floor(availW * 0.28) },
        { label = "CharLabel", drop = "CharDrop", w = math.floor(availW * 0.25) },
        { label = "CategoryLabel", drop = "CategoryDrop", w = 0 },
    }
    cols[4].w = math.max(96, availW - cols[1].w - cols[2].w - cols[3].w)

    local x = 0
    for i = 1, #cols do
        local c = cols[i]
        local lbl = MaterialWorld.Child(panel, c.label)
        local drop = MaterialWorld.Child(panel, c.drop)
        if lbl and lbl.ClearAnchors and lbl.SetAnchor then
            lbl:ClearAnchors()
            lbl:SetAnchor(TOPLEFT, panel, TOPLEFT, x, 34)
            if lbl.SetWidth then lbl:SetWidth(c.w) end
        end
        if drop and drop.ClearAnchors and drop.SetAnchor then
            drop:ClearAnchors()
            drop:SetAnchor(TOPLEFT, panel, TOPLEFT, x, 50)
            if drop.SetWidth then drop:SetWidth(c.w) end
        end
        x = x + c.w + gap
    end

    local backdrop = MaterialWorld.Child(panel, "ListBackdrop")
    if backdrop and backdrop.ClearAnchors then
        backdrop:ClearAnchors()
        backdrop:SetAnchor(TOPLEFT, panel, TOPLEFT, 0, 86)
        backdrop:SetAnchor(BOTTOMRIGHT, panel, BOTTOMRIGHT, 0, -28)
    end
    local helpPane = MaterialWorld.Child(panel, "HelpPane")
    if helpPane and helpPane.ClearAnchors then
        helpPane:ClearAnchors()
        helpPane:SetAnchor(TOPLEFT, panel, TOPLEFT, 0, 86)
        helpPane:SetAnchor(BOTTOMRIGHT, panel, BOTTOMRIGHT, 0, -28)
    end
end

function MaterialWorld.OnPanelResize(panel)
    MaterialWorld.LayoutPanel(panel)
end

function MaterialWorld.OnPanelShown(panel)
    S.showingHelp = false
    MaterialWorld.BindPanel(panel)
    MaterialWorld.LayoutPanel(panel)
    MaterialWorld.RefreshReport()
end

function MaterialWorld.RefreshReport()
    if not S.panelBound then
        MaterialWorld.BindPanel()
    end
    if S.showingHelp then
        return
    end
    local rows, info = MaterialWorld.CollectRows()
    if #rows == 0 then
        MaterialWorld.FillList({
            {
                text = "Nothing recorded for the selected filters yet. Gather materials, surveys, or master writs with Material World enabled.",
                r = C.COL_MUTED[1],
                g = C.COL_MUTED[2],
                b = C.COL_MUTED[3],
            },
        }, true, true)
        MaterialWorld.UpdateFooter(info or {})
        return
    end
    MaterialWorld.FillList(rows, false, true)
    MaterialWorld.UpdateFooter(info)
end
