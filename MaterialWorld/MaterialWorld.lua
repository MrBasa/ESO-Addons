-- MaterialWorld entry: SavedVars, standalone window, optional LAM panel, slash commands.
local C = MaterialWorld.C
local S = MaterialWorld._

local function GetStandaloneWindow()
    return rawget(_G, "MaterialWorldWindow")
end

local function SaveWindowGeom(win)
    if not win or not S.saved then
        return
    end
    if type(S.saved.window) ~= "table" then
        S.saved.window = {}
    end
    S.saved.window.left = win:GetLeft()
    S.saved.window.top = win:GetTop()
    S.saved.window.width = win:GetWidth()
    S.saved.window.height = win:GetHeight()
end

local function RestoreWindowGeom(win)
    if not win or not S.saved or type(S.saved.window) ~= "table" then
        return
    end
    local g = S.saved.window
    if type(g.width) == "number" and type(g.height) == "number" then
        win:SetDimensions(math.max(660, math.min(1500, g.width)), math.max(420, math.min(1050, g.height)))
    end
    if type(g.left) == "number" and type(g.top) == "number" then
        win:ClearAnchors()
        win:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, g.left, g.top)
    end
end

local function EnsureStandalonePanel()
    local win = GetStandaloneWindow()
    if not win then
        return nil
    end
    if not S.standaloneBuilt and WINDOW_MANAGER and type(WINDOW_MANAGER.CreateControlFromVirtual) == "function" then
        local content = MaterialWorld.Child(win, "Content") or win
        local panel = WINDOW_MANAGER:CreateControlFromVirtual("MaterialWorldStandalonePanel", content, "MaterialWorldPanel")
        if panel then
            panel:ClearAnchors()
            panel:SetAnchorFill(content)
            MaterialWorld.BindPanel(panel)
            S.standaloneBuilt = true
        end
    end
    if not S.windowGeomBound then
        RestoreWindowGeom(win)
        if win.SetHandler then
            win:SetHandler("OnMoveStop", function(ctrl)
                SaveWindowGeom(ctrl)
            end)
            win:SetHandler("OnResizeStop", function(ctrl)
                SaveWindowGeom(ctrl)
                MaterialWorld.OnPanelResize(S.boundPanel)
            end)
            win:SetHandler("OnShow", function()
                MaterialWorld.OnPanelShown(S.boundPanel)
            end)
        end
        S.windowGeomBound = true
    end
    return win
end

function MaterialWorld.SetHostShow(fn)
    if fn == nil or type(fn) == "function" then
        S.hostShow = fn
    end
end

function MaterialWorld.Open()
    if type(S.hostShow) == "function" then
        S.hostShow()
        return
    end
    local win = EnsureStandalonePanel()
    if win then
        win:SetHidden(false)
        MaterialWorld.OnPanelShown(S.boundPanel)
    end
end

function MaterialWorld.ToggleWindow()
    if type(S.hostShow) == "function" then
        S.hostShow()
        return
    end
    local win = EnsureStandalonePanel()
    if not win then
        return
    end
    if win.IsHidden and win:IsHidden() then
        win:SetHidden(false)
        MaterialWorld.OnPanelShown(S.boundPanel)
    else
        win:SetHidden(true)
    end
end

