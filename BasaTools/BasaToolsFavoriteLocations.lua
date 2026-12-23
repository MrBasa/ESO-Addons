BasaTools = BasaTools or {}

BasaTools.RegisterTab({
    id = "FavoriteLocations",
    title = "Favorites",
    tooltip = "Favorite wayshrines, houses & visited player homes, notes, and travel settings.",
    texture = "EsoUI/Art/Icons/poi/poi_wayshrine_complete.dds",
    panelTemplate = "FavoriteLocationsPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        local t = rawget(_G, "FavoriteLocations")
        return type(t) == "table" and type(t.BindPanel) == "function"
    end,
    buildPanel = function(panel)
        if FavoriteLocations and type(FavoriteLocations.BindPanel) == "function" then
            FavoriteLocations.BindPanel(panel)
        end
    end,
    onShown = function(panel)
        if FavoriteLocations and type(FavoriteLocations.OnPanelShown) == "function" then
            FavoriteLocations.OnPanelShown(panel)
        end
    end,
    onResize = function(panel)
        if FavoriteLocations and type(FavoriteLocations.OnPanelResize) == "function" then
            FavoriteLocations.OnPanelResize(panel)
        end
    end,
    getHelp = function()
        return table.concat({
            "Right-click any wayshrine or player house icon on the World Map—or any housing link in Guild MOTD, Guild About Us, Chat, or Mail—to add it to Favorites with an optional short note.",
            "When adding or editing one of your own houses, choose Inside or Outside arrival; the choice appears at the start of the note.",
            "Favorited wayshrines and own houses appear with a gold star badge on the World Map and under 'Favorite Wayshrines & Houses' at the top of the map's Locations tab.",
            "Left-click an entry in Locations (or click Travel / Visit here) to travel. Right-click a Locations entry to edit or remove it.",
            "Use the Up/Down arrow buttons here to reorder favorites (Shift-click to move to top/bottom), click Sort A-Z, or enable 'Order favorites by most-recent usage' to automatically float recently visited favorites to the top.",
            "Enable 'Travel to Quest Objective' (on by default) to include an uneditable entry that fast-travels to the nearest discovered wayshrine (or special fast-travel spot like The Harborage), ports directly into a Group Dungeon / Trial instance when the objective is inside one, or jumps outside the nearest owned house if closer.",
            "Favorites are saved account-wide; wayshrines not yet discovered on an alt character appear dimmed.",
        }, "\n")
    end,
})
