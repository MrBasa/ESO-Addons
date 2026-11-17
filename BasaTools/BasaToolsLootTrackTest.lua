BasaTools = BasaTools or {}

BasaTools.RegisterTab({
    id = "LootTrackTest",
    title = "LootTrack",
    tooltip = "Live LibLootTracker debug log and loot table.",
    texture = "EsoUI/Art/Journal/journal_tabIcon_cadwell_up.dds",
    panelTemplate = "LootTrackTestPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "LTT")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    buildPanel = function(panel)
        if LTT and type(LTT.BindPanel) == "function" then
            LTT.BindPanel(panel)
        end
    end,
    onShown = function(panel)
        if LTT and type(LTT.OnPanelShown) == "function" then
            LTT.OnPanelShown(panel)
        end
    end,
    onResize = function(panel)
        if LTT and type(LTT.OnPanelResized) == "function" then
            LTT.OnPanelResized(panel)
        end
    end,
    onHelp = function()
        if LTT and type(LTT.ShowHelp) == "function" then
            LTT.ShowHelp()
        end
    end,
})