local function RegisterLamPanel()
    if S.lamPanel then
        return
    end
    local lam = rawget(_G, "LibAddonMenu2")
    if not lam or type(lam.RegisterAddonPanel) ~= "function" then
        return
    end
    local priceNames = { "NPC vendor", "Tamriel Trade Centre", "Master Merchant" }
    local priceByValue = { npc = "NPC vendor", ttc = "Tamriel Trade Centre", mm = "Master Merchant" }
    local valueByName = { ["NPC vendor"] = "npc", ["Tamriel Trade Centre"] = "ttc", ["Master Merchant"] = "mm" }

    S.lamPanel = lam:RegisterAddonPanel("MaterialWorldSettingsPanel", {
        type = "panel",
        name = "MaterialWorld",
        displayName = "|cFF69B4MaterialWorld|r",
        author = "mrbasa",
        version = "1.0.0",
        registerForRefresh = true,
        registerForDefaults = false,
    })
    lam:RegisterOptionControls("MaterialWorldSettingsPanel", {
        {
            type = "checkbox",
            name = "Enable recording",
            tooltip = "Record gathered materials, survey caches, daily-writ coffer contents, and hireling mail (rolling 3-day window).",
            getFunc = function()
                return S.saved and S.saved.enabled ~= false
            end,
            setFunc = function(checked)
                if S.saved then
                    S.saved.enabled = checked and true or false
                end
                MaterialWorld.SetEnabled(checked)
                if MaterialWorld.IsPanelVisible() then
                    MaterialWorld.RefreshReport()
                end
            end,
        },
        {
            type = "checkbox",
            name = "Summary view",
            tooltip = "Stack identical items across characters. Off shows one row per item per character.",
            getFunc = function()
                return S.saved and S.saved.view == "summary"
            end,
            setFunc = function(checked)
                if S.saved then
                    S.saved.view = checked and "summary" or "full"
                end
                if MaterialWorld.IsPanelVisible() then
                    MaterialWorld.RefreshReport()
                end
            end,
        },
        {
            type = "dropdown",
            name = "Price source",
            tooltip = "Pricing source used when LibPrice is installed.",
            choices = priceNames,
            getFunc = function()
                local v = (S.saved and S.saved.priceSource) or "npc"
                return priceByValue[v] or "NPC vendor"
            end,
            setFunc = function(name)
                if S.saved then
                    S.saved.priceSource = valueByName[name] or "npc"
                end
                if MaterialWorld.IsPanelVisible() then
                    MaterialWorld.RefreshFilterCombos()
                    MaterialWorld.RefreshReport()
                end
            end,
        },
        {
            type = "button",
            name = "Open MaterialWorld",
            tooltip = "Open the MaterialWorld table window (same as /mw or /materialworld).",
            func = function()
                MaterialWorld.Open()
            end,
        },
        {
            type = "description",
            title = "How to Use",
            text = "MaterialWorld tracks world materials, survey caches, daily-writ rewards, and hireling mail over the last 3 daily-reset days. Vendor buys, guild-store buys, gold, and player mail are ignored. Use /materialworld or /mw to open the full filterable table.",
        },
    })
end

function MaterialWorld.Initialize(savedVars)
    S.saved = savedVars
    if S.saved then
        if type(S.saved.dayKey) == "string" and S.saved.dayKey ~= "" then
            S.selectedDayKey = S.saved.dayKey
        end
        if type(S.saved.char) == "string" and S.saved.char ~= "" then
            S.selectedChar = S.saved.char
        end
        if S.saved.category == C.SOURCE_WRIT
            or S.saved.category == C.SOURCE_HIRELING
            or S.saved.category == C.SOURCE_WORLD
        then
            S.selectedCategory = S.saved.category
        else
            S.selectedCategory = "all"
        end
        if type(S.saved.sortKey) == "string" and C.SORT_KEYS[S.saved.sortKey] then
            S.sortKey = S.saved.sortKey
        end
        if S.saved.sortAsc ~= nil then
            S.sortAsc = S.saved.sortAsc and true or false
        end
    end
    MaterialWorld.LoadLogFromSaved()
    MaterialWorld.PruneOldDays()
    MaterialWorld.SetEnabled(S.saved and S.saved.enabled ~= false)
    RegisterLamPanel()

    if SLASH_COMMANDS then
        SLASH_COMMANDS["/materialworld"] = MaterialWorld.ToggleWindow
        SLASH_COMMANDS["/mw"] = MaterialWorld.ToggleWindow
    end
end

if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
    EVENT_MANAGER:RegisterForEvent(C.ADDON_NAME, EVENT_ADD_ON_LOADED, function(_, addonName)
        if addonName ~= C.ADDON_NAME then
            return
        end
        EVENT_MANAGER:UnregisterForEvent(C.ADDON_NAME, EVENT_ADD_ON_LOADED)

        local defaults = {
            enabled = true,
            view = "full",
            priceSource = "npc",
            dayKey = nil,
            char = "all",
            category = "all",
            sortKey = "item",
            sortAsc = true,
            encoded = {},
            window = {},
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
            S.saved = ZO_SavedVars:NewAccountWide("MaterialWorldSaved", C.SV_VERSION, nil, defaults, profile, displayName)
        else
            S.saved = defaults
        end
        MaterialWorld.Initialize(S.saved)

        EVENT_MANAGER:RegisterForEvent(C.ADDON_NAME .. "Deactivated", EVENT_PLAYER_DEACTIVATED, function()
            MaterialWorld.PersistLog()
        end)

        MaterialWorld.GetLogger():Info("loaded")
    end)
end
