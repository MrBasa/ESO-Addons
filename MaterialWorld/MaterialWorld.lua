-- MaterialWorld entry: SavedVars, standalone TopLevel window, Inventory footer button,
-- global keybind, optional LAM panel, and slash commands.
local C = MaterialWorld.C
local S = MaterialWorld._

local INVENTORY_BUTTON_HOSTS = {
    { barName = "ZO_PlayerInventoryInfoBar", btnName = "MaterialWorldInventoryFooterButton" },
    { barName = "ZO_CraftBagInfoBar", btnName = "MaterialWorldCraftBagFooterButton" },
}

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
    if not S.topLevelRegistered and SCENE_MANAGER and type(SCENE_MANAGER.RegisterTopLevel) == "function" then
        SCENE_MANAGER:RegisterTopLevel(win, false)
        S.topLevelRegistered = true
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

function MaterialWorld.Open(opts)
    if opts and opts.closeMenu and SCENE_MANAGER and type(SCENE_MANAGER.ShowBaseScene) == "function" then
        if type(SCENE_MANAGER.IsShowing) ~= "function" or SCENE_MANAGER:IsShowing("gameMenuInGame") then
            SCENE_MANAGER:ShowBaseScene()
        end
    end
    if type(S.hostShow) == "function" then
        S.hostShow()
        return
    end
    local win = EnsureStandalonePanel()
    if not win then
        return
    end
    if S.topLevelRegistered and SCENE_MANAGER and type(SCENE_MANAGER.ShowTopLevel) == "function" then
        SCENE_MANAGER:ShowTopLevel(win)
    else
        win:SetHidden(false)
    end
    if win.BringWindowToTop then
        win:BringWindowToTop()
    end
    MaterialWorld.OnPanelShown(S.boundPanel)
end

function MaterialWorld.HideWindow()
    local win = GetStandaloneWindow()
    if not win then
        return
    end
    if S.topLevelRegistered and SCENE_MANAGER and type(SCENE_MANAGER.HideTopLevel) == "function" then
        SCENE_MANAGER:HideTopLevel(win)
    else
        win:SetHidden(true)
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
    local isHidden = true
    if win.IsControlHidden then
        isHidden = win:IsControlHidden()
    elseif win.IsHidden then
        isHidden = win:IsHidden()
    end
    if isHidden then
        MaterialWorld.Open()
    else
        MaterialWorld.HideWindow()
    end
end

function MaterialWorld.RefreshInventoryButtons()
    local show = not S.saved or S.saved.showInventoryButton ~= false
    if type(S.inventoryButtons) ~= "table" then
        return
    end
    for _, btn in pairs(S.inventoryButtons) do
        if btn and btn.SetHidden then
            btn:SetHidden(not show)
        end
    end
end

