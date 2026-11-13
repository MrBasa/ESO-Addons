if not Taneth then return end

local REAL_G = _G

Taneth("LootTrackTest", function()
    local I = LTT.Internal
    local C = LTT.Constants
    local capturedLogs
    local origDebugMode
    local activeStubs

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
        LTT.ResetState()
        origDebugMode = LTT.DebugMode
        LTT.DebugMode = false
        capturedLogs = {}
        activeStubs = {}
        StubField(LTT, "AddLog", function(sourceCat, sourceName, itemName, qty, itemCat, isStolen, rawLink)
            table.insert(capturedLogs, {
                sourceCat = sourceCat,
                sourceName = sourceName,
                itemName = itemName,
                qty = qty,
                itemCat = itemCat,
                isStolen = isStolen,
                rawLink = rawLink,
            })
        end)
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            activeStubs[i]:revert()
        end
        LTT.DebugMode = origDebugMode
    end)

    describe("Metadata & Sanitization", function()
        it("exposes matching semantic and numeric versions", function()
            assert.equals("1.2.0", LTT.version)
            assert.equals(1200, LTT.addOnVersion)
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
                if id == 57745 then return ITEMTYPE_TROPHY, SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT end
                if id == 99901 then return ITEMTYPE_TROPHY, 0 end
                if id == 62714 then return ITEMTYPE_TREASURE, 0 end
                if id == 135142 then return ITEMTYPE_CONTAINER, 0 end
                if id == 88001 then return ITEMTYPE_ARMOR, 0 end
                if id == 88002 then return ITEMTYPE_RECIPE, 0 end
                if id == 88003 then return ITEMTYPE_FURNISHING, 0 end
                return 0, 0
            end)
        end)

        it("classifies raw materials, ingredients, master writs, surveys, treasures, and gear", function()
            assert.equals(C.ItemCategory.MATERIAL, I.ResolveItemCategory(MakeLink(28610, "Jazbay Grapes"), 28610, "Jazbay Grapes"))
            assert.equals(C.ItemCategory.MATERIAL, I.ResolveItemCategory(MakeLink(71198, "Rubedite Ore"), 71198, "Rubedite Ore"))
            assert.equals(C.ItemCategory.MASTER_WRIT, I.ResolveItemCategory(MakeLink(119563, "Sealed Woodworking Writ"), 119563, "Sealed Woodworking Writ"))
            assert.equals(C.ItemCategory.SURVEY_REPORT, I.ResolveItemCategory(MakeLink(57745, "Blacksmith Survey"), 57745, "Blacksmith Survey"))
            assert.equals(C.ItemCategory.TROPHY, I.ResolveItemCategory(MakeLink(99901, "Trophy"), 99901, "Trophy"))
            assert.equals(C.ItemCategory.TREASURE, I.ResolveItemCategory(MakeLink(62714, "Spidersilk Tapestry"), 62714, "Spidersilk Tapestry"))
            assert.equals(C.ItemCategory.GEAR, I.ResolveItemCategory(MakeLink(88001, "Rubedite Cuirass"), 88001, "Rubedite Cuirass"))
            assert.equals(C.ItemCategory.RECIPE, I.ResolveItemCategory(MakeLink(88002, "Recipe"), 88002, "Recipe"))
            assert.equals(C.ItemCategory.FURNISHING, I.ResolveItemCategory(MakeLink(88003, "Tapestry"), 88003, "Tapestry"))
        end)

        it("uses 21-zero dummy link fallback when only numeric itemId is provided", function()
            assert.equals(C.ItemCategory.CONTAINER, I.ResolveItemCategory("Shipment of Ounces", 135142, "Shipment of Ounces"))
        end)

        it("marks unknown items as Unclassified with ID", function()
            assert.equals("Unclassified (ID: 999999)", I.ResolveItemCategory("Mystery Item", 999999, "Mystery Item"))
        end)
    end)

    describe("World Source Classification & 8-Return Reticle Capture", function()
        it("captures 8-return GetGameCameraInteractableActionInfo including isOwned, additionalInteractInfo, and isCriminalInteract", function()
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Unlock", "Safebox", false, true, 1, 2, nil, true
            end)
            StubGlobal("GetInteractionType", function()
                return 0
            end)

            I.OnReticleTargetChanged()
            assert.is_not_nil(LTT.LastReticleTarget)
            assert.equals("Safebox", LTT.LastReticleTarget.name)
            assert.equals("Unlock", LTT.LastReticleTarget.action)
            assert.is_true(LTT.LastReticleTarget.isOwned)

            assert.is_true(I.CaptureInteractTarget(nil, true))
            assert.is_true(LTT.LockedInteractTarget.isOwned)
            assert.is_true(LTT.LockedInteractTarget.isLockpick)
        end)

        it("classifies world containers, owned safeboxes, chests, survey nodes, heavy sacks, corpses, and fishing holes", function()
            local cat, name

            cat, name = I.ClassifyWorldSource("Grape Basket", 0, "Search", false, 0)
            assert.equals(C.SourceCategory.WORLD_CONTAINER, cat)
            assert.equals("Grape Basket", name)

            cat = I.ClassifyWorldSource("Safebox", 0, "Unlock", true, 0)
            assert.equals(C.SourceCategory.OWNED_CONTAINER, cat)

            cat = I.ClassifyWorldSource("Treasure Chest", 0, "Unlock", false, 0)
            assert.equals(C.SourceCategory.CHEST, cat)

            cat = I.ClassifyWorldSource("Heavy Sack", 0, "Search", false, 0)
            assert.equals(C.SourceCategory.HEAVY_SACK, cat)

            cat = I.ClassifyWorldSource("Rich Rubedite Ore", INTERACTION_HARVEST, "Mine", false, 0)
            assert.equals(C.SourceCategory.SURVEY_NODE, cat)

            cat = I.ClassifyWorldSource("Ancestor Silk", INTERACTION_HARVEST, "Collect", false, 0)
            assert.equals(C.SourceCategory.RESOURCE_NODE, cat)

            cat = I.ClassifyWorldSource("Bandit", 0, "Loot", false, 0)
            assert.equals(C.SourceCategory.CORPSE, cat)

            cat = I.ClassifyWorldSource("Foul Water", 0, "Fish", false, ADDITIONAL_INTERACT_INFO_FISHING_NODE)
            assert.equals(C.SourceCategory.FISHING, cat)
        end)

        it("attributes lockpicked stolen safebox loot through OnBeginLockpick -> OnLockpickSuccess -> OnLootUpdated -> OnLootReceived", function()
            local fakeTime = 10000
            StubGlobal("GetGameTimeMilliseconds", function() return fakeTime end)
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Unlock", "Safebox", false, true, 1, 2, nil, true
            end)

            I.OnBeginLockpick()
            -- Simulate 8 seconds spent lockpicking (exceeds 6s without refresh)
            fakeTime = 18000
            I.OnLockpickSuccess()

            -- Simulate auto-loot / reticle cleared before LootUpdated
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
            I.OnLootReceived(0, "Player", tapestryLink, 1, 0, 0, true, false, nil, 62714, true)

            assert.equals(1, #capturedLogs)
            assert.equals(C.SourceCategory.OWNED_CONTAINER, capturedLogs[1].sourceCat)
            assert.equals("Safebox", capturedLogs[1].sourceName)
            assert.equals(C.ItemCategory.TREASURE, capturedLogs[1].itemCat)
            assert.is_true(capturedLogs[1].isStolen)
        end)

        it("attributes LWC coffer auto-loot via LastLootTarget when ExpectedLoot is empty", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_CONTAINER, 0 end)
            StubGlobal("GetLootTargetInfo", function()
                return "Blacksmith's Crate", INTERACT_TARGET_TYPE_ITEM, "Loot", false
            end)
            I.UpdateLastLootTarget()

            local link = MakeLink(135142, "Shipment of Ounces")
            I.OnLootReceived(0, "Player", link, 1, 0, 0, true, false, nil, 135142, false)

            assert.equals(1, #capturedLogs)
            assert.equals(C.SourceCategory.DAILY_WRIT_REWARD, capturedLogs[1].sourceCat)
            assert.equals("Blacksmith's Crate", capturedLogs[1].sourceName)
        end)

        it("attributes pickpocketing to Pickpocket source category", function()
            StubGlobal("GetItemLinkItemType", function() return ITEMTYPE_TREASURE, 0 end)
            StubGlobal("GetGameCameraInteractableActionInfo", function()
                return "Pickpocket", "Noble Citizen", false, false, 6, 80, nil, true
            end)
            I.OnReticleTargetChanged()

            local link = MakeLink(62714, "Silver Comb")
            I.OnLootReceived(0, "Player", link, 1, 0, 0, true, true, nil, 62714, true)

            assert.equals(1, #capturedLogs)
            assert.equals(C.SourceCategory.PICKPOCKET, capturedLogs[1].sourceCat)
            assert.equals("Noble Citizen", capturedLogs[1].sourceName)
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
            }
            StubGlobal("GetMailItemInfo", function(id)
                local m = mails[id]
                return m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9]
            end)

            assert.equals(C.SourceCategory.HIRELING_MAIL, I.ClassifyMail(1))
            assert.equals(C.SourceCategory.PLAYER_MAIL, I.ClassifyMail(2))
            assert.equals(C.SourceCategory.GUILD_STORE_PURCHASE, I.ClassifyMail(3))
            assert.equals(C.SourceCategory.RETURNED_MAIL, I.ClassifyMail(4))
            assert.equals(C.SourceCategory.SYSTEM_MAIL, I.ClassifyMail(5))
        end)

        it("correlates unread single-mail attachments via strict icon + quantity matching", function()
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

            I.UpdateMailCache(5091865685, "MailReadable")
            I.OnMailTakeSuccess(0, 5091865685)
            assert.equals(1, #LTT.PendingMailStrictMatches)
            assert.equals(0, #capturedLogs)

            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 6)
            assert.equals(0, #LTT.PendingMailStrictMatches)
            assert.equals(1, #capturedLogs)
            assert.equals(C.SourceCategory.HIRELING_MAIL, capturedLogs[1].sourceCat)
            assert.equals("Granny Gravius", capturedLogs[1].sourceName)
            assert.equals(6, capturedLogs[1].qty)
            assert.equals(C.ItemCategory.MATERIAL, capturedLogs[1].itemCat)
        end)

        it("attributes bulk Take All across mixed mails and BAG_BACKPACK non-stackables", function()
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
            assert.is_not_nil(LTT.PendingBulkMailTake)
            assert.equals(C.SourceCategory.MAIL, LTT.PendingBulkMailTake.sourceCat)
            assert.equals("Take All (1 Guild Store Purchase, 1 Hireling Mail)", LTT.PendingBulkMailTake.sourceName)

            -- Merged Craft Bag stack + non-stackable backpack item with delta=0 & isNewItem=true
            I.OnInventoryUpdate(0, BAG_VIRTUAL, 71198, false, 0, 0, 12)
            I.OnInventoryUpdate(0, BAG_BACKPACK, 5, true, 0, 0, 0)

            assert.equals(2, #capturedLogs)
            assert.equals(12, capturedLogs[1].qty)
            assert.equals(C.ItemCategory.MATERIAL, capturedLogs[1].itemCat)
            assert.equals(1, capturedLogs[2].qty)
            assert.equals(C.ItemCategory.MASTER_WRIT, capturedLogs[2].itemCat)
        end)
    end)
end)
