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
    group = "addon",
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
    getHelp = function()
        return table.concat({
            "Hosted settings for Port Authority (identical to LibAddonMenu-2.0).",
            "Right-click any wayshrine, house pin, or housing link to add it with an optional note.",
            "Double-click a row in Saved Favorites (or click Travel) to fast-travel. Click the gear icon in World Map Locations to jump straight here.",
        }, "\n")
    end,
})

BasaTools.RegisterTab({
    id = "DungeonDash",
    group = "addon",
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
    getHelp = function()
        return table.concat({
            "Hosted settings for Dungeon Dash (identical to LibAddonMenu-2.0).",
            "Configure Veteran dungeon & Trial speedrun countdown HUD, split start/warning/time-up sound alerts (checking a box plays a preview), warning pulse, opacity, and general countdown/stopwatch timer.",
            "Right-click the HUD in-game for Reset, Stop, Lock/Unlock, or Settings.",
        }, "\n")
    end,
})

BasaTools.RegisterTab({
    id = "MaterialWorld",
    group = "addon",
    title = "Material World",
    tooltip = "Settings for Material World daily crafting material, survey, hireling mail & writ tracker.",
    texture = "EsoUI/Art/Inventory/inventory_tabIcon_crafting_up.dds",
    panelTemplate = "BasaToolsOptionsPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "MaterialWorld")
        return type(t) == "table" and type(t.GetLamOptions) == "function"
    end,
    buildPanel = function(panel)
        if MaterialWorld and type(MaterialWorld.GetLamOptions) == "function" and BasaTools.OptionsHost then
            BasaTools.OptionsHost.Build(panel, "MaterialWorld", MaterialWorld.GetLamOptions)
        end
    end,
    onShown = function()
        if type(BasaTools.RefreshOptionsTab) == "function" then
            BasaTools.RefreshOptionsTab("MaterialWorld")
        end
    end,
    onResize = function()
        if type(BasaTools.LayoutOptionsTab) == "function" then
            BasaTools.LayoutOptionsTab("MaterialWorld")
        end
    end,
    getHelp = function()
        return table.concat({
            "Hosted settings for Material World (identical to LibAddonMenu-2.0).",
            "Toggle Enable Tracking or Summary view, adjust 1-7 day retention and price source, or click Open Material World to launch the tracker window.",
            "Inside the Material World window, use the gear icon for settings, ? to toggle Help, or Esc to close.",
        }, "\n")
    end,
})
