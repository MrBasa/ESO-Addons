if not Taneth then return end

local REAL_G = _G

Taneth("BasaTools WritMatch", function()
    local WM = WritMatch
    local T = WM._test
    local snap
    local activeStubs
    local chatLines
    local sinkLines
    local registeredUpdates
    local origCraftBS = rawget(REAL_G, "CRAFTING_TYPE_BLACKSMITHING")
    local origChat = rawget(REAL_G, "CHAT_ROUTER")

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function ChatContains(needle)
        for i = 1, #chatLines do
            if chatLines[i]:find(needle, 1, true) then
                return true
            end
        end
        return false
    end

    local function MakeBagStubs(slots)
        local maxSlot = -1
        for slotIdx in pairs(slots) do
            if slotIdx > maxSlot then maxSlot = slotIdx end
        end
        StubGlobal("BAG_BACKPACK", 1)
        StubGlobal("INVENTORY_BACKPACK", 1)
        StubGlobal("GetBagSize", function() return math.max(0, maxSlot) end)
        StubGlobal("GetItemType", function(_, slotIdx)
            local s = slots[slotIdx]
            return s and s.itemType or 0
        end)
        StubGlobal("GetItemLink", function(_, slotIdx)
            local s = slots[slotIdx]
            return s and s.link or ""
        end)
        StubGlobal("GetItemUniqueId", function(_, slotIdx)
            local s = slots[slotIdx]
            return s and s.uid or nil
        end)
        StubGlobal("GetItemCreatorName", function(_, slotIdx)
            local s = slots[slotIdx]
            return s and s.creator or ""
        end)
    end

    local function MakeMockLLC(opts)
        opts = opts or {}
        local cancelled = {}
        local queuedImproves = {}
        local addons = opts.addons or {}
        local ownCb = nil
        local llc = {
            craftingQueue = opts.craftingQueue or {},
            isCurrentlyCrafting = opts.isCurrentlyCrafting or { false },
            GetRequestingAddon = function(_, name)
                return addons[name]
            end,
            AddRequestingAddon = function(_, name, _auto, cb)
                ownCb = cb
                local own = {
                    cancelItemByReference = function(_, ref)
                        table.insert(cancelled, { addon = name, ref = ref })
                    end,
                    ImproveSmithingItem = function(_, bagId, slotId, quality, auto, ref)
                        table.insert(queuedImproves, {
                            bagId = bagId,
                            slotId = slotId,
                            quality = quality,
                            auto = auto,
                            ref = ref,
                        })
                    end,
                }
                addons[name] = own
                return own
            end,
            GetItemTemplateIdPatternIndex = opts.patternForTemplate or function(tid)
                return tid == 9001 and 1 or nil
            end,
            getItemLinkFromParticulars = opts.linkFromParticulars or function(pattern, _champ, _lvl, _style, _trait, _station, _set)
                if pattern == 1 then
                    return "|H1:item:50001:0:0|h|h"
                end
                return nil
            end,
            craftInteract = opts.craftInteract or function() end,
        }
        return llc, cancelled, queuedImproves, function() return ownCb end
    end

    before_each(function()
        snap = T.SnapshotState()
        activeStubs = {}
        chatLines = {}
        sinkLines = {}
        registeredUpdates = {}
        T.ClearWritStationMap()
        T.SetOwnLLC(nil)
        T.SetKickState(false, 0)
        WM.SetOutputSink(function(msg) table.insert(sinkLines, msg) end)

        StubGlobal("CHAT_ROUTER", {
            AddSystemMessage = function(_, msg) table.insert(chatLines, msg) end,
            AddDebugMessage = function(_, ...)
                if origChat and origChat.AddDebugMessage then
                    return origChat:AddDebugMessage(...)
                end
            end,
        })
        StubGlobal("EVENT_MANAGER", {
            RegisterForUpdate = function(_, name, ms, fn)
                registeredUpdates[name] = { ms = ms, fn = fn }
            end,
            UnregisterForUpdate = function(_, name)
                registeredUpdates[name] = nil
            end,
            RegisterForEvent = function() end,
            UnregisterForEvent = function() end,
        })
        StubGlobal("CRAFTING_TYPE_INVALID", 0)
        StubGlobal("CRAFTING_TYPE_BLACKSMITHING", 1)
        StubGlobal("CRAFTING_TYPE_CLOTHIER", 2)
        StubGlobal("CRAFTING_TYPE_ENCHANTING", 3)
        StubGlobal("CRAFTING_TYPE_ALCHEMY", 4)
        StubGlobal("CRAFTING_TYPE_PROVISIONING", 5)
        StubGlobal("CRAFTING_TYPE_WOODWORKING", 6)
        StubGlobal("CRAFTING_TYPE_JEWELRYCRAFTING", 7)
        StubGlobal("ITEMTYPE_NONE", 0)
        StubGlobal("ITEMTYPE_ARMOR", 2)
        StubGlobal("ITEMTYPE_MASTER_WRIT", 60)
        StubGlobal("LLC_CRAFT_SUCCESS", 1)
        StubGlobal("LLC_CRAFT_PARTIAL_IMPROVEMENT", 2)
        StubGlobal("LLC_NO_FURTHER_CRAFT_POSSIBLE", 3)
        StubGlobal("BAG_BACKPACK", 1)
        StubGlobal("INVENTORY_BACKPACK", 1)
        StubGlobal("Id64ToString", function(id) return tostring(id) end)
        StubGlobal("GetUnitName", function() return "Hero" end)
        StubGlobal("GetString", function(prefix, val)
            if prefix == "SI_TRADESKILLTYPE" then
                local names = { [1] = "Blacksmithing", [2] = "Clothier", [3] = "Enchanting", [4] = "Alchemy", [5] = "Provisioning", [6] = "Woodworking", [7] = "Jewelry" }
                return names[val] or ""
            end
            if prefix == "SI_ITEMQUALITY" then
                local q = { [1] = "Normal", [2] = "Fine", [3] = "Superior", [4] = "Epic", [5] = "Legendary" }
                return q[val] or ""
            end
            if prefix == "SI_ITEMTRAITTYPE" then
                local tr = { [1] = "Powered", [2] = "Charged", [16] = "Divines" }
                return tr[val] or ""
            end
            return ""
        end)
        StubGlobal("GetItemStyleName", function(id) return id == 34 and "Xixkyn" or "" end)
        StubGlobal("GetItemLinkName", function(link)
            if link == "|H1:item:119680:6:1:0:0:0:47:188:4:240:12:29:0:0:0:0:0:0:0:0:56375|h|h" then return "Sealed Blacksmithing Writ" end
            if link == "|H1:item:121532:6:1:0:0:0:26:194:5:178:15:34:0:0:0:0:0:0:0:0:883200|h|h" then return "Sealed Clothier Writ" end
            if link == "|H1:item:119682:6:1:0:0:0:65:192:4:95:14:47:0:0:0:0:0:0:0:0:63250|h|h" then return "Sealed Woodworking Writ" end
            if link == "|H1:item:119564:5:1:0:0:0:26581:207:4:0:0:0:0:0:0:0:0:0:0:20000|h|h" then return "Sealed Enchanting Writ" end
            if link == "|H1:item:119693:5:1:0:0:0:68276:0:0:0:0:0:0:0:0:0:0:0:0:0:20000|h|h" then return "Sealed Provisioning Writ" end
            if link == "|H1:item:119705:5:1:0:0:0:199:19:3:15:0:0:0:0:0:0:0:0:0:0:50000|h|h" then return "Sealed Alchemy Writ" end
            if link == "|H1:item:153737:5:1:0:0:0:18:255:4:439:33:0:0:0:0:0:0:0:0:0:346500|h|h" then return "Sealed Jewelry Writ" end
            if link == "|H1:item:50001:0:0|h|h" then return "Rubedite Cuirass" end
            if link:find("50001", 1, true) then return "Rubedite Cuirass" end
            if link:find("119680", 1, true) then return "Sealed Blacksmithing Writ" end
            if link:find("119705", 1, true) then return "Sealed Alchemy Writ" end
            return ""
        end)
        StubGlobal("GetItemLinkItemId", function(link)
            local id = type(link) == "string" and string.match(link, "item:(%d+)")
            return id and tonumber(id) or 0
        end)
        StubGlobal("GetItemLinkSetInfo", function() return true, "Hunding's Rage" end)
        StubGlobal("GetItemLinkTraitInfo", function(link)
            if link:find("trait=16", 1, true) then return 16 end
            return 1
        end)
        StubGlobal("GetItemLinkItemStyle", function(link)
            if link:find("style=34", 1, true) then return 34 end
            return 1
        end)
        StubGlobal("GetItemLinkFunctionalQuality", function(link)
            if link:find("q=5", 1, true) then return 5 end
            if link:find("q=4", 1, true) then return 4 end
            if link:find("q=2", 1, true) then return 2 end
            return 1
        end)
        StubGlobal("IsItemLinkCrafted", function(link)
            return type(link) == "string" and link:find("crafted", 1, true) ~= nil
        end)
        StubGlobal("ZO_LinkHandler_ParseLink", function()
            return nil, nil, "item", "119680", "6", "1", "0", "0", "0", "9001", "1", "4", "12", "16", "34"
        end)
        StubGlobal("GetCraftingInteractionType", function() return 0 end)
        StubGlobal("ZO_CraftingUtils_IsPerformingCraftProcess", function() return false end)
        StubGlobal("SKILLS_DATA_MANAGER", nil)
        StubGlobal("PLAYER_INVENTORY", nil)
        StubGlobal("WritWorthy", nil)
        StubGlobal("WritWorthyInventoryList", nil)
        StubGlobal("WritCreater", nil)
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        T.RestoreState(snap)
    end)

    describe("Parsing, Matching & Formatting Helpers", function()
        it("parses smithing writ links and matches gear by itemId, trait, and optional style", function()
            local parsed = T.ParseSmithingWrit("writ")
            assert.equals(9001, parsed.templateId)
            assert.equals(4, parsed.quality)
            assert.equals(12, parsed.setIndex)
            assert.equals(16, parsed.traitType)
            assert.equals(34, parsed.styleId)

            assert.is_false(T.ItemMatchesWrit("|H1:item:50001:trait=16:style=34|h|h", nil, parsed))
            assert.is_true(T.ItemMatchesWrit("|H1:item:50001:trait=16:style=34|h|h", "|H1:item:50001:0:0|h|h", parsed))
            assert.is_false(T.ItemMatchesWrit("|H1:item:50001:trait=1:style=34|h|h", "|H1:item:50001:0:0|h|h", parsed))
            assert.is_false(T.ItemMatchesWrit("|H1:item:50001:trait=16:style=1|h|h", "|H1:item:50001:0:0|h|h", parsed))

            -- Jewelry (styleId == 0) ignores style mismatch
            local jewParsed = { templateId = 9001, quality = 4, setIndex = 12, traitType = 16, styleId = 0 }
            assert.is_true(T.ItemMatchesWrit("|H1:item:50001:trait=16:style=1|h|h", "|H1:item:50001:0:0|h|h", jewParsed))
        end)

        it("FindGear prefers complete over improve, picks highest quality improve, and skips used items", function()
            local llc = MakeMockLLC()
            StubGlobal("LibLazyCrafting", llc)
            local writ = {
                station = 1,
                parsed = { templateId = 9001, quality = 4, setIndex = 12, traitType = 16, styleId = 34 },
            }
            local gear = {
                { link = "|H1:item:50001:trait=16:style=34:q=1|h|h", quality = 1, used = false },
                { link = "|H1:item:50001:trait=16:style=34:q=2|h|h", quality = 2, used = false },
                { link = "|H1:item:50001:trait=16:style=34:q=4|h|h", quality = 4, used = true },
            }
            local item, kind = T.FindGear(writ, gear)
            assert.equals("improve", kind)
            assert.equals(2, item.quality)

            gear[3].used = false
            item, kind = T.FindGear(writ, gear)
            assert.equals("complete", kind)
            assert.equals(4, item.quality)
        end)

        it("checks IsPlayerCrafted, WantString, IsCraftNew, and RequestHint", function()
            MakeBagStubs({
                [0] = { creator = "Hero" },
                [1] = { creator = "OtherPlayer" },
            })
            assert.is_true(T.IsPlayerCrafted(1, 0, "|H1:item:50001:crafted|h|h"))
            assert.is_false(T.IsPlayerCrafted(1, 1, "|H1:item:50001:crafted|h|h"))
            assert.is_false(T.IsPlayerCrafted(1, 0, "|H1:item:50001:dropped|h|h"))

            local want = T.WantString({ templateId = 9001, quality = 4, setIndex = 12, traitType = 16, styleId = 34 }, "|H1:item:50001:0:0|h|h")
            assert.is_not_nil(want:find("Hunding's Rage", 1, true))
            assert.is_not_nil(want:find("Rubedite Cuirass", 1, true))
            assert.is_not_nil(want:find("Divines", 1, true))
            assert.is_not_nil(want:find("Xixkyn", 1, true))
            assert.is_not_nil(want:find("Epic", 1, true))

            assert.is_false(T.IsCraftNew(nil))
            assert.is_false(T.IsCraftNew({ type = "improvement" }))
            assert.is_false(T.IsCraftNew({ type = "deconstruct" }))
            assert.is_true(T.IsCraftNew({ type = "smithing" }))
            assert.is_true(T.IsCraftNew({}))

            assert.equals("?", T.RequestHint(nil))
            local hint = T.RequestHint({ type = "smithing", setIndex = 5, pattern = 2, quality = 4, style = 34, reference = "uid1" })
            assert.is_not_nil(hint:find("smithing", 1, true))
            assert.is_not_nil(hint:find("set=5", 1, true))
            assert.is_not_nil(hint:find("ref=uid1", 1, true))
        end)
    end)

    describe("Reconciliation & LLC Integration Guards", function()
        it("reports missing LibLazyCrafting safely", function()
            StubGlobal("LibLazyCrafting", nil)
            WM.Run("reconcile")
            assert.is_true(ChatContains("LibLazyCrafting is not loaded"))
            assert.equals(1, #sinkLines)
        end)

        it("reconciles mixed backpack: already-complete, complete, improve (with expertise warn), unmatched, and non-smithing", function()
            local wwSavedStates = {}
            local invUpdated = 0
            local lwcCrafted = {}
            local wwCancelled = {}
            local wwAddon = {
                cancelItemByReference = function(_, ref) table.insert(wwCancelled, ref) end,
                personalQueue = {},
            }
            local llc, cancelled, queuedImproves = MakeMockLLC({
                addons = { WritWorthy = wwAddon },
            })
            StubGlobal("LibLazyCrafting", llc)
            StubGlobal("WritCreater", {
                savedVarsAccountWide = {
                    craftedMasterWrits = { ["uid-already"] = true },
                },
            })
            StubGlobal("WritWorthyInventoryList", {
                SaveChariableState = function(uid, st) wwSavedStates[uid] = st end,
                singleton = { Refresh = function() end },
            })
            StubGlobal("PLAYER_INVENTORY", {
                UpdateList = function(_, inv) if inv == 1 then invUpdated = invUpdated + 1 end end,
            })
            StubGlobal("SKILLS_DATA_MANAGER", {
                GetCraftingSkillLineData = function()
                    return { GetIndices = function() return 1, 1 end }
                end,
            })
            StubGlobal("GetNumSkillAbilities", function() return 1 end)
            StubGlobal("GetSkillAbilityInfo", function() return "Temper Expertise", "/esoui/art/icons/ability_smith_004.dds" end)
            StubGlobal("GetSkillAbilityUpgradeInfo", function() return 1, 3 end)

            -- Unmatched writ returns different templateId (9999)
            StubGlobal("ZO_LinkHandler_ParseLink", function(link)
                if link:find("unmatched", 1, true) then
                    return nil, nil, "item", "119680", "6", "1", "0", "0", "0", "9999", "1", "4", "12", "16", "34"
                end
                return nil, nil, "item", "119680", "6", "1", "0", "0", "0", "9001", "1", "4", "12", "16", "34"
            end)

            MakeBagStubs({
                [0] = { itemType = 60, link = "|H1:item:119680:already|h|h", uid = "uid-already" },
                [1] = { itemType = 60, link = "|H1:item:119680:done|h|h", uid = "uid-complete" },
                [2] = { itemType = 60, link = "|H1:item:119680:imp|h|h", uid = "uid-improve" },
                [3] = { itemType = 60, link = "|H1:item:119680:unmatched|h|h", uid = "uid-unmatched" },
                [4] = { itemType = 60, link = "|H1:item:119705:alch|h|h", uid = "uid-alch" },
                [5] = { itemType = 2, link = "|H1:item:50001:crafted:trait=16:style=34:q=4|h|h", creator = "Hero" },
                [6] = { itemType = 2, link = "|H1:item:50001:crafted:trait=16:style=34:q=2|h|h", creator = "Hero" },
            })
            lwcCrafted = WritCreater.savedVarsAccountWide.craftedMasterWrits

            T.Reconcile()
            assert.equals(1, invUpdated)
            assert.is_true(lwcCrafted["uid-complete"])
            assert.equals("completed", wwSavedStates["uid-already"])
            assert.equals("completed", wwSavedStates["uid-complete"])
            assert.is_nil(wwSavedStates["uid-unmatched"]) -- unmatched not dequeued
            assert.equals(1, #queuedImproves)
            assert.equals("uid-improve", queuedImproves[1].ref)
            assert.equals(6, queuedImproves[1].slotId)
            assert.equals(4, queuedImproves[1].quality)
            assert.is_true(#wwCancelled >= 3)
            assert.equals(0, #cancelled) -- ownLLC is lazily created during QueueImprove after earlier cancels
            assert.is_true(ChatContains("1 complete, 1 improve queued, 1 unmatched, 0 orphan."))
            -- EXPERTISE_NAME is populated at file load time from CRAFTING_TYPE_BLACKSMITHING,
            -- which is nil in offline ESOLua but defined on live ESO clients.
            if origCraftBS ~= nil then
                assert.is_true(ChatContains("Temper Expertise is 1/3"))
            end
            assert.is_true(ChatContains("Ignored:"))
        end)

        it("prints nothing-to-do summary when backpack only has already-complete writs", function()
            StubGlobal("LibLazyCrafting", MakeMockLLC())
            StubGlobal("WritCreater", {
                savedVarsAccountWide = { craftedMasterWrits = { ["uid-1"] = true } },
            })
            MakeBagStubs({
                [0] = { itemType = 60, link = "|H1:item:119680:1|h|h", uid = "uid-1" },
            })
            T.Reconcile()
            assert.is_true(ChatContains("nothing to do (1 already complete)"))
        end)
    end)

    describe("Queue Inspection, Craft-New Cancellation & Orphans", function()
        it("DumpQueues reports missing LLC, empty queue, and mixed NEW/improve/decon jobs", function()
            StubGlobal("LibLazyCrafting", nil)
            WM.Run("queues")
            assert.is_true(ChatContains("LibLazyCrafting is not loaded"))

            chatLines = {}
            StubGlobal("LibLazyCrafting", MakeMockLLC({ craftingQueue = {} }))
            WM.Run("queues")
            assert.is_true(ChatContains("(empty)"))

            chatLines = {}
            StubGlobal("WritCreater", {
                GetSettings = function() return { autoCraft = true } end,
            })
            StubGlobal("LibLazyCrafting", MakeMockLLC({
                craftingQueue = {
                    WritWorthy = {
                        [1] = {
                            { type = "smithing", setIndex = 5 },
                            { type = "improvement", reference = "r1" },
                            { type = "deconstruct", reference = "r2" },
                        },
                    },
                },
            }))
            WM.Run("queues")
            assert.is_true(ChatContains("LWC auto-craft: ON"))
            assert.is_true(ChatContains("[NEW]"))
            assert.is_true(ChatContains("[improve]"))
            assert.is_true(ChatContains("[decon]"))
            assert.is_true(ChatContains("3 LLC job(s): 1 craft-new, 1 improve."))
        end)

        it("CancelCraftNews drops only craft-new jobs and clears only queued WritWorthy flags", function()
            local savedWW = {}
            local queue = {
                { type = "smithing", reference = "new1" },
                { type = "improvement", reference = "imp1" },
                { reference = "prov1" }, -- no type = craft-new
                { type = "deconstruct", reference = "dec1" },
            }
            StubGlobal("LibLazyCrafting", MakeMockLLC({
                craftingQueue = { WritWorthy = { [1] = queue } },
            }))
            StubGlobal("WritCreater", {
                GetSettings = function() return { autoCraft = true } end,
            })
            StubGlobal("WritWorthy", {
                savedChariables = {
                    writ_unique_id = {
                        ["q1"] = { state = "queued" },
                        ["c1"] = { state = "completed" },
                    },
                },
            })
            StubGlobal("WritWorthyInventoryList", {
                SaveChariableState = function(uid, st) savedWW[uid] = st or "CLEARED" end,
                singleton = { Refresh = function() end },
            })

            WM.Run("crafts")
            assert.equals(2, #queue)
            assert.equals("imp1", queue[1].reference)
            assert.equals("dec1", queue[2].reference)
            assert.equals("CLEARED", savedWW["q1"])
            assert.is_nil(savedWW["c1"])
            assert.is_true(ChatContains("cleared 1 WritWorthy queued flag(s), dropped 2 craft-new LLC job(s)"))
            assert.is_true(ChatContains("auto-craft is still ON"))
        end)

        it("CollectOrphans and CancelOrphans detect and cancel only orphaned string references", function()
            local cancelled = {}
            local wwAddon = {
                cancelItemByReference = function(_, ref) table.insert(cancelled, ref) end,
                personalQueue = {
                    [1] = {
                        { reference = "present-uid", ItemLink = "present-link" },
                        { reference = "orphan-uid", setIndex = 7 },
                        { reference = "" },
                        { reference = nil },
                    },
                },
            }
            StubGlobal("LibLazyCrafting", MakeMockLLC({
                addons = { WritWorthy = wwAddon },
            }))
            MakeBagStubs({
                [0] = { itemType = 60, link = "|H1:item:119680:1|h|h", uid = "present-uid" },
            })

            local orphans = T.CollectOrphans()
            assert.equals(1, #orphans)
            assert.equals("orphan-uid", orphans[1].reference)
            assert.equals("set 7", T.OrphanHint(orphans[1].request))

            WM.Run("orphans")
            assert.equals(1, #cancelled)
            assert.equals("orphan-uid", cancelled[1])
            assert.is_true(ChatContains("1 orphaned LLC job(s) cancelled."))

            -- Empty orphan list message
            wwAddon.personalQueue[1] = { { reference = "present-uid" } }
            chatLines = {}
            WM.Run("orphans")
            assert.is_true(ChatContains("no orphaned LLC jobs"))
        end)
    end)

    describe("Kick Improve & Own LLC Callback", function()
        it("guards kick when not at station and registers update when at station with improves", function()
            StubGlobal("GetCraftingInteractionType", function() return 0 end)
            WM.Run("kick")
            assert.is_true(ChatContains("interact with a station first"))
            assert.is_nil(registeredUpdates[T.GetKickName()])

            StubGlobal("GetCraftingInteractionType", function() return 1 end)
            StubGlobal("LibLazyCrafting", MakeMockLLC({
                craftingQueue = {
                    WritMatch = {
                        [1] = { { type = "improvement", itemStringUniqueId = "gear-uid" } },
                    },
                },
            }))
            WM.Run("kick")
            assert.is_not_nil(registeredUpdates[T.GetKickName()])
            assert.is_true(ChatContains("kicking improve queue"))
        end)

        it("TryKick unregisters when leaving station, gives up after 12 busy tries, and refreshes slots before craftInteract", function()
            local interacted = 0
            local req = { type = "improvement", itemStringUniqueId = "gear-uid" }
            StubGlobal("LibLazyCrafting", MakeMockLLC({
                craftingQueue = { WritMatch = { [1] = { req } } },
                craftInteract = function() interacted = interacted + 1 end,
            }))
            MakeBagStubs({
                [3] = { itemType = 2, uid = "gear-uid" },
            })

            -- Leave station -> unregister
            StubGlobal("GetCraftingInteractionType", function() return 0 end)
            T.SetKickState(true, 0)
            T.TryKick()
            local pending = T.GetKickState()
            assert.is_false(pending)

            -- Busy for 12 tries -> gives up without craftInteract
            StubGlobal("GetCraftingInteractionType", function() return 1 end)
            StubGlobal("ZO_CraftingUtils_IsPerformingCraftProcess", function() return true end)
            T.SetKickState(true, 11)
            T.TryKick()
            pending = T.GetKickState()
            assert.is_false(pending)
            assert.equals(0, interacted)

            -- Ready -> refreshes ItemBagID / ItemSlotID and calls craftInteract
            StubGlobal("ZO_CraftingUtils_IsPerformingCraftProcess", function() return false end)
            T.SetKickState(true, 0)
            T.TryKick()
            assert.equals(1, req.ItemBagID)
            assert.equals(3, req.ItemSlotID)
            assert.equals(1, interacted)
        end)

        it("EnsureOwnLLC callback marks complete on LLC_CRAFT_SUCCESS and kicks improve on partial improvement", function()
            local llc, _cancelled, _imp, getCb = MakeMockLLC({
                craftingQueue = { WritMatch = { [1] = { { type = "improvement" } } } },
            })
            StubGlobal("LibLazyCrafting", llc)
            StubGlobal("WritCreater", { savedVarsAccountWide = { craftedMasterWrits = {} } })

            T.EnsureOwnLLC()
            local cb = getCb()
            assert.is_not_nil(cb)

            cb(1, 1, { reference = "done-ref" }) -- LLC_CRAFT_SUCCESS
            assert.is_true(WritCreater.savedVarsAccountWide.craftedMasterWrits["done-ref"])
            assert.is_not_nil(registeredUpdates[T.GetKickName()])

            registeredUpdates = {}
            T.SetKickState(false, 0)
            cb(2, 1, {}) -- LLC_CRAFT_PARTIAL_IMPROVEMENT
            assert.is_not_nil(registeredUpdates[T.GetKickName()])

            -- Unknown subcommand prints usage
            chatLines = {}
            WM.Run("bogus")
            assert.is_true(ChatContains("/writmatch  |  crafts  |  queues  |  kick  |  orphans"))
        end)
    end)
end)
