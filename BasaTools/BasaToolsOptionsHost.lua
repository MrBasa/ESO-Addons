-- Generic declarative LibAddonMenu-2.0 optionsTable renderer for BasaTools tabs.
-- Renders a single LAM optionsTable (header, description, checkbox, slider,
-- editbox, button, submenu, custom) inside a scrollable BasaToolsOptionsPanel.
BasaTools = BasaTools or {}
BasaTools.OptionsHost = BasaTools.OptionsHost or {}

local OptionsHost = BasaTools.OptionsHost
local hosts = {}

local function Child(parent, name)
    if BasaTools.Child then
        return BasaTools.Child(parent, name)
    end
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

local function Eval(val)
    if type(val) == "function" then
        return val()
    end
    return val
end

local function EvalDisabled(opt)
    if not opt or opt.disabled == nil then
        return false
    end
    return Eval(opt.disabled) and true or false
end

local function ShowTooltip(ctrl, text)
    if not ctrl or type(text) ~= "string" or text == "" then
        return
    end
    if type(ZO_Tooltips_ShowTextTooltip) == "function" then
        ZO_Tooltips_ShowTextTooltip(ctrl, TOP, text)
    end
end

local function HideTooltip()
    if type(ZO_Tooltips_HideTextTooltip) == "function" then
        ZO_Tooltips_HideTextTooltip()
    end
end

local function BindTooltip(ctrl, opt)
    if not ctrl or not opt or not opt.tooltip or not ctrl.SetHandler then
        return
    end
    ctrl:SetHandler("OnMouseEnter", function()
        local tip = Eval(opt.tooltip)
        if type(tip) == "string" and tip ~= "" then
            ShowTooltip(ctrl, tip)
        end
    end)
    ctrl:SetHandler("OnMouseExit", HideTooltip)
end

local function FormatSliderValue(opt, val)
    local num = tonumber(val) or 0
    if type(opt.format) == "string" and opt.format ~= "" then
        local ok, formatted = pcall(string.format, opt.format, num)
        if ok and formatted then
            return formatted
        end
    end
    return tostring(num)
end

local function SetControlEnabled(ctrl, enabled)
    if not ctrl then
        return
    end
    if ctrl.SetEnabled then
        ctrl:SetEnabled(enabled and true or false)
    end
end

local function EnsureUniqueName(basePrefix, index)
    return basePrefix .. "_" .. tostring(index)
end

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

local function RefreshHost(tabId)
    local host = hosts[tabId]
    if not host then
        return
    end
    local layoutDirty = false
    local panel = host.panel
    if panel then
        local curW = (panel.GetWidth and panel:GetWidth()) or 0
        local curH = (panel.GetHeight and panel:GetHeight()) or 0
        if curW ~= host.lastWidth or curH ~= host.lastHeight then
            layoutDirty = true
        end
    end
    for i = 1, #host.refreshers do
        local fn = host.refreshers[i]
        local dirty = fn()
        if dirty then
            layoutDirty = true
        end
    end
    if layoutDirty and type(host.layoutFn) == "function" then
        host.layoutFn()
    end
end

local function LayoutHost(tabId)
    local host = hosts[tabId]
    if not host or type(host.layoutFn) ~= "function" then
        return
    end
    host.layoutFn()
    for i = 1, #host.customRefreshers do
        host.customRefreshers[i]()
    end
end

local function ApplyThemeToHost(host)
    if not host or not BasaTools.GetTheme then
        return
    end
    local t = BasaTools.GetTheme()
    local hr, hg, hb = BasaTools.HexToRGB(t.header)
    local br, bg, bb = BasaTools.HexToRGB(t.border)
    for i = 1, #host.themedHeaders do
        local entry = host.themedHeaders[i]
        if entry.label and entry.label.SetColor then
            entry.label:SetColor(hr, hg, hb, 1)
        end
        if entry.div and entry.div.SetColor then
            entry.div:SetColor(br, bg, bb, 0.70)
        end
    end
    for i = 1, #host.themedSubmenus do
        local entry = host.themedSubmenus[i]
        if entry.bodyBg and BasaTools.ApplyBackdropStyle then
            BasaTools.ApplyBackdropStyle(entry.bodyBg, "card", t)
        end
    end
