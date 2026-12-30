-- Shared helpers and centralized theme system for BasaTools.
BasaTools = BasaTools or {}

-- Keep in sync with ## Title: |cFF69B4BasaTools|r in BasaTools.txt (manifests are static).
BasaTools.BRAND_COLOR_HEX = "FF69B4"

local loggers = {}
local boundChecks = {}
local themeListeners = {}

-- ---------------------------------------------------------------------------
-- Centralized Theme Palette & Presets
-- ---------------------------------------------------------------------------
BasaTools.THEME_PRESETS = {
    {
        id = "basa-pink-slate",
        name = "Basa Pink Slate",
        surface = "0D0F18",
        card = "141724",
        border = "343A52",
        accent = "FF69B4",
        header = "EEDB8C",
        guildTag = "6EE7A8",
        opacity = 94,
    },
    {
        id = "fury-indigo",
        name = "Fury Indigo",
        surface = "101222",
        card = "171A30",
        border = "4C5496",
        accent = "7C8CFF",
        header = "9EB0FF",
        guildTag = "7CE6B8",
        opacity = 94,
    },
    {
        id = "obsidian-gold",
        name = "Obsidian Gold",
        surface = "0E0E10",
        card = "16161B",
        border = "4C432F",
        accent = "E5B84B",
        header = "F2D57E",
        guildTag = "86EFAC",
        opacity = 95,
    },
    {
        id = "emerald-slate",
        name = "Emerald Slate",
        surface = "0B1211",
        card = "121D1B",
        border = "2B4A42",
        accent = "3ED695",
        header = "EEDB8C",
        guildTag = "5EEAD4",
        opacity = 94,
    },
    {
        id = "eso-classic-dark",
        name = "ESO Classic Dark",
        surface = "0B0A08",
        card = "14120F",
        border = "4E4638",
        accent = "C5B076",
        header = "EEDB8C",
        guildTag = "7AE582",
        opacity = 92,
    },
}

local THEME_COLOR_KEYS = {
    surface = true,
    card = true,
    border = true,
    accent = true,
    header = true,
    guildTag = true,
}

local function NormalizeHex(hex)
    if type(hex) ~= "string" then
        return nil
    end
    local clean = string.gsub(hex, "^#", "")
    clean = string.upper(string.gsub(clean, "%s+", ""))
    if #clean == 6 and string.match(clean, "^%x%x%x%x%x%x$") then
        return clean
    end
    return nil
end

function BasaTools.HexToRGB(hex)
    local clean = NormalizeHex(hex)
    if not clean then
        return 1, 1, 1
    end
    local r = tonumber(string.sub(clean, 1, 2), 16) or 255
    local g = tonumber(string.sub(clean, 3, 4), 16) or 255
    local b = tonumber(string.sub(clean, 5, 6), 16) or 255
    return r / 255, g / 255, b / 255
end

function BasaTools.RGBToHex(r, g, b)
    local function byte(x)
        local n = math.floor((tonumber(x) or 0) * 255 + 0.5)
        if n < 0 then
            n = 0
        elseif n > 255 then
            n = 255
        end
        return n
    end
    return string.format("%02X%02X%02X", byte(r), byte(g), byte(b))
end

local function FindThemePreset(id)
    for i = 1, #BasaTools.THEME_PRESETS do
        if BasaTools.THEME_PRESETS[i].id == id then
            return BasaTools.THEME_PRESETS[i]
        end
    end
    return BasaTools.THEME_PRESETS[1]
end

local function EnsureThemeSaved()
    local sv = (type(BasaTools.GetSaved) == "function") and BasaTools.GetSaved() or nil
    if type(sv) ~= "table" then
        return nil
    end
    if type(sv.theme) ~= "table" then
        sv.theme = { preset = "basa-pink-slate", colors = {}, opacity = nil }
    end
    if type(sv.theme.colors) ~= "table" then
        sv.theme.colors = {}
    end
    if type(sv.theme.preset) ~= "string" or sv.theme.preset == "" then
        sv.theme.preset = "basa-pink-slate"
    end
    return sv.theme
