if not Taneth then return end

local REAL_G = _G

Taneth("LootTrackTest", function()
    local Lib = LibLootTracker
    local SC = Lib.SOURCE_CATEGORY
    local IC = Lib.ITEM_CATEGORY
    local origChatOutput
    local origSessionLog
    local origTableRows

    before_each(function()
        origChatOutput = LTT.ChatOutputEnabled
        origSessionLog = LTT.SessionLogText
        origTableRows = LTT.TableRows
        LTT.SessionLogText = {}
        LTT.TableRows = {}
    end)

    after_each(function()
        LTT.ChatOutputEnabled = origChatOutput
        LTT.SessionLogText = origSessionLog
        LTT.TableRows = origTableRows
    end)

    describe("Metadata", function()
        it("exposes matching semantic and numeric versions", function()
            local major, minor, patch = tostring(LTT.version):match("^(%d+)%.(%d+)%.(%d+)$")
            assert.is_not_nil(major)
            assert.equals(tonumber(major) * 1000 + tonumber(minor) * 100 + tonumber(patch), LTT.addOnVersion)
        end)
    end)

    describe("Chat Formatting & Toggle", function()
        it("emits valid |cHEX...|r color tags when ChatOutputEnabled is true and suppresses chat when false", function()
            local sent = {}
            local savedRouter = REAL_G.CHAT_ROUTER
            REAL_G.CHAT_ROUTER = {
                AddSystemMessage = function(_, msg)
                    table.insert(sent, msg)
                end
            }

            LTT.ChatOutputEnabled = true
            local ok, err = pcall(LTT.AddLog, SC.WORLD_CONTAINER, "Meal", "Jazbay Grapes", 3,
                IC.MATERIAL, false, "|H0:item:28610:25:1|h|h")
            assert.is_true(ok, err)
            assert.equals(1, #sent)
            local msg = sent[1]
            assert.is_nil(msg:match("|[^cr|]"), "Found unexpected single pipe escape in chat message: " .. msg)
            assert.is_not_nil(msg:find("|c00FFFF[LTT]|r", 1, true))
            assert.is_not_nil(msg:find("|cFFFF00[World Container]|r Meal", 1, true))
            assert.is_not_nil(msg:find("|c00FF003x Jazbay Grapes|r", 1, true))

            LTT.ChatOutputEnabled = false
            ok, err = pcall(LTT.AddLog, SC.WORLD_CONTAINER, "Meal", "Jazbay Grapes", 1,
                IC.MATERIAL, false, "|H0:item:28610:25:1|h|h")
            REAL_G.CHAT_ROUTER = savedRouter
            assert.is_true(ok, err)
            assert.equals(1, #sent)
            assert.equals(2, #LTT.SessionLogText)
            assert.equals(2, #LTT.TableRows)
        end)

        it("formats stolen items and debug lines in SessionLogText and TableRows", function()
            LTT.ChatOutputEnabled = false
            LTT.AddLog(SC.OWNED_CONTAINER, "Safebox", "Silver Comb", 1, IC.TREASURE, true, "|H1:item:62714:0:0|h|h")
            LTT.AddDebugLog("Sample trace")

            assert.equals(2, #LTT.SessionLogText)
            assert.is_not_nil(LTT.SessionLogText[1]:find("[Stolen] 1x Silver Comb", 1, true))
            assert.is_not_nil(LTT.SessionLogText[2]:find("[LTT Debug] Sample trace", 1, true))
            assert.equals(1, #LTT.TableRows)
            assert.equals(1, LTT.TableRows[1].qty)
            assert.is_true(LTT.TableRows[1].isStolen)
            assert.equals("[Stolen] Silver Comb", LTT.TableRows[1].item)
            assert.equals("|H1:item:62714:0:0|h|h", LTT.TableRows[1].itemLink)
            assert.is_not_nil(LTT.TableRows[1].icon)
        end)

        it("returns distinct source-type colors and separate red shades for stolen treasure vs owned containers", function()
            local r1, g1, b1 = LTT.GetSourceColor(SC.OWNED_CONTAINER, true)
            local r2, g2, b2 = LTT.GetSourceColor(SC.RESOURCE_NODE, false)
            local r3, g3, b3 = LTT.GetSourceColor(SC.HIRELING_MAIL, false)
            local r4, g4, b4 = LTT.GetSourceColor(SC.TREASURE, true)
            local r5, g5, b5 = LTT.GetSourceColor(SC.TREASURE, false)
            assert.is_true(r1 ~= r2 or g1 ~= g2 or b1 ~= b2)
            assert.is_true(r2 ~= r3 or g2 ~= g3 or b2 ~= b3)
            assert.is_true(r4 ~= r1 or g4 ~= g1 or b4 ~= b1)
            assert.is_true(r4 ~= r5 or g4 ~= g5 or b4 ~= b5)
        end)
    end)

    describe("LibLootTracker Consumer Integration", function()
        it("logs LibLootTracker LOOT_RECEIVED and DEBUG callbacks into LootTrackTest and respects SetEnabled", function()
            LTT.ChatOutputEnabled = false
            local origEnabled = LTT.Enabled
            LTT.SetEnabled(true)
            Lib:SetDebugMode(true)

            Lib:FireCallbacks(Lib.EVENT.LOOT_RECEIVED, {
                sourceCategory = SC.HIRELING_MAIL,
                sourceName = "Granny Gravius",
                itemName = "Raw Ancestor Silk",
                quantity = 6,
                itemCategory = IC.MATERIAL,
                isStolen = false,
                itemLink = "|H1:item:71198:0:0|h|h",
            })
            Lib:Debug("Consumer debug check")

            assert.equals(1, #LTT.TableRows)
            assert.equals("Granny Gravius", LTT.TableRows[1].sourceName)
            assert.equals(6, LTT.TableRows[1].qty)
            assert.equals("Raw Ancestor Silk", LTT.TableRows[1].item)
            assert.equals(2, #LTT.SessionLogText)
            assert.is_not_nil(LTT.SessionLogText[2]:find("Consumer debug check", 1, true))

            LTT.SetEnabled(false)
            Lib:FireCallbacks(Lib.EVENT.LOOT_RECEIVED, {
                sourceCategory = SC.WORLD_CONTAINER,
                sourceName = "Barrel",
                itemName = "Jazbay Grapes",
                quantity = 2,
                itemCategory = IC.MATERIAL,
                isStolen = false,
                itemLink = "|H1:item:28610:0:0|h|h",
            })
            Lib:Debug("Ignored while disabled")

            assert.equals(1, #LTT.TableRows)
            assert.equals(2, #LTT.SessionLogText)

            LTT.SetEnabled(origEnabled)
        end)

        it("caps SessionLogText at 2000 lines", function()
            LTT.ChatOutputEnabled = false
            for i = 1, 2005 do
                LTT.AddDebugLog("Line " .. tostring(i))
            end

            assert.equals(2000, #LTT.SessionLogText)
            assert.is_not_nil(LTT.SessionLogText[1]:find("Line 6", 1, true))
            assert.is_not_nil(LTT.SessionLogText[2000]:find("Line 2005", 1, true))
        end)
    end)
end)
