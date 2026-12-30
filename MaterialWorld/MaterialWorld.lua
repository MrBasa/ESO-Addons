-- MaterialWorld entry: SavedVars, standalone TopLevel window, Inventory/Craft Bag footer button,
-- global keybind, optional LAM panel, and slash commands.
local C = MaterialWorld.C
local S = MaterialWorld._

local INVENTORY_BUTTON_HOSTS = {
    { parentName = "ZO_PlayerInventoryInfoBar", moneyName = "ZO_PlayerInventoryInfoBarMoney", tabsName = "ZO_PlayerInventoryTabs", btnName = "MaterialWorldInventoryButton" },
    { parentName = "ZO_CraftBagInfoBar", moneyName = "ZO_CraftBagInfoBarMoney", tabsName = "ZO_CraftBagTabs", btnName = "MaterialWorldCraftBagButton" },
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
    local root = rawget(_G, "GuiRoot")
    local maxW, maxH = 1500, 1050
    local rw, rh = nil, nil
    if root and type(root.GetDimensions) == "function" then
        rw, rh = root:GetDimensions()
        if type(rw) == "number" and rw > 0 and type(rh) == "number" and rh > 0 then
            maxW = math.min(1500, rw)
            maxH = math.min(1050, rh)
        end
    end
    local w = math.max(660, math.min(maxW, (type(g.width) == "number" and g.width) or 780))
    local h = math.max(420, math.min(maxH, (type(g.height) == "number" and g.height) or 560))
    if win.SetDimensions then
        win:SetDimensions(w, h)
    end
    if type(g.left) == "number" and type(g.top) == "number" then
        local left, top = g.left, g.top
        if type(rw) == "number" and rw > 0 and type(rh) == "number" and rh > 0 then
            left = math.max(0, math.min(left, math.max(0, rw - w)))
            top = math.max(0, math.min(top, math.max(0, rh - h)))
        end
        win:ClearAnchors()
        win:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, left, top)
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

local function IsInventorySceneActive()
    if SCENE_MANAGER and type(SCENE_MANAGER.IsShowing) == "function" then
        return SCENE_MANAGER:IsShowing("inventory") and true or false
    end
    return true
end

local function IsControlOwnHidden(ctrl)
    if not ctrl then
        return false
    end
    if type(ctrl.IsControlHidden) == "function" then
        return ctrl:IsControlHidden() and true or false
    end
    if type(ctrl.IsHidden) == "function" then
        return ctrl:IsHidden() and true or false
    end
    return false
end

local function EnsureInventorySceneHooks()
    if S.inventorySceneHooked then
        return
    end
    local hookedAny = false
    local fragShowing = rawget(_G, "SCENE_FRAGMENT_SHOWING")
    local fragShown = rawget(_G, "SCENE_FRAGMENT_SHOWN")
    for _, fragName in ipairs({ "INVENTORY_FRAGMENT", "CRAFT_BAG_FRAGMENT" }) do
        local frag = rawget(_G, fragName)
        if frag and type(frag.RegisterCallback) == "function" then
            frag:RegisterCallback("StateChange", function(_, newState)
                if fragShowing == nil or newState == fragShowing or newState == fragShown then
                    MaterialWorld.RefreshInventoryButtons()
                end
            end)
            hookedAny = true
        end
    end
    if SCENE_MANAGER and type(SCENE_MANAGER.GetScene) == "function" then
        local invScene = SCENE_MANAGER:GetScene("inventory")
        if invScene and type(invScene.RegisterCallback) == "function" then
            local sceneShowing = rawget(_G, "SCENE_SHOWING")
            local sceneShown = rawget(_G, "SCENE_SHOWN")
            local sceneHiding = rawget(_G, "SCENE_HIDING")
            local sceneHidden = rawget(_G, "SCENE_HIDDEN")
            invScene:RegisterCallback("StateChange", function(_, newState)
                if newState == sceneShowing or newState == sceneShown or newState == sceneHiding or newState == sceneHidden then
                    MaterialWorld.RefreshInventoryButtons()
                end
            end)
            hookedAny = true
        end
    end
    if hookedAny then
        S.inventorySceneHooked = true
    end
end

function MaterialWorld.RefreshInventoryButtons()
    local enabled = (not S.saved or S.saved.showInventoryButton ~= false)
    local inInvScene = IsInventorySceneActive()
    if type(S.inventoryButtons) ~= "table" then
        return
    end
    for i = 1, #INVENTORY_BUTTON_HOSTS do
        local spec = INVENTORY_BUTTON_HOSTS[i]
        local btn = S.inventoryButtons[spec.parentName]
        if btn and btn.SetHidden then
            local tabs = rawget(_G, spec.tabsName)
            local tabsHidden = IsControlOwnHidden(tabs)
            btn:SetHidden(not (enabled and inInvScene and not tabsHidden))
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
        local parent = rawget(_G, spec.parentName)
        if parent then
            local btn = S.inventoryButtons[spec.parentName] or rawget(_G, spec.btnName)
            if not btn then
                btn = WINDOW_MANAGER:CreateControl(spec.btnName, parent, CT_BUTTON)
            end
            if btn then
                S.inventoryButtons[spec.parentName] = btn
                if btn.SetDimensions then
                    btn:SetDimensions(32, 32)
                end
                if btn.SetNormalTexture then
                    btn:SetNormalTexture("EsoUI/Art/Inventory/inventory_tabIcon_Craftbag_up.dds")
                end
                if btn.SetPressedTexture then
                    btn:SetPressedTexture("EsoUI/Art/Inventory/inventory_tabIcon_Craftbag_down.dds")
                end
                if btn.SetMouseOverTexture then
                    btn:SetMouseOverTexture("EsoUI/Art/Inventory/inventory_tabIcon_Craftbag_over.dds")
                end
                if btn.SetMouseEnabled then
                    btn:SetMouseEnabled(true)
                end
                if btn.SetDrawLevel then
                    btn:SetDrawLevel(5)
                end
                if btn.ClearAnchors then
                    btn:ClearAnchors()
                end
                local money = MaterialWorld.Child(parent, "Money") or rawget(_G, spec.moneyName)
                if money and btn.SetAnchor then
                    btn:SetAnchor(RIGHT, money, LEFT, -12, 0)
                elseif btn.SetAnchor then
                    btn:SetAnchor(TOPRIGHT, parent, TOPRIGHT, -160, 1)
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
    EnsureInventorySceneHooks()
    MaterialWorld.RefreshInventoryButtons()
