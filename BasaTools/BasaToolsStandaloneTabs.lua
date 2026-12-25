-- Optional dynamic tabs for standalone add-ons (zero circular dependencies),
-- plus hot-pink (#FF69B4) brand title styling when BasaTools is active.
BasaTools = BasaTools or {}

local BRANDED_ADDONS = {
    PortAuthority = true,
    DungeonDash = true,
    MaterialWorld = true,
}

local BRANDED_LAM_PANELS = {
    PortAuthoritySettingsPanel = "Port Authority",
    DungeonDashSettingsPanel = "Dungeon Dash",
    MaterialWorldSettingsPanel = "Material World",
}

local addOnManagerHooked = false
local lamBrandHooked = false

local function BrandColorize(plainText)
    local hex = BasaTools.BRAND_COLOR_HEX or "FF69B4"
    local clean = tostring(plainText or "")
    clean = string.gsub(clean, "|c%x%x%x%x%x%x", "")
    clean = string.gsub(clean, "|r", "")
    return "|c" .. hex .. clean .. "|r"
end

function BasaTools.TintAddOnManagerMasterList(manager)
    if type(manager) ~= "table" or type(manager.addonTypes) ~= "table" then
        return
    end
    for _, list in pairs(manager.addonTypes) do
        if type(list) == "table" then
            for i = 1, #list do
                local entry = list[i]
                if type(entry) == "table" and BRANDED_ADDONS[entry.addOnFileName] then
                    local base = (type(entry.strippedAddOnName) == "string" and entry.strippedAddOnName ~= "")
                        and entry.strippedAddOnName
                        or entry.addOnName
                    if type(base) == "string" and base ~= "" then
                        entry.addOnName = BrandColorize(base)
                    end
                end
            end
        end
    end
end

function BasaTools.TintLamPanel(panel)
    if type(panel) ~= "table" and type(panel) ~= "userdata" then
        return
    end
    local panelName = panel.GetName and panel:GetName() or nil
    local baseTitle = panelName and BRANDED_LAM_PANELS[panelName] or nil
    if not baseTitle and type(panel.data) == "table" then
        for _, label in pairs(BRANDED_LAM_PANELS) do
            if panel.data.name == label then
                baseTitle = label
                break
            end
        end
    end
    if not baseTitle then
        return
    end
    local colored = BrandColorize(baseTitle)
    if type(panel.data) == "table" then
        panel.data.displayName = colored
    end
    if panel.label and panel.label.SetText then
        panel.label:SetText(colored)
    end
end

function BasaTools.ApplyBrandTitleStyling()
    if not addOnManagerHooked and ZO_AddOnManager and type(ZO_AddOnManager.BuildMasterList) == "function"
        and type(SecurePostHook) == "function"
    then
        addOnManagerHooked = true
        SecurePostHook(ZO_AddOnManager, "BuildMasterList", function(manager)
            BasaTools.TintAddOnManagerMasterList(manager)
        end)
    end
    local mgr = rawget(_G, "ADD_ON_MANAGER")
    if mgr then
        BasaTools.TintAddOnManagerMasterList(mgr)
    end

    for panelId in pairs(BRANDED_LAM_PANELS) do
        local panel = rawget(_G, panelId)
        if panel then
            BasaTools.TintLamPanel(panel)
        end
    end
    local lam = rawget(_G, "LibAddonMenu2")
    if type(lam) == "table" and type(lam.panels) == "table" then
        for _, panel in pairs(lam.panels) do
            BasaTools.TintLamPanel(panel)
        end
    end
    if not lamBrandHooked and CALLBACK_MANAGER and type(CALLBACK_MANAGER.RegisterCallback) == "function" then
        lamBrandHooked = true
        CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", function(panel)
            BasaTools.TintLamPanel(panel)
        end)
    end
end

BasaTools.RegisterTab({
    id = "PortAuthority",
    title = "Port Authority",
    tooltip = "Favorite wayshrines, houses & visited player homes, notes, and travel settings.",
    texture = "EsoUI/Art/Icons/poi/poi_wayshrine_complete.dds",
    panelTemplate = "BasaToolsOptionsPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "PortAuthority")
        return type(t) == "table" and type(t.GetLamOptions) == "function"
    end,
    buildPanel = function(panel)
        if PortAuthority and type(PortAuthority.GetLamOptions) == "function" and BasaTools.OptionsHost then
            BasaTools.OptionsHost.Build(panel, "PortAuthority", PortAuthority.GetLamOptions)
        end
    end,
    onShown = function()
        if type(BasaTools.RefreshOptionsTab) == "function" then
            BasaTools.RefreshOptionsTab("PortAuthority")
        end
    end,
    onResize = function()
        if type(BasaTools.LayoutOptionsTab) == "function" then
            BasaTools.LayoutOptionsTab("PortAuthority")
        end
    end,
})

BasaTools.RegisterTab({
    id = "DungeonDash",
    title = "Dungeon Dash",
    tooltip = "Veteran Dungeon & Trial speedrun countdown HUD, or general-purpose timer.",
    texture = "EsoUI/Art/Icons/achievements_indexicon_dungeons_up.dds",
    panelTemplate = "BasaToolsOptionsPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "DungeonDash")
        return type(t) == "table" and type(t.GetLamOptions) == "function"
    end,
    buildPanel = function(panel)
        if DungeonDash and type(DungeonDash.GetLamOptions) == "function" and BasaTools.OptionsHost then
            BasaTools.OptionsHost.Build(panel, "DungeonDash", DungeonDash.GetLamOptions)
        end
    end,
    onShown = function()
        if type(BasaTools.RefreshOptionsTab) == "function" then
            BasaTools.RefreshOptionsTab("DungeonDash")
        end
    end,
    onResize = function()
        if type(BasaTools.LayoutOptionsTab) == "function" then
            BasaTools.LayoutOptionsTab("DungeonDash")
        end
    end,
})

BasaTools.RegisterTab({
    id = "MaterialWorld",
    title = "Material World",
    tooltip = "Track gathered materials, surveys, hireling mail, and master writs.",
    texture = "EsoUI/Art/Inventory/inventory_tabIcon_crafting_up.dds",
    panelTemplate = "MaterialWorldPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "MaterialWorld")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    onInit = function()
        local mw = rawget(_G, "MaterialWorld")
        if type(mw) == "table" and type(mw.SetHostShow) == "function" then
            mw.SetHostShow(function()
                BasaTools.Show()
                BasaTools.SetTab("MaterialWorld")
            end)
        end
    end,
    buildPanel = function(panel)
        if MaterialWorld and type(MaterialWorld.BindPanel) == "function" then
            MaterialWorld.BindPanel(panel)
        end
    end,
    onShown = function(panel)
        if MaterialWorld and type(MaterialWorld.OnPanelShown) == "function" then
            MaterialWorld.OnPanelShown(panel)
        end
    end,
    onResize = function(panel)
        if MaterialWorld and type(MaterialWorld.OnPanelResize) == "function" then
            MaterialWorld.OnPanelResize(panel)
        end
    end,
    getHelp = function()
        return table.concat({
            "Material World records gathered materials, survey caches, hireling mail, and master writ rewards per day (configurable 1–7 day retention, default 3).",
            "Full view shows each pickup; Summary view stacks identical items by day.",
            "Use the filter dropdowns to switch price sources, day, character, or category. Hover truncated cells to read the full text.",
        }, "\n")
    end,
})
