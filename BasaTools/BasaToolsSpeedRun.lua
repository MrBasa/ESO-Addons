BasaTools = BasaTools or {}

BasaTools.RegisterTab({
    id = "SpeedRun",
    title = "SpeedRun",
    tooltip = "Dungeon & Trial speedrun timer, or general-purpose timer.",
    texture = "EsoUI/Art/Icons/achievements_indexicon_dungeons_up.dds",
    panelTemplate = "SpeedRunPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "SpeedRun")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    buildPanel = function(panel)
        if SpeedRun and type(SpeedRun.BindPanel) == "function" then
            SpeedRun.BindPanel(panel)
        end
    end,
    onShown = function(panel)
        if SpeedRun and type(SpeedRun.OnPanelShown) == "function" then
            SpeedRun.OnPanelShown(panel)
        end
    end,
    getHelp = function()
        local sr = rawget(_G, "SpeedRun")
        local lines = sr and sr.L and sr.L.HELP_LINES
        if type(lines) == "table" and #lines > 0 then
            return table.concat(lines, "\n")
        end
        return table.concat({
            "In Veteran 4-person dungeons and Trials with a speedrun achievement, SpeedRun arms on entry and starts when you or any group member enters combat (ignoring 1-HP critters).",
            "Color shifts smoothly from Green (100%) to Yellow (at the Warning Threshold) to Red (0%), or directly Green to Red when Warning Threshold is 0%, then counts up negatively (-MM:SS) after expiration.",
            "Trials and Dungeon Finder (LFG) runs stop automatically on completion. Note: exiting the instance resets the timer.",
            "Outside a dungeon/trial, use Start Timer with optional minutes for a general-purpose countdown or stopwatch.",
        }, "\n")
    end,
})