end

function MaterialWorld.OpenSettings()
    local lam = rawget(_G, "LibAddonMenu2")
    if lam and S.lamPanel and type(lam.OpenToPanel) == "function" then
        lam:OpenToPanel(S.lamPanel)
    end
end

function MaterialWorld.GetLamOptions()
    local priceNames = { "NPC vendor", "Tamriel Trade Centre", "Master Merchant" }
    local priceByValue = { npc = "NPC vendor", ttc = "Tamriel Trade Centre", mm = "Master Merchant" }
    local valueByName = { ["NPC vendor"] = "npc", ["Tamriel Trade Centre"] = "ttc", ["Master Merchant"] = "mm" }

    return {
        {
            type = "header",
            name = "Tracking & Display",
        },
        {
            type = "checkbox",
            name = "Enable Tracking",
            tooltip = "Record gathered materials, survey caches, daily-writ coffer contents, and hireling mail (rolling 1-7 day window).",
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
            tooltip = "Stacks identical items across characters, sources, and days (hides the Character column). Syncs with the Summary checkbox in Material World.",
            getFunc = function()
                return S.saved and S.saved.view == "summary"
            end,
            setFunc = function(checked)
                if S.saved then
                    S.saved.view = checked and "summary" or "full"
                end
                if MaterialWorld.SyncSummaryCheckbox then
                    MaterialWorld.SyncSummaryCheckbox()
                end
                if MaterialWorld.IsPanelVisible() then
                    MaterialWorld.RefreshReport()
                end
            end,
        },
        {
            type = "checkbox",
            name = "Show button in Inventory & Craft Bag",
            tooltip = "Add a quick-launch Material World icon button to the Inventory and Craft Bag windows.",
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
            type = "header",
            name = "Data & Pricing",
        },
        {
            type = "slider",
            name = "History retention (days)",
            tooltip = "Number of daily-reset days to retain in saved history (1-7 days, default 3). Lowering this value prunes older days immediately.",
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
            name = "Price Source",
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
            type = "submenu",
            name = "How to Use",
            controls = {
                {
                    type = "description",
                    text = "Material World tracks world materials, survey caches, daily-writ rewards, and hireling mail over a configurable 1-7 day window (default 3 days). Vendor buys, guild-store buys, gold, and player mail are ignored. Open it anytime from the Inventory/Craft Bag icon, your Controls keybind, the button above, or /mw (/materialworld).",
                },
            },
        },
    }
end

local function RegisterLamPanel()
    if S.lamPanel then
        return
    end
    local lam = rawget(_G, "LibAddonMenu2")
    if not lam or type(lam.RegisterAddonPanel) ~= "function" then
        return
    end

    S.lamPanel = lam:RegisterAddonPanel("MaterialWorldSettingsPanel", {
        type = "panel",
        name = "Material World",
        displayName = "Material World",
        author = "MrBasa",
        version = "1.0.0",
        slashCommand = "/mw",
        website = "https://github.com/MrBasa/ESO-Addons",
        feedback = "https://github.com/MrBasa/ESO-Addons/issues",
        donation = "https://ko-fi.com/mrbasa",
        registerForRefresh = true,
        registerForDefaults = false,
    })
    lam:RegisterOptionControls("MaterialWorldSettingsPanel", MaterialWorld.GetLamOptions())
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
        local function HandleSlash(arg)
            local cmd = string.lower(string.gsub(tostring(arg or ""), "^%s*(.-)%s*$", "%1"))
            if cmd == "settings" then
                MaterialWorld.OpenSettings()
                return
            elseif cmd == "help" then
                MaterialWorld.Open()
                MaterialWorld.ShowHelp()
                return
            end
            MaterialWorld.ToggleWindow()
        end
        SLASH_COMMANDS["/materialworld"] = HandleSlash
        SLASH_COMMANDS["/mw"] = HandleSlash
    end

    if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent and rawget(_G, "EVENT_SCREEN_RESIZED") ~= nil then
        EVENT_MANAGER:RegisterForEvent(C.ADDON_NAME .. "Resize", EVENT_SCREEN_RESIZED, function()
            local win = GetStandaloneWindow()
            if win then
                RestoreWindowGeom(win)
                MaterialWorld.OnPanelResize(S.boundPanel)
            end
        end)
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
