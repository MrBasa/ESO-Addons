if not Taneth then return end

local REAL_G = _G

Taneth("PortAuthority", function()
    local PA = PortAuthority
    local T = PA._test
    local QKEY = T.GetQuestObjectiveKey()
    local origSaved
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

    before_each(function()
        origSaved = T.GetSaved()
        origRefreshStars = PA.RefreshVisibleMapPinStars
        origRefreshLocs = PA.RefreshLocationsList
        origRefreshPanel = PA.RefreshPanelList
        activeStubs = {}
        -- Prevent test mutations from touching live World Map / LAM UI.
        PA.RefreshVisibleMapPinStars = function() end
        PA.RefreshLocationsList = function() end
        PA.RefreshPanelList = function() end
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
        T.SetSaved(origSaved)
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

        it("prefixes own house notes with (Inside) or (Outside) and trims others", function()
            StubGlobal("GetDisplayName", function() return "@Me" end)
            assert.equals("(Inside)", T.FormatDisplayNote({ note = "", jumpOutside = false }, "house"))
            assert.equals("(Outside) Crafting hall", T.FormatDisplayNote({ note = "  Crafting hall ", jumpOutside = true }, "house"))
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

        it("sorts favorites alphabetically A-Z by formatted title", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:2:Zed", kind = "wayshrine", name = "Zed", zoneName = "Stonefalls" },
                { key = "ws:1:Beta", kind = "wayshrine", name = "Beta", zoneName = "Auridon" },
                { key = "ws:1:Alpha", kind = "wayshrine", name = "Alpha", zoneName = "Auridon" },
            }
            T.SortFavoritesAlphabetically()
            assert.equals("ws:1:Alpha", sv.favorites[1].key)
            assert.equals("ws:1:Beta", sv.favorites[2].key)
            assert.equals("ws:2:Zed", sv.favorites[3].key)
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

        it("removes favorites by key cleanly", function()
            local sv = T.GetSaved()
            sv.favorites = {
                { key = "ws:1:A", kind = "wayshrine", name = "A", zoneName = "Z" },
                { key = "ws:1:B", kind = "wayshrine", name = "B", zoneName = "Z" },
            }
            T.RemoveFavoriteByKey("ws:1:A")
            assert.equals(1, #sv.favorites)
            assert.equals("ws:1:B", sv.favorites[1].key)
        end)
    end)

    describe("Nearest Node & LAM Contract", function()
        it("picks nearest discovered wayshrine, owned house, or dungeon entrance", function()
            StubGlobal("POI_TYPE_WAYSHRINE", 6)
            StubGlobal("POI_TYPE_HOUSE", 10)
            StubGlobal("POI_TYPE_GROUP_DUNGEON", 3)
            StubGlobal("GetFastTravelNodeOutboundOnlyInfo", function() return false, 0 end)
            StubGlobal("GetCollectibleIdForHouse", function(id) return id == 99 and 500 or 0 end)
            StubGlobal("IsCollectibleUnlocked", function(cid) return cid == 500 end)

            local nodes = {
                { true, "Far WS", 0.90, 0.90, "", false, 6, true, false, 0 },
                { true, "Near WS", 0.50, 0.50, "", false, 6, true, false, 0 },
                { false, "Undiscovered Closest WS", 0.41, 0.41, "", false, 6, true, false, 0 },
                { true, "Owned House", 0.42, 0.42, "", false, 10, true, false, 99 },
                { true, "Group Dungeon", 0.405, 0.405, "", false, 3, true, false, 0 },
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
        end)

        it("keeps custom list host last in GetLamOptions and gates house-travel checkbox", function()
            local opts = PA.GetLamOptions()
            assert.is_true(#opts >= 2)
            local last = opts[#opts]
            assert.equals("custom", last.type)
            assert.equals("PortAuthorityLamListHost", last.reference)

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
                        opt.getFunc()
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