end

local function BuildControlList(options, parent, prefix, host, state)
    local items = {}
    local idx = 0
    local theme = BasaTools.GetTheme and BasaTools.GetTheme() or nil
    local hr, hg, hb = 0.93, 0.86, 0.55
    local br, bg, bb = 0.20, 0.23, 0.32
    if theme then
        hr, hg, hb = BasaTools.HexToRGB(theme.header)
        br, bg, bb = BasaTools.HexToRGB(theme.border)
    end

    local function NextName(suffix)
        idx = idx + 1
        return EnsureUniqueName(prefix .. "_" .. (suffix or "Ctrl"), idx)
    end

    local wm = WINDOW_MANAGER
    if not wm then
        return items
    end

    for i = 1, #options do
        local opt = options[i]
        if type(opt) == "table" and type(opt.type) == "string" then
            local otype = opt.type

            if otype == "header" then
                local row = wm:CreateControl(NextName("Header"), parent, CT_CONTROL)
                local skipDiv = (i == 1)
                local div = nil
                if not skipDiv then
                    div = wm:CreateControl(NextName("HeaderDiv"), row, CT_TEXTURE)
                    if div then
                        if div.SetColor then div:SetColor(br, bg, bb, 0.70) end
                        div:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 4)
                        div:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 4)
                        div:SetHeight(1)
                    end
                end
                local label = wm:CreateControl(NextName("HeaderLabel"), row, CT_LABEL)
                label:SetFont("ZoFontGameBold")
                label:SetColor(hr, hg, hb, 1)
                local labelTop = skipDiv and 0 or 10
                label:SetAnchor(TOPLEFT, row, TOPLEFT, 0, labelTop)
                label:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, labelTop)
                label:SetHeight(22)
                label:SetText(Eval(opt.name) or "")

                host.themedHeaders[#host.themedHeaders + 1] = { label = label, div = div }

                host.refreshers[#host.refreshers + 1] = function()
                    local text = Eval(opt.name) or ""
                    if label.SetText then
                        label:SetText(text)
                    end
                    return false
                end

                items[#items + 1] = {
                    kind = "header",
                    control = row,
                    baseHeight = skipDiv and 24 or 34,
                    gapAfter = 6,
                }

            elseif otype == "description" then
                local row = wm:CreateControl(NextName("Desc"), parent, CT_CONTROL)
                local titleLabel = nil
                if opt.title ~= nil then
                    titleLabel = wm:CreateControl(NextName("DescTitle"), row, CT_LABEL)
                    titleLabel:SetFont("ZoFontGameBold")
                    titleLabel:SetColor(0.93, 0.86, 0.55, 1)
                    titleLabel:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 0)
                    titleLabel:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 0)
                    if titleLabel.SetWrapMode and TEXT_WRAP_MODE_TRUNCATE then
                        titleLabel:SetWrapMode(TEXT_WRAP_MODE_TRUNCATE)
                    end
                    titleLabel:SetText(Eval(opt.title) or "")
                end
                local body = wm:CreateControl(NextName("DescBody"), row, CT_LABEL)
                body:SetFont("ZoFontGame")
                body:SetColor(0.81, 0.86, 0.74, 1)
                if titleLabel then
                    body:SetAnchor(TOPLEFT, titleLabel, BOTTOMLEFT, 0, 2)
                else
                    body:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 0)
                end
                body:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 0)
                body:SetText(Eval(opt.text) or "")

                local lastText = Eval(opt.text) or ""
                local lastTitle = titleLabel and (Eval(opt.title) or "") or ""
                host.refreshers[#host.refreshers + 1] = function()
                    local newText = Eval(opt.text) or ""
                    local dirty = false
                    if newText ~= lastText then
                        lastText = newText
                        body:SetText(newText)
                        dirty = true
                    end
                    if titleLabel then
                        local newTitle = Eval(opt.title) or ""
                        if newTitle ~= lastTitle then
                            lastTitle = newTitle
                            titleLabel:SetText(newTitle)
                            dirty = true
                        end
                    end
                    return dirty
                end

                items[#items + 1] = {
                    kind = "description",
                    control = row,
                    titleLabel = titleLabel,
                    body = body,
                    gapAfter = 8,
                }

            elseif otype == "checkbox" then
                local ctrl = wm:CreateControlFromVirtual(NextName("Check"), parent, "ZO_CheckButton")
                if ctrl then
                    local labelText = Eval(opt.name) or ""
                    local tipText = type(opt.tooltip) == "string" and opt.tooltip or nil
                    BasaTools.BindCheck(
                        ctrl,
                        labelText,
                        tipText,
                        function()
                            return opt.getFunc and (opt.getFunc() and true or false) or false
                        end,
                        function(checked)
                            if opt.setFunc then
                                opt.setFunc(checked and true or false)
                            end
                            RefreshHost(host.tabId)
                        end
                    )
                    if type(opt.tooltip) == "function" then
                        local tipLabel = ctrl.label or Child(ctrl, "Label")
                        if tipLabel then
                            BindTooltip(tipLabel, opt)
                        end
                    end
                    local tipLabel = ctrl.label or Child(ctrl, "Label")
                    if tipLabel and tipLabel.SetWrapMode and TEXT_WRAP_MODE_ELLIPSIS then
                        tipLabel:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)
                    end

                    host.refreshers[#host.refreshers + 1] = function()
                        local checked = opt.getFunc and (opt.getFunc() and true or false) or false
                        if checked then
                            ZO_CheckButton_SetChecked(ctrl)
                        else
                            ZO_CheckButton_SetUnchecked(ctrl)
                        end
                        if type(ZO_CheckButton_SetEnableState) == "function" then
                            ZO_CheckButton_SetEnableState(ctrl, not EvalDisabled(opt))
                        end
                        if tipLabel and tipLabel.SetText and type(opt.name) == "function" then
                            tipLabel:SetText(Eval(opt.name) or "")
                        end
                        return false
                    end

                    items[#items + 1] = {
                        kind = "checkbox",
                        control = ctrl,
                        labelCtrl = tipLabel,
                        baseHeight = 24,
                        gapAfter = 8,
                    }
                end

            elseif otype == "slider" then
                local row = wm:CreateControl(NextName("SliderRow"), parent, CT_CONTROL)
                local label = wm:CreateControl(NextName("SliderLabel"), row, CT_LABEL)
                label:SetFont("ZoFontGame")
                label:SetColor(0.81, 0.86, 0.74, 1)
                label:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 2)
                label:SetHeight(22)
                label:SetWidth(220)
                label:SetText(Eval(opt.name) or "")
                BindTooltip(label, opt)

                local slider = wm:CreateControlFromVirtual(NextName("Slider"), row, "ZO_Slider")
                local valLabel = wm:CreateControl(NextName("SliderVal"), row, CT_LABEL)
                valLabel:SetFont("ZoFontGame")
                valLabel:SetColor(0.81, 0.86, 0.74, 1)
                valLabel:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
                valLabel:SetDimensions(56, 22)
                valLabel:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 2)

                local minVal = tonumber(opt.min) or 0
                local maxVal = tonumber(opt.max) or 100
                local step = tonumber(opt.step) or 1
                if step <= 0 then
                    step = 1
                end

                local updating = false
                if slider then
                    slider:SetDimensions(180, 16)
                    slider:SetAnchor(RIGHT, valLabel, LEFT, -10, -1)
                    if slider.SetMinMax then
                        slider:SetMinMax(minVal, maxVal)
                    end
                    if slider.SetValueStep then
                        slider:SetValueStep(step)
                    end
                    if slider.SetMouseEnabled then
                        slider:SetMouseEnabled(true)
                    end
                    BindTooltip(slider, opt)
                    if slider.SetHandler then
                        slider:SetHandler("OnValueChanged", function(_, value)
                            if updating then
                                return
                            end
                            local raw = tonumber(value) or minVal
                            local snapped = math.floor(((raw - minVal) + step * 0.5) / step) * step + minVal
                            if snapped < minVal then
                                snapped = minVal
                            elseif snapped > maxVal then
                                snapped = maxVal
                            end
                            valLabel:SetText(FormatSliderValue(opt, snapped))
                            if opt.setFunc then
                                opt.setFunc(snapped)
                            end
                            RefreshHost(host.tabId)
                        end)
                    end
                end

                host.refreshers[#host.refreshers + 1] = function()
                    local cur = opt.getFunc and tonumber(opt.getFunc()) or minVal
                    if cur == nil then
                        cur = minVal
                    end
                    updating = true
                    if slider and slider.SetValue then
                        slider:SetValue(cur)
                    end
                    updating = false
                    valLabel:SetText(FormatSliderValue(opt, cur))
                    local disabled = EvalDisabled(opt)
                    SetControlEnabled(slider, not disabled)
                    local alpha = disabled and 0.45 or 1
                    if label.SetAlpha then
                        label:SetAlpha(alpha)
                    end
                    if valLabel.SetAlpha then
                        valLabel:SetAlpha(alpha)
                    end
                    return false
                end

                items[#items + 1] = {
                    kind = "slider",
                    control = row,
                    labelCtrl = label,
                    sliderCtrl = slider,
                    baseHeight = 26,
                    gapAfter = 8,
                }

            elseif otype == "editbox" then
                local row = wm:CreateControl(NextName("EditRow"), parent, CT_CONTROL)
                local label = wm:CreateControl(NextName("EditLabel"), row, CT_LABEL)
                label:SetFont("ZoFontGame")
                label:SetColor(0.81, 0.86, 0.74, 1)
                label:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 4)
                label:SetHeight(22)
                label:SetWidth(220)
                label:SetText(Eval(opt.name) or "")
                BindTooltip(label, opt)

                local backdrop = wm:CreateControlFromVirtual(NextName("EditBD"), row, "ZO_SingleLineEditBackdrop_Keyboard")
                local edit = backdrop and wm:CreateControlFromVirtual(NextName("EditBox"), backdrop, "ZO_DefaultEditForBackdrop") or nil
                if backdrop then
                    backdrop:SetDimensions(180, 28)
                    backdrop:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 0)
                end
                if edit then
                    if edit.SetMaxInputChars and opt.maxInputChars then
                        edit:SetMaxInputChars(opt.maxInputChars)
                    end
                    if opt.isNumeric and edit.SetTextType and TEXT_TYPE_NUMERIC_UNSIGNED_INT then
                        edit:SetTextType(TEXT_TYPE_NUMERIC_UNSIGNED_INT)
                    end
                    BindTooltip(edit, opt)
                    local function Commit()
                        if opt.setFunc and edit.GetText then
                            opt.setFunc(edit:GetText() or "")
                        end
                    end
                    if edit.SetHandler then
                        edit:SetHandler("OnTextChanged", Commit)
                        edit:SetHandler("OnFocusLost", function()
                            Commit()
                            RefreshHost(host.tabId)
                        end)
                        edit:SetHandler("OnEnter", function()
                            if edit.LoseFocus then
                                edit:LoseFocus()
                            end
                            Commit()
                            RefreshHost(host.tabId)
                        end)
                    end
                end

                host.refreshers[#host.refreshers + 1] = function()
                    if edit and edit.GetText and edit.SetText then
                        local desired = tostring(opt.getFunc and opt.getFunc() or "")
                        local hasFocus = edit.HasFocus and edit:HasFocus()
                        if not hasFocus and edit:GetText() ~= desired then
                            edit:SetText(desired)
                        end
                    end
                    local disabled = EvalDisabled(opt)
                    if edit then
                        if edit.SetEditEnabled then
                            edit:SetEditEnabled(not disabled)
                        end
                        if edit.SetMouseEnabled then
                            edit:SetMouseEnabled(not disabled)
                        end
                        if edit.SetAlpha then
                            edit:SetAlpha(disabled and 0.45 or 1)
                        end
                    end
                    if label.SetAlpha then
                        label:SetAlpha(disabled and 0.45 or 1)
                    end
                    return false
                end

                items[#items + 1] = {
                    kind = "editbox",
                    control = row,
                    labelCtrl = label,
                    baseHeight = 30,
                    gapAfter = 8,
                }

            elseif otype == "dropdown" then
                local row = wm:CreateControl(NextName("DropRow"), parent, CT_CONTROL)
                local label = wm:CreateControl(NextName("DropLabel"), row, CT_LABEL)
                label:SetFont("ZoFontGame")
                label:SetColor(0.81, 0.86, 0.74, 1)
                label:SetAnchor(TOPLEFT, row, TOPLEFT, 0, 4)
                label:SetHeight(22)
                label:SetWidth(220)
                label:SetText(Eval(opt.name) or "")
                BindTooltip(label, opt)

                local dropCtrl = wm:CreateControlFromVirtual(NextName("Drop"), row, "ZO_ComboBox")
                if dropCtrl then
                    dropCtrl:SetDimensions(210, 28)
                    dropCtrl:SetAnchor(TOPRIGHT, row, TOPRIGHT, 0, 0)
                    BindTooltip(dropCtrl, opt)
                end

                local comboObj = (dropCtrl and type(ZO_ComboBox_ObjectFromContainer) == "function")
                    and ZO_ComboBox_ObjectFromContainer(dropCtrl)
                    or nil
                if comboObj and comboObj.SetSortsItems then
                    comboObj:SetSortsItems(false)
                end

                local function PopulateDropdown()
                    if not comboObj then
                        return
                    end
                    local choices = Eval(opt.choices) or {}
                    local values = Eval(opt.choicesValues)
                    local current = opt.getFunc and opt.getFunc() or nil
                    local selectedLabel = nil
                    if comboObj.ClearItems then
                        comboObj:ClearItems()
                    end
                    for cIdx = 1, #choices do
                        local choiceText = tostring(choices[cIdx])
                        local choiceVal = (type(values) == "table" and values[cIdx] ~= nil) and values[cIdx] or choiceText
                        local entry = comboObj.CreateItemEntry and comboObj:CreateItemEntry(choiceText, function()
                            if opt.setFunc then
                                opt.setFunc(choiceVal)
                            end
                            RefreshHost(host.tabId)
                        end) or nil
                        if entry and comboObj.AddItem then
                            comboObj:AddItem(entry, ZO_COMBOBOX_SUPPRESS_UPDATE)
                        end
                        if current == choiceVal or (current == choiceText and selectedLabel == nil) then
                            selectedLabel = choiceText
                        end
                    end
                    if selectedLabel and comboObj.SetSelectedItem then
                        comboObj:SetSelectedItem(selectedLabel)
                    elseif current ~= nil and comboObj.SetSelectedItem then
                        comboObj:SetSelectedItem(tostring(current))
                    end
                end
                PopulateDropdown()

                host.refreshers[#host.refreshers + 1] = function()
                    PopulateDropdown()
                    local disabled = EvalDisabled(opt)
                    if comboObj and comboObj.SetEnabled then
                        comboObj:SetEnabled(not disabled)
                    elseif dropCtrl and dropCtrl.SetMouseEnabled then
                        dropCtrl:SetMouseEnabled(not disabled)
                    end
                    local alpha = disabled and 0.45 or 1
                    if dropCtrl and dropCtrl.SetAlpha then
                        dropCtrl:SetAlpha(alpha)
                    end
                    if label.SetAlpha then
                        label:SetAlpha(alpha)
                    end
                    return false
                end

                items[#items + 1] = {
                    kind = "dropdown",
                    control = row,
                    labelCtrl = label,
                    dropCtrl = dropCtrl,
                    combo = comboObj,
                    baseHeight = 30,
                    gapAfter = 8,
                }

            elseif otype == "button" then
                local btn = wm:CreateControlFromVirtual(NextName("Btn"), parent, "ZO_DefaultButton")
                if btn then
                    btn:SetHeight(28)
                    btn:SetText(Eval(opt.name) or "")
                    BindTooltip(btn, opt)
                    if btn.SetHandler then
                        btn:SetHandler("OnClicked", function()
                            if EvalDisabled(opt) then
                                return
                            end
                            if opt.func then
                                opt.func()
                            end
                            RefreshHost(host.tabId)
                        end)
                    end

                    host.refreshers[#host.refreshers + 1] = function()
                        if btn.SetText then
                            btn:SetText(Eval(opt.name) or "")
                        end
                        SetControlEnabled(btn, not EvalDisabled(opt))
                        return false
                    end

                    items[#items + 1] = {
                        kind = "button",
                        control = btn,
                        widthMode = opt.width or "full",
                        baseHeight = 28,
                        gapAfter = 8,
                    }
                end

            elseif otype == "submenu" then
                local expanded = false
                local headerBtn = wm:CreateControlFromVirtual(NextName("SubHeader"), parent, "ZO_DefaultButton")
                local bodyContainer = wm:CreateControl(NextName("SubBody"), parent, CT_CONTROL)
                bodyContainer:SetHidden(true)

                local bodyBg = nil
                if CT_BACKDROP then
                    bodyBg = wm:CreateControl(NextName("SubBodyBG"), bodyContainer, CT_BACKDROP)
                    if bodyBg then
                        bodyBg:SetAnchor(TOPLEFT, bodyContainer, TOPLEFT, -8, -4)
                        bodyBg:SetAnchor(BOTTOMRIGHT, bodyContainer, BOTTOMRIGHT, 8, 4)
                        if bodyBg.SetEdgeSize then bodyBg:SetEdgeSize(1) end
                        if BasaTools.ApplyBackdropStyle then
                            BasaTools.ApplyBackdropStyle(bodyBg, "card", theme)
                        end
                    end
                end
                host.themedSubmenus[#host.themedSubmenus + 1] = { headerBtn = headerBtn, bodyBg = bodyBg }

                local subPrefix = NextName("Sub")
                local subItems = BuildControlList(opt.controls or {}, bodyContainer, subPrefix, host, state)

                local function UpdateHeaderLabel()
                    local marker = expanded and "[-] " or "[+] "
                    headerBtn:SetText(marker .. (Eval(opt.name) or ""))
                end
                UpdateHeaderLabel()
                if headerBtn.SetHandler then
                    headerBtn:SetHandler("OnClicked", function()
                        expanded = not expanded
                        bodyContainer:SetHidden(not expanded)
                        UpdateHeaderLabel()
                        if type(host.layoutFn) == "function" then
                            host.layoutFn()
                        end
                    end)
                end
                BindTooltip(headerBtn, opt)

                host.refreshers[#host.refreshers + 1] = function()
                    UpdateHeaderLabel()
                    return false
                end

                items[#items + 1] = {
                    kind = "submenu",
                    control = headerBtn,
                    bodyContainer = bodyContainer,
                    subItems = subItems,
                    isExpanded = function()
                        return expanded
                    end,
                    baseHeight = 26,
                    gapAfter = 8,
                }

            elseif otype == "custom" then
                local container = wm:CreateControl(NextName("Custom"), parent, CT_CONTROL)
                local minH = tonumber(opt.height) or 280
                container:SetHeight(minH)
                if type(opt.mountFunc) == "function" then
                    opt.mountFunc(container, { host = "BasaTools", tabId = host.tabId })
                end
                local refreshCustom = function()
                    if type(opt.refreshFunc) == "function" then
                        opt.refreshFunc(container)
                    end
                end
                host.refreshers[#host.refreshers + 1] = function()
                    refreshCustom()
                    return false
                end
                host.customRefreshers[#host.customRefreshers + 1] = refreshCustom

                items[#items + 1] = {
                    kind = "custom",
                    control = container,
                    baseHeight = minH,
                    fillRemaining = opt.fillRemaining and true or false,
                    gapAfter = 8,
                }
            end
        end
    end

    return items
end

local function LayoutItems(container, items, width, availableHeight)
    local y = 0
    local i = 1
    while i <= #items do
        local item = items[i]
        local ctrl = item.control
        if item.kind == "button" and item.widthMode == "half" then
            local nextItem = items[i + 1]
            local gap = 10
            local halfW = math.floor((width - gap) * 0.5)
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(halfW)
            ctrl:SetHeight(item.baseHeight)
            if nextItem and nextItem.kind == "button" and nextItem.widthMode == "half" then
                nextItem.control:ClearAnchors()
                nextItem.control:SetAnchor(TOPLEFT, container, TOPLEFT, halfW + gap, y)
                nextItem.control:SetWidth(halfW)
                nextItem.control:SetHeight(nextItem.baseHeight)
                i = i + 2
            else
                i = i + 1
            end
            y = y + item.baseHeight + item.gapAfter
        elseif item.kind == "description" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            local h = 0
            if item.titleLabel then
                item.titleLabel:SetWidth(width)
                local th = (item.titleLabel.GetTextHeight and item.titleLabel:GetTextHeight()) or 18
                h = h + math.max(18, th) + 2
            end
            item.body:SetWidth(width)
            local bh = (item.body.GetTextHeight and item.body:GetTextHeight()) or 20
            h = h + math.max(18, bh)
            ctrl:SetHeight(h)
            y = y + h + item.gapAfter
            i = i + 1
        elseif item.kind == "checkbox" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            if item.labelCtrl and item.labelCtrl.SetWidth then
                item.labelCtrl:SetWidth(math.max(120, width - 28))
            end
            y = y + item.baseHeight + item.gapAfter
            i = i + 1
        elseif item.kind == "slider" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            ctrl:SetHeight(item.baseHeight)
            if item.labelCtrl and item.labelCtrl.SetWidth then
                item.labelCtrl:SetWidth(math.max(100, width - 256))
            end
            y = y + item.baseHeight + item.gapAfter
            i = i + 1
        elseif item.kind == "editbox" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            ctrl:SetHeight(item.baseHeight)
            if item.labelCtrl and item.labelCtrl.SetWidth then
                item.labelCtrl:SetWidth(math.max(100, width - 196))
            end
            y = y + item.baseHeight + item.gapAfter
            i = i + 1
        elseif item.kind == "dropdown" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            ctrl:SetHeight(item.baseHeight)
            if item.labelCtrl and item.labelCtrl.SetWidth then
                item.labelCtrl:SetWidth(math.max(100, width - 226))
            end
            y = y + item.baseHeight + item.gapAfter
            i = i + 1
        elseif item.kind == "submenu" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            ctrl:SetHeight(item.baseHeight)
            y = y + item.baseHeight + 6
            if item.isExpanded() then
                local indent = 14
                local innerW = math.max(160, width - indent)
                local subH = LayoutItems(item.bodyContainer, item.subItems, innerW, 0)
                item.bodyContainer:ClearAnchors()
                item.bodyContainer:SetAnchor(TOPLEFT, container, TOPLEFT, indent, y)
                item.bodyContainer:SetWidth(innerW)
                item.bodyContainer:SetHeight(subH)
                item.bodyContainer:SetHidden(false)
                y = y + subH + item.gapAfter
            else
                item.bodyContainer:SetHidden(true)
            end
            i = i + 1
        elseif item.kind == "custom" then
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            local h = item.baseHeight
            if item.fillRemaining and availableHeight and availableHeight > 0 then
                local afterReserve = 8
                for j = i + 1, #items do
                    local afterItem = items[j]
                    afterReserve = afterReserve + (afterItem.baseHeight or 28) + (afterItem.gapAfter or 8)
                end
                local rem = availableHeight - y - afterReserve
                if rem > h then
                    h = rem
                end
            end
            ctrl:SetHeight(h)
            y = y + h + item.gapAfter
            i = i + 1
        else
            ctrl:ClearAnchors()
            ctrl:SetAnchor(TOPLEFT, container, TOPLEFT, 0, y)
            ctrl:SetWidth(width)
            ctrl:SetHeight(item.baseHeight or 24)
            y = y + (item.baseHeight or 24) + (item.gapAfter or 6)
            i = i + 1
        end
    end
    return y
end

function OptionsHost.Build(panel, tabId, optionsOrFn)
    if not panel or not tabId then
        return nil
    end
    local scrollContainer, scrollChild = GetScrollChild(panel)
    if not scrollContainer or not scrollChild then
        return nil
    end
    local options = Eval(optionsOrFn)
    if type(options) ~= "table" then
        return nil
    end

    local host = {
        tabId = tabId,
        panel = panel,
        scrollContainer = scrollContainer,
        scrollChild = scrollChild,
        refreshers = {},
        customRefreshers = {},
        themedHeaders = {},
        themedSubmenus = {},
        items = {},
        layoutFn = nil,
        lastWidth = 0,
        lastHeight = 0,
    }
    hosts[tabId] = host

    local prefix = "BasaToolsOpt_" .. tostring(tabId)
    host.items = BuildControlList(options, scrollChild, prefix, host, {})
    ApplyThemeToHost(host)
    if BasaTools.RegisterThemeListener then
        BasaTools.RegisterThemeListener(function()
            ApplyThemeToHost(host)
        end)
    end

    host.layoutFn = function()
        local rawW = (panel.GetWidth and panel:GetWidth()) or 0
        local rawH = (panel.GetHeight and panel:GetHeight()) or 0
        host.lastWidth = rawW
        host.lastHeight = rawH
        local w = rawW >= 240 and rawW or 580
        local sbWidth = rawget(_G, "ZO_SCROLL_BAR_WIDTH") or 16
        local contentW = math.max(200, w - sbWidth - 10)
        local viewH = rawH > 0 and rawH or 520
        scrollChild:SetWidth(contentW)
        local totalH = LayoutItems(scrollChild, host.items, contentW, viewH)
        scrollChild:SetHeight(math.max(totalH + 12, viewH))
        if type(ZO_Scroll_UpdateScrollBar) == "function" then
            ZO_Scroll_UpdateScrollBar(scrollContainer)
        end
        for i = 1, #host.customRefreshers do
            host.customRefreshers[i]()
        end
    end

    RefreshHost(tabId)
    host.layoutFn()
    if type(ZO_Scroll_ResetToTop) == "function" then
        ZO_Scroll_ResetToTop(scrollContainer)
    end
    return host
end

function BasaTools.RefreshOptionsTab(tabId)
    RefreshHost(tabId)
end

function BasaTools.LayoutOptionsTab(tabId)
    LayoutHost(tabId)
end

OptionsHost._test = {
    GetHost = function(tabId) return hosts[tabId] end,
    ClearHost = function(tabId) hosts[tabId] = nil end,
    FormatSliderValue = FormatSliderValue,
    EvalDisabled = EvalDisabled,
}
