if not Taneth then return end

local REAL_G = _G

Taneth("MaterialWorld", function()
    local MW = MaterialWorld
    local C = MW.C
    local S = MW._
    local origState
    local origScheduleEncode
    local origRefreshIfShown
    local activeStubs

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    before_each(function()
        origState = {
            saved = S.saved,
            log = S.log,
            logDirty = S.logDirty,
            selectedDayKey = S.selectedDayKey,
            selectedChar = S.selectedChar,
            selectedCategory = S.selectedCategory,
            sortKey = S.sortKey,
            sortAsc = S.sortAsc,
            listenersOn = S.listenersOn,
        }
        origScheduleEncode = MW.ScheduleEncode
        origRefreshIfShown = MW.RefreshIfShown
        activeStubs = {}

        -- Re-register material types now that offline fallback ITEMTYPE_* globals exist.
        if MW.InitMaterialTypes then
            MW.InitMaterialTypes()
        end

        S.saved = {
            enabled = true,
            view = "full",
            priceSource = "npc",
            encoded = {},
        }
        S.log = {}
        S.logDirty = false
        S.selectedDayKey = nil
        S.selectedChar = "all"
        S.selectedCategory = "all"
        S.sortKey = "item"
        S.sortAsc = true
        S.listenersOn = true
        MW.ScheduleEncode = function() end
        MW.RefreshIfShown = function() end
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        MW.ScheduleEncode = origScheduleEncode
        MW.RefreshIfShown = origRefreshIfShown
        S.saved = origState.saved
        S.log = origState.log
        S.logDirty = origState.logDirty
        S.selectedDayKey = origState.selectedDayKey
        S.selectedChar = origState.selectedChar
        S.selectedCategory = origState.selectedCategory
        S.sortKey = origState.sortKey
        S.sortAsc = origState.sortAsc
        S.listenersOn = origState.listenersOn
    end)

    describe("Compact Keys & Enums", function()
        it("encodes and decodes compact source keys", function()
            assert.equals("w:119563", MW.CompactKey(nil, C.SOURCE_WRIT, 119563))
            assert.equals("h:71198", MW.CompactKey(nil, C.SOURCE_HIRELING, 71198))
            assert.equals("o:44879", MW.CompactKey(nil, C.SOURCE_WORLD, 44879))
            assert.equals(C.SOURCE_WRIT, MW.SourceFromKey("w:119563"))
            assert.equals(C.SOURCE_HIRELING, MW.SourceFromKey("h:71198"))
            assert.equals(C.SOURCE_WORLD, MW.SourceFromKey("o:44879"))
            assert.equals(119563, MW.ItemIdFromKey("w:119563"))
            assert.equals(C.SOURCE_HIRELING, MW.NormalizeSource("unknown"))
        end)

        it("maps kind enums and names round-trip", function()
            assert.equals(C.KIND_MATERIAL, MW.KindEnum("material"))
            assert.equals(C.KIND_SURVEY, MW.KindEnum("survey"))
            assert.equals(C.KIND_WRIT, MW.KindEnum("writ"))
            assert.equals("material", MW.KindName(C.KIND_MATERIAL))
            assert.equals("survey", MW.KindName(C.KIND_SURVEY))
            assert.equals("writ", MW.KindName(C.KIND_WRIT))
        end)
    end)

    describe("Classification & LibLootTracker Consumer Mapping", function()
        it("classifies materials, surveys, and master writs while rejecting trash", function()
            assert.is_true(MW.LooksLikeSurveyName("Blacksmithing Survey: Auridon"))
            assert.is_false(MW.LooksLikeSurveyName("Rubedite Ore"))
            assert.is_true(MW.LooksLikeMasterWritName("A Master Writ"))
            assert.is_true(MW.LooksLikeMasterWritName("Sealed Blacksmithing Writ"))
            assert.is_false(MW.LooksLikeMasterWritName("Daily Crafting Writ"))

            assert.equals("writ", MW.ClassifyFromTypes(ITEMTYPE_MASTER_WRIT, 0, "Writ"))
            assert.equals("survey", MW.ClassifyFromTypes(ITEMTYPE_TROPHY, SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT, "Map"))
            assert.equals("material", MW.ClassifyFromTypes(ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0, "Rubedite Ore"))
            assert.is_nil(MW.ClassifyFromTypes(ITEMTYPE_TRASH, 0, "Foul Hide"))
        end)

        it("maps LibLootTracker categories and sources accurately", function()
            local Lib = LibLootTracker
            local IC = Lib.ITEM_CATEGORY
            local ST = Lib.SOURCE_TYPE
            local SST = Lib.SUB_SOURCE_TYPE

            assert.equals("material", MW.MapLibLootKind({ itemCategory = IC.MATERIAL }))
            assert.equals("survey", MW.MapLibLootKind({ itemCategory = IC.SURVEY_REPORT }))
            assert.equals("writ", MW.MapLibLootKind({ itemCategory = IC.MASTER_WRIT }))
            assert.is_nil(MW.MapLibLootKind({ itemCategory = IC.TRASH }))

            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_CONTAINER_STACKABLE, 0 end)
            assert.equals("survey", MW.MapLibLootKind({
                itemCategory = IC.CONTAINER,
                itemLink = "|H1:item:1:0:0|h[Unknown Survey]|h",
                itemName = "Unknown Survey",
            }))

            assert.equals(C.SOURCE_HIRELING, MW.MapLibLootSource(ST.MAIL, SST.HIRELING_MAIL))
            assert.equals(C.SOURCE_WRIT, MW.MapLibLootSource(ST.CONTAINER, SST.DAILY_WRIT_REWARD))
            assert.is_nil(MW.MapLibLootSource(ST.MAIL, SST.PLAYER_MAIL))
            assert.equals(C.SOURCE_WORLD, MW.MapLibLootSource(ST.RESOURCE_NODE, SST.RESOURCE_NODE))
        end)

        it("records eligible LibLootTracker events and ignores disabled or player mail", function()
            local Lib = LibLootTracker
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("GetUnitName", function() return "Crafter" end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)

            S.listenersOn = true
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.MATERIAL,
                sourceType = Lib.SOURCE_TYPE.MAIL,
                subSourceType = Lib.SUB_SOURCE_TYPE.HIRELING_MAIL,
                itemLink = "|H1:item:71198:0:0|h[Raw Ancestor Silk]|h",
                itemName = "Raw Ancestor Silk",
                quantity = 6,
                itemId = 71198,
            })
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.MATERIAL,
                sourceType = Lib.SOURCE_TYPE.MAIL,
                subSourceType = Lib.SUB_SOURCE_TYPE.PLAYER_MAIL,
                itemLink = "|H1:item:71198:0:0|h[Raw Ancestor Silk]|h",
                itemName = "Raw Ancestor Silk",
                quantity = 99,
                itemId = 71198,
            })
            S.listenersOn = false
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.MATERIAL,
                sourceType = Lib.SOURCE_TYPE.RESOURCE_NODE,
                subSourceType = Lib.SUB_SOURCE_TYPE.RESOURCE_NODE,
                itemLink = "|H1:item:44879:0:0|h[Rubedite Ore]|h",
                itemName = "Rubedite Ore",
                quantity = 4,
                itemId = 44879,
            })

            local day = S.log[MW.CurrentDayKey()]
            assert.is_not_nil(day)
            assert.is_not_nil(day["Crafter"])
            assert.equals(6, day["Crafter"]["h:71198"].c)
            assert.is_nil(day["Crafter"]["o:44879"])
        end)
    end)

    describe("Retention, Aggregation & Persistence", function()
        it("prunes days older than 3 days and sorts newest first", function()
            local now = 1000000
            StubGlobal("GetTimeStamp", function() return now end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)

            local dOld = tostring(now - 5 * C.DAY_LENGTH)
            local d2 = tostring(now - 2 * C.DAY_LENGTH)
            local d1 = tostring(now - 1 * C.DAY_LENGTH)
            local dNow = MW.CurrentDayKey()
            S.log = {
                [dOld] = { A = {} },
                [d2] = { A = {} },
                [d1] = { A = {} },
                [dNow] = { A = {} },
            }

            MW.PruneOldDays()
            assert.is_nil(S.log[dOld])
            assert.is_not_nil(S.log[d2])

            local keys = MW.SortedDayKeys()
            assert.equals(3, #keys)
            assert.equals(dNow, keys[1])
            assert.equals(d1, keys[2])
            assert.equals(d2, keys[3])
        end)

        it("CollectRows separates characters in Full view and stacks in Summary view", function()
            local now = 1000000
            StubGlobal("GetTimeStamp", function() return now end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            StubGlobal("LibPrice", nil)

            local dayKey = MW.CurrentDayKey()
            S.selectedDayKey = dayKey
            S.log = {
                [dayKey] = {
                    ["Alpha"] = {
                        ["w:119563"] = { c = 2, k = C.KIND_WRIT },
                    },
                    ["Beta"] = {
                        ["w:119563"] = { c = 3, k = C.KIND_WRIT },
                        ["o:44879"] = { c = 5, k = C.KIND_MATERIAL },
                    },
                },
            }

            S.saved.view = "full"
            S.selectedCategory = "all"
            S.selectedChar = "all"
            local fullRows = MW.CollectRows()
            assert.equals(3, #fullRows)

            S.selectedCategory = C.SOURCE_WRIT
            local writRows = MW.CollectRows()
            assert.equals(2, #writRows)

            S.saved.view = "summary"
            S.selectedCategory = C.SOURCE_WRIT
            local sumRows = MW.CollectRows()
            assert.equals(1, #sumRows)
            assert.equals("5", sumRows[1].qty)
        end)

        it("round-trips PersistLog and LoadLogFromSaved through LibDataEncode", function()
            local encodedStore = nil
            StubGlobal("LibDataEncode", {
                Encode = function(tbl)
                    encodedStore = tbl
                    return { "chunk1" }
                end,
                Decode = function()
                    return encodedStore
                end,
            })

            S.log = { ["1000"] = { ["Hero"] = { ["o:44879"] = { c = 7, k = C.KIND_MATERIAL } } } }
            S.logDirty = true
            MW.PersistLog()
            assert.is_false(S.logDirty)
            assert.equals(1, #S.saved.encoded)

            S.log = {}
            MW.LoadLogFromSaved()
            assert.equals(7, S.log["1000"]["Hero"]["o:44879"].c)
        end)
    end)
end)
