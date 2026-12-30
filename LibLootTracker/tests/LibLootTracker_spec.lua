if not Taneth then return end

local REAL_G = _G

Taneth("LibLootTracker", function()
    local Lib = LibLootTracker
    local I = Lib.Internal
    local ST = Lib.SOURCE_TYPE
    local SST = Lib.SUB_SOURCE_TYPE
    local IC = Lib.ITEM_CATEGORY
    local S = Lib._state
    local capturedLogs
    local origDebugMode
    local origCallbackRegistry
    local origDirtyEvents
    local origFireCallbackDepth
    local origLibState
    local activeStubs
    local lootCallback

    local function StubField(tbl, key, fn)
        local s = stub.on(tbl, key):invokes(fn)
        table.insert(activeStubs, s)
        return s
    end

    local function StubGlobal(key, fn)
        return StubField(REAL_G, key, fn)
    end

    local function MakeLink(itemId, name)
        return string.format("|H1:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h[%s]|h", itemId, name)
    end

    before_each(function()
        origCallbackRegistry = Lib.callbackRegistry
        origDirtyEvents = Lib.dirtyEvents
        origFireCallbackDepth = Lib.fireCallbackDepth
        origLibState = {}
        for k, v in pairs(S) do
            origLibState[k] = v
        end
        Lib.callbackRegistry = {}
        Lib.dirtyEvents = nil
        Lib.fireCallbackDepth = 0

        Lib.ResetState()
        origDebugMode = Lib:IsDebugMode()
        Lib:SetDebugMode(false)
        capturedLogs = {}
        activeStubs = {}
        StubGlobal("GetItemLinkName", function(link)
            if type(link) ~= "string" then return "" end
            local inner = link:match("|H.-|h(.-)|h")
            if not inner or inner == "" then return "" end
            return inner:gsub("^%[", ""):gsub("%]$", "")
        end)
        lootCallback = function(payload)
            table.insert(capturedLogs, {
                sourceType = payload.sourceType,
                subSourceType = payload.subSourceType,
                sourceName = payload.sourceName,
                itemName = payload.itemName,
                qty = payload.quantity,
                itemCat = payload.itemCategory,
                isStolen = payload.isStolen,
                rawLink = payload.itemLink,
                itemType = payload.itemType,
                specializedItemType = payload.specializedItemType,
                lootType = payload.lootType,
                currencyType = payload.currencyType,
                itemId = payload.itemId,
                bagId = payload.bagId,
                slotIndex = payload.slotIndex,
                timestamp = payload.timestamp,
                timestampMs = payload.timestampMs,
            })
        end
        Lib:RegisterCallback(Lib.EVENT.LOOT_RECEIVED, lootCallback)
    end)

    after_each(function()
        Lib:UnregisterCallback(Lib.EVENT.LOOT_RECEIVED, lootCallback)
        for i = #activeStubs, 1, -1 do
            activeStubs[i]:revert()
        end
        Lib:SetDebugMode(origDebugMode)
        for k in pairs(S) do
            S[k] = nil
        end
        for k, v in pairs(origLibState) do
            S[k] = v
        end
        Lib.callbackRegistry = origCallbackRegistry
        Lib.dirtyEvents = origDirtyEvents
        Lib.fireCallbackDepth = origFireCallbackDepth
    end)

    describe("Metadata, Pub/Sub & Sanitization", function()
        it("exposes matching semantic and numeric versions and public metadata helpers", function()
            local major, minor, patch = tostring(Lib.version):match("^(%d+)%.(%d+)%.(%d+)$")
            assert.is_not_nil(major)
            assert.equals(tonumber(major) * 10000 + tonumber(minor) * 100 + tonumber(patch), Lib.addOnVersion)
            local ver, addonVer = Lib:GetVersion()
            assert.equals(Lib.version, ver)
            assert.equals(Lib.addOnVersion, addonVer)
            assert.equals("boolean", type(Lib:IsInitialized()))
            assert.equals("Jazbay Grapes", Lib:GetCleanName(MakeLink(28610, "Jazbay Grapes")))
        end)

        it("isolates callbackRegistry so live subscribers do not receive synthetic test loot", function()
            if origCallbackRegistry ~= nil then
                assert.is_true(origCallbackRegistry ~= Lib.callbackRegistry)
            end
            local lootRegs = Lib.callbackRegistry and Lib.callbackRegistry[Lib.EVENT.LOOT_RECEIVED]
            assert.is_not_nil(lootRegs)
            assert.equals(1, #lootRegs)
        end)

        it("supports multiple independent LOOT_RECEIVED and DEBUG subscribers and respects debugMode", function()
            local secondCount = 0
            local debugMsgs = {}
            local secondCb = function(payload)
                if payload and payload.itemName == "Jazbay Grapes" then
                    secondCount = secondCount + 1
                end
            end
            local debugCb = function(msg)
                table.insert(debugMsgs, msg)
            end

            Lib:RegisterCallback(Lib.EVENT.LOOT_RECEIVED, secondCb)
            Lib:RegisterCallback(Lib.EVENT.DEBUG, debugCb)

            -- Silent when debugMode is false
            Lib:SetDebugMode(false)
            Lib:Debug("suppressed debug line")
            assert.equals(0, #debugMsgs)

            Lib:SetDebugMode(true)
            Lib:Debug("test debug line")
            assert.equals(1, #debugMsgs)

            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)
            I.OnLootReceived(0, "Player", MakeLink(28610, "Jazbay Grapes"), 3, 0, LOOT_TYPE_ITEM, true, false, nil, 28610, false)

            Lib:UnregisterCallback(Lib.EVENT.LOOT_RECEIVED, secondCb)
            Lib:UnregisterCallback(Lib.EVENT.DEBUG, debugCb)

            assert.equals(1, #capturedLogs)
            assert.equals(1, secondCount)
            assert.is_true(#debugMsgs >= 2)
            assert.equals(LOOT_TYPE_ITEM, capturedLogs[1].lootType)
            assert.equals(ITEMTYPE_INGREDIENT, capturedLogs[1].itemType)
        end)

        it("cleans valid, malformed, and non-string item links", function()
            local link = MakeLink(28610, "Jazbay Grapes")
            assert.equals("Jazbay Grapes", I.GetCleanName(link))
            assert.equals("Truncated Item", I.GetCleanName("|H1:item:123:0:0|hTruncated Item"))
            assert.equals("Unknown Item", I.GetCleanName("|H1:item:123:0:0"))
            assert.equals("Unknown", I.GetCleanName(nil))
        end)
    end)

    describe("Item Classification", function()
        before_each(function()
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 28610 then return ITEMTYPE_INGREDIENT, 0 end
                if id == 71198 then return ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0 end
                if id == 119563 then return ITEMTYPE_MASTER_WRIT, 0 end
                if id == 119564 then return ITEMTYPE_TROPHY, SPECIALIZED_ITEMTYPE_MASTER_WRIT end
                if id == 57745 then return ITEMTYPE_TROPHY, SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT end
                if id == 99901 then return ITEMTYPE_TROPHY, 0 end
                if id == 62714 then return ITEMTYPE_TREASURE, 0 end
                if id == 135142 then return ITEMTYPE_CONTAINER, 0 end
                if id == 135143 then return ITEMTYPE_CONTAINER_STACKABLE, 0 end
                if id == 135144 then return ITEMTYPE_CONTAINER_CURRENCY, 0 end
                if id == 88001 then return ITEMTYPE_ARMOR, 0 end
                if id == 88002 then return ITEMTYPE_RECIPE, 0 end
                if id == 88003 then return ITEMTYPE_FURNISHING, 0 end
                if id == 88004 then return ITEMTYPE_POTION, 0 end
                if id == 88005 then return ITEMTYPE_POISON, 0 end
                if id == 88006 then return ITEMTYPE_FOOD, 0 end
                if id == 88007 then return ITEMTYPE_DRINK, 0 end
                if id == 88008 then return ITEMTYPE_GLYPH_WEAPON, 0 end
                if id == 88009 then return ITEMTYPE_RACIAL_STYLE_MOTIF, 0 end
                if id == 88010 then return ITEMTYPE_TRASH, 0 end
                if id == 88011 then return ITEMTYPE_LOCKPICK, 0 end
                if id == 88012 then return ITEMTYPE_SOUL_GEM, 0 end
                if id == 88013 then return ITEMTYPE_TOOL, 0 end
                return 0, 0
            end)
        end)

        it("classifies materials, writs, surveys, treasures, gear, consumables, glyphs, motifs, trash, misc, and containers", function()
            assert.equals(IC.MATERIAL, I.ResolveItemCategory(MakeLink(28610, "Jazbay Grapes"), 28610, "Jazbay Grapes"))
            assert.equals(IC.MATERIAL, I.ResolveItemCategory(MakeLink(71198, "Rubedite Ore"), 71198, "Rubedite Ore"))
            assert.equals(IC.MASTER_WRIT, I.ResolveItemCategory(MakeLink(119563, "Sealed Woodworking Writ"), 119563, "Sealed Woodworking Writ"))
            assert.equals(IC.MASTER_WRIT, I.ResolveItemCategory(MakeLink(119564, "Specialized Master Writ"), 119564, "Specialized Master Writ"))
            assert.equals(IC.SURVEY_REPORT, I.ResolveItemCategory(MakeLink(57745, "Blacksmith Survey"), 57745, "Blacksmith Survey"))
            assert.equals(IC.TROPHY, I.ResolveItemCategory(MakeLink(99901, "Trophy"), 99901, "Trophy"))
            assert.equals(IC.TREASURE, I.ResolveItemCategory(MakeLink(62714, "Spidersilk Tapestry"), 62714, "Spidersilk Tapestry"))
            assert.equals(IC.GEAR, I.ResolveItemCategory(MakeLink(88001, "Rubedite Cuirass"), 88001, "Rubedite Cuirass"))
            assert.equals(IC.RECIPE, I.ResolveItemCategory(MakeLink(88002, "Recipe"), 88002, "Recipe"))
            assert.equals(IC.FURNISHING, I.ResolveItemCategory(MakeLink(88003, "Tapestry"), 88003, "Tapestry"))
            assert.equals(IC.CONSUMABLE, I.ResolveItemCategory(MakeLink(88004, "Essence of Health"), 88004, "Essence of Health"))
            assert.equals(IC.CONSUMABLE, I.ResolveItemCategory(MakeLink(88005, "Damage Health Poison"), 88005, "Damage Health Poison"))
            assert.equals(IC.CONSUMABLE, I.ResolveItemCategory(MakeLink(88006, "Bewitched Sugar Skulls"), 88006, "Bewitched Sugar Skulls"))
            assert.equals(IC.CONSUMABLE, I.ResolveItemCategory(MakeLink(88007, "Dubious Camoran Throne"), 88007, "Dubious Camoran Throne"))
            assert.equals(IC.GLYPH, I.ResolveItemCategory(MakeLink(88008, "Glyph of Flame"), 88008, "Glyph of Flame"))
            assert.equals(IC.MOTIF, I.ResolveItemCategory(MakeLink(88009, "Crafting Motif 1"), 88009, "Crafting Motif 1"))
            assert.equals(IC.TRASH, I.ResolveItemCategory(MakeLink(88010, "Foul Hide"), 88010, "Foul Hide"))
            assert.equals(IC.MISC, I.ResolveItemCategory(MakeLink(88011, "Lockpick"), 88011, "Lockpick"))
            assert.equals(IC.MISC, I.ResolveItemCategory(MakeLink(88012, "Soul Gem"), 88012, "Soul Gem"))
            assert.equals(IC.MISC, I.ResolveItemCategory(MakeLink(88013, "Repair Kit"), 88013, "Repair Kit"))
            assert.equals(IC.CONTAINER, I.ResolveItemCategory(MakeLink(135143, "Stackable Coffer"), 135143, "Stackable Coffer"))
            assert.equals(IC.CONTAINER, I.ResolveItemCategory(MakeLink(135144, "Currency Pouch"), 135144, "Currency Pouch"))
        end)

        it("falls back to GetItemLinkSpecializedItemType when GetItemLinkItemType returns 0 specializedType", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TROPHY, 0 end)
            StubGlobal("GetItemLinkSpecializedItemType", function() return SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT end)

            assert.equals(IC.SURVEY_REPORT, I.ResolveItemCategory(MakeLink(57745, "Blacksmith Survey"), 57745, "Blacksmith Survey"))
        end)

        it("uses 21-zero dummy link fallback when only numeric itemId is provided", function()
            assert.equals(IC.CONTAINER, I.ResolveItemCategory("Shipment of Ounces", 135142, "Shipment of Ounces"))
        end)

        it("marks unknown items as exact ITEM_CATEGORY.UNCLASSIFIED while preserving itemId and public helpers", function()
            local cat, _, _, resolvedId = I.ResolveItemCategory("Mystery Item", 999999, "Mystery Item")
            assert.equals(IC.UNCLASSIFIED, cat)
            assert.equals(999999, resolvedId)
            assert.is_true(Lib:IsUnclassified(cat))
            assert.is_true(Lib:IsUnclassified({ itemCategory = cat }))
            assert.is_false(Lib:IsUnclassified(IC.MATERIAL))

            local pubCat, _, _, pubId = Lib:ClassifyItem(MakeLink(28610, "Jazbay Grapes"), 28610)
            assert.equals(IC.MATERIAL, pubCat)
            assert.equals(28610, pubId)
        end)

        it("classifies collectibles, scribing scripts, dye stamps, and crown/recall misc items", function()
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 91001 then return ITEMTYPE_COLLECTIBLE, 0 end
                if id == 91002 then return ITEMTYPE_COSTUME, 0 end
                if id == 91003 then return ITEMTYPE_CRAFTED_ABILITY_SCRIPT, 0 end
                if id == 91004 then return ITEMTYPE_DYE_STAMP, 0 end
                if id == 91005 then return ITEMTYPE_RECALL_STONE, 0 end
                return 0, 0
            end)
            assert.equals(IC.COLLECTIBLE, Lib:ClassifyItem(MakeLink(91001, "Style Fragment"), 91001))
            assert.equals(IC.COLLECTIBLE, Lib:ClassifyItem(MakeLink(91002, "Event Costume"), 91002))
            assert.equals(IC.MISC, Lib:ClassifyItem(MakeLink(91003, "Focus Script"), 91003))
            assert.equals(IC.CONSUMABLE, Lib:ClassifyItem(MakeLink(91004, "Dye Stamp"), 91004))
            assert.equals(IC.MISC, Lib:ClassifyItem(MakeLink(91005, "Recall Stone"), 91005))
        end)
    end)

    describe("World Source Classification & 8-Return Reticle Capture", function()
        it("captures 8-return GetGameCameraInteractableActionInfo including isOwned, additionalInteractInfo, and isCriminalInteract", function()
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Unlock", "Safebox", false, true, 1, 2, nil, true
            end)
            StubGlobal("GetInteractionType", function()
                return INTERACTION_NONE
            end)

            I.OnReticleTargetChanged()
            assert.is_not_nil(S.lastReticleTarget)
            assert.equals("Safebox", S.lastReticleTarget.name)
            assert.equals("Unlock", S.lastReticleTarget.action)
            assert.is_true(S.lastReticleTarget.isOwned)

            assert.is_true(I.CaptureInteractTarget(nil, true))
            assert.is_true(S.lockedInteractTarget.isOwned)
            assert.is_true(S.lockedInteractTarget.isLockpick)
        end)

        it("hooks INTERACTIVE_WHEEL_MANAGER.StartInteraction strictly for ZO_INTERACTIVE_WHEEL_TYPE_FISHING", function()
            local savedWheelMgr = REAL_G.INTERACTIVE_WHEEL_MANAGER
            local savedFishingType = REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_FISHING
            local savedUtilityType = REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_UTILITY
            REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_FISHING = savedFishingType or 2
            REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_UTILITY = savedUtilityType or 1
            REAL_G.INTERACTIVE_WHEEL_MANAGER = {
                StartInteraction = function() return false end
            }

            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Grape Basket", false, false, 0, nil, nil, false
            end)

            I.SetupInteractionHook()

            REAL_G.INTERACTIVE_WHEEL_MANAGER:StartInteraction(REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_UTILITY)
            assert.is_nil(S.lockedInteractTarget)

            REAL_G.INTERACTIVE_WHEEL_MANAGER:StartInteraction(REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_FISHING)
            assert.is_not_nil(S.lockedInteractTarget)
            assert.equals("Grape Basket", S.lockedInteractTarget.name)
            assert.equals("Search", S.lockedInteractTarget.action)

            REAL_G.INTERACTIVE_WHEEL_MANAGER = savedWheelMgr
            REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_FISHING = savedFishingType
            REAL_G.ZO_INTERACTIVE_WHEEL_TYPE_UTILITY = savedUtilityType
        end)

        it("classifies world containers, owned containers, chests, thieves troves, treasure maps, survey nodes, heavy sacks, corpses, pickpocketing, and fishing holes", function()
            local st, sst, name

            st, sst, name = I.ClassifyWorldSource("Meal", 0, "Search", false, 0)
            assert.equals(ST.CONTAINER, st)
            assert.equals(SST.WORLD_CONTAINER, sst)
            assert.equals("Meal", name)

            st, sst, name = I.ClassifyWorldSource("Meal", 0, "Steal From", true, 0)
            assert.equals(ST.CONTAINER, st)
            assert.equals(SST.OWNED_CONTAINER, sst)
            assert.equals("Meal", name)

            st, sst, name = I.ClassifyWorldSource("Wine Rack", 0, "Search", false, 0)
            assert.equals(ST.CONTAINER, st)
            assert.equals(SST.WORLD_CONTAINER, sst)
            assert.equals("Wine Rack", name)

            st, sst, name = I.ClassifyWorldSource("Mystery Vessel", 0, "Steal", false, 0)
            assert.equals(ST.CONTAINER, st)
            assert.equals(SST.OWNED_CONTAINER, sst)
            assert.equals("Mystery Vessel", name)

            st, sst = I.ClassifyWorldSource("Safebox", 0, "Unlock", true, 0)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.SAFEBOX, sst)

            st, sst = I.ClassifyWorldSource("Treasure Chest", 0, "Unlock", false, 0)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.CHEST, sst)

            st, sst = I.ClassifyWorldSource("Thieves Trove", 0, "Open", false, 0)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.THIEVES_TROVE, sst)

            st, sst = I.ClassifyWorldSource("Dirt Mound", 0, "Dig", false, 0)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.TREASURE_MAP, sst)

            st, sst = I.ClassifyWorldSource("Heavy Sack", 0, "Search", false, 0)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.HEAVY_SACK, sst)

            st, sst = I.ClassifyWorldSource("Rich Rubedite Ore", INTERACTION_HARVEST, "Mine", false, 0)
            assert.equals(ST.RESOURCE_NODE, st)
            assert.equals(SST.SURVEY_NODE, sst)

            st, sst = I.ClassifyWorldSource("Lush Ancestor Silk", INTERACTION_HARVEST, "Collect", false, 0)
            assert.equals(ST.RESOURCE_NODE, st)
            assert.equals(SST.SURVEY_NODE, sst)

            st, sst = I.ClassifyWorldSource("Ancestor Silk", INTERACTION_HARVEST, "Collect", false, 0)
            assert.equals(ST.RESOURCE_NODE, st)
            assert.equals(SST.RESOURCE_NODE, sst)

            st, sst = I.ClassifyWorldSource("Bandit", 0, "Loot", false, 0, true)
            assert.equals(ST.CORPSE, st)
            assert.equals(SST.CORPSE, sst)

            st, sst = I.ClassifyWorldSource("Gryphon", 0, "Search", false, 0, true)
            assert.equals(ST.CORPSE, st)
            assert.equals(SST.CORPSE, sst)

            -- Dead unit behind a fixture container (e.g. Spider corpse behind Heavy Sack / Desk)
            st, sst = I.ClassifyWorldSource("Heavy Sack", 0, "Search", false, 0, true, false, false, INTERACT_TARGET_TYPE_FIXTURE)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.HEAVY_SACK, sst)

            st, sst = I.ClassifyWorldSource("Desk", 0, "Search", false, 0, true, false, false, INTERACT_TARGET_TYPE_FIXTURE)
            assert.equals(ST.CONTAINER, st)
            assert.equals(SST.WORLD_CONTAINER, sst)

            -- Livestock / 1-HP critter (e.g. Sheep/Cow/Spider/Snake): DoesUnitExist("reticleover") is false, targetType is OBJECT -> Corpse
            st, sst = I.ClassifyWorldSource("Sheep", 2, "Search", true, 0, false, false, false, INTERACT_TARGET_TYPE_OBJECT)
            assert.equals(ST.CORPSE, st)
            assert.equals(SST.CORPSE, sst)

            st, sst = I.ClassifyWorldSource("Psijic Portal", 0, "Loot", false, 0, false)
            assert.equals(ST.RESOURCE_NODE, st)
            assert.equals(SST.PSIJIC_PORTAL, sst)

            st, sst = I.ClassifyWorldSource("Giant Clam", 0, "Open", false, 0, false)
            assert.equals(ST.RESOURCE_NODE, st)
            assert.equals(SST.GIANT_CLAM, sst)

            st, sst = I.ClassifyWorldSource("Versteckte Truhe", 0, "Unlock", false, ADDITIONAL_INTERACT_INFO_LOCKED, false, false)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.TREASURE, sst)

            st, sst = I.ClassifyWorldSource("Erdhaufen", INTERACTION_TREASURE_MAP, "Dig", false, 0, false, false)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.TREASURE_MAP, sst)

            st, sst = I.ClassifyWorldSource("Unknown Locked Object", 0, "Unlock", false, 0, false, true)
            assert.equals(ST.TREASURE, st)
            assert.equals(SST.TREASURE, sst)

            st, sst = I.ClassifyWorldSource("Noble Citizen", INTERACTION_PICKPOCKET, "Pickpocket", true, 0)
            assert.equals(ST.PICKPOCKET, st)
            assert.equals(SST.PICKPOCKET, sst)

            st, sst = I.ClassifyWorldSource("Foul Water", 0, "Fish", false, ADDITIONAL_INTERACT_INFO_FISHING_NODE)
            assert.equals(ST.FISHING, st)
            assert.equals(SST.FISHING_HOLE, sst)

            st, sst = I.ClassifyWorldSource("Unknown Object", 0, "Interact", false, 0)
            assert.equals(ST.WORLD_LOOT, st)
            assert.equals(SST.WORLD_LOOT, sst)
        end)

        it("does not mark containers as isDeadUnit when reticleover is a different dead unit", function()
            StubGlobal("DoesUnitExist", function(tag) return tag == "reticleover" end)
            StubGlobal("IsUnitDead", function(tag) return tag == "reticleover" end)
            StubGlobal("GetUnitName", function() return "Spider" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Heavy Sack", false, false, 0, nil, nil, false
            end)
            assert.is_true(I.CaptureInteractTarget(nil, false))
            assert.is_false(S.lockedInteractTarget.isDeadUnit)

            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Spider", false, false, 0, nil, nil, false
            end)
            assert.is_true(I.CaptureInteractTarget(nil, false))
            assert.is_true(S.lockedInteractTarget.isDeadUnit)
        end)

        it("remembers living unit names from reticleover so Search loot resolves as Corpse even when GetLootTargetInfo is NONE", function()
            local fakeTime = 20000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("DoesUnitExist", function(tag) return tag == "reticleover" end)
            StubGlobal("IsUnitDead", function() return false end)
            StubGlobal("GetUnitName", function() return "Scuttler" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return nil, nil, false, false, 0, nil, nil, false
            end)
            I.OnReticleTargetChanged()

            -- Dead critter: reticleover unit is gone, GetLootTargetInfo is NONE, action is Search
            fakeTime = 22000
            StubGlobal("DoesUnitExist", function() return false end)
            StubGlobal("GetUnitName", function() return "" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Scuttler", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetLootTargetInfo", function()
                return "", INTERACT_TARGET_TYPE_NONE, "", false
            end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)
            assert.is_true(I.CaptureInteractTarget(nil, false))
            I.OnLootReceived(0, "Player", MakeLink(34321, "Poultry"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 34321, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CORPSE, capturedLogs[1].sourceType)
            assert.equals(SST.CORPSE, capturedLogs[1].subSourceType)
            assert.equals("Scuttler", capturedLogs[1].sourceName)
        end)

        it("resolves LockedInteract AoE corpse loot as CorpseAoE with (AoE) suffix when targetType is INTERACT_TARGET_TYPE_AOE_LOOT", function()
            local fakeTime = 30000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("DoesUnitExist", function(tag) return tag == "reticleover" end)
            StubGlobal("IsUnitDead", function(tag) return tag == "reticleover" end)
            StubGlobal("GetUnitName", function() return "Spider" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Spider", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetLootTargetInfo", function()
                return "Spider", INTERACT_TARGET_TYPE_AOE_LOOT, "Loot", false
            end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)
            assert.is_true(I.CaptureInteractTarget(nil, false))

            I.OnLootReceived(0, "Player", MakeLink(77584, "Spider Egg"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 77584, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CORPSE, capturedLogs[1].sourceType)
            assert.equals(SST.CORPSE_AOE, capturedLogs[1].subSourceType)
            assert.equals("Spider (AoE)", capturedLogs[1].sourceName)
        end)

        it("attributes lockpicked stolen safebox loot through OnBeginLockpick -> OnLockpickSuccess -> OnLootUpdated -> OnLootReceived", function()
            local fakeTime = 10000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Unlock", "Safebox", false, true, 1, 2, nil, true
            end)

            I.OnBeginLockpick()
            fakeTime = 18000
            I.OnLockpickSuccess()

            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return nil, nil, false, false, 0, nil, nil, false
            end)
            StubGlobal("GetLootTargetInfo", function()
                return "Safebox", INTERACT_TARGET_TYPE_FIXTURE, "Open", true
            end)
            StubGlobal("GetNumLootItems", function() return 1 end)
            local tapestryLink = MakeLink(62714, "Spidersilk Kragenmoor Tapestry")
            StubGlobal("GetLootItemInfo", function() return 1, "Spidersilk Kragenmoor Tapestry", "", 1 end)
            StubGlobal("GetLootItemLink", function() return tapestryLink end)

            fakeTime = 18100
            I.OnLootUpdated()
            I.OnLootReceived(0, "Player", tapestryLink, 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, true)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.TREASURE, capturedLogs[1].sourceType)
            assert.equals(SST.SAFEBOX, capturedLogs[1].subSourceType)
            assert.equals("Safebox", capturedLogs[1].sourceName)
            assert.equals(IC.TREASURE, capturedLogs[1].itemCat)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("attributes LWC coffer auto-loot via LastLootTarget and classifies non-writ inventory coffers", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_CONTAINER, 0 end)
            StubGlobal("GetLootTargetInfo", function()
                return "Blacksmith's Crate", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            I.UpdateLastLootTarget()

            local link = MakeLink(135142, "Shipment of Ounces")
            I.OnLootReceived(0, "Player", link, 1, 0, LOOT_TYPE_ITEM, true, false, nil, 135142, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.DAILY_WRIT_REWARD, capturedLogs[1].subSourceType)
            assert.equals("Blacksmith's Crate", capturedLogs[1].sourceName)

            -- Non-writ inventory container (e.g. Transmute Geode / Wet Gunny Sack)
            StubGlobal("GetLootTargetInfo", function()
                return "Transmute Geode", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            I.UpdateLastLootTarget()
            I.OnLootReceived(0, "Player", MakeLink(71198, "Transmute Crystal"), 5, 0, LOOT_TYPE_ITEM, true, false, nil, 71198, false)

            assert.equals(2, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[2].sourceType)
            assert.equals(SST.INVENTORY_COFFER, capturedLogs[2].subSourceType)
            assert.equals("Transmute Geode", capturedLogs[2].sourceName)
        end)

        it("attributes pickpocketing to Pickpocket source category", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Pickpocket", "Noble Citizen", false, false, 6, 80, nil, true
            end)
            I.OnReticleTargetChanged()

            local link = MakeLink(62714, "Silver Comb")
            I.OnLootReceived(0, "Player", link, 1, 0, LOOT_TYPE_ITEM, true, true, nil, 62714, true)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.PICKPOCKET, capturedLogs[1].sourceType)
            assert.equals(SST.PICKPOCKET, capturedLogs[1].subSourceType)
            assert.equals("Noble Citizen", capturedLogs[1].sourceName)
        end)
    end)

    describe("Loot Router Edge Cases & TTL Expiry", function()
        it("ignores group loot when lootedBySelf is false", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)
            I.OnLootReceived(0, "GroupMember", MakeLink(28610, "Jazbay Grapes"), 2, 0, LOOT_TYPE_ITEM, false, false, nil, 28610, false)
            assert.equals(0, #capturedLogs)
        end)

        it("evicts expired ExpectedLoot (>= 5000ms) and expired LockedInteractTarget (>= 6000ms) and falls back cleanly", function()
            local fakeTime = 10000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)

            S.expectedLoot["Jazbay Grapes"] = {
                { lootId = 1, sourceType = ST.CONTAINER, subSourceType = SST.WORLD_CONTAINER, sourceName = "Sack", category = IC.MATERIAL, time = 10000 },
            }
            S.lockedInteractTarget = {
                name = "Barrel",
                action = "Search",
                interactType = INTERACTION_NONE,
                isOwned = false,
                additionalInteractInfo = 0,
                time = 10000,
            }

            -- Advance past both ExpectedLoot (5000ms) and LockedInteractTarget (6000ms)
            fakeTime = 16500
            I.OnLootReceived(0, "Player", MakeLink(28610, "Jazbay Grapes"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 28610, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.UNKNOWN, capturedLogs[1].sourceType)
            assert.equals(SST.UNKNOWN, capturedLogs[1].subSourceType)
            assert.equals("Unknown", capturedLogs[1].sourceName)
        end)

        it("upgrades ExpectedLoot WORLD_CONTAINER/CHEST to OWNED_CONTAINER when isStolen is true", function()
            local fakeTime = 10000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)

            S.expectedLoot["Silver Comb"] = {
                { lootId = 1, sourceType = ST.CONTAINER, subSourceType = SST.WORLD_CONTAINER, sourceName = "Nightstand", category = IC.TREASURE, time = 10000 },
            }

            fakeTime = 10200
            I.OnLootReceived(0, "Player", MakeLink(62714, "Silver Comb"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, true)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.OWNED_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Nightstand", capturedLogs[1].sourceName)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("uses LastReticleTarget fallback when LockedInteractTarget and LastLootTarget are absent", function()
            local fakeTime = 10000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Crate", false, false, 0, nil, nil, false
            end)
            I.OnReticleTargetChanged()

            fakeTime = 11000
            I.OnLootReceived(0, "Player", MakeLink(28610, "Jazbay Grapes"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 28610, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.WORLD_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Crate", capturedLogs[1].sourceName)
        end)
        it("classifies Hidden Treasure Bag as Treasure, AoE corpse loot as CorpseAoE with (AoE), and insects as Critter", function()
            local fakeTime = 20000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)

            -- Hidden Treasure Bag (Inventory Coffer -> Treasure / HiddenTreasureBag)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetLootTargetInfo", function()
                return "Hidden Treasure Bag", INTERACT_TARGET_TYPE_ITEM, "Use", false
            end)
            StubGlobal("GetNumLootItems", function() return 0 end)
            I.UpdateLastLootTarget()
            I.OnLootReceived(0, "Player", MakeLink(62714, "Silver Comb"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)
            assert.equals(ST.TREASURE, capturedLogs[1].sourceType)
            assert.equals(SST.HIDDEN_TREASURE_BAG, capturedLogs[1].subSourceType)
            assert.equals("Hidden Treasure Bag", capturedLogs[1].sourceName)

            -- AoE Loot on corpses -> Corpse / CorpseAoE with "{target} (AoE)"
            Lib.ResetState()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_ARMOR, 0 end)
            StubGlobal("GetLootTargetInfo", function()
                return "Reef Viper", INTERACT_TARGET_TYPE_AOE_LOOT, "Search", false
            end)
            I.UpdateLastLootTarget()
            I.OnLootReceived(0, "Player", MakeLink(12345, "Crab Chitin Cuirass"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 12345, false)
            assert.equals(ST.CORPSE, capturedLogs[2].sourceType)
            assert.equals(SST.CORPSE_AOE, capturedLogs[2].subSourceType)
            assert.equals("Reef Viper (AoE)", capturedLogs[2].sourceName)

            -- Overland insects (Torchbug / Butterfly) -> ResourceNode / Critter via Reagent/Lure promotion
            Lib.ResetState()
            StubGlobal("GetLootTargetInfo", function() return "", INTERACT_TARGET_TYPE_NONE, "", false end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_REAGENT, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Take", "Torchbug", false, false, 0, nil, nil, false
            end)
            StubGlobal("DoesUnitExist", function() return false end)
            StubGlobal("IsUnitDead", function() return false end)
            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", MakeLink(42861, "Torchbug Thorax"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 42861, false)
            assert.equals(ST.RESOURCE_NODE, capturedLogs[3].sourceType)
            assert.equals(SST.CRITTER, capturedLogs[3].subSourceType)
            assert.equals("Torchbug", capturedLogs[3].sourceName)

            Lib.ResetState()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_LURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Take", "Butterfly", false, false, 0, nil, nil, false
            end)
            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", MakeLink(42870, "Insect Parts"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 42870, false)
            assert.equals(ST.RESOURCE_NODE, capturedLogs[4].sourceType)
            assert.equals(SST.CRITTER, capturedLogs[4].subSourceType)
            assert.equals("Butterfly", capturedLogs[4].sourceName)

            -- 1-HP critter with "Search" action & expired/empty GetLootTargetInfo() (e.g. Frog / Spider / Snake)
            Lib.ResetState()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_LURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Frog", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetLootTargetInfo", function() return "", 0, "", false end)
            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", MakeLink(42870, "Guts, Lake Bait"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 42870, false)
            assert.equals(ST.RESOURCE_NODE, capturedLogs[5].sourceType)
            assert.equals(SST.CRITTER, capturedLogs[5].subSourceType)
            assert.equals("Frog", capturedLogs[5].sourceName)
        end)
    end)

    describe("Mail Classification, Strict Correlation & Bulk Take All", function()
        it("classifies Hireling, Player, Guild Store Purchase, Returned, and System mails", function()
            local mails = {
                [1] = { "Granny Gravius", "Granny Gravius", "Raw Clothier Materials", "", false, true, false, false, 5 },
                [2] = { "@Friend", "Friend", "Here are some mats", "", false, false, false, false, 1 },
                [3] = { "Guild Store", "Guild Store", "Item Purchased: Rubedite Ore", "", false, true, false, false, 1 },
                [4] = { "Guild Store", "Guild Store", "Listing Expired / Returned", "", false, true, false, true, 1 },
                [5] = { "ESO Support", "ESO Support", "Rewards for the Worthy!", "", false, true, false, false, 1 },
                [6] = { "Pacrooti", "Pacrooti", "Your shipment", "", false, true, false, false, 2 },
            }
            StubGlobal("GetMailItemInfo", function(id)
                local m = mails[id]
                return m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9]
            end)

            local st, sst
            st, sst = I.ClassifyMail(1)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.HIRELING_MAIL, sst)
            st, sst = I.ClassifyMail(2)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.PLAYER_MAIL, sst)
            st, sst = I.ClassifyMail(3)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.GUILD_STORE_PURCHASE, sst)
            st, sst = I.ClassifyMail(4)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.RETURNED_MAIL, sst)
            st, sst = I.ClassifyMail(5)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.SYSTEM_MAIL, sst)
            st, sst = I.ClassifyMail(6)
            assert.equals(ST.MAIL, st)
            assert.equals(SST.HIRELING_MAIL, sst)
        end)

        it("matches all UESP hireling senders literally (including hyphenated names)", function()
            local hirelingSenders = {
                "Abnab", "Aksel Rockbiter", "Eron Salt", "Ezdab", "Farrokh",
                "Gaereleth Surefoot", "Gavin Gavonne", "Granny Gravius",
                "Karamel Little-Leaf", "Low-Neck", "Ludovic Laumont",
                "Madam Firilanya", "Margog the Hammer", "Melina Cassel",
                "Nonette Gavonne", "Orbinor", "Pacrooti", "Sixul the Thorough",
                "Uraviin Dres", "Urbek", "Valgus the Barrow-breaker",
                "Valinka Stoneheaver", "Valyne Hlan", "Veesk-Olan",
                "Velothril Sisters", "Zukki-dar",
            }
            for _, sender in ipairs(hirelingSenders) do
                StubGlobal("GetMailItemInfo", function()
                    return sender, sender, "Your shipment", "", false, true, false, false, 1
                end)
                local st, sst, name = I.ClassifyMail(100)
                assert.equals(ST.MAIL, st)
                assert.equals(SST.HIRELING_MAIL, sst)
                assert.equals(sender, name)
            end
        end)

        it("logs pre-loaded single-mail attachment links immediately without queuing strict matches", function()
            local silkLink = MakeLink(71198, "Raw Ancestor Silk")
            StubGlobal("GetMailItemInfo", function()
                return "Granny Gravius", "Granny Gravius", "Raw Clothier Materials", "", false, true, false, false, 1
            end)
            StubGlobal("GetAttachedItemLink", function() return silkLink end)
            StubGlobal("GetAttachedItemInfo", function() return "/esoui/art/icons/test.dds", 6 end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0 end)

            I.UpdateMailCache(5091865686)
            I.OnMailTakeSuccess(0, 5091865686)

            assert.equals(0, #S.pendingMailStrictMatches)
            assert.equals(1, #capturedLogs)
            assert.equals(ST.MAIL, capturedLogs[1].sourceType)
            assert.equals(SST.HIRELING_MAIL, capturedLogs[1].subSourceType)
            assert.equals(6, capturedLogs[1].qty)
        end)

        it("correlates unread single-mail attachments via strict icon + quantity matching and expires stale matches (> 10s)", function()
            local fakeTime = 20000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            local silkLink = MakeLink(71198, "Raw Ancestor Silk")
            local silkIcon = "/esoui/art/icons/crafting_cloth_ancestor_silk_raw.dds"
            StubGlobal("GetMailItemInfo", function()
                return "Granny Gravius", "Granny Gravius", "Raw Clothier Materials", "", false, true, false, false, 1
            end)
            StubGlobal("GetAttachedItemLink", function() return "" end)
            StubGlobal("GetAttachedItemInfo", function() return silkIcon, 6 end)
            StubGlobal("GetItemLink", function() return silkLink end)
            StubGlobal("GetItemLinkIcon", function() return silkIcon end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0 end)

            I.UpdateMailCache(5091865685)
            I.OnMailTakeSuccess(0, 5091865685)
            assert.equals(1, #S.pendingMailStrictMatches)
            assert.equals(0, #capturedLogs)

            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 6)
            assert.equals(0, #S.pendingMailStrictMatches)
            assert.equals(1, #capturedLogs)
            assert.equals(ST.MAIL, capturedLogs[1].sourceType)
            assert.equals(SST.HIRELING_MAIL, capturedLogs[1].subSourceType)
            assert.equals("Granny Gravius", capturedLogs[1].sourceName)
            assert.equals(6, capturedLogs[1].qty)
            assert.equals(IC.MATERIAL, capturedLogs[1].itemCat)

            -- Queue another and expire after 10001ms
            I.UpdateMailCache(5091865685)
            I.OnMailTakeSuccess(0, 5091865685)
            assert.equals(1, #S.pendingMailStrictMatches)
            fakeTime = 30001
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 6)
            assert.equals(0, #S.pendingMailStrictMatches)
            assert.equals(1, #capturedLogs)
        end)

        it("attributes bulk Take All across mixed mails, homogeneous mails, 0-mail inbox, and expires after 10s", function()
            local fakeTime = 40000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            local mailList = { 101, 102 }
            local mailData = {
                [101] = { "Urbek", "Urbek", "Raw Blacksmith Materials", "", true, true, false, false, 2 },
                [102] = { "Guild Store", "Guild Store", "Item Purchased: Sealed Writ", "", true, true, false, false, 1 },
            }
            StubGlobal("GetNextMailId", function(prev)
                if prev == nil then return mailList[1] end
                if prev == 101 then return mailList[2] end
                return nil
            end)
            StubGlobal("GetMailItemInfo", function(id)
                local m = mailData[id]
                return m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9]
            end)
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 71198 then return ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0 end
                if id == 119563 then return ITEMTYPE_MASTER_WRIT, 0 end
                return 0, 0
            end)
            StubGlobal("GetItemLink", function(bagId, slot)
                if bagId == BAG_VIRTUAL and slot == 71198 then return MakeLink(71198, "Rubedite Ore") end
                if bagId == BAG_BACKPACK and slot == 5 then return MakeLink(119563, "Sealed Woodworking Writ") end
                return ""
            end)
            StubGlobal("GetSlotStackSize", function(bagId, slot)
                if bagId == BAG_BACKPACK and slot == 5 then return 1, 1 end
                return 0, 0
            end)

            I.PrepareBulkMailTake(MAIL_CATEGORY_SYSTEM_MAIL)
            assert.is_not_nil(S.pendingBulkMailTake)
            assert.equals(ST.MAIL, S.pendingBulkMailTake.sourceType)
            assert.equals(SST.MAIL, S.pendingBulkMailTake.subSourceType)
            assert.equals("Take All (1 GuildStorePurchase, 1 HirelingMail)", S.pendingBulkMailTake.sourceName)

            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 12)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 5, true, 0, 0, 0)

            assert.equals(2, #capturedLogs)
            assert.equals(12, capturedLogs[1].qty)
            assert.equals(IC.MATERIAL, capturedLogs[1].itemCat)
            assert.equals(1, capturedLogs[2].qty)
            assert.equals(IC.MASTER_WRIT, capturedLogs[2].itemCat)

            -- Bulk take expiry after > 10s
            fakeTime = 55000
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 4)
            assert.is_nil(S.pendingBulkMailTake)
            assert.equals(2, #capturedLogs)

            -- 0 attachable mails in Player tab
            I.PrepareBulkMailTake(MAIL_CATEGORY_PLAYER_MAIL)
            assert.is_nil(S.pendingBulkMailTake)
        end)
    end)

    describe("Inventory Container vs LockedInteract Priority", function()
        it("attributes INTERACT_TARGET_TYPE_ITEM loot to Daily Writ Reward even when LockedInteractTarget is fresh", function()
            local now = 50000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            S.lockedInteractTarget = {
                name = "Sack",
                action = "Search",
                interactType = INTERACTION_NONE,
                isOwned = false,
                additionalInteractInfo = 0,
                time = now - 500,
            }

            StubGlobal("GetLootTargetInfo", function()
                return "Shipment of Ounces V", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            I.UpdateLastLootTarget()

            I.OnLootReceived(0, "Player", MakeLink(135142, "Silver Ounce"), 3, 0, LOOT_TYPE_ITEM, true, false, nil, 135142)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.DAILY_WRIT_REWARD, capturedLogs[1].subSourceType)
            assert.equals("Shipment of Ounces V", capturedLogs[1].sourceName)
            assert.equals("Silver Ounce", capturedLogs[1].itemName)
            assert.equals(3, capturedLogs[1].qty)
        end)

        it("prefers newer LockedInteractTarget over older LastLootTarget(Item)", function()
            local now = 50000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetLootTargetInfo", function()
                return "Provisioner's Pack VII", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            I.UpdateLastLootTarget()

            now = 50500
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Loot", "Clothier Delivery Crate", false, false, 0, nil, nil, false
            end)
            I.OnClientInteractResult(0, 0, "Clothier Delivery Crate")

            I.OnLootReceived(0, "Player", MakeLink(121297, "Clothier's Satchel (Cloth) X"), 1, 0, LOOT_TYPE_ITEM, true, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.QUEST_REWARD, capturedLogs[1].sourceType)
            assert.equals(SST.DELIVERY_CRATE, capturedLogs[1].subSourceType)
            assert.equals("Clothier Delivery Crate", capturedLogs[1].sourceName)
            assert.equals("Clothier's Satchel (Cloth) X", capturedLogs[1].itemName)
        end)

        it("preserves in-flight LootAll coffer items via ExpectedLoot when Apple Basket is interacted before server response", function()
            local now = 50000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetLootTargetInfo", function()
                return "Enchanter's Coffer X", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            StubGlobal("GetNumLootItems", function() return 2 end)
            StubGlobal("GetLootItemInfo", function(idx)
                if idx == 1 then return 101, "Superb Glyph of Poison" end
                return 102, "Soul Gem (Empty)"
            end)
            StubGlobal("GetLootItemLink", function(lootId)
                if lootId == 101 then return MakeLink(26587, "Superb Glyph of Poison") end
                return MakeLink(33265, "Soul Gem (Empty)")
            end)

            I.SnapshotCurrentLootWindow("LootAll")
            I.SnapshotCurrentLootWindow("LootUpdated")

            now = 50200
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Apple Basket", false, false, 0, nil, nil, false
            end)
            I.CaptureInteractTarget(nil, false)

            I.OnLootReceived(0, "Player", MakeLink(26587, "Superb Glyph of Poison"), 1, 0, LOOT_TYPE_ITEM, true, false)
            I.OnLootReceived(0, "Player", MakeLink(33265, "Soul Gem (Empty)"), 2, 0, LOOT_TYPE_ITEM, true, false)
            I.OnLootReceived(0, "Player", MakeLink(34311, "Apples"), 2, 0, LOOT_TYPE_ITEM, true, false)

            assert.equals(3, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.DAILY_WRIT_REWARD, capturedLogs[1].subSourceType)
            assert.equals("Enchanter's Coffer X", capturedLogs[1].sourceName)
            assert.equals("Superb Glyph of Poison", capturedLogs[1].itemName)
            assert.equals(ST.CONTAINER, capturedLogs[2].sourceType)
            assert.equals(SST.DAILY_WRIT_REWARD, capturedLogs[2].subSourceType)
            assert.equals("Enchanter's Coffer X", capturedLogs[2].sourceName)
            assert.equals("Soul Gem (Empty)", capturedLogs[2].itemName)
            assert.equals(ST.CONTAINER, capturedLogs[3].sourceType)
            assert.equals(SST.WORLD_CONTAINER, capturedLogs[3].subSourceType)
            assert.equals("Apple Basket", capturedLogs[3].sourceName)
            assert.equals("Apples", capturedLogs[3].itemName)
        end)
    end)

    describe("Currency / Gold Loot Tracking", function()
        local curtMoney = CURT_MONEY or 1
        local locChar = CURRENCY_LOCATION_CHARACTER or 0
        local locBank = CURRENCY_LOCATION_BANK or 1
        local reasonLoot = CURRENCY_CHANGE_REASON_LOOT or 0
        local reasonStolen = CURRENCY_CHANGE_REASON_LOOT_STOLEN or 62
        local reasonPickpocket = CURRENCY_CHANGE_REASON_PICKPOCKET or 59
        local reasonBankWithdraw = CURRENCY_CHANGE_REASON_BANK_WITHDRAWAL or 43
        local lootTypeCurrency = LOOT_TYPE_CURRENCY or 3

        it("tracks stolen gold from a world pile of coins via EVENT_CURRENCY_UPDATE", function()
            local now = 60000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetCurrencyName", function() return "Gold" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Steal", "Coins", false, true, 0, nil, nil, true
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)

            I.CaptureInteractTarget(nil, false)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 1045, 1000, reasonStolen)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.OWNED_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Coins", capturedLogs[1].sourceName)
            assert.equals("Gold", capturedLogs[1].itemName)
            assert.equals(45, capturedLogs[1].qty)
            assert.equals(IC.CURRENCY, capturedLogs[1].itemCat)
            assert.equals(lootTypeCurrency, capturedLogs[1].lootType)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("tracks unowned world gold and pickpocketed gold with proper source attribution", function()
            local now = 60000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetCurrencyName", function() return "Gold" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Take", "Pile of Coins", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)

            I.CaptureInteractTarget(nil, false)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 512, 500, reasonLoot)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.WORLD_LOOT, capturedLogs[1].sourceType)
            assert.equals(SST.WORLD_LOOT, capturedLogs[1].subSourceType)
            assert.equals("Pile of Coins", capturedLogs[1].sourceName)
            assert.equals(12, capturedLogs[1].qty)
            assert.equals(IC.CURRENCY, capturedLogs[1].itemCat)
            assert.is_false(capturedLogs[1].isStolen)

            -- Pickpocketed gold
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Pickpocket", "Noble Citizen", false, false, 6, 80, nil, true
            end)
            I.OnReticleTargetChanged()
            I.CaptureInteractTarget(nil, false)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 550, 512, reasonPickpocket)

            assert.equals(2, #capturedLogs)
            assert.equals(ST.PICKPOCKET, capturedLogs[2].sourceType)
            assert.equals(SST.PICKPOCKET, capturedLogs[2].subSourceType)
            assert.equals("Noble Citizen", capturedLogs[2].sourceName)
            assert.equals(38, capturedLogs[2].qty)
            assert.is_true(capturedLogs[2].isStolen)
        end)

        it("ignores non-loot currency updates, bank location updates, and non-positive deltas", function()
            StubGlobal("GetCurrencyName", function() return "Gold" end)

            -- Bank withdrawal (non-loot reason)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 2000, 1000, reasonBankWithdraw)
            -- Bank location
            I.OnCurrencyUpdate(0, curtMoney, locBank, 2000, 1000, reasonLoot)
            -- Spending / negative delta
            I.OnCurrencyUpdate(0, curtMoney, locChar, 900, 1000, reasonLoot)
            -- Zero delta
            I.OnCurrencyUpdate(0, curtMoney, locChar, 1000, 1000, reasonLoot)

            assert.equals(0, #capturedLogs)
        end)
    end)

    describe("Fish Filleting (Inventory Use & Provisioning Station)", function()
        it("tracks single fish fillet via EVENT_INVENTORY_ITEM_USED(ITEM_SOUND_CATEGORY_FISH) and ignores non-fish use or expired state", function()
            local fakeTime = 70000
            local fishSound = ITEM_SOUND_CATEGORY_FISH or 43
            local potionSound = ITEM_SOUND_CATEGORY_POTION or 20
            local defaultReason = INVENTORY_UPDATE_REASON_DEFAULT or 0

            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLink", function(bagId, slot)
                if bagId == BAG_VIRTUAL and slot == 42870 then return MakeLink(42870, "Fish") end
                if bagId == BAG_VIRTUAL and slot == 64222 then return MakeLink(64222, "Perfect Roe") end
                return ""
            end)
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 42870 then return ITEMTYPE_INGREDIENT, 0 end
                if id == 64222 then return ITEMTYPE_INGREDIENT, 0 end
                return 0, 0
            end)

            -- Non-fish item use should not arm pendingFishUse
            I.OnInventoryItemUsed(0, potionSound)
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 42870, false, 0, defaultReason, 1)
            assert.equals(0, #capturedLogs)

            -- Fish item use arms pendingFishUse; -1 fish consumption ignored, +1 Fish and +1 Perfect Roe logged
            I.OnInventoryItemUsed(0, fishSound)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 12, false, fishSound, defaultReason, -1)
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 42870, false, 0, defaultReason, 1)
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 64222, false, 0, defaultReason, 1)

            assert.equals(2, #capturedLogs)
            assert.equals(ST.FISHING, capturedLogs[1].sourceType)
            assert.equals(SST.FISH_FILLET, capturedLogs[1].subSourceType)
            assert.equals("Fillet (Inventory)", capturedLogs[1].sourceName)
            assert.equals("Fish", capturedLogs[1].itemName)
            assert.equals(1, capturedLogs[1].qty)
            assert.equals(IC.MATERIAL, capturedLogs[1].itemCat)
            assert.equals(ST.FISHING, capturedLogs[2].sourceType)
            assert.equals(SST.FISH_FILLET, capturedLogs[2].subSourceType)
            assert.equals("Perfect Roe", capturedLogs[2].itemName)
            assert.equals(1, capturedLogs[2].qty)

            -- Expired pendingFishUse (> 3000ms) is ignored
            fakeTime = 73500
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 42870, false, 0, defaultReason, 1)
            assert.equals(2, #capturedLogs)
        end)

        it("tracks provisioning station Fillet / Fillet All via Deconstruct hooks + EVENT_CRAFT_COMPLETED without double-logging", function()
            local fakeTime = 80000
            local fishType = ITEMTYPE_FISH or 54
            local provType = CRAFTING_TYPE_PROVISIONING or 5
            local fishLink = MakeLink(42870, "Fish")
            local roeLink = MakeLink(64222, "Perfect Roe")

            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemType", function(bagId, slot)
                if bagId == BAG_BACKPACK and (slot == 3 or slot == 4) then
                    return fishType, 0
                end
                return ITEMTYPE_ARMOR, 0
            end)
            StubGlobal("GetItemLinkItemType", function()
                return ITEMTYPE_INGREDIENT, 0
            end)
            StubGlobal("GetNumLastCraftingResultItemsAndPenalty", function()
                return 2, false
            end)
            StubGlobal("GetLastCraftingResultItemInfo", function(idx)
                if idx == 1 then return "Fish", "", 2 end
                return "Perfect Roe", "", 1
            end)
            StubGlobal("GetLastCraftingResultItemLink", function(idx)
                if idx == 1 then return fishLink end
                return roeLink
            end)

            local savedPrepare = REAL_G.PrepareDeconstructMessage
            local savedAdd = REAL_G.AddItemToDeconstructMessage
            local savedSend = REAL_G.SendDeconstructMessage
            REAL_G.PrepareDeconstructMessage = function() end
            REAL_G.AddItemToDeconstructMessage = function() return true end
            REAL_G.SendDeconstructMessage = function() return true end

            I.SetupFilletHooks()

            -- Simulate Fillet All of 2 fish stacks (1 + 2 = 3 fish)
            REAL_G.PrepareDeconstructMessage()
            REAL_G.AddItemToDeconstructMessage(BAG_BACKPACK, 3, 1)
            REAL_G.AddItemToDeconstructMessage(BAG_BACKPACK, 4, 2)
            REAL_G.SendDeconstructMessage()

            I.OnCraftStarted(0, provType)
            -- Intermediate inventory updates must not double-log
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 42870, false, 0, 0, 2)
            assert.equals(0, #capturedLogs)

            I.OnCraftCompleted(0, provType)
            assert.equals(2, #capturedLogs)
            assert.equals(ST.FISHING, capturedLogs[1].sourceType)
            assert.equals(SST.FISH_FILLET, capturedLogs[1].subSourceType)
            assert.equals("Fillet (3 Fish)", capturedLogs[1].sourceName)
            assert.equals("Fish", capturedLogs[1].itemName)
            assert.equals(2, capturedLogs[1].qty)
            assert.equals(IC.MATERIAL, capturedLogs[1].itemCat)
            assert.equals(ST.FISHING, capturedLogs[2].sourceType)
            assert.equals(SST.FISH_FILLET, capturedLogs[2].subSourceType)
            assert.equals("Fillet (3 Fish)", capturedLogs[2].sourceName)
            assert.equals("Perfect Roe", capturedLogs[2].itemName)
            assert.equals(1, capturedLogs[2].qty)

            -- Non-fish deconstruction (e.g. armor) should not trigger fillet logging
            REAL_G.PrepareDeconstructMessage()
            REAL_G.AddItemToDeconstructMessage(BAG_BACKPACK, 10, 1)
            REAL_G.SendDeconstructMessage()
            I.OnCraftStarted(0, CRAFTING_TYPE_BLACKSMITHING or 1)
            I.OnCraftCompleted(0, CRAFTING_TYPE_BLACKSMITHING or 1)
            assert.equals(2, #capturedLogs)

            REAL_G.PrepareDeconstructMessage = savedPrepare
            REAL_G.AddItemToDeconstructMessage = savedAdd
            REAL_G.SendDeconstructMessage = savedSend
        end)

        it("fast-exits OnInventoryUpdate when no mail or fish-use state is pending", function()
            local linkCalls = 0
            StubGlobal("GetItemLink", function()
                linkCalls = linkCalls + 1
                return MakeLink(42870, "Fish")
            end)

            I.OnInventoryUpdate(0, BAG_BACKPACK, 1, true, 0, 0, 5)
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 42870, false, 0, 0, 10)

            assert.equals(0, linkCalls)
            assert.equals(0, #capturedLogs)
        end)
    end)

    describe("Quest Reward Tracking (Items & Gold)", function()
        it("attributes quest turn-in item and gold rewards to Quest Reward with quest name", function()
            local now = 90000
            local curtMoney = CURT_MONEY or 1
            local locChar = CURRENCY_LOCATION_CHARACTER or 0
            local questReason = CURRENCY_CHANGE_REASON_QUESTREWARD or 4

            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetJournalQuestName", function() return "The Abyssal Cabal" end)
            StubGlobal("GetCurrencyName", function() return "Gold" end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_CONTAINER, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Talk", "Battlereeve Tanerline", false, false, 0, nil, nil, false
            end)

            I.CaptureInteractTarget(nil, false)
            I.OnQuestCompleteDialog(0, 1)
            now = 91000
            I.OnQuestComplete(0, "The Abyssal Cabal")

            I.OnLootReceived(0, "Player", MakeLink(139000, "Summerset Daily Recompense"), 1, 0, LOOT_TYPE_ITEM, true, false)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 1332, 1000, questReason)

            assert.equals(2, #capturedLogs)
            assert.equals(ST.QUEST_REWARD, capturedLogs[1].sourceType)
            assert.equals(SST.QUEST_REWARD, capturedLogs[1].subSourceType)
            assert.equals("The Abyssal Cabal", capturedLogs[1].sourceName)
            assert.equals("Summerset Daily Recompense", capturedLogs[1].itemName)
            assert.equals(IC.CONTAINER, capturedLogs[1].itemCat)

            assert.equals(ST.QUEST_REWARD, capturedLogs[2].sourceType)
            assert.equals(SST.QUEST_REWARD, capturedLogs[2].subSourceType)
            assert.equals("The Abyssal Cabal", capturedLogs[2].sourceName)
            assert.equals("Gold", capturedLogs[2].itemName)
            assert.equals(332, capturedLogs[2].qty)
            assert.equals(IC.CURRENCY, capturedLogs[2].itemCat)
        end)
    end)

    describe("Antiquity Digging Bonus Loot & Gold", function()
        it("tracks bonus materials, sellable treasure items, and gold from antiquity digs without double-logging", function()
            local now = 100000
            local curtMoney = CURT_MONEY or 1
            local locChar = CURRENCY_LOCATION_CHARACTER or 0
            local antiquityReason = CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD or 11
            local victoryFlag = ANTIQUITY_DIGGING_GAME_OVER_FLAGS_VICTORY or 0
            local abortFlag = ANTIQUITY_DIGGING_GAME_OVER_FLAGS_ABORTED or 4
            local defaultReason = INVENTORY_UPDATE_REASON_DEFAULT or 0

            local silkLink = MakeLink(71198, "Raw Ancestor Silk")
            local treasureLink = MakeLink(62714, "Ancient Bronze Coin")

            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetDigSpotAntiquityId", function() return 42 end)
            StubGlobal("GetAntiquityName", function(id)
                if id == 42 then return "Torc of Tonal Constancy" end
                return ""
            end)
            StubGlobal("GetCurrencyName", function() return "Gold" end)
            StubGlobal("GetItemLink", function(bagId, slot)
                if bagId == BAG_VIRTUAL and slot == 71198 then return silkLink end
                if bagId == BAG_BACKPACK and slot == 9 then return treasureLink end
                return ""
            end)
            StubGlobal("GetSlotStackSize", function(bagId, slot)
                if bagId == BAG_BACKPACK and slot == 9 then return 1, 1 end
                return 0, 0
            end)
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 71198 then return ITEMTYPE_BLACKSMITHING_RAW_MATERIAL, 0 end
                if id == 62714 then return ITEMTYPE_TREASURE, 0 end
                return 0, 0
            end)

            I.OnAntiquityDiggingReady()
            I.OnAntiquityBonusLootUnearthed()
            now = 105000
            I.OnAntiquityDiggingGameOver(0, victoryFlag)

            -- Bonus material via InvUpdate + duplicate LootReceived (must log only once)
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, defaultReason, 4)
            I.OnLootReceived(0, "Player", silkLink, 4, 0, LOOT_TYPE_ITEM, true, false, nil, 71198, false)

            -- Sellable treasure item in backpack (isNewItem with stackCountChange=0 -> GetSlotStackSize fallback)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 9, true, 0, defaultReason, 0)

            -- Bonus gold via CURRENCY_CHANGE_REASON_ANTIQUITY_REWARD
            I.OnCurrencyUpdate(0, curtMoney, locChar, 1500, 1000, antiquityReason)

            I.OnStopAntiquityDigging()

            assert.equals(3, #capturedLogs)
            assert.equals(ST.TREASURE, capturedLogs[1].sourceType)
            assert.equals(SST.ANTIQUITY, capturedLogs[1].subSourceType)
            assert.equals("Torc of Tonal Constancy", capturedLogs[1].sourceName)
            assert.equals("Raw Ancestor Silk", capturedLogs[1].itemName)
            assert.equals(4, capturedLogs[1].qty)
            assert.equals(IC.MATERIAL, capturedLogs[1].itemCat)

            assert.equals(ST.TREASURE, capturedLogs[2].sourceType)
            assert.equals(SST.ANTIQUITY, capturedLogs[2].subSourceType)
            assert.equals("Torc of Tonal Constancy", capturedLogs[2].sourceName)
            assert.equals("Ancient Bronze Coin", capturedLogs[2].itemName)
            assert.equals(1, capturedLogs[2].qty)
            assert.equals(IC.TREASURE, capturedLogs[2].itemCat)

            assert.equals(ST.TREASURE, capturedLogs[3].sourceType)
            assert.equals(SST.ANTIQUITY, capturedLogs[3].subSourceType)
            assert.equals("Torc of Tonal Constancy", capturedLogs[3].sourceName)
            assert.equals("Gold", capturedLogs[3].itemName)
            assert.equals(500, capturedLogs[3].qty)
            assert.equals(IC.CURRENCY, capturedLogs[3].itemCat)

            -- Post-dig window expires after 10s
            now = 116000
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, defaultReason, 2)
            assert.equals(3, #capturedLogs)

            -- Aborted dig clears pendingAntiquityDig immediately
            I.OnAntiquityDiggingReady()
            I.OnAntiquityDiggingGameOver(0, abortFlag)
            assert.is_nil(S.pendingAntiquityDig)
        end)
    end)

    describe("Thieves Trove & IsItemLinkStolen Fallback", function()
        it("flags Thieves Trove items as stolen even when EVENT_LOOT_RECEIVED passes isStolen=false", function()
            local now = 120000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Open", "Thieves Trove", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            StubGlobal("GetItemLinkItemType", function(link)
                local id = tonumber(tostring(link):match("|H%d+:item:(%d+):"))
                if id == 88011 then return ITEMTYPE_LOCKPICK, 0 end
                return ITEMTYPE_TREASURE, 0
            end)

            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", MakeLink(88011, "Lockpick"), 7, 0, LOOT_TYPE_ITEM, true, false, nil, 88011, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.TREASURE, capturedLogs[1].sourceType)
            assert.equals(SST.THIEVES_TROVE, capturedLogs[1].subSourceType)
            assert.equals("Thieves Trove", capturedLogs[1].sourceName)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("flags items as stolen when IsItemLinkStolen returns true despite EVENT_LOOT_RECEIVED isStolen=false", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("IsItemLinkStolen", function() return true end)

            I.OnLootReceived(0, "Player", MakeLink(62714, "Silver Comb"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)

            assert.equals(1, #capturedLogs)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("classifies LOOT_TYPE_QUEST_ITEM as Quest Item and clears plain-text item links", function()
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Canopic Jar", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetLootTargetInfo", function() return "Canopic Jar", INTERACT_TARGET_TYPE_FIXTURE, "Search", false end)

            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", "Preserved Heart", 1, 0, LOOT_TYPE_QUEST_ITEM, true, false, "/esoui/art/icons/quest.dds", 7357, false)

            assert.equals(1, #capturedLogs)
            assert.equals(IC.QUEST_ITEM, capturedLogs[1].itemCat)
            assert.equals("Preserved Heart", capturedLogs[1].itemName)
            assert.equals("", capturedLogs[1].rawLink)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.WORLD_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Canopic Jar", capturedLogs[1].sourceName)
        end)

        it("flags OwnedContainer loot as stolen even when EVENT_LOOT_RECEIVED and IsItemLinkStolen return false", function()
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)
            StubGlobal("IsItemLinkStolen", function() return false end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Steal from", "Barrel", false, true, 0, nil, nil, true
            end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_INGREDIENT, 0 end)

            I.CaptureInteractTarget(nil, false)
            I.OnLootReceived(0, "Player", MakeLink(28610, "Rice"), 3, 0, LOOT_TYPE_ITEM, true, false, nil, 28610, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.OWNED_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Barrel", capturedLogs[1].sourceName)
            assert.equals(3, capturedLogs[1].qty)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("flags Pickpocket loot as stolen even when EVENT_LOOT_RECEIVED passes isStolen=false", function()
            StubGlobal("IsItemLinkStolen", function() return false end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Pickpocket", "Goldyn Dalvani", false, false, 6, 80, nil, true
            end)
            I.OnReticleTargetChanged()

            I.OnLootReceived(0, "Player", MakeLink(62714, "Blank Leatherbound Journal"), 1, 0, LOOT_TYPE_ITEM, true, true, nil, 62714, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.PICKPOCKET, capturedLogs[1].sourceType)
            assert.equals(SST.PICKPOCKET, capturedLogs[1].subSourceType)
            assert.equals("Goldyn Dalvani", capturedLogs[1].sourceName)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("flags Safebox loot as stolen even when EVENT_LOOT_RECEIVED passes isStolen=false", function()
            StubGlobal("IsItemLinkStolen", function() return false end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Unlock", "Safebox", false, true, 1, 2, nil, true
            end)

            I.OnBeginLockpick()
            I.OnLockpickSuccess()
            I.OnLootReceived(0, "Player", MakeLink(62714, "Silver Comb"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.TREASURE, capturedLogs[1].sourceType)
            assert.equals(SST.SAFEBOX, capturedLogs[1].subSourceType)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("correlates stolen backpack items from murdered citizen corpses via OnInventoryUpdate without leaking to subsequent non-stolen loot", function()
            local now = 130000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("IsItemLinkStolen", function() return false end)
            StubGlobal("DoesUnitExist", function(tag) return tag == "reticleover" end)
            StubGlobal("IsUnitDead", function(tag) return tag == "reticleover" end)
            StubGlobal("GetUnitName", function() return "Goldyn Dalvani" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Goldyn Dalvani", false, false, 0, nil, nil, false
            end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)

            -- Negative delta and non-default update reason must not record stolen items
            StubGlobal("IsItemStolen", function() return true end)
            StubGlobal("GetItemId", function() return 62714 end)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 10, false, 0, 0, -1)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 10, false, 0, 1, 1)

            I.CaptureInteractTarget(nil, false)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 10, true, 0, 0, 1)
            I.OnLootReceived(0, "Player", MakeLink(62714, "Argonian Reading Glass"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CORPSE, capturedLogs[1].sourceType)
            assert.equals(SST.CORPSE, capturedLogs[1].subSourceType)
            assert.equals("Goldyn Dalvani", capturedLogs[1].sourceName)
            assert.is_true(capturedLogs[1].isStolen)

            -- Subsequent non-stolen drop of same itemId must not consume a stale stolen entry
            now = 130100
            StubGlobal("IsItemStolen", function() return false end)
            StubGlobal("DoesUnitExist", function() return false end)
            StubGlobal("IsUnitDead", function() return false end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Search", "Crate", false, false, 0, nil, nil, false
            end)
            I.CaptureInteractTarget(nil, false)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 11, true, 0, 0, 1)
            I.OnLootReceived(0, "Player", MakeLink(62714, "Argonian Reading Glass"), 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)

            assert.equals(2, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[2].sourceType)
            assert.equals(SST.WORLD_CONTAINER, capturedLogs[2].subSourceType)
            assert.is_false(capturedLogs[2].isStolen)
        end)

        it("captures GetLootItemInfo 8th return isStolen in SnapshotCurrentLootWindow and upgrades WorldContainer to OwnedContainer", function()
            local now = 140000
            StubGlobal("GetGameTimeMilliseconds", function() return now end)
            StubGlobal("IsItemLinkStolen", function() return false end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetLootTargetInfo", function()
                return "Nightstand", INTERACT_TARGET_TYPE_FIXTURE, "Search", false
            end)
            StubGlobal("GetNumLootItems", function() return 1 end)
            local combLink = MakeLink(62714, "Silver Comb")
            StubGlobal("GetLootItemInfo", function() return 1, "Silver Comb", "", 1, 0, 0, false, true end)
            StubGlobal("GetLootItemLink", function() return combLink end)

            I.SnapshotCurrentLootWindow("LootUpdated")
            I.OnLootReceived(0, "Player", combLink, 1, 0, LOOT_TYPE_ITEM, true, false, nil, 62714, false)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.OWNED_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Nightstand", capturedLogs[1].sourceName)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("flags currency from OwnedContainer / Safebox as stolen even under CURRENCY_CHANGE_REASON_LOOT", function()
            local curtMoney = CURT_MONEY or 1
            local locChar = CURRENCY_LOCATION_CHARACTER or 0
            local reasonLoot = CURRENCY_CHANGE_REASON_LOOT or 0
            StubGlobal("GetCurrencyName", function() return "Gold" end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Steal from", "Trunk", false, true, 0, nil, nil, true
            end)
            StubGlobal("GetInteractionType", function() return INTERACTION_NONE end)

            I.CaptureInteractTarget(nil, false)
            I.OnCurrencyUpdate(0, curtMoney, locChar, 1020, 1000, reasonLoot)

            assert.equals(1, #capturedLogs)
            assert.equals(ST.CONTAINER, capturedLogs[1].sourceType)
            assert.equals(SST.OWNED_CONTAINER, capturedLogs[1].subSourceType)
            assert.equals("Trunk", capturedLogs[1].sourceName)
            assert.equals(20, capturedLogs[1].qty)
            assert.equals(curtMoney, capturedLogs[1].currencyType)
            assert.is_true(capturedLogs[1].isStolen)
            assert.equals("number", type(capturedLogs[1].timestampMs))
        end)
    end)
end)