function MaterialWorld.EnsureInventoryButtons()
    if not WINDOW_MANAGER or type(WINDOW_MANAGER.CreateControl) ~= "function" then
        return
    end
    if type(S.inventoryButtons) ~= "table" then
        S.inventoryButtons = {}
    end
    for i = 1, #INVENTORY_BUTTON_HOSTS do
        local spec = INVENTORY_BUTTON_HOSTS[i]
        local bar = rawget(_G, spec.barName)
        if bar then
            local btn = S.inventoryButtons[spec.barName] or rawget(_G, spec.btnName)
            if not btn then
                btn = WINDOW_MANAGER:CreateControl(spec.btnName, bar, CT_BUTTON)
            end
            if btn then
                S.inventoryButtons[spec.barName] = btn
                if btn.SetDimensions then
                    btn:SetDimensions(28, 28)
                end
                if btn.SetNormalTexture then
                    btn:SetNormalTexture("EsoUI/Art/Inventory/inventory_tabIcon_crafting_up.dds")
                end
                if btn.SetPressedTexture then
                    btn:SetPressedTexture("EsoUI/Art/Inventory/inventory_tabIcon_crafting_down.dds")
                end
                if btn.SetMouseOverTexture then
                    btn:SetMouseOverTexture("EsoUI/Art/Inventory/inventory_tabIcon_crafting_over.dds")
                end
                if btn.SetMouseEnabled then
                    btn:SetMouseEnabled(true)
                end
                if btn.ClearAnchors then
                    btn:ClearAnchors()
                end
                local money = MaterialWorld.Child(bar, "Money") or rawget(_G, spec.barName .. "Money")
                if money and btn.SetAnchor then
                    btn:SetAnchor(RIGHT, money, LEFT, -12, 0)
                elseif btn.SetAnchor then
                    btn:SetAnchor(TOPRIGHT, bar, TOPRIGHT, -140, 3)
                end
                if btn.SetHandler then
                    btn:SetHandler("OnClicked", function()
                        MaterialWorld.ToggleWindow()
                    end)
                    btn:SetHandler("OnMouseEnter", function(ctrl)
                        if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                            ZO_Tooltips_ShowTextTooltip(ctrl, TOP, "Material World\nClick to toggle Material World (/mw)")
                        end
                    end)
                    btn:SetHandler("OnMouseExit", function()
                        if type(ZO_Tooltips_HideTextTooltip) == "function" then
                            ZO_Tooltips_HideTextTooltip()
                        end
                    end)
                end
            end
        end
    end
    MaterialWorld.RefreshInventoryButtons()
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
        name = "Material World",
        displayName = "Material World",
        author = "MrBasa",
        version = "1.0.0",
        website = "https://github.com/MrBasa/ESO-Addons",
        feedback = "https://github.com/MrBasa/ESO-Addons/issues",
        donation = "https://ko-fi.com/mrbasa",
        registerForRefresh = true,
        registerForDefaults = false,
    })
    lam:RegisterOptionControls("MaterialWorldSettingsPanel", {
        {
            type = "checkbox",
            name = "Enable recording",
            tooltip = "Record gathered materials, survey caches, daily-writ coffer contents, and hireling mail (rolling 1–7 day window).",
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
            tooltip = "Stack identical items across characters (with separate Unit and Total gold columns). Off shows one row per item per character.",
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
            type = "checkbox",
            name = "Show button in Inventory & Craft Bag",
            tooltip = "Add a quick-launch Material World icon button to the footer bar of the Inventory and Craft Bag windows.",
            getFunc = function()
                return not S.saved or S.saved.showInventoryButton ~= false
            end,
            setFunc = function(checked)
                if S.saved then
                    S.saved.showInventoryButton = checked and true or false
                end
                MaterialWorld.EnsureInventoryButtons()
            end,
        },
        {
            type = "slider",
            name = "History retention (days)",
            tooltip = "Number of daily-reset days to retain in saved history (1–7 days, default 3). Lowering this value prunes older days immediately.",
            min = C.MIN_RETENTION_DAYS or 1,
            max = C.MAX_RETENTION_DAYS or 7,
            step = 1,
            format = "%d",
            getFunc = function()
                return MaterialWorld.RetentionDays()
            end,
            setFunc = function(val)
                if S.saved then
                    S.saved.retentionDays = MaterialWorld.NormalizeRetentionDays(val)
                end
                MaterialWorld.PruneOldDays()
                if MaterialWorld.IsPanelVisible() then
                    MaterialWorld.RefreshFilterCombos()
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
            name = "Open Material World",
            tooltip = "Close Settings and open the Material World table window (same as /mw or /materialworld).",
            func = function()
                MaterialWorld.Open({ closeMenu = true })
            end,
        },
        {
            type = "description",
            title = "How to Use",
            text = "Material World tracks world materials, survey caches, daily-writ rewards, and hireling mail over a configurable 1–7 day window (default 3 days). Vendor buys, guild-store buys, gold, and player mail are ignored. Open it anytime from the Inventory/Craft Bag footer icon, your Controls keybind, or /mw (/materialworld).",
        },
    })
end

function MaterialWorld.Initialize(savedVars)
    S.saved = savedVars
    if S.saved then
        if S.saved.showInventoryButton == nil then
            S.saved.showInventoryButton = true
        end
        S.saved.retentionDays = MaterialWorld.NormalizeRetentionDays(S.saved.retentionDays)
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
    MaterialWorld.EnsureInventoryButtons()
    RegisterLamPanel()

    if type(ZO_CreateStringId) == "function" then
        ZO_CreateStringId("SI_BINDING_CATEGORY_MATERIALWORLD", "Material World")
        ZO_CreateStringId("SI_BINDING_NAME_MATERIALWORLD_TOGGLE", "Toggle Material World")
    end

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
            showInventoryButton = true,
            retentionDays = C.RETENTION_DAYS,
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

        EVENT_MANAGER:RegisterForEvent(C.ADDON_NAME .. "FooterInit", EVENT_PLAYER_ACTIVATED, function()
            EVENT_MANAGER:UnregisterForEvent(C.ADDON_NAME .. "FooterInit", EVENT_PLAYER_ACTIVATED)
            MaterialWorld.EnsureInventoryButtons()
        end)

        EVENT_MANAGER:RegisterForEvent(C.ADDON_NAME .. "Deactivated", EVENT_PLAYER_DEACTIVATED, function()
            MaterialWorld.PersistLog()
        end)

        MaterialWorld.GetLogger():Info("loaded")
    end)
end
