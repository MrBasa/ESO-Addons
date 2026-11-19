BasaTools = BasaTools or {}

BasaTools.RegisterTab({
    id = "MatLog",
    title = "MatLog",
    tooltip = "Track gathered materials, surveys, and master writs.",
    texture = "EsoUI/Art/Inventory/inventory_tabIcon_crafting_up.dds",
    panelTemplate = "MatLogPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "MatLog")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    buildPanel = function(panel)
        if MatLog and type(MatLog.BindPanel) == "function" then
            MatLog.BindPanel(panel)
        end
    end,
    onShown = function(panel)
        if MatLog and type(MatLog.OnPanelShown) == "function" then
            MatLog.OnPanelShown(panel)
        end
    end,
    onResize = function(panel)
        if MatLog and type(MatLog.OnPanelResize) == "function" then
            MatLog.OnPanelResize(panel)
        end
    end,
    getHelp = function()
        return table.concat({
            "MatLog records gathered materials, survey caches, hireling mail, and master writ rewards per day (pruned after 3 days).",
            "Full view shows each pickup; Summary view stacks identical items by day.",
            "Use the filter dropdowns to switch price sources, day, character, or category. Hover truncated cells to read the full text.",
        }, "\n")
    end,
})
