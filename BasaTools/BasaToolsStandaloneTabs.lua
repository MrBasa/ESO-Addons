-- Optional dynamic tabs for standalone add-ons (zero circular dependencies).
-- Each tab appears automatically only when its standalone add-on is loaded.
BasaTools = BasaTools or {}

BasaTools.RegisterTab({
    id = "PortAuthority",
    title = "PortAuthority",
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
    title = "DungeonDash",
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
    title = "MaterialWorld",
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
            "MaterialWorld records gathered materials, survey caches, hireling mail, and master writ rewards per day (pruned after 3 days).",
            "Full view shows each pickup; Summary view stacks identical items by day.",
            "Use the filter dropdowns to switch price sources, day, character, or category. Hover truncated cells to read the full text.",
        }, "\n")
    end,
})

BasaTools.RegisterTab({
    id = "LibScanner",
    title = "LibScanner",
    tooltip = "Scan enabled add-ons for library dependency problems.",
    texture = "EsoUI/Art/Journal/journal_tabIcon_loreLibrary_up.dds",
    panelTemplate = "LibScannerPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "LibScanner")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    onInit = function()
        local ls = rawget(_G, "LibScanner")
        if type(ls) == "table" and type(ls.SetHostShow) == "function" then
            ls.SetHostShow(function()
                BasaTools.Show()
                BasaTools.SetTab("LibScanner")
            end)
        end
    end,
    buildPanel = function(panel)
        if LibScanner and type(LibScanner.BindPanel) == "function" then
            LibScanner.BindPanel(panel, {
                show = function()
                    BasaTools.Show()
                    BasaTools.SetTab("LibScanner")
                end,
            })
        end
    end,
    onShown = function(panel)
        if LibScanner and type(LibScanner.OnPanelShown) == "function" then
            LibScanner.OnPanelShown(panel)
        end
    end,
    onHelp = function()
        if LibScanner and type(LibScanner.ShowHostHelp) == "function" then
            LibScanner.ShowHostHelp()
        end
    end,
})