end

function BasaTools.GetTheme()
    local cfg = EnsureThemeSaved()
    local preset = FindThemePreset(cfg and cfg.preset or "basa-pink-slate")
    local resolved = {
        id = preset.id,
        name = preset.name,
        surface = preset.surface,
        card = preset.card,
        border = preset.border,
        accent = preset.accent,
        header = preset.header,
        guildTag = preset.guildTag,
        opacity = preset.opacity,
        text = "EEF0F6",
        muted = "8E94AA",
    }
    if cfg then
        for k in pairs(THEME_COLOR_KEYS) do
            local ov = NormalizeHex(cfg.colors[k])
            if ov then
                resolved[k] = ov
            end
        end
        if type(cfg.opacity) == "number" then
            local op = math.floor(cfg.opacity + 0.5)
            if op < 70 then
                op = 70
            elseif op > 100 then
                op = 100
            end
            resolved.opacity = op
        end
    end
    return resolved
end

function BasaTools.RegisterThemeListener(fn)
    if type(fn) ~= "function" then
        return
    end
    for i = 1, #themeListeners do
        if themeListeners[i] == fn then
            return
        end
    end
    themeListeners[#themeListeners + 1] = fn
end

function BasaTools.NotifyThemeChanged()
    local theme = BasaTools.GetTheme()
    for i = 1, #themeListeners do
        local fn = themeListeners[i]
        pcall(fn, theme)
    end
end

function BasaTools.SetThemePreset(id)
    local preset = FindThemePreset(id)
    local cfg = EnsureThemeSaved()
    if cfg then
        cfg.preset = preset.id
        cfg.colors = {}
        cfg.opacity = nil
    end
    BasaTools.NotifyThemeChanged()
end

function BasaTools.SetThemeColor(key, hex)
    if not THEME_COLOR_KEYS[key] then
        return false
    end
    local clean = NormalizeHex(hex)
    if not clean then
        return false
    end
    local cfg = EnsureThemeSaved()
    if cfg then
        cfg.colors[key] = clean
    end
    BasaTools.NotifyThemeChanged()
    return true
end

function BasaTools.SetThemeOpacity(pct)
    local n = tonumber(pct)
    if not n then
        return false
    end
    n = math.floor(n + 0.5)
    if n < 70 then
        n = 70
    elseif n > 100 then
        n = 100
    end
    local cfg = EnsureThemeSaved()
    if cfg then
        cfg.opacity = n
    end
    BasaTools.NotifyThemeChanged()
    return true
end

function BasaTools.ResetTheme()
    local cfg = EnsureThemeSaved()
    if cfg then
        cfg.colors = {}
        cfg.opacity = nil
    end
    BasaTools.NotifyThemeChanged()
end

function BasaTools.ApplyBackdropStyle(ctrl, kind, theme)
    if not ctrl then
        return
    end
    local t = theme or BasaTools.GetTheme()
    local op = (t.opacity or 94) / 100
    local sr, sg, sb = BasaTools.HexToRGB(t.surface)
    local cr, cg, cb = BasaTools.HexToRGB(t.card)
    local br, bg, bb = BasaTools.HexToRGB(t.border)

    if ctrl.SetCenterTexture then
        ctrl:SetCenterTexture("")
    end
    if ctrl.SetEdgeTexture then
        ctrl:SetEdgeTexture("", 1, 1, 1)
    end
    if kind == "card" then
        if ctrl.SetCenterColor then
            ctrl:SetCenterColor(cr, cg, cb, math.max(0.55, math.min(1, op - 0.02)))
        end
        if ctrl.SetEdgeColor then
            ctrl:SetEdgeColor(br, bg, bb, 0.85)
        end
    elseif kind == "pill" then
        if ctrl.SetCenterColor then
            ctrl:SetCenterColor(sr, sg, sb, math.min(0.95, op))
        end
        if ctrl.SetEdgeColor then
            ctrl:SetEdgeColor(br, bg, bb, 0.90)
        end
    else
        if ctrl.SetCenterColor then
            ctrl:SetCenterColor(sr, sg, sb, op)
        end
        if ctrl.SetEdgeColor then
            ctrl:SetEdgeColor(br, bg, bb, 0.95)
        end
    end
end

local function ChatSystem(msg)
    if CHAT_ROUTER and type(CHAT_ROUTER.AddSystemMessage) == "function" then
        CHAT_ROUTER:AddSystemMessage(msg)
    elseif type(d) == "function" then
        d(msg)
    end
end

--- Chat progress for SavedVariables / data migrations (suite-wide).
--- phase: "start" | "ok" | "fail"
function BasaTools.NotifyMigration(addonName, description, phase, detail)
    local who = addonName or "BasaTools"
    local what = description or "data migration"
    local suffix = ""
    if type(detail) == "string" and detail ~= "" then
        suffix = " — " .. detail
    end
    if phase == "start" then
        ChatSystem(string.format("[%s] Migrating: %s…", who, what))
        return
    end
    if phase == "ok" then
        ChatSystem(string.format("[%s] Migration OK: %s%s", who, what, suffix))
        return
    end
    if phase == "fail" then
        ChatSystem(string.format("[%s] Migration FAILED: %s%s", who, what, suffix))
        return
    end
    ChatSystem(string.format("[%s] Migration (%s): %s%s", who, tostring(phase), what, suffix))
end

function BasaTools.GetLogger(addonName)
    local name = addonName or "BasaTools"
    if loggers[name] then
        return loggers[name]
    end
    local lib = rawget(_G, "LibDebugLogger")
    local logger
    if type(lib) == "function" then
        logger = lib(name)
    elseif type(lib) == "table" and type(lib.Create) == "function" then
        logger = lib.Create(name)
    else
        -- Variadic stubs so LuaLS matches LibDebugLogger call sites (:Info(msg)).
        logger = {
            Debug = function(_, ...) end,
            Info = function(_, ...) end,
            Warn = function(_, msg, ...)
                if type(d) == "function" then
                    d(name .. ": " .. tostring(msg))
                end
            end,
            Error = function(_, msg, ...)
                if type(d) == "function" then
                    d(name .. " ERROR: " .. tostring(msg))
                end
            end,
        }
    end
    loggers[name] = logger
    return logger
end

function BasaTools.Child(parent, name)
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

--- Sanitize pipe markup for panel / EditBox display.
--- opts.stripItemLinks (default true): replace |H links with names
--- opts.editBoxStrict (default false): also strip /c mangled colors and trim
function BasaTools.SanitizeMarkup(text, opts)
    opts = opts or {}
    if text == nil then
        return ""
    end
    local s = tostring(text)
    local stripLinks = opts.stripItemLinks ~= false
    if stripLinks then
        s = string.gsub(s, "(|H.-|h.-|h)", function(link)
            if type(GetItemLinkName) == "function" then
                local name = GetItemLinkName(link)
                if type(name) == "string" and name ~= "" then
                    return name
                end
            end
            local inner = string.match(link, "|h(.-)|h")
            if inner and inner ~= "" then
                return inner
            end
            return "[item]"
        end)
    end
    s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|C%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    s = string.gsub(s, "|R", "")
    if opts.editBoxStrict then
        s = string.gsub(s, "/c%x%x%x%x%x%x%x%x", "")
        s = string.gsub(s, "/C%x%x%x%x%x%x%x%x", "")
        s = string.gsub(s, "/r", "")
        s = string.gsub(s, "/R", "")
    end
    s = string.gsub(s, "|", " ")
    if not opts.preserveBrackets then
        s = string.gsub(s, "%[", "(")
        s = string.gsub(s, "%]", ")")
    end
    if opts.editBoxStrict then
        s = string.gsub(s, "^%s+", "")
        s = string.gsub(s, "%s+$", "")
    end
    return s
end

local function ColorByte(x)
    local n = math.floor((tonumber(x) or 1) * 255 + 0.5)
    if n < 0 then
        n = 0
    elseif n > 255 then
        n = 255
    end
    return n
end

function BasaTools.ColorizeLine(text, r, g, b)
    if type(text) ~= "string" or text == "" then
        return text or ""
    end
    if ZO_ColorDef and ZO_ColorDef.New then
        local def = ZO_ColorDef:New(r, g, b, 1)
        if def and def.Colorize then
            return def:Colorize(text)
        end
    end
    return string.format("|cFF%02X%02X%02X%s|r", ColorByte(r), ColorByte(g), ColorByte(b), text)
end

function BasaTools.BindCheck(control, label, tooltip, getFn, setFn)
    if not control then
        return
    end
    if not boundChecks[control] then
        ZO_CheckButton_SetLabelText(control, label)
        ZO_CheckButton_SetToggleFunction(control, function(button, checked)
            local on = checked
            if on == nil then
                on = ZO_CheckButton_IsChecked(control)
            end
            setFn(on and true or false)
        end)
        if tooltip then
            local function ShowTip(anchorCtrl)
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    ZO_Tooltips_ShowTextTooltip(anchorCtrl, TOP, tooltip)
                end
            end
            local function HideTip()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end
            if control.SetHandler then
                control:SetHandler("OnMouseEnter", function()
                    ShowTip(control)
                end)
                control:SetHandler("OnMouseExit", HideTip)
            end
            local tipLabel = control.label or BasaTools.Child(control, "Label")
            if tipLabel and tipLabel.SetHandler then
                tipLabel:SetHandler("OnMouseEnter", function()
                    ShowTip(tipLabel)
                end)
                tipLabel:SetHandler("OnMouseExit", HideTip)
            end
        end
        boundChecks[control] = true
    end
    if getFn() then
        ZO_CheckButton_SetChecked(control)
    else
        ZO_CheckButton_SetUnchecked(control)
    end
end

--- Clear a ZO_ScrollList and commit data entries of a single type.
function BasaTools.CommitScrollList(list, entries, dataType, resetToTop)
    if not list or type(ZO_ScrollList_Clear) ~= "function" then
        return
    end
    dataType = dataType or 1
    ZO_ScrollList_Clear(list)
    local scrollData = ZO_ScrollList_GetDataList(list)
    for i = 1, #entries do
        table.insert(scrollData, ZO_ScrollList_CreateDataEntry(dataType, entries[i]))
    end
    ZO_ScrollList_Commit(list)
    if resetToTop ~= false and type(ZO_ScrollList_ResetToTop) == "function" then
        ZO_ScrollList_ResetToTop(list)
    end
end

local boundTruncatedTips = {}

--- Show full label text in a tooltip on hover when the label is truncated.
function BasaTools.BindTruncatedTooltip(label)
    if not label or boundTruncatedTips[label] or not label.SetHandler then
        return
    end
    if label.SetMouseEnabled then
        label:SetMouseEnabled(true)
    end
    label:SetHandler("OnMouseEnter", function(ctrl)
        if ctrl.WasTruncated and ctrl:WasTruncated() and ctrl.GetText then
            local text = ctrl:GetText()
            if type(text) == "string" and text ~= "" and type(ZO_Tooltips_ShowTextTooltip) == "function" then
                ZO_Tooltips_ShowTextTooltip(ctrl, TOP, text)
            end
        end
    end)
    label:SetHandler("OnMouseExit", function()
        if type(ZO_Tooltips_HideTextTooltip) == "function" then
            ZO_Tooltips_HideTextTooltip()
        end
    end)
    boundTruncatedTips[label] = true
end

--- Lay out controls left-to-right within container width, wrapping onto new rows.
--- items: array of controls or { control, gapX, offsetY, keepWithNext }
--- opts: { startX, startY, gapX, rowGap, rowHeight, maxWidth }
--- Returns total height consumed from startY.
function BasaTools.LayoutFlow(container, items, opts)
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

BasaTools._testShared = {
    SnapshotThemeListeners = function()
        return themeListeners
    end,
    SetThemeListeners = function(list)
        themeListeners = list or {}
    end,
}
