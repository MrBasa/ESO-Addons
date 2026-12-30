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

    local SYNTHETIC_NAMES = {
        [44879] = "Rubedite Ore",
        [71198] = "Raw Ancestor Silk",
        [119563] = "Sealed Blacksmithing Writ",
        [57851] = "Blacksmithing Survey: Auridon",
        [100001] = "Alpha Material",
        [100002] = "Beta Material",
    }

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function StubGlobalIfNil(name, val)
        if rawget(REAL_G, name) == nil then
            StubGlobal(name, val)
        end
    end

    local function StubSyntheticItemLinks(nameMap)
        nameMap = nameMap or SYNTHETIC_NAMES
        StubGlobal("GetItemLinkItemId", function(link)
            if type(link) ~= "string" then return 0 end
            local id = string.match(link, "item:(%d+)")
            return id and tonumber(id) or 0
        end)
        StubGlobal("GetItemLinkName", function(link)
            if type(link) ~= "string" then return "" end
            local id = string.match(link, "item:(%d+)")
            local n = id and tonumber(id)
            return (n and nameMap[n]) or ""
        end)
        StubGlobal("GetItemLinkIcon", function(link)
            if type(link) ~= "string" then return "" end
            local id = string.match(link, "item:(%d+)")
            return id and ("/icon/" .. id .. ".dds") or ""
        end)
    end

    local function SnapshotInternalState()
        return {
            saved = S.saved,
            log = S.log,
            logDirty = S.logDirty,
            encodeToken = S.encodeToken,
            refreshToken = S.refreshToken,
            listenersOn = S.listenersOn,
            listTypesReady = S.listTypesReady,
            panelBound = S.panelBound,
            showingHelp = S.showingHelp,
            selectedDayKey = S.selectedDayKey,
            selectedChar = S.selectedChar,
            selectedCategory = S.selectedCategory,
            sortKey = S.sortKey,
            sortAsc = S.sortAsc,
            sortHeaderGroup = S.sortHeaderGroup,
            boundPanel = S.boundPanel,
            hostShow = S.hostShow,
            standaloneBuilt = S.standaloneBuilt,
            windowGeomBound = S.windowGeomBound,
            topLevelRegistered = S.topLevelRegistered,
            inventoryButtons = S.inventoryButtons,
            inventorySceneHooked = S.inventorySceneHooked,
            lamPanel = S.lamPanel,
        }
    end

    local function RestoreInternalState(st)
        for k, v in pairs(st) do
            S[k] = v
        end
    end

    before_each(function()
        origState = SnapshotInternalState()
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
        S.encodeToken = 0
        S.refreshToken = 0
        S.selectedDayKey = nil
        S.selectedChar = "all"
        S.selectedCategory = "all"
        S.sortKey = "item"
        S.sortAsc = true
        S.showingHelp = false
        S.listenersOn = true
        S.hostShow = nil
        S.topLevelRegistered = false
        S.inventoryButtons = {}
        S.inventorySceneHooked = false
        MW.ScheduleEncode = function() end
        MW.RefreshIfShown = function() end
        StubSyntheticItemLinks()
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        MW.ScheduleEncode = origScheduleEncode
        MW.RefreshIfShown = origRefreshIfShown
        RestoreInternalState(origState)
    end)

    describe("Compact Keys, Enums & Formatting", function()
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

        it("formats gold, clamps HexRGB, preserves icon in ColorGoldText, and sanitizes item names", function()
            StubGlobal("ZO_CommaDelimitNumber", function(n) return tostring(n) end)
            local g = MW.FormatGold(1250.4)
            assert.is_not_nil(g:find("1250", 1, true))
            assert.is_not_nil(g:find("currency_gold.dds", 1, true))
            assert.equals("", MW.FormatGold(nil))

            assert.equals("00FF80", MW.HexRGB({ -1, 2, 0.5 }))

            local colored = MW.ColorGoldText("500 |t16:16:icon.dds|t", { 1, 0, 0 })
            assert.equals("|cFF0000500 |r|t16:16:icon.dds|t", colored)
            assert.equals("", MW.ColorGoldText("", { 1, 0, 0 }))

            StubGlobal("SI_TOOLTIP_ITEM_NAME", nil)
            StubGlobal("zo_strformat", nil)
            assert.equals("Rubedite Ore", MW.SanitizeItemName("Rubedite Ore^n"))
            assert.equals("Grapes", MW.SanitizeItemName("Grapes^p"))
        end)

        it("formats TotalsText for Full and Summary views with and without LibPrice", function()
            StubGlobal("LibPrice", nil)
            local t1 = MW.TotalsText({ count = 3, priced = false, summary = false })
            assert.is_not_nil(t1:find("3 row(s)", 1, true))
            assert.is_not_nil(t1:find("LibPrice not loaded", 1, true))

            local t2 = MW.TotalsText({ count = 2, priced = true, totalValue = 400, summary = true })
            assert.is_not_nil(t2:find("2 stacked item(s)", 1, true))
            assert.is_not_nil(t2:find("Total 400", 1, true))
        end)
    end)

    describe("Classification & LibLootTracker Event Ingestion", function()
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

        it("ClassifyLink falls back to name when link is empty and honors specialized type override", function()
            assert.equals("survey", MW.ClassifyLink("", "Alchemy Survey: Glenumbra"))
            assert.equals("writ", MW.ClassifyLink(nil, "Sealed Clothier Writ"))
            assert.is_nil(MW.ClassifyLink("", "Junk"))

            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TROPHY, 0 end)
            StubGlobal("GetItemLinkSpecializedItemType", function() return SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT end)
            assert.equals("survey", MW.ClassifyLink("|H1:item:999:0:0|h|h", "Map"))
        end)

        it("registers standalone window as SCENE_MANAGER TopLevel and builds toggleable Inventory/Craft Bag footer buttons", function()
            local regCalls, showCalls, hideCalls, baseCalls, topCalls = 0, 0, 0, 0, 0
            local mockWin = {
                hidden = true,
                SetHidden = function(self, h) self.hidden = h end,
                IsControlHidden = function(self) return self.hidden end,
                BringWindowToTop = function() topCalls = topCalls + 1 end,
                SetDimensions = function() end,
                ClearAnchors = function() end,
                SetAnchor = function() end,
                SetHandler = function() end,
            }
            StubGlobal("MaterialWorldWindow", mockWin)
            StubGlobal("SCENE_MANAGER", {
                RegisterTopLevel = function(_, win, locks)
                    assert.equals(mockWin, win)
                    assert.is_false(locks)
                    regCalls = regCalls + 1
                end,
                ShowTopLevel = function(_, win)
                    win.hidden = false
                    showCalls = showCalls + 1
                end,
                HideTopLevel = function(_, win)
                    win.hidden = true
                    hideCalls = hideCalls + 1
                end,
                IsShowing = function(_, name) return name == "gameMenuInGame" end,
                ShowBaseScene = function() baseCalls = baseCalls + 1 end,
            })
            local origOnShown = MW.OnPanelShown
            MW.OnPanelShown = function() end
            S.standaloneBuilt = true
            S.windowGeomBound = true

            MW.Open({ closeMenu = true })
            assert.equals(1, regCalls)
            assert.equals(1, baseCalls)
            assert.equals(1, showCalls)
            assert.equals(1, topCalls)
            assert.is_false(mockWin.hidden)

            MW.ToggleWindow()
            assert.equals(1, hideCalls)
            assert.is_true(mockWin.hidden)

            MW.ToggleWindow()
            assert.equals(2, showCalls)
            assert.is_false(mockWin.hidden)

            MW.HideWindow()
            assert.equals(2, hideCalls)
            MW.OnPanelShown = origOnShown

            -- Footer buttons on Inventory & Craft Bag (anchored dynamically left of Money; hidden on Bank Deposit / other scenes)
            local created = {}
            local currentScene = "inventory"
            local invFragCallbacks = {}
            local invSceneCallbacks = {}
            local function MakeMockTabs(parentHidden)
                return {
                    ownHidden = false,
                    parentHidden = parentHidden and true or false,
                    IsControlHidden = function(self) return self.ownHidden end,
                    IsHidden = function(self) return self.ownHidden or self.parentHidden end,
                }
            end
            local invTabs = MakeMockTabs(true) -- parent ZO_PlayerInventory is still hidden during SCENE_FRAGMENT_SHOWING
            local bagTabs = MakeMockTabs(true)
            local invMoney = { name = "ZO_PlayerInventoryInfoBarMoney" }
            local bagMoney = { name = "ZO_CraftBagInfoBarMoney" }
            StubGlobal("MaterialWorldInventoryButton", nil)
            StubGlobal("MaterialWorldCraftBagButton", nil)
            StubGlobal("ZO_PlayerInventoryInfoBar", { name = "ZO_PlayerInventoryInfoBar" })
            StubGlobal("ZO_CraftBagInfoBar", { name = "ZO_CraftBagInfoBar" })
            StubGlobal("ZO_PlayerInventoryInfoBarMoney", invMoney)
            StubGlobal("ZO_CraftBagInfoBarMoney", bagMoney)
            StubGlobal("ZO_PlayerInventoryTabs", invTabs)
            StubGlobal("ZO_CraftBagTabs", bagTabs)
            StubGlobal("INVENTORY_FRAGMENT", {
                RegisterCallback = function(_, event, cb)
                    if event == "StateChange" then table.insert(invFragCallbacks, cb) end
                end,
            })
            StubGlobal("CRAFT_BAG_FRAGMENT", {
                RegisterCallback = function() end,
            })
            StubGlobal("SCENE_MANAGER", {
                IsShowing = function(_, name) return name == currentScene end,
                GetScene = function(_, name)
                    if name == "inventory" then
                        return {
                            RegisterCallback = function(_, event, cb)
                                if event == "StateChange" then table.insert(invSceneCallbacks, cb) end
                            end,
                        }
                    end
                    return nil
                end,
            })
            StubGlobalIfNil("CT_BUTTON", 1)
            StubGlobalIfNil("LEFT", 2)
            StubGlobalIfNil("RIGHT", 8)
            StubGlobalIfNil("TOPRIGHT", 9)
            StubGlobalIfNil("SCENE_FRAGMENT_SHOWING", "showing")
            StubGlobalIfNil("SCENE_FRAGMENT_SHOWN", "shown")
            StubGlobalIfNil("SCENE_SHOWING", "showing")
            StubGlobalIfNil("SCENE_SHOWN", "shown")
            StubGlobalIfNil("SCENE_HIDING", "hiding")
            StubGlobalIfNil("SCENE_HIDDEN", "hidden")
            StubGlobal("WINDOW_MANAGER", {
                CreateControl = function(_, name, parent)
                    local btn = {
                        name = name,
                        parent = parent,
                        hidden = false,
                        SetDimensions = function(self, w, h) self.w, self.h = w, h end,
                        SetNormalTexture = function(self, tex) self.normalTex = tex end,
                        SetPressedTexture = function(self, tex) self.pressedTex = tex end,
                        SetMouseOverTexture = function(self, tex) self.overTex = tex end,
                        SetMouseEnabled = function() end,
                        SetDrawLevel = function() end,
                        ClearAnchors = function() end,
                        SetAnchor = function(self, ...) self.anchor = { ... } end,
                        SetHandler = function() end,
                        SetHidden = function(self, h) self.hidden = h end,
                    }
                    created[name] = btn
                    return btn
                end,
            })

            S.saved.showInventoryButton = true
            MW.EnsureInventoryButtons()
            local invBtn = created["MaterialWorldInventoryButton"]
            local bagBtn = created["MaterialWorldCraftBagButton"]
            assert.is_not_nil(invBtn)
            assert.is_not_nil(bagBtn)
            assert.equals("EsoUI/Art/Inventory/inventory_tabIcon_Craftbag_up.dds", invBtn.normalTex)
            assert.equals("EsoUI/Art/Inventory/inventory_tabIcon_Craftbag_up.dds", bagBtn.normalTex)
            assert.equals(invMoney, invBtn.anchor[2])
            assert.equals(-12, invBtn.anchor[4])
            assert.equals(0, invBtn.anchor[5])
            assert.equals(bagMoney, bagBtn.anchor[2])
            assert.equals(-12, bagBtn.anchor[4])
            assert.equals(0, bagBtn.anchor[5])
            -- Visible even while parent ZO_PlayerInventory/ZO_CraftBag is still hidden during SCENE_FRAGMENT_SHOWING
            assert.is_false(invBtn.hidden)
            assert.is_false(bagBtn.hidden)

            -- Hidden when the tab bar itself is hidden (e.g. hideTabBar layout) and restored on SCENE_FRAGMENT_SHOWN
            invTabs.ownHidden = true
            invFragCallbacks[1](nil, SCENE_FRAGMENT_SHOWING)
            assert.is_true(invBtn.hidden)
            invTabs.ownHidden = false
            invTabs.parentHidden = false
            invFragCallbacks[1](nil, SCENE_FRAGMENT_SHOWN)
            assert.is_false(invBtn.hidden)

            -- Hidden on Bank Deposit even when showInventoryButton = true
            currentScene = "bank"
            invSceneCallbacks[1](nil, SCENE_HIDDEN)
            assert.is_true(invBtn.hidden)
            assert.is_true(bagBtn.hidden)

            -- Visible again on Inventory scene
            currentScene = "inventory"
            invSceneCallbacks[1](nil, SCENE_SHOWN)
            assert.is_false(invBtn.hidden)
            assert.is_false(bagBtn.hidden)

            -- Hidden when disabled in settings
            S.saved.showInventoryButton = false
            MW.RefreshInventoryButtons()
            assert.is_true(invBtn.hidden)
            assert.is_true(bagBtn.hidden)
        end)

        it("maps LibLootTracker categories and sources accurately", function()
            local Lib = LibLootTracker
            local IC = Lib.ITEM_CATEGORY
            local ST = Lib.SOURCE_TYPE
            local SST = Lib.SUB_SOURCE_TYPE

            assert.is_nil(MW.MapLibLootKind(nil))
            assert.equals("material", MW.MapLibLootKind({ itemCategory = IC.MATERIAL }))
            assert.equals("survey", MW.MapLibLootKind({ itemCategory = IC.SURVEY_REPORT }))
            assert.equals("writ", MW.MapLibLootKind({ itemCategory = IC.MASTER_WRIT }))
            assert.is_nil(MW.MapLibLootKind({ itemCategory = IC.TRASH }))

            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_CONTAINER_STACKABLE, 0 end)
            StubGlobal("GetItemLinkSpecializedItemType", function() return 0 end)
            assert.equals("survey", MW.MapLibLootKind({
                itemCategory = IC.CONTAINER,
                itemLink = "|H1:item:1:0:0|h[Unknown Survey]|h",
                itemName = "Unknown Survey",
            }))
            assert.equals("writ", MW.MapLibLootKind({
                itemCategory = IC.CONTAINER,
                itemLink = "|H1:item:2:0:0|h[Unknown Writ]|h",
                itemName = "Sealed Alchemy Writ",
            }))
            assert.is_nil(MW.MapLibLootKind({
                itemCategory = IC.CONTAINER,
                itemLink = "|H1:item:3:0:0|h[Crate]|h",
                itemName = "Regular Coffer",
            }))

            -- Exact UNCLASSIFIED handling
            if IC.UNCLASSIFIED then
                assert.equals("writ", MW.MapLibLootKind({
                    itemCategory = IC.UNCLASSIFIED,
                    itemLink = "|H1:item:4:0:0|h|h",
                    itemName = "Sealed Blacksmithing Writ",
                }))
                assert.is_nil(MW.MapLibLootKind({
                    itemCategory = IC.UNCLASSIFIED,
                    itemLink = "|H1:item:5:0:0|h|h",
                    itemName = "Mystery Junk",
                }))
            end

            assert.equals(C.SOURCE_HIRELING, MW.MapLibLootSource(ST.MAIL, SST.HIRELING_MAIL))
            assert.equals(C.SOURCE_WRIT, MW.MapLibLootSource(ST.CONTAINER, SST.DAILY_WRIT_REWARD))
            assert.is_nil(MW.MapLibLootSource(ST.MAIL, SST.PLAYER_MAIL))
            assert.is_nil(MW.MapLibLootSource(ST.MAIL, SST.GUILD_STORE_MAIL))
            assert.equals(C.SOURCE_WORLD, MW.MapLibLootSource(ST.RESOURCE_NODE, SST.RESOURCE_NODE))
            assert.equals(C.SOURCE_WORLD, MW.MapLibLootSource(ST.CORPSE, SST.CORPSE))
        end)

        it("records eligible LibLootTracker events, stacks repeats, and ignores invalid/disabled/player mail", function()
            local Lib = LibLootTracker
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("GetUnitName", function() return "Crafter" end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            local encodeCalls = 0
            local refreshCalls = 0
            MW.ScheduleEncode = function() encodeCalls = encodeCalls + 1 end
            MW.RefreshIfShown = function() refreshCalls = refreshCalls + 1 end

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
                subSourceType = Lib.SUB_SOURCE_TYPE.HIRELING_MAIL,
                itemLink = "|H1:item:71198:0:0|h[Raw Ancestor Silk]|h",
                itemName = "Raw Ancestor Silk",
                quantity = 4,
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
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.MATERIAL,
                sourceType = Lib.SOURCE_TYPE.RESOURCE_NODE,
                subSourceType = Lib.SUB_SOURCE_TYPE.RESOURCE_NODE,
                itemLink = "|H1:item:44879:0:0|h|h",
                quantity = 0,
                itemId = 44879,
            })
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.MATERIAL,
                sourceType = Lib.SOURCE_TYPE.RESOURCE_NODE,
                subSourceType = Lib.SUB_SOURCE_TYPE.RESOURCE_NODE,
                itemLink = "|H1:item:44879:0:0|h|h",
                quantity = "bad",
                itemId = 44879,
            })
            MW.OnLibLootReceived(nil)
            MW.OnLibLootReceived({
                itemCategory = Lib.ITEM_CATEGORY.TRASH,
                sourceType = Lib.SOURCE_TYPE.CORPSE,
                subSourceType = Lib.SUB_SOURCE_TYPE.CORPSE,
                itemLink = "|H1:item:999:0:0|h|h",
                quantity = 1,
                itemId = 999,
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
            assert.equals(10, day["Crafter"]["h:71198"].c)
            assert.is_nil(day["Crafter"]["o:44879"])
            assert.equals(2, encodeCalls)
            assert.equals(2, refreshCalls)
        end)

        it("SetEnabled registers and unregisters LibLootTracker and EVENT_MANAGER listeners safely", function()
            local regCb, unregCb, regEv, unregEv = 0, 0, 0, 0
            local Lib = LibLootTracker
            local origReg = Lib.RegisterCallback
            local origUnreg = Lib.UnregisterCallback
            Lib.RegisterCallback = function() regCb = regCb + 1 end
            Lib.UnregisterCallback = function() unregCb = unregCb + 1 end
            StubGlobal("EVENT_MANAGER", {
                RegisterForEvent = function() regEv = regEv + 1 end,
                UnregisterForEvent = function() unregEv = unregEv + 1 end,
            })
            StubGlobal("GetTimeStamp", function() return 1000000 end)

            S.listenersOn = false
            MW.SetEnabled(true)
            assert.is_true(S.listenersOn)
            assert.equals(1, regCb)
            assert.equals(1, regEv)

            -- Repeat enable is a no-op
            MW.SetEnabled(true)
            assert.equals(1, regCb)

            MW.SetEnabled(false)
            assert.is_false(S.listenersOn)
            assert.equals(1, unregCb)
            assert.equals(1, unregEv)

            Lib.RegisterCallback = origReg
            Lib.UnregisterCallback = origUnreg
        end)
    end)

    describe("Pricing Source Selection & Fallbacks", function()
        it("selects requested LibPrice source, falls back to default waterfall, and handles missing LibPrice", function()
            local calls = {}
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function(link, source)
                    table.insert(calls, { link = link, source = source })
                    if source == "ttc" then return 120 end
                    if source == "mm" then return nil end
                    if source == "att" then return "invalid" end
                    if source == nil then return 75 end
                    return 50
                end,
            })

            S.saved.priceSource = "ttc"
            assert.equals(120, MW.PriceGold("|H0:item:44879:0:0|h|h"))
            assert.equals("ttc", calls[#calls].source)

            calls = {}
            S.saved.priceSource = "mm"
            assert.equals(75, MW.PriceGold("|H0:item:44879:0:0|h|h"))
            assert.equals(2, #calls)
            assert.equals("mm", calls[1].source)
            assert.is_nil(calls[2].source)

            calls = {}
            S.saved.priceSource = "att"
            assert.equals(75, MW.PriceGold("|H0:item:44879:0:0|h|h"))
            assert.equals(2, #calls)

            assert.is_nil(MW.PriceGold(""))
            assert.is_nil(MW.PriceGold(nil))

            StubGlobal("LibPrice", nil)
            assert.is_nil(MW.PriceGold("|H0:item:44879:0:0|h|h"))
        end)

        it("caches per-link LibPrice lookups in CollectRows and totals line values", function()
            local lookCalls = {}
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function(link, _src)
                    lookCalls[link] = (lookCalls[link] or 0) + 1
                    if link:find("44879", 1, true) then return 10 end
                    return 25
                end,
            })
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)

            local dayKey = MW.CurrentDayKey()
            S.selectedDayKey = dayKey
            S.saved.view = "full"
            S.log = {
                [dayKey] = {
                    ["Alpha"] = {
                        ["o:44879"] = { c = 5, k = C.KIND_MATERIAL },
                        ["w:44879"] = { c = 3, k = C.KIND_MATERIAL },
                    },
                    ["Beta"] = {
                        ["h:44879"] = { c = 2, k = C.KIND_MATERIAL },
                    },
                },
            }

            local rows, info = MW.CollectRows()
            assert.equals(3, #rows)
            assert.is_true(info.priced)
            assert.equals(100, info.totalValue) -- (5+3+2) * 10
            local link44879 = MW.LinkFromItemId(44879)
            assert.equals(1, lookCalls[link44879])
        end)
    end)

    describe("Filters, Stacking, Sorting & Retention", function()
        it("filters by day, character, and category combinations", function()
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function() return 10 end,
            })

            local d1 = "1000000"
            local d2 = "913600"
            S.log = {
                [d1] = {
                    ["Alpha"] = {
                        ["w:119563"] = { c = 1, k = C.KIND_WRIT },
                        ["h:71198"] = { c = 4, k = C.KIND_MATERIAL },
                    },
                    ["Beta"] = {
                        ["w:119563"] = { c = 2, k = C.KIND_WRIT },
                        ["o:44879"] = { c = 5, k = C.KIND_MATERIAL },
                    },
                },
                [d2] = {
                    ["Gamma"] = {
                        ["o:44879"] = { c = 9, k = C.KIND_MATERIAL },
                    },
                },
            }

            S.selectedDayKey = d2
            local d2Rows = MW.CollectRows()
            assert.equals(1, #d2Rows)
            assert.equals("Gamma", d2Rows[1].character)

            S.selectedDayKey = d1
            S.selectedChar = "Alpha"
            S.selectedCategory = C.SOURCE_HIRELING
            local filtered, info = MW.CollectRows()
            assert.equals(1, #filtered)
            assert.equals("Alpha", filtered[1].character)
            assert.equals("Hireling", filtered[1].category)
            assert.equals(40, info.totalValue)

            local chars = MW.DayChars(d1)
            assert.equals(2, #chars)
            assert.equals("Alpha", chars[1])
            assert.equals("Beta", chars[2])
            assert.equals(0, #MW.DayChars("nonexistent"))
        end)

        it("CollectRows separates chars/sources in Full view and stacks across both in Summary view", function()
            local now = 1000000
            StubGlobal("GetTimeStamp", function() return now end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function(link)
                    return link:find("119563", 1, true) and 100 or 20
                end,
            })

            local dayKey = MW.CurrentDayKey()
            S.selectedDayKey = dayKey
            S.log = {
                [dayKey] = {
                    ["Alpha"] = {
                        ["w:119563"] = { c = 2, k = C.KIND_WRIT },
                        ["o:44879"] = { c = 4, k = C.KIND_MATERIAL },
                    },
                    ["Beta"] = {
                        ["w:119563"] = { c = 3, k = C.KIND_WRIT },
                        ["h:44879"] = { c = 5, k = C.KIND_MATERIAL },
                    },
                },
            }

            S.saved.view = "full"
            S.selectedCategory = "all"
            S.selectedChar = "all"
            local fullRows = MW.CollectRows()
            assert.equals(4, #fullRows)

            S.selectedCategory = C.SOURCE_WRIT
            local writRows = MW.CollectRows()
            assert.equals(2, #writRows)

            S.saved.view = "summary"
            S.selectedCategory = "all"
            local sumRows, sumInfo = MW.CollectRows()
            assert.equals(2, #sumRows)
            assert.equals(680, sumInfo.totalValue) -- 5*100 + 9*20
            local byId = {}
            for _, r in ipairs(sumRows) do
                byId[r.item] = r
                assert.is_true(r.hideCharacter)
                assert.equals("", r.character)
            end
            assert.equals("9", byId["Rubedite Ore"].qty)
            assert.equals("Material", byId["Rubedite Ore"].category)
            assert.equals("5", byId["Sealed Blacksmithing Writ"].qty)
            assert.equals("Writ", byId["Sealed Blacksmithing Writ"].category)
        end)

        it("sorts across all 6 keys asc/desc and handles SortBy toggle & help guard", function()
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function(link)
                    if link:find("100001", 1, true) then return 50 end
                    if link:find("100002", 1, true) then return 10 end
                    return 20
                end,
            })

            local dayKey = MW.CurrentDayKey()
            S.selectedDayKey = dayKey
            S.saved.view = "full"
            S.log = {
                [dayKey] = {
                    ["Zed"] = { ["o:100001"] = { c = 1, k = C.KIND_MATERIAL } },   -- unit 50, val 50
                    ["Amy"] = { ["w:100002"] = { c = 10, k = C.KIND_MATERIAL } },  -- unit 10, val 100
                },
            }

            S.sortKey = "item"; S.sortAsc = true
            assert.equals("Alpha Material", MW.CollectRows()[1].item)
            S.sortKey = "qty"; S.sortAsc = false
            assert.equals(10, MW.CollectRows()[1].qtyNum)
            S.sortKey = "category"; S.sortAsc = true
            assert.equals("World", MW.CollectRows()[1].category)
            S.sortKey = "character"; S.sortAsc = true
            assert.equals("Amy", MW.CollectRows()[1].character)
            S.sortKey = "unit"; S.sortAsc = false
            assert.equals(50, MW.CollectRows()[1].unitNum)
            S.sortKey = "value"; S.sortAsc = false
            assert.equals(100, MW.CollectRows()[1].valueNum)

            -- SortBy toggles, defaults value to descending, persists to S.saved, and ignores invalid / help mode
            local origRefreshReport = MW.RefreshReport
            MW.RefreshReport = function() end
            S.sortHeaderGroup = nil
            S.sortKey = "item"
            S.sortAsc = true
            MW.SortBy("value")
            assert.equals("value", S.sortKey)
            assert.is_false(S.sortAsc)
            assert.equals("value", S.saved.sortKey)
            assert.is_false(S.saved.sortAsc)
            MW.SortBy("value")
            assert.is_true(S.sortAsc)
            MW.SortBy("invalid")
            assert.equals("value", S.sortKey)
            S.showingHelp = true
            MW.SortBy("item")
            assert.equals("value", S.sortKey)
            MW.RefreshReport = origRefreshReport
        end)

        it("prunes days older than retentionDays (1-7, default 3), clamps invalid values, and caps SortedDayKeys", function()
            assert.equals(3, MW.NormalizeRetentionDays(nil))
            assert.equals(3, MW.NormalizeRetentionDays("bad"))
            assert.equals(1, MW.NormalizeRetentionDays(0))
            assert.equals(1, MW.NormalizeRetentionDays(-5))
            assert.equals(7, MW.NormalizeRetentionDays(99))
            assert.equals(5, MW.NormalizeRetentionDays(4.6))

            local now = 1000000
            StubGlobal("GetTimeStamp", function() return now end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)

            local dOld = tostring(now - 8 * C.DAY_LENGTH)
            local d5 = tostring(now - 5 * C.DAY_LENGTH)
            local d2 = tostring(now - 2 * C.DAY_LENGTH)
            local d1 = tostring(now - 1 * C.DAY_LENGTH)
            local dNow = MW.CurrentDayKey()
            S.log = {
                [dOld] = { A = {} },
                [d5] = { A = {} },
                [d2] = { A = {} },
                [d1] = { A = {} },
                [dNow] = { A = {} },
            }

            -- 7-day retention keeps d5 and prunes dOld (8 days)
            S.saved.retentionDays = 7
            S.logDirty = false
            MW.PruneOldDays()
            assert.is_nil(S.log[dOld])
            assert.is_not_nil(S.log[d5])
            assert.is_true(S.logDirty)
            assert.equals(4, #MW.SortedDayKeys())

            -- Lowering to default 3-day retention prunes d5 and resets stale selectedDayKey
            S.saved.retentionDays = 3
            S.selectedDayKey = d5
            S.logDirty = false
            MW.PruneOldDays()
            assert.is_nil(S.log[d5])
            assert.is_not_nil(S.log[d2])
            assert.is_true(S.logDirty)
            assert.equals(dNow, S.selectedDayKey)

            S.logDirty = false
            MW.PruneOldDays()
            assert.is_false(S.logDirty)

            local keys = MW.SortedDayKeys()
            assert.equals(3, #keys)
            assert.equals(dNow, keys[1])
            assert.equals(d1, keys[2])
            assert.equals(d2, keys[3])

            -- 1-day retention keeps only current day
            S.saved.retentionDays = 1
            MW.PruneOldDays()
            assert.equals(1, #MW.SortedDayKeys())
            assert.equals(dNow, MW.SortedDayKeys()[1])

            -- Empty log still returns current day key
            S.log = {}
            local emptyKeys = MW.SortedDayKeys()
            assert.equals(1, #emptyKeys)
            assert.equals(dNow, emptyKeys[1])
        end)

        it("GetAnchorTime prefers TIMED_ACTIVITIES_MANAGER and falls back to daily login reward claim time", function()
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", {
                GetTimedActivityTypeTimeRemainingSeconds = function() return 3600 end,
            })
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 99999 end)
            local a1 = MW.GetAnchorTime()
            assert.is_true(math.abs(a1 - 1003600) <= 120)

            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 7200 end)
            local a2 = MW.GetAnchorTime()
            assert.is_true(math.abs(a2 - 1007200) <= 120)
        end)
    end)

    describe("Persistence, LibDataEncode Guards & Initialize", function()
        it("round-trips PersistLog and LoadLogFromSaved through LibDataEncode with global dict", function()
            local encodedStore = nil
            local sawDict = nil
            StubGlobal("LibDataEncode", {
                Encode = function(tbl, _compress, dict)
                    encodedStore = tbl
                    sawDict = dict
                    return { "chunk1" }
                end,
                Decode = function(_enc, dict)
                    assert.equals(C.LDE_GLOBAL_DICT, dict)
                    return encodedStore
                end,
            })

            S.saved.legacyData = { stale = true }
            S.log = { ["1000"] = { ["Hero"] = { ["o:44879"] = { c = 7, k = C.KIND_MATERIAL } } } }
            S.logDirty = true
            MW.PersistLog()
            assert.is_false(S.logDirty)
            assert.equals(C.LDE_GLOBAL_DICT, sawDict)
            assert.equals(1, #S.saved.encoded)
            assert.is_nil(S.saved.legacyData)

            S.log = {}
            MW.LoadLogFromSaved()
            assert.equals(7, S.log["1000"]["Hero"]["o:44879"].c)
        end)

        it("safely no-ops PersistLog and LoadLogFromSaved when dirty=false, saved=nil, or LibDataEncode missing", function()
            StubGlobal("LibDataEncode", nil)
            S.log = { ["1000"] = { ["Hero"] = {} } }
            S.logDirty = true
            MW.PersistLog()
            assert.is_true(S.logDirty) -- left dirty when encoder missing

            S.logDirty = false
            MW.PersistLog()
            assert.is_false(S.logDirty)

            S.saved = { encoded = { "chunk1" }, legacyData = { old = true } }
            MW.LoadLogFromSaved()
            assert.is_nil(S.saved.legacyData)
            assert.equals(0, #S.log)

            StubGlobal("LibDataEncode", { Decode = function() return "not-a-table" end })
            S.saved = { encoded = { "chunk1" } }
            MW.LoadLogFromSaved()
            assert.equals("table", type(S.log))

            S.saved = nil
            MW.PersistLog()
            MW.LoadLogFromSaved()
            assert.equals("table", type(S.log))
        end)

        it("debounces ScheduleEncode so stale callbacks do not persist", function()
            local callbacks = {}
            StubGlobal("zo_callLater", function(fn)
                table.insert(callbacks, fn)
            end)
            local persistCount = 0
            local origPersist = MW.PersistLog
            MW.PersistLog = function() persistCount = persistCount + 1 end
            MW.ScheduleEncode = origScheduleEncode

            MW.ScheduleEncode()
            MW.ScheduleEncode()
            assert.equals(2, #callbacks)

            callbacks[1]() -- stale
            assert.equals(0, persistCount)

            callbacks[2]() -- latest
            assert.equals(1, persistCount)
            MW.PersistLog = origPersist
        end)

        it("Initialize restores saved filters and normalizes invalid category", function()
            StubGlobal("LibDataEncode", nil)
            StubGlobal("LibAddonMenu2", nil)
            StubGlobal("SLASH_COMMANDS", {})
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            local origSetEnabled = MW.SetEnabled
            local enabledArg = nil
            MW.SetEnabled = function(on) enabledArg = on end

            MW.Initialize({
                enabled = false,
                dayKey = "1000000",
                char = "Crafter",
                category = "invalid_cat",
                sortKey = "value",
                sortAsc = false,
                encoded = {},
            })
            MW.SetEnabled = origSetEnabled

            assert.equals("1000000", S.selectedDayKey)
            assert.equals("Crafter", S.selectedChar)
            assert.equals("all", S.selectedCategory)
            assert.equals("value", S.sortKey)
            assert.is_false(S.sortAsc)
            assert.is_false(enabledArg)
        end)
    end)

    describe("All-Days Aggregation, View/Help Helpers & LAM Settings", function()
        it("supports selectedDayKey = 'all' in FormatDayKey, DayChars, and CollectRows (full & summary)", function()
            StubGlobal("GetTimeStamp", function() return 1000000 end)
            StubGlobal("TIMED_ACTIVITIES_MANAGER", nil)
            StubGlobal("GetTimeUntilNextDailyLoginRewardClaimS", function() return 0 end)
            StubGlobal("LibPrice", {
                ItemLinkToPriceGold = function() return 10 end,
            })

            local d1 = "1000000"
            local d2 = "913600"
            S.log = {
                [d1] = {
                    ["Alpha"] = {
                        ["o:44879"] = { c = 5, k = C.KIND_MATERIAL },
                    },
                },
                [d2] = {
                    ["Alpha"] = {
                        ["o:44879"] = { c = 3, k = C.KIND_MATERIAL },
                    },
                    ["Beta"] = {
                        ["w:119563"] = { c = 2, k = C.KIND_WRIT },
                    },
                },
            }

            assert.equals("All", MW.FormatDayKey("all"))
            local chars = MW.DayChars("all")
            assert.equals(2, #chars)
            assert.equals("Alpha", chars[1])
            assert.equals("Beta", chars[2])

            S.selectedDayKey = "all"
            S.selectedChar = "all"
            S.selectedCategory = "all"

            S.saved.view = "full"
            local fullRows, fullInfo = MW.CollectRows()
            assert.equals(3, #fullRows) -- per-day entries preserved when Summary is unchecked
            assert.equals(100, fullInfo.totalValue)

            S.saved.view = "summary"
            local sumRows, sumInfo = MW.CollectRows()
            assert.equals(2, #sumRows)
            assert.equals(100, sumInfo.totalValue)
            for _, r in ipairs(sumRows) do
                assert.is_true(r.hideCharacter)
            end
        end)

        it("exports GetLamOptions with Enable Tracking, Summary, Open button, and How to Use submenu", function()
            local opts = MW.GetLamOptions()
            assert.is_true(#opts >= 5)
            local foundEnable, foundSummary, foundOpen = false, false, false
            for i = 1, #opts do
                if opts[i].name == "Enable Tracking" then foundEnable = true end
                if opts[i].name == "Summary view" then foundSummary = true end
                if opts[i].name == "Open Material World" then foundOpen = true end
            end
            assert.is_true(foundEnable)
            assert.is_true(foundSummary)
            assert.is_true(foundOpen)
            local last = opts[#opts]
            assert.equals("submenu", last.type)
            assert.equals("How to Use", last.name)
        end)

        it("OpenSettings delegates to LibAddonMenu2 and SetView / ShowHelp / HideHelp toggle state", function()
            local openedPanel = nil
            StubGlobal("LibAddonMenu2", {
                OpenToPanel = function(_, panel) openedPanel = panel end,
            })
            local prevLamPanel = S.lamPanel
            S.lamPanel = { id = "mw-lam" }
            MW.OpenSettings()
            assert.equals(S.lamPanel, openedPanel)
            S.lamPanel = prevLamPanel

            local origRefresh = MW.RefreshReport
            MW.RefreshReport = function() end
            S.showingHelp = false
            MW.ShowHelp()
            assert.is_true(S.showingHelp)
            MW.HideHelp()
            assert.is_false(S.showingHelp)
            MW.ToggleHelp()
            assert.is_true(S.showingHelp)
            MW.SetView("summary")
            assert.equals("summary", S.saved.view)
            MW.SetView("full")
            assert.equals("full", S.saved.view)
            MW.RefreshReport = origRefresh
        end)
    end)
end)
