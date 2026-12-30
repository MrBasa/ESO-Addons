if not Taneth then return end

local REAL_G = _G

Taneth("PortAuthority", function()
    local PA = PortAuthority
    local T = PA._test
    local QKEY = T.GetQuestObjectiveKey()
    local snap
    local activeStubs
    local origRefreshStars
    local origRefreshLocs
    local origRefreshPanel

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function NewScratchSaved()
        return {
            favorites = {},
            settings = {
                bypassTravelConfirm = false,
                showMapStars = true,
                sortByMostRecent = false,
                enableQuestTravel = false,
                questUseNearestHouse = true,
            },
        }
    end

    local function MakeAlertCapture()
        local alerts = {}
        StubGlobal("UI_ALERT_CATEGORY_ERROR", 1)
        StubGlobal("SOUNDS", { NEGATIVE_CLICK = "neg", MAP_WAYSHRINE_TELEPORT = "tp" })
        StubGlobal("ZO_Alert", function(_, _, msg)
            table.insert(alerts, msg)
        end)
        return alerts
    end

    before_each(function()
        snap = T.SnapshotState()
        origRefreshStars = PA.RefreshVisibleMapPinStars
        origRefreshLocs = PA.RefreshLocationsList
        origRefreshPanel = PA.RefreshPanelList
        activeStubs = {}
        -- Prevent test mutations from touching live World Map / LAM UI.
        PA.RefreshVisibleMapPinStars = function() end
        PA.RefreshLocationsList = function() end
        PA.RefreshPanelList = function() end
        T.ResetCache()
        StubGlobal("BasaTools", nil)
        T.SetSaved(NewScratchSaved())
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        PA.RefreshVisibleMapPinStars = origRefreshStars
        PA.RefreshLocationsList = origRefreshLocs
        PA.RefreshPanelList = origRefreshPanel
        T.RestoreState(snap)
    end)

    describe("Keys & Formatting", function()
        it("normalizes self display name to nil and trims other owners", function()
            StubGlobal("GetDisplayName", function() return "@SelfPlayer" end)
            assert.is_nil(T.NormalizeOwner(""))
            assert.is_nil(T.NormalizeOwner("   "))
            assert.is_nil(T.NormalizeOwner("@selfplayer"))
            assert.equals("@GuildMate", T.NormalizeOwner("  @GuildMate  "))
        end)

        it("builds deterministic keys for wayshrines, own houses, and visited houses", function()
            StubGlobal("GetDisplayName", function() return "@SelfPlayer" end)
            assert.equals("ws:381:Vivec City Wayshrine", T.MakeKey("wayshrine", 381, "Vivec City Wayshrine", 0, nil))
            assert.equals("house:42", T.MakeKey("house", 381, "My House", 42, nil))
            assert.equals("house:42", T.MakeKey("house", 381, "My House", 42, "@SelfPlayer"))
            assert.equals("house:42:@friend", T.MakeKey("house", 381, "Friend House", 42, "@Friend"))
        end)

        it("formats favorite titles for wayshrine, own house, other house, and quest objective", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            assert.equals("Travel to Quest Objective", T.FormatFavoriteTitle({ kind = "quest", key = QKEY }, nil))
            assert.equals("Vvardenfell: Vivec City Wayshrine", T.FormatFavoriteTitle(
                { kind = "wayshrine", name = "Vivec City Wayshrine", zoneName = "Vvardenfell" },
                nil
            ))
            assert.equals("Summerset: @Other's Grand Psijic Villa", T.FormatFavoriteTitle(
                { kind = "house", owner = "@Other", name = "Grand Psijic Villa", zoneName = "Summerset" },
                nil
            ))
        end)

        it("prefixes own house notes with (Inside) or (Outside), skips prefix on unowned preview houses, and trims others", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            assert.equals("(Inside)", T.FormatDisplayNote({ note = "", jumpOutside = false }, "house"))
            assert.equals("(Outside) Crafting hall", T.FormatDisplayNote({ note = "  Crafting hall ", jumpOutside = true }, "house", { owned = true }))
            assert.equals("Preview only", T.FormatDisplayNote({ note = "  Preview only ", jumpOutside = true }, "house", { owned = false }))
            assert.equals("Guild hall", T.FormatDisplayNote({ owner = "@Guild", note = " Guild hall " }, "house"))
            assert.equals("Turn-in", T.FormatDisplayNote({ note = "  Turn-in " }, "wayshrine"))
        end)

        it("parses valid housing links and ignores non-housing links", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            StubGlobal("HOUSING_LINK_TYPE", "housing")
            StubGlobal("ZO_LinkHandler_ParseLink", function(link)
                if link == "|H1:housing:55:@Friend|h|h" then
                    return nil, nil, "housing", "55", "@Friend"
                elseif link == "|H1:housing:55:@Me|h|h" then
                    return nil, nil, "housing", "55", "@Me"
                end
                return nil, nil, "item", "123", ""
            end)
            StubGlobal("GetCollectibleIdForHouse", function() return 999 end)
            StubGlobal("GetCollectibleName", function() return "Sleek Creek House" end)
            StubGlobal("IsCollectibleUnlocked", function() return true end)
            StubGlobal("GetHouseFoundInZoneId", function() return 382 end)
            StubGlobal("GetZoneNameById", function() return "Reaper's March" end)

            assert.is_nil(T.ParseHousingLink("|H1:item:123|h|h"))
            assert.is_nil(T.ParseHousingLink(""))

            local other = T.ParseHousingLink("|H1:housing:55:@Friend|h|h")
            assert.is_not_nil(other)
            assert.equals("house:55:@friend", other.key)
            assert.equals("@Friend", other.owner)
            assert.equals("Sleek Creek House", other.rawName)

            local own = T.ParseHousingLink("|H1:housing:55:@Me|h|h")
            assert.is_not_nil(own)
            assert.equals("house:55", own.key)
            assert.is_nil(own.owner)
        end)
    end)

    describe("SavedVariables Defaults & Migration", function()
        it("backfills missing settings keys while preserving explicit false values", function()
            T.SetSaved({
                favorites = nil,
                settings = {
                    showMapStars = false,
                    enableQuestTravel = false,
                    questUseNearestHouse = false,
                },
            })
            local st = T.SettingsTable()
            assert.is_false(st.bypassTravelConfirm)
            assert.is_false(st.showMapStars)
            assert.is_false(st.sortByMostRecent)
            assert.is_false(st.enableQuestTravel)
            assert.is_false(st.questUseNearestHouse)

            T.SetSaved({})
            st = T.SettingsTable()
            assert.is_false(st.bypassTravelConfirm)
            assert.is_true(st.showMapStars)
            assert.is_false(st.sortByMostRecent)
            assert.is_true(st.enableQuestTravel)
            assert.is_true(st.questUseNearestHouse)
        end)

        it("creates favorites list when missing or non-table and returns nil without saved", function()
            T.SetSaved({ favorites = "corrupted" })
            local favs = T.FavoritesList()
            assert.equals("table", type(favs))
            assert.equals(0, #favs)

            T.SetSaved(nil)
            assert.is_nil(T.SettingsTable())
            assert.is_nil(T.FavoritesList())
        end)

        it("EnsureQuestObjectiveEntry inserts once at index 1 and is idempotent", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:1:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Z" },
            }
            T.EnsureQuestObjectiveEntry()
            T.EnsureQuestObjectiveEntry()
            assert.equals(2, #sv.favorites)
            assert.equals(QKEY, sv.favorites[1].key)
            assert.equals("quest", sv.favorites[1].kind)
            assert.equals("ws:1:Alpha", sv.favorites[2].key)
        end)
    end)

    describe("Housing Link Parsing & Context Menu Edge Cases", function()
        it("returns nil for invalid links, missing parser, non-positive houseId, and falls back on missing metadata", function()
            StubGlobal("HOUSING_LINK_TYPE", "housing")
            StubGlobal("GetDisplayName", function() return "@Me" end)
            StubGlobal("ZO_LinkHandler_ParseLink", nil)
            assert.is_nil(T.ParseHousingLink("|H1:housing:55:@Friend|h|h"))

            StubGlobal("ZO_LinkHandler_ParseLink", function(link)
                if link == "zero" then return nil, nil, "housing", "0", "@Friend" end
                if link == "neg" then return nil, nil, "housing", "-5", "@Friend" end
                if link == "nan" then return nil, nil, "housing", "abc", "@Friend" end
                if link == "nometa" then return nil, nil, "housing", "77", "  @Buddy  " end
                if link == "selfcase" then return nil, nil, "housing", "88", "@me" end
                return nil, nil, "item", "1", ""
            end)
            StubGlobal("zo_parseUnsignedInteger", function(s) return tonumber(s) end)
            StubGlobal("GetCollectibleIdForHouse", function() return 0 end)
            StubGlobal("GetHouseFoundInZoneId", function() return 0 end)

            assert.is_nil(T.ParseHousingLink(nil))
            assert.is_nil(T.ParseHousingLink(""))
            assert.is_nil(T.ParseHousingLink(123))
            assert.is_nil(T.ParseHousingLink("zero"))
            assert.is_nil(T.ParseHousingLink("neg"))
            assert.is_nil(T.ParseHousingLink("nan"))

            local nometa = T.ParseHousingLink("nometa")
            assert.is_not_nil(nometa)
            assert.equals("house:77:@buddy", nometa.key)
            assert.equals("@Buddy", nometa.owner)
            assert.equals("House #77", nometa.rawName)
            assert.equals(0, nometa.zoneId)

            local selfcase = T.ParseHousingLink("selfcase")
            assert.is_not_nil(selfcase)
            assert.equals("house:88", selfcase.key)
            assert.is_nil(selfcase.owner)
        end)

        it("ExtractLinkAndButton finds housing link and button in any vararg order", function()
            StubGlobal("HOUSING_LINK_TYPE", "housing")
            StubGlobal("GetDisplayName", function() return "@Me" end)
            StubGlobal("ZO_LinkHandler_ParseLink", function(link)
                if link == "hl" then return nil, nil, "housing", "55", "@Friend" end
                return nil, nil, "item", "1", ""
            end)
            StubGlobal("GetCollectibleIdForHouse", function() return 0 end)
            StubGlobal("GetHouseFoundInZoneId", function() return 0 end)

            local info1, raw1, btn1 = T.ExtractLinkAndButton({}, "ignored", 2, "hl")
            assert.is_not_nil(info1)
            assert.equals("hl", raw1)
            assert.equals(2, btn1)

            local info2, raw2, btn2 = T.ExtractLinkAndButton({}, "hl", "extra", 1)
            assert.is_not_nil(info2)
            assert.equals("hl", raw2)
            assert.equals(1, btn2)
        end)

        it("TryHandleHousingLinkRightClick builds Visit+Add or Visit+Edit+Remove menus", function()
            StubGlobal("HOUSING_LINK_TYPE", "housing")
            StubGlobal("MOUSE_BUTTON_INDEX_LEFT", 1)
            StubGlobal("MOUSE_BUTTON_INDEX_RIGHT", 2)
            StubGlobal("GetDisplayName", function() return "@Me" end)
            StubGlobal("ZO_LinkHandler_ParseLink", function(link)
                if link == "hl" then return nil, nil, "housing", "55", "@Friend" end
                return nil, nil, "item", "1", ""
            end)
            StubGlobal("GetCollectibleIdForHouse", function() return 0 end)
            StubGlobal("GetHouseFoundInZoneId", function() return 0 end)

            local menuItems = {}
            local shown = 0
            local cleared = 0
            StubGlobal("ClearMenu", function()
                cleared = cleared + 1
                menuItems = {}
            end)
            StubGlobal("AddCustomMenuItem", function(label, cb)
                table.insert(menuItems, { label = label, cb = cb })
            end)
            StubGlobal("ShowMenu", function()
                shown = shown + 1
            end)

            assert.is_false(T.TryHandleHousingLinkRightClick("hl", 1, {}))
            assert.is_false(T.TryHandleHousingLinkRightClick("other", 2, {}))
            assert.equals(0, shown)

            assert.is_true(T.TryHandleHousingLinkRightClick("hl", 2, {}))
            assert.equals(1, cleared)
            assert.equals(1, shown)
            assert.equals(2, #menuItems) -- Visit + Add
            assert.is_not_nil(menuItems[1].label:find("Visit House:", 1, true))
            assert.is_not_nil(menuItems[2].label:find("Add to Favorites:", 1, true))

            -- Now mark it as favorited
            table.insert(T.GetSaved().favorites, {
                key = "house:55:@friend",
                kind = "house",
                houseId = 55,
                owner = "@Friend",
                name = "House #55",
                zoneName = "",
            })
            assert.is_true(T.TryHandleHousingLinkRightClick("hl", 2, {}))
            assert.equals(3, #menuItems) -- Visit + Edit + Remove
            assert.is_not_nil(menuItems[2].label:find("Edit Favorite Note:", 1, true))
            assert.equals("Remove from Favorites", menuItems[3].label)
        end)
    end)

    describe("Visited Houses, Deduping, Dialog Save & Live Node Resolution", function()
        it("saves visited house, dedupes updates in place, and coexists with own house of same houseId", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            local editText = "  Guild crafting  "
            StubGlobal("ZO_Dialogs_GetEditBoxText", function() return editText end)

            local visitedData = {
                key = "house:55:@friend",
                kind = "house",
                zoneId = 382,
                houseId = 55,
                owner = "@Friend",
                rawName = "Sleek Creek House",
                zoneName = "Reaper's March",
            }
            T.SaveFavoriteFromDialog({ data = visitedData }, false)
            local sv = T.GetSaved()
            assert.equals(1, #sv.favorites)
            assert.equals("Guild crafting", sv.favorites[1].note)
            assert.is_nil(sv.favorites[1].jumpOutside)

            -- Re-save same visited house updates in place
            editText = "Updated note"
            visitedData.zoneName = "New Zone"
            T.SaveFavoriteFromDialog({ data = visitedData }, false)
            assert.equals(1, #sv.favorites)
            assert.equals("Updated note", sv.favorites[1].note)
            assert.equals("New Zone", sv.favorites[1].zoneName)

            -- Own house with same houseId coexists
            local ownData = {
                key = "house:55",
                kind = "house",
                zoneId = 382,
                houseId = 55,
                owner = nil,
                rawName = "Sleek Creek House",
                zoneName = "Reaper's March",
            }
            editText = "  Home  "
            local selectedBtn = { data = false }
            local ownDialog = {
                data = ownData,
                radioButtonGroup = {
                    GetClickedButton = function() return selectedBtn end,
                },
            }
            T.SaveFavoriteFromDialog(ownDialog, true)
            assert.equals(2, #sv.favorites)
            assert.is_false(sv.favorites[2].jumpOutside)
            assert.equals("(Inside) Home", T.FormatDisplayNote(sv.favorites[2], "house"))

            -- Toggle arrival to Outside
            selectedBtn.data = true
            T.SaveFavoriteFromDialog(ownDialog, true)
            assert.equals(2, #sv.favorites)
            assert.is_true(sv.favorites[2].jumpOutside)
            assert.equals("(Outside) Home", T.FormatDisplayNote(sv.favorites[2], "house"))
        end)

        it("ResolveLiveNode preserves visited owner when unowned and falls back to nodesByName", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            StubGlobal("POI_TYPE_WAYSHRINE", 6)
            StubGlobal("POI_TYPE_HOUSE", 10)
            StubGlobal("GetNumFastTravelNodes", function() return 1 end)
            StubGlobal("GetFastTravelNodeInfo", function()
                return true, "Vivec City Wayshrine", 0.5, 0.5, "", false, 6, true, false
            end)
            StubGlobal("GetFastTravelNodeHouseId", function() return 0 end)
            StubGlobal("GetFastTravelNodePOIIndicies", function() return 1, 1 end)
            StubGlobal("GetZoneId", function() return 849 end)
            StubGlobal("GetZoneNameById", function() return "Vvardenfell" end)
            StubGlobal("GetCollectibleIdForHouse", function() return 700 end)
            StubGlobal("GetCollectibleName", function() return "Psijic Villa" end)
            StubGlobal("IsCollectibleUnlocked", function() return false end)
            StubGlobal("GetHouseFoundInZoneId", function() return 1011 end)

            T.RefreshNodeCache()

            local visited = T.ResolveLiveNode({
                key = "house:60:@friend",
                kind = "house",
                houseId = 60,
                owner = "@Friend",
                name = "Old Name",
            })
            assert.is_not_nil(visited)
            assert.is_true(visited.known)
            assert.is_false(visited.owned)
            assert.equals("@Friend", visited.owner)
            assert.equals("Psijic Villa", visited.rawName)

            local byName = T.ResolveLiveNode({
                key = "ws:999:Vivec City Wayshrine",
                kind = "wayshrine",
                zoneId = 999,
                name = "Vivec City Wayshrine",
            })
            assert.is_not_nil(byName)
            assert.equals(1, byName.nodeIndex)
        end)
    end)

    describe("Ordering, Reorder, Sort & Quest Toggle", function()
        it("moves favorites up/down, to top/bottom, and clamps boundaries", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:1:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Zone" },
                { key = "ws:1:Beta", kind = "wayshrine", name = "Beta", zoneName = "Zone" },
                { key = "ws:1:Gamma", kind = "wayshrine", name = "Gamma", zoneName = "Zone" },
            }

            T.MoveFavorite("ws:1:Beta", -1, false)
            assert.equals("ws:1:Beta", sv.favorites[1].key)
            assert.equals("ws:1:Alpha", sv.favorites[2].key)

            T.MoveFavorite("ws:1:Beta", -1, false) -- clamp at top
            assert.equals("ws:1:Beta", sv.favorites[1].key)

            T.MoveFavorite("ws:1:Beta", 1, true) -- shift-click to bottom
            assert.equals("ws:1:Alpha", sv.favorites[1].key)
            assert.equals("ws:1:Gamma", sv.favorites[2].key)
            assert.equals("ws:1:Beta", sv.favorites[3].key)

            T.MoveFavorite("ws:1:Beta", -1, true) -- shift-click to top
            assert.equals("ws:1:Beta", sv.favorites[1].key)
        end)

        it("skips hidden quest entry when moving and handles unknown keys / short lists safely", function()
            local sv = T.GetSaved()
            sv.settings.enableQuestTravel = false
            sv.favorites = {
                { key = QKEY, kind = "quest" },
                { key = "ws:1:A", kind = "wayshrine", name = "A", zoneName = "Z" },
                { key = "ws:1:B", kind = "wayshrine", name = "B", zoneName = "Z" },
            }
            T.MoveFavorite("ws:1:B", -1, false)
            assert.equals(QKEY, sv.favorites[1].key)
            assert.equals("ws:1:B", sv.favorites[2].key)
            assert.equals("ws:1:A", sv.favorites[3].key)

            T.MoveFavorite("ws:1:Missing", 1, false)
            assert.equals("ws:1:B", sv.favorites[2].key)

            sv.favorites = { { key = "ws:1:Only", kind = "wayshrine", name = "Only", zoneName = "Z" } }
            T.MoveFavorite("ws:1:Only", 1, true)
            assert.equals("ws:1:Only", sv.favorites[1].key)
        end)

        it("sorts favorites alphabetically A-Z by formatted title and breaks ties by key", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:2:Zed", kind = "wayshrine", name = "Zed", zoneName = "Stonefalls" },
                { key = "ws:2:Same", kind = "wayshrine", name = "Same", zoneName = "Auridon" },
                { key = "ws:1:Same", kind = "wayshrine", name = "Same", zoneName = "Auridon" },
                { key = "ws:1:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Auridon" },
            }
            T.SortFavoritesAlphabetically()
            assert.equals("ws:1:Alpha", sv.favorites[1].key)
            assert.equals("ws:1:Same", sv.favorites[2].key)
            assert.equals("ws:2:Same", sv.favorites[3].key)
            assert.equals("ws:2:Zed", sv.favorites[4].key)
        end)

        it("floats recently used entries without destroying manual order", function()
            local sv = T.GetSaved()
            local clock = 1000
            StubGlobal("GetTimeStamp", function()
                clock = clock + 10
                return clock
            end)
            sv.favorites = {
                { key = "ws:1:One", kind = "wayshrine", name = "One", zoneName = "Z" },
                { key = "ws:1:Two", kind = "wayshrine", name = "Two", zoneName = "Z" },
                { key = "ws:1:Three", kind = "wayshrine", name = "Three", zoneName = "Z" },
            }
            sv.settings.sortByMostRecent = true

            T.RecordFavoriteUsedByKey("ws:1:Three")
            T.RecordFavoriteUsedByKey("ws:1:Two")

            local ordered = T.GetOrderedFavorites()
            assert.equals("ws:1:Two", ordered[1].fav.key)
            assert.equals("ws:1:Three", ordered[2].fav.key)
            assert.equals("ws:1:One", ordered[3].fav.key)

            sv.settings.sortByMostRecent = false
            local manual = T.GetOrderedFavorites()
            assert.equals("ws:1:One", manual[1].fav.key)
            assert.equals("ws:1:Two", manual[2].fav.key)
            assert.equals("ws:1:Three", manual[3].fav.key)
        end)

        it("falls back to incrementing lastUsed when GetTimeStamp returns 0 and refreshes only when sorting by recent", function()
            local refreshCount = 0
            PA.RefreshPanelList = function() refreshCount = refreshCount + 1 end
            StubGlobal("GetTimeStamp", function() return 0 end)
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:1:One", kind = "wayshrine", name = "One", zoneName = "Z", lastUsed = 5 },
            }
            sv.settings.sortByMostRecent = false
            T.RecordFavoriteUsedByKey(nil)
            T.RecordFavoriteUsedByKey("ws:1:Unknown")
            T.RecordFavoriteUsedByKey("ws:1:One")
            assert.equals(6, sv.favorites[1].lastUsed)
            assert.equals(0, refreshCount)

            sv.settings.sortByMostRecent = true
            T.RecordFavoriteUsedByKey("ws:1:One")
            assert.equals(7, sv.favorites[1].lastUsed)
            assert.equals(1, refreshCount)
        end)

        it("shows Travel to Quest Objective only when enableQuestTravel is enabled", function()
            local sv = T.GetSaved()
            sv.settings.enableQuestTravel = false
            assert.equals(0, #T.GetOrderedFavorites())

            sv.settings.enableQuestTravel = true
            local rows = T.GetOrderedFavorites()
            assert.equals(1, #rows)
            assert.equals("quest", rows[1].kind)
            assert.equals(QKEY, rows[1].fav.key)
        end)

        it("removes favorites by key cleanly and ignores unknown keys", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:1:A", kind = "wayshrine", name = "A", zoneName = "Z" },
                { key = "ws:1:B", kind = "wayshrine", name = "B", zoneName = "Z" },
            }
            T.RemoveFavoriteByKey("ws:1:Missing")
            assert.equals(2, #sv.favorites)
            T.RemoveFavoriteByKey("ws:1:A")
            assert.equals(1, #sv.favorites)
            assert.equals("ws:1:B", sv.favorites[1].key)
        end)
    end)

    describe("Travel-to-Quest-Objective Resolution & Fallbacks", function()
        local function SetupQuestGlobals(opts)
            opts = opts or {}
            StubGlobal("TRACK_TYPE_QUEST", 1)
            StubGlobal("QUEST_MAIN_STEP_INDEX", 1)
            StubGlobal("SET_MAP_RESULT_FAILED", 0)
            StubGlobal("SET_MAP_RESULT_MAP_CHANGED", 1)
            StubGlobal("MAPTYPE_SUBZONE", 2)
            StubGlobal("MAPTYPE_ZONE", 3)
            StubGlobal("MAP_CONTENT_DUNGEON", 2)
            StubGlobal("ZONE_DISPLAY_TYPE_DUNGEON", 2)
            StubGlobal("ZONE_DISPLAY_TYPE_RAID", 3)
            StubGlobal("ZONE_DISPLAY_TYPE_ENDLESS_DUNGEON", 4)
            StubGlobal("POI_TYPE_WAYSHRINE", 6)
            StubGlobal("POI_TYPE_HOUSE", 10)
            StubGlobal("POI_TYPE_GROUP_DUNGEON", 3)
            StubGlobal("GetNumJournalQuests", function() return opts.numQuests or 1 end)
            StubGlobal("GetTrackedIsAssisted", function(_, i) return opts.assisted == i end)
            StubGlobal("GetJournalQuestInfo", function() return opts.questName or "Test Quest" end)
            StubGlobal("GetJournalQuestLocationInfo", function() return opts.zoneName or "Stonefalls" end)
            StubGlobal("GetCurrentMapId", function() return opts.currentMapId or 10 end)
            StubGlobal("SetMapToMapId", function(id)
                if opts.restoredMaps then table.insert(opts.restoredMaps, id) end
                opts.currentMapId = id
            end)
        end

        it("alerts when no active quest is selected or assistance API is unavailable", function()
            local alerts = MakeAlertCapture()
            SetupQuestGlobals({ numQuests = 0 })
            T.TravelToQuestObjective()
            assert.equals("No active quest selected.", alerts[1])

            SetupQuestGlobals({ numQuests = 1, assisted = 1 })
            StubGlobal("RequestJournalQuestConditionAssistance", nil)
            T.TravelToQuestObjective()
            assert.equals("Quest location assistance is unavailable.", alerts[2])
        end)

        it("zooms out subzone, requests assistance, and handles timeout cancellation", function()
            local alerts = MakeAlertCapture()
            local state = { currentMapId = 10, restoredMaps = {} }
            SetupQuestGlobals({ numQuests = 1, assisted = 1, currentMapId = 10, restoredMaps = state.restoredMaps })
            local subzoneDepth = 2
            local zoomCalls = 0
            local cancelledTask = nil
            local laterCb = nil
            StubGlobal("GetCurrentMapId", function() return state.currentMapId end)
            StubGlobal("SetMapToMapId", function(id)
                table.insert(state.restoredMaps, id)
                state.currentMapId = id
            end)
            StubGlobal("GetJournalQuestNumSteps", function() return 1 end)
            StubGlobal("GetJournalQuestNumConditions", function() return 1 end)
            StubGlobal("GetJournalQuestConditionValues", function() return 0, 1, false, false, false, true end)
            StubGlobal("SetMapToQuestCondition", function()
                state.currentMapId = 20
                return 1
            end)
            StubGlobal("GetMapContentType", function() return 0 end)
            StubGlobal("GetMapName", function() return "Subzone" end)
            StubGlobal("GetJournalQuestZoneDisplayType", function() return 0 end)
            StubGlobal("GetMapType", function() return subzoneDepth > 0 and 2 or 3 end)
            StubGlobal("MapZoomOut", function()
                zoomCalls = zoomCalls + 1
                subzoneDepth = subzoneDepth - 1
                state.currentMapId = 25
                return 1
            end)
            StubGlobal("RequestJournalQuestConditionAssistance", function() return 42 end)
            StubGlobal("CancelRequestJournalQuestConditionAssistance", function(id) cancelledTask = id end)
            StubGlobal("zo_callLater", function(fn) laterCb = fn end)

            T.TravelToQuestObjective()
            assert.equals(2, zoomCalls)
            local req = T.GetPendingQuestTravel()
            assert.is_not_nil(req)
            assert.equals(42, req.taskId)
            assert.equals(10, req.prevMapId)
            assert.equals(25, req.mapId)

            -- Trigger timeout
            laterCb()
            assert.is_nil(T.GetPendingQuestTravel())
            assert.equals(42, cancelledTask)
            assert.equals(10, state.currentMapId)
            assert.equals("Timed out locating quest objective.", alerts[1])
        end)

        it("follows fallback chain: step ending -> second pass condition -> quest zone -> restore on total failure", function()
            local alerts = MakeAlertCapture()
            local state = { currentMapId = 10, restoredMaps = {} }
            SetupQuestGlobals({ numQuests = 1, assisted = 1 })
            StubGlobal("GetCurrentMapId", function() return state.currentMapId end)
            StubGlobal("SetMapToMapId", function(id)
                table.insert(state.restoredMaps, id)
                state.currentMapId = id
            end)
            StubGlobal("GetMapContentType", function() return 0 end)
            StubGlobal("GetJournalQuestZoneDisplayType", function() return 0 end)
            StubGlobal("GetMapType", function() return 3 end)
            StubGlobal("GetJournalQuestNumSteps", function() return 1 end)
            StubGlobal("GetJournalQuestNumConditions", function() return 1 end)
            StubGlobal("GetJournalQuestConditionValues", function() return 0, 1, false, true, false, true end)
            StubGlobal("IsJournalQuestStepEnding", function() return true end)

            local stepEndCalls = 0
            local condCalls = 0
            local zoneCalls = 0
            StubGlobal("SetMapToQuestCondition", function()
                condCalls = condCalls + 1
                return 0
            end)
            StubGlobal("SetMapToQuestStepEnding", function()
                stepEndCalls = stepEndCalls + 1
                state.currentMapId = 33
                return 1
            end)
            StubGlobal("SetMapToQuestZone", function()
                zoneCalls = zoneCalls + 1
                return 0
            end)
            StubGlobal("RequestJournalQuestConditionAssistance", function() return 11 end)
            StubGlobal("zo_callLater", function() end)

            -- Fallback 1: step ending
            T.TravelToQuestObjective()
            assert.equals(1, stepEndCalls)
            assert.equals(11, T.GetPendingQuestTravel().taskId)
            T.CancelPendingQuestTravel()

            -- Fallback 2: all failed except quest zone
            StubGlobal("SetMapToQuestStepEnding", function() return 0 end)
            StubGlobal("SetMapToQuestZone", function()
                zoneCalls = zoneCalls + 1
                state.currentMapId = 44
                return 1
            end)
            T.TravelToQuestObjective()
            assert.equals(1, zoneCalls)
            assert.equals(44, T.GetPendingQuestTravel().mapId)
            T.CancelPendingQuestTravel()

            -- Fallback 3: total failure restores prevMapId and alerts
            StubGlobal("SetMapToQuestZone", function() return 0 end)
            state.currentMapId = 99
            local savedPrev = 10
            StubGlobal("GetCurrentMapId", function() return savedPrev end)
            T.TravelToQuestObjective()
            assert.is_nil(T.GetPendingQuestTravel())
            assert.equals("Could not locate a map position for the active quest.", alerts[1])
        end)

        it("ports directly into matching dungeon instance (including colon-prefix name) and skips outbound/locked nodes", function()
            local alerts = MakeAlertCapture()
            local state = { currentMapId = 10, restoredMaps = {} }
            local traveledTo = nil
            SetupQuestGlobals({ numQuests = 1, assisted = 1 })
            StubGlobal("GetCurrentMapId", function() return state.currentMapId end)
            StubGlobal("SetMapToMapId", function(id)
                table.insert(state.restoredMaps, id)
                state.currentMapId = id
            end)
            StubGlobal("GetJournalQuestNumSteps", function() return 1 end)
            StubGlobal("GetJournalQuestNumConditions", function() return 1 end)
            StubGlobal("GetJournalQuestConditionValues", function() return 0, 1, false, false, false, true end)
            StubGlobal("SetMapToQuestCondition", function() state.currentMapId = 50; return 1 end)
            StubGlobal("GetMapContentType", function() return 2 end)
            StubGlobal("GetMapName", function() return "Fungal Grotto I" end)
            StubGlobal("GetJournalQuestZoneDisplayType", function() return 2 end)
            StubGlobal("RequestJournalQuestConditionAssistance", function() error("should not be called") end)
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function(i) return i == 1, 0 end)
            StubGlobal("GetNumFastTravelNodes", function() return 3 end)
            StubGlobal("GetFastTravelNodeInfo", function(i)
                if i == 1 then return true, "Fungal Grotto I", 0, 0, "", false, 3, true, false end
                if i == 2 then return true, "Fungal Grotto I", 0, 0, "", false, 3, true, true end -- locked
                return true, "Dungeon: Fungal Grotto I", 0, 0, "", false, 3, true, false
            end)
            StubGlobal("ZO_Map_GetFastTravelNode", function() return 1 end)
            StubGlobal("FastTravelToNode", function(idx) traveledTo = idx end)
            T.GetSaved().settings.bypassTravelConfirm = true

            T.TravelToQuestObjective()
            assert.equals(3, traveledTo)
            assert.equals(10, state.currentMapId)
            assert.equals(0, #alerts)
        end)

        it("OnQuestPositionRequestComplete handles taskId mismatch, invalid coords, no nodes, house vs wayshrine", function()
            local alerts = MakeAlertCapture()
            local state = { currentMapId = 10 }
            local houseJumped = nil
            local wsJumped = nil
            SetupQuestGlobals({})
            StubGlobal("GetCurrentMapId", function() return state.currentMapId end)
            StubGlobal("SetMapToMapId", function(id) state.currentMapId = id end)
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function() return false, 0 end)
            StubGlobal("GetCollectibleIdForHouse", function(id) return id == 99 and 500 or 0 end)
            StubGlobal("IsCollectibleUnlocked", function(cid) return cid == 500 end)
            StubGlobal("ZO_Map_GetFastTravelNode", function() return 1 end)
            StubGlobal("FastTravelToNode", function(idx) wsJumped = idx end)
            StubGlobal("RequestJumpToHouse", function(hid, outside) houseJumped = { hid = hid, outside = outside } end)
            StubGlobal("zo_callLater", function() end)
            StubGlobal("GetJournalQuestNumSteps", function() return 1 end)
            StubGlobal("GetJournalQuestNumConditions", function() return 1 end)
            StubGlobal("GetJournalQuestConditionValues", function() return 0, 1, false, false, false, true end)
            StubGlobal("SetMapToQuestCondition", function() state.currentMapId = 20; return 1 end)
            StubGlobal("GetMapContentType", function() return 0 end)
            StubGlobal("GetJournalQuestZoneDisplayType", function() return 0 end)
            StubGlobal("GetMapType", function() return 3 end)
            StubGlobal("RequestJournalQuestConditionAssistance", function() return 77 end)
            StubGlobal("GetNumJournalQuests", function() return 1 end)
            StubGlobal("GetTrackedIsAssisted", function(_, i) return i == 1 end)

            local sv = T.GetSaved()
            sv.settings.bypassTravelConfirm = true
            sv.settings.questUseNearestHouse = true

            -- Mismatched taskId is ignored
            StubGlobal("GetNumFastTravelNodes", function() return 0 end)
            T.TravelToQuestObjective()
            T.OnQuestPositionRequestComplete(nil, 999, nil, 0.5, 0.5)
            assert.is_not_nil(T.GetPendingQuestTravel())

            -- Invalid (0, 0) coords
            T.OnQuestPositionRequestComplete(nil, 77, nil, 0, 0)
            assert.is_nil(T.GetPendingQuestTravel())
            assert.equals("Could not locate quest objective coordinates on the map.", alerts[1])

            -- Valid coords with no nodes
            T.TravelToQuestObjective()
            T.OnQuestPositionRequestComplete(nil, 77, nil, 0.5, 0.5)
            assert.equals("No discovered wayshrines or owned houses found in this quest's zone.", alerts[2])

            -- Owned house closer than wayshrine
            StubGlobal("GetNumFastTravelNodes", function() return 2 end)
            StubGlobal("GetFastTravelNodeInfo", function(i)
                if i == 1 then return true, "Far WS", 0.9, 0.9, "", false, 6, true, false end
                return true, "Near House", 0.51, 0.51, "", false, 10, true, false
            end)
            StubGlobal("GetFastTravelNodeHouseId", function(i) return i == 2 and 99 or 0 end)
            T.TravelToQuestObjective()
            T.OnQuestPositionRequestComplete(nil, 77, nil, 0.5, 0.5)
            assert.is_not_nil(houseJumped)
            assert.equals(99, houseJumped.hid)
            assert.is_true(houseJumped.outside)
            assert.is_nil(wsJumped)
        end)
    end)

    describe("Nearest Node, Travel Guards, World Map & LAM Contract", function()
        it("picks nearest discovered wayshrine, owned house, or dungeon entrance", function()
            StubGlobal("POI_TYPE_WAYSHRINE", 6)
            StubGlobal("POI_TYPE_HOUSE", 10)
            StubGlobal("POI_TYPE_GROUP_DUNGEON", 3)
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function(i) return i == 6, 0 end)
            StubGlobal("GetCollectibleIdForHouse", function(id) return id == 99 and 500 or 0 end)
            StubGlobal("IsCollectibleUnlocked", function(cid) return cid == 500 end)

            local nodes = {
                { true, "Far WS", 0.90, 0.90, "", false, 6, true, false, 0 },
                { true, "Near WS", 0.50, 0.50, "", false, 6, true, false, 0 },
                { false, "Undiscovered Closest WS", 0.41, 0.41, "", false, 6, true, false, 0 },
                { true, "Owned House", 0.42, 0.42, "", false, 10, true, false, 99 },
                { true, "Group Dungeon", 0.405, 0.405, "", false, 3, true, false, 0 },
                { true, "Outbound WS", 0.401, 0.401, "", false, 6, true, false, 0 },
                { true, "Other Map WS", 0.400, 0.400, "", false, 6, false, false, 0 },
                { true, "Unowned House", 0.402, 0.402, "", false, 10, true, false, 100 },
            }
            StubGlobal("GetNumFastTravelNodes", function() return #nodes end)
            StubGlobal("GetFastTravelNodeInfo", function(i)
                local n = nodes[i]
                return n[1], n[2], n[3], n[4], n[5], n[6], n[7], n[8], n[9]
            end)
            StubGlobal("GetFastTravelNodeHouseId", function(i) return nodes[i][10] end)

            local wsOnly = T.FindNearestFastTravelNode(0.40, 0.40, false, false)
            assert.equals("wayshrine", wsOnly.kind)
            assert.equals(2, wsOnly.nodeIndex)

            local withHouse = T.FindNearestFastTravelNode(0.40, 0.40, true, false)
            assert.equals("house", withHouse.kind)
            assert.equals(99, withHouse.houseId)

            local withDungeon = T.FindNearestFastTravelNode(0.40, 0.40, true, true)
            assert.equals("dungeon", withDungeon.kind)
            assert.equals(5, withDungeon.nodeIndex)

            -- When dungeon is farther than distSq 0.0004 (sqrt = 0.02), falls back to wayshrine/house.
            local farDungeon = T.FindNearestFastTravelNode(0.45, 0.45, true, true)
            assert.equals("house", farDungeon.kind)
        end)

        it("enforces CanRecallCheck guards for campaign, teleport lock, and dead state", function()
            StubGlobal("IsInCampaign", function() return true end)
            local ok, reason = T.CanRecallCheck()
            assert.is_false(ok)
            assert.is_not_nil(reason:find("AvA", 1, true))

            StubGlobal("IsInCampaign", function() return false end)
            StubGlobal("CanLeaveCurrentLocationViaTeleport", function() return false end)
            ok = T.CanRecallCheck()
            assert.is_false(ok)

            StubGlobal("CanLeaveCurrentLocationViaTeleport", function() return true end)
            StubGlobal("IsUnitDead", function() return true end)
            ok, reason = T.CanRecallCheck()
            assert.is_false(ok)
            assert.is_not_nil(reason:find("dead", 1, true))

            StubGlobal("IsUnitDead", function() return false end)
            ok, reason = T.CanRecallCheck()
            assert.is_true(ok)
            assert.is_nil(reason)
        end)

        it("handles TravelToWayshrineNode outbound-only, cooldown, insufficient gold, bypass vs confirm dialogs", function()
            local alerts = MakeAlertCapture()
            local dialogs = {}
            local fastTraveled = nil
            StubGlobal("ZO_Dialogs_ReleaseDialog", function() end)
            StubGlobal("ZO_Dialogs_ShowPlatformDialog", function(name, data)
                table.insert(dialogs, { name = name, data = data })
            end)
            StubGlobal("FastTravelToNode", function(idx) fastTraveled = idx end)
            StubGlobal("GetErrorString", function() return "Outbound only" end)

            -- Outbound only
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function() return true, 1 end)
            T.TravelToWayshrineNode(3, "Blocked WS")
            assert.equals("Outbound only", alerts[1])

            -- At wayshrine, confirm vs bypass
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function() return false, 0 end)
            StubGlobal("ZO_Map_GetFastTravelNode", function() return 1 end)
            T.GetSaved().settings.bypassTravelConfirm = false
            T.TravelToWayshrineNode(3, "Vivec WS")
            assert.equals("FAST_TRAVEL_CONFIRM", dialogs[1].name)

            T.GetSaved().settings.bypassTravelConfirm = true
            T.TravelToWayshrineNode(3, "Vivec WS")
            assert.equals(3, fastTraveled)

            -- Recall: cooldown check
            fastTraveled = nil
            StubGlobal("ZO_Map_GetFastTravelNode", function() return nil end)
            StubGlobal("IsInCampaign", function() return false end)
            StubGlobal("CanLeaveCurrentLocationViaTeleport", function() return true end)
            StubGlobal("IsUnitDead", function() return false end)
            StubGlobal("GetRecallCooldown", function() return 0, 5000 end)
            StubGlobal("ZO_FormatTimeMilliseconds", nil)
            T.TravelToWayshrineNode(3, "Vivec WS")
            assert.equals("Fast-travel is on cooldown.", alerts[2])

            -- Recall: insufficient gold in bypass mode
            StubGlobal("GetRecallCooldown", function() return 0, 0 end)
            StubGlobal("GetRecallCost", function() return 500 end)
            StubGlobal("GetRecallCurrency", function() return 1 end)
            StubGlobal("GetCurrencyAmount", function() return 100 end)
            T.TravelToWayshrineNode(3, "Vivec WS")
            assert.equals("Not enough gold to fast-travel.", alerts[3])
            assert.is_nil(fastTraveled)

            -- Recall: confirm dialog when bypass is false
            T.GetSaved().settings.bypassTravelConfirm = false
            T.TravelToWayshrineNode(3, "Vivec WS")
            assert.equals("RECALL_CONFIRM", dialogs[2].name)
        end)

        it("TravelToOwnHouse forces inside when house is unowned", function()
            local jumped = nil
            StubGlobal("ZO_Map_GetFastTravelNode", function() return 1 end)
            StubGlobal("RequestJumpToHouse", function(id, outside) jumped = { id = id, outside = outside } end)
            T.GetSaved().settings.bypassTravelConfirm = true

            T.TravelToOwnHouse(55, "Preview House", true, false)
            assert.equals(55, jumped.id)
            assert.is_false(jumped.outside)

            T.TravelToOwnHouse(55, "Owned House", true, true)
            assert.is_true(jumped.outside)
        end)

        it("ApplyFavoritesToLocationsList strips old fav rows, preserves normal rows, and adds header/rows/divider", function()
            local scrollData = {
                { typeId = 100, data = {} }, -- stale header
                { typeId = 101, data = {} }, -- stale row
                { typeId = 1, data = { text = "Auridon" } },
            }
            local committed = 0
            StubGlobal("ZO_ScrollList_GetDataList", function() return scrollData end)
            StubGlobal("ZO_ScrollList_CreateDataEntry", function(tid, data) return { typeId = tid, data = data } end)
            StubGlobal("ZO_ScrollList_Commit", function() committed = committed + 1 end)
            StubGlobal("ZO_ScrollList_AddDataType", function() end)

            local locObj = { list = { portAuthorityWidened = true } }
            T.GetSaved().favorites = {}
            T.ApplyFavoritesToLocationsList(locObj)
            assert.equals(1, #scrollData)
            assert.equals("Auridon", scrollData[1].data.text)
            assert.equals(1, committed)

            T.GetSaved().favorites = {
                { key = "ws:1:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Zone", note = "" },
                { key = "ws:1:Beta", kind = "wayshrine", name = "Beta", zoneName = "Zone", note = "Turn-in" },
            }
            T.ApplyFavoritesToLocationsList(locObj)
            assert.equals(5, #scrollData) -- header + 2 rows + divider + Auridon
            assert.equals(100, scrollData[1].typeId)
            assert.equals(101, scrollData[2].typeId) -- no note
            assert.equals(102, scrollData[3].typeId) -- with note
            assert.equals(103, scrollData[4].typeId) -- divider
            assert.equals(1, scrollData[5].typeId)
        end)

        it("inserts a horizontal divider between Travel to Quest Objective and favorites only when first or last", function()
            local rowTypeFn = function() return 1 end
            local qRow = { kind = "quest", title = "Travel to Quest Objective" }
            local f1 = { kind = "wayshrine", title = "Alpha" }
            local f2 = { kind = "wayshrine", title = "Beta" }

            -- Quest first with >= 1 favorite -> divider between row 1 and row 2
            local firstRes = T.BuildDisplayEntries({ qRow, f1, f2 }, rowTypeFn, 2)
            assert.equals(4, #firstRes)
            assert.equals(1, firstRes[1].typeId)
            assert.equals("quest", firstRes[1].data.kind)
            assert.equals(2, firstRes[2].typeId) -- divider
            assert.equals(1, firstRes[3].typeId)
            assert.equals(1, firstRes[4].typeId)

            -- Quest last with >= 1 favorite -> divider between second-to-last and last
            local lastRes = T.BuildDisplayEntries({ f1, f2, qRow }, rowTypeFn, 2)
            assert.equals(4, #lastRes)
            assert.equals(1, lastRes[1].typeId)
            assert.equals(1, lastRes[2].typeId)
            assert.equals(2, lastRes[3].typeId) -- divider
            assert.equals(1, lastRes[4].typeId)
            assert.equals("quest", lastRes[4].data.kind)

            -- Quest in the middle -> no divider
            local midRes = T.BuildDisplayEntries({ f1, qRow, f2 }, rowTypeFn, 2)
            assert.equals(3, #midRes)
            assert.equals(1, midRes[1].typeId)
            assert.equals(1, midRes[2].typeId)
            assert.equals(1, midRes[3].typeId)

            -- Quest alone -> no divider
            local aloneRes = T.BuildDisplayEntries({ qRow }, rowTypeFn, 2)
            assert.equals(1, #aloneRes)
            assert.equals(1, aloneRes[1].typeId)

            -- No quest -> no divider
            local noQuestRes = T.BuildDisplayEntries({ f1, f2 }, rowTypeFn, 2)
            assert.equals(2, #noQuestRes)
        end)

        it("places 'How to Use' submenu at the bottom of GetLamOptions after the favorites list and preserves LAM host width", function()
            local opts = PA.GetLamOptions()
            local listIdx, helpIdx = nil, nil
            for i = 1, #opts do
                if opts[i].reference == "PortAuthorityLamListHost" then
                    listIdx = i
                elseif opts[i].type == "submenu" and opts[i].name == "How to Use" then
                    helpIdx = i
                end
            end
            assert.is_not_nil(listIdx)
            assert.is_not_nil(helpIdx)
            assert.equals(#opts, helpIdx)
            assert.is_true(helpIdx > listIdx)

            -- SizeLamHostControl preserves LAM's minW/maxW while lifting LAM's 104px maxH cap to 360
            local state = { minW = 510, minH = 26, maxW = 510, maxH = 104, w = 510, h = 104, resizeToFit = true }
            local mockHost = {
                GetDimensionConstraints = function() return state.minW, state.minH, state.maxW, state.maxH end,
                SetDimensionConstraints = function(_, a, b, c, d) state.minW, state.minH, state.maxW, state.maxH = a, b, c, d end,
                GetWidth = function() return state.w end,
                SetDimensions = function(_, w, h) state.w, state.h = w, h end,
                SetResizeToFitDescendents = function(_, flag) state.resizeToFit = flag end,
            }
            T.SizeLamHostControl(mockHost, 360)
            assert.is_false(state.resizeToFit)
            assert.equals(510, state.minW)
            assert.equals(510, state.maxW)
            assert.equals(360, state.minH)
            assert.equals(360, state.maxH)
            assert.equals(510, state.w)
            assert.equals(360, state.h)
        end)

        it("UpdatePinStar creates/shows/hides star and TryShowMapPinContextMenu respects gamepad mode", function()
            StubGlobal("POI_TYPE_WAYSHRINE", 6)
            StubGlobal("POI_TYPE_HOUSE", 10)
            StubGlobal("GetNumFastTravelNodes", function() return 1 end)
            StubGlobal("GetFastTravelNodeInfo", function()
                return true, "Alpha", 0.5, 0.5, "", false, 6, true, false
            end)
            StubGlobal("GetFastTravelNodeHouseId", function() return 0 end)
            StubGlobal("GetFastTravelNodePOIIndicies", function() return 1, 1 end)
            StubGlobal("GetZoneId", function() return 100 end)
            StubGlobal("GetZoneNameById", function() return "Z" end)
            T.RefreshNodeCache()

            local starHidden = nil
            local starW, starH = nil, nil
            local mockStar = {
                SetTexture = function() end,
                SetDimensions = function(_, w, h) starW, starH = w, h end,
                SetAnchor = function() end,
                SetHidden = function(_, h) starHidden = h end,
            }
            StubGlobal("WINDOW_MANAGER", {
                CreateControl = function() return mockStar end,
            })
            local mockCtrl = { GetName = function() return "Pin1" end }
            local mockPin = {
                IsFastTravelWayShrine = function() return true end,
                GetFastTravelNodeIndex = function() return 1 end,
                GetControl = function() return mockCtrl end,
            }

            T.GetSaved().favorites = {
                { key = "ws:100:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Z" },
            }
            T.GetSaved().settings.showMapStars = true
            T.UpdatePinStar(mockPin)
            assert.is_false(starHidden)
            assert.equals(24, starW)
            assert.equals(24, starH)
            assert.equals(mockStar, mockPin.portAuthorityStar)

            T.GetSaved().settings.showMapStars = false
            T.UpdatePinStar(mockPin)
            assert.is_true(starHidden)

            StubGlobal("IsInGamepadPreferredMode", function() return true end)
            assert.is_false(T.TryShowMapPinContextMenu())
        end)

        it("places custom list host before 'How to Use' submenu at bottom of GetLamOptions, gates house-travel checkbox, and runs setFuncs safely", function()
            local opts = PA.GetLamOptions()
            assert.is_true(#opts >= 3)
            local last = opts[#opts]
            assert.equals("submenu", last.type)
            assert.equals("How to Use", last.name)
            local listOpt = opts[#opts - 1]
            assert.equals("custom", listOpt.type)
            assert.equals("PortAuthorityLamListHost", listOpt.reference)

            local houseOpt = nil
            for i = 1, #opts do
                if opts[i].name == "Travel to nearest owned house if closer (outside)" then
                    houseOpt = opts[i]
                    break
                end
            end
            assert.is_not_nil(houseOpt)

            local sv = T.GetSaved()
            sv.settings.enableQuestTravel = false
            assert.is_true(houseOpt.disabled())
            sv.settings.enableQuestTravel = true
            assert.is_false(houseOpt.disabled())

            local function EvalAll(list)
                for i = 1, #list do
                    local opt = list[i]
                    if type(opt.text) == "function" then
                        opt.text()
                    end
                    if type(opt.disabled) == "function" then
                        opt.disabled()
                    end
                    if type(opt.getFunc) == "function" then
                        local cur = opt.getFunc()
                        if type(opt.setFunc) == "function" then
                            opt.setFunc(not cur)
                            assert.equals(not cur, opt.getFunc())
                            opt.setFunc(cur)
                        end
                    end
                    if type(opt.controls) == "table" then
                        EvalAll(opt.controls)
                    end
                end
            end
            assert.has_no_error(function()
                EvalAll(opts)
            end)
        end)
    end)
end)
