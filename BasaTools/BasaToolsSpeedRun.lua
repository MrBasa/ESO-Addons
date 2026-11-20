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
        return table.concat({
            "In Veteran 4-person dungeons and Trials, SpeedRun arms on entry and starts when you or any group member enters combat (ignoring 1-HP critters).",
            "Color shifts smoothly from Green (100%) to Yellow (25%) to Red (0%), then counts up negatively (-MM:SS) after expiration.",
            "Trials and Dungeon Finder (LFG) runs stop automatically on completion. Note: exiting the instance resets the timer.",
            "Outside a dungeon/trial, use Start Timer with optional minutes for a general-purpose countdown or stopwatch.",
        }, "\n")
    end,
})
