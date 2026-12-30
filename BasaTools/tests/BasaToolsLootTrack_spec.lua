if not Taneth then return end

local REAL_G = _G

Taneth("BasaTools LootTrack", function()
    local Lib = LibLootTracker
    local ST = Lib.SOURCE_TYPE
    local SST = Lib.SUB_SOURCE_TYPE
    local IC = Lib.ITEM_CATEGORY
    local origChatOutput
    local origEnabled
    local origSessionLog
    local origTableRows
    local origPanelSnap
    local origDebugMode
    local origCallbackRegistry
    local origDirtyEvents
    local origFireCallbackDepth

    before_each(function()
        origChatOutput = LTT.ChatOutputEnabled
        origEnabled = LTT.Enabled
        origSessionLog = LTT.SessionLogText
        origTableRows = LTT.TableRows
        origPanelSnap = LTT._test and LTT._test.SnapshotPanel() or nil
        origDebugMode = Lib:IsDebugMode()
        origCallbackRegistry = Lib.callbackRegistry
        origDirtyEvents = Lib.dirtyEvents
        origFireCallbackDepth = Lib.fireCallbackDepth
        Lib.callbackRegistry = {}
        Lib.dirtyEvents = nil
        Lib.fireCallbackDepth = 0
        if LTT._test then
            LTT._test.RestorePanel({
                boundPanel = nil,
                currentView = "log",
                saved = nil,
                callbacksRegistered = false,
            })
        end
        LTT.SessionLogText = {}
        LTT.TableRows = {}
    end)

    after_each(function()
        LTT.ChatOutputEnabled = origChatOutput
        LTT.Enabled = origEnabled
        LTT.SessionLogText = origSessionLog
        LTT.TableRows = origTableRows
        if origPanelSnap and LTT._test then
            LTT._test.RestorePanel(origPanelSnap)
        end
        Lib:SetDebugMode(origDebugMode)
        Lib.callbackRegistry = origCallbackRegistry
        Lib.dirtyEvents = origDirtyEvents
        Lib.fireCallbackDepth = origFireCallbackDepth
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
            local ok, err = pcall(LTT.AddLog, ST.CONTAINER, SST.WORLD_CONTAINER, "Meal", "Jazbay Grapes", 3,
                IC.MATERIAL, false, "|H0:item:28610:25:1|h|h")
            assert(ok, err)
            assert.equals(1, #sent)
            local msg = sent[1]
            assert(msg:match("|[^cr|]") == nil, "Found unexpected single pipe escape in chat message: " .. msg)
            assert.is_not_nil(msg:find("|c00FFFF[LTT]|r", 1, true))
            assert.is_not_nil(msg:find("|cFFFF00[Container/WorldContainer]|r Meal", 1, true))
            assert.is_not_nil(msg:find("|c00FF003x Jazbay Grapes|r", 1, true))

            LTT.ChatOutputEnabled = false
            ok, err = pcall(LTT.AddLog, ST.CONTAINER, SST.WORLD_CONTAINER, "Meal", "Jazbay Grapes", 1,
                IC.MATERIAL, false, "|H0:item:28610:25:1|h|h")
            REAL_G.CHAT_ROUTER = savedRouter
            assert(ok, err)
            assert.equals(1, #sent)
            assert.equals(2, #LTT.SessionLogText)
            assert.equals(2, #LTT.TableRows)
            assert.equals(ST.CONTAINER, LTT.TableRows[1].sourceType)
            assert.equals(SST.WORLD_CONTAINER, LTT.TableRows[1].subSourceType)
        end)

        it("formats stolen items and debug lines in SessionLogText and TableRows", function()
            LTT.ChatOutputEnabled = false
            LTT.AddLog(ST.CONTAINER, SST.OWNED_CONTAINER, "Safebox", "Silver Comb", 1, IC.TREASURE, true, "|H1:item:62714:0:0|h|h")
            LTT.AddDebugLog("Sample trace")

            assert.equals(2, #LTT.SessionLogText)
            assert.is_not_nil(LTT.SessionLogText[1]:find("[Stolen] 1x Silver Comb", 1, true))
            assert.is_not_nil(LTT.SessionLogText[2]:find("[LTT Debug] Sample trace", 1, true))
            assert.equals(1, #LTT.TableRows)
            assert.equals(1, LTT.TableRows[1].qty)
            assert.is_true(LTT.TableRows[1].isStolen)
            assert.equals("Silver Comb", LTT.TableRows[1].item)
            assert.equals("|H1:item:62714:0:0|h|h", LTT.TableRows[1].itemLink)
            assert.is_not_nil(LTT.TableRows[1].icon)
        end)

        it("returns distinct source-type colors and separate red shades for stolen treasure vs owned containers", function()
            local r1, g1, b1 = LTT.GetSourceColor(ST.CONTAINER, SST.OWNED_CONTAINER, true)
            local r2, g2, b2 = LTT.GetSourceColor(ST.RESOURCE_NODE, SST.RESOURCE_NODE, false)
            local r3, g3, b3 = LTT.GetSourceColor(ST.MAIL, SST.HIRELING_MAIL, false)
            local r4, g4, b4 = LTT.GetSourceColor(ST.TREASURE, SST.SAFEBOX, true)
            local r5, g5, b5 = LTT.GetSourceColor(ST.TREASURE, SST.CHEST, false)
            assert.is_true(r1 ~= r2 or g1 ~= g2 or b1 ~= b2)
            assert.is_true(r2 ~= r3 or g2 ~= g3 or b2 ~= b3)
            assert.is_true(r4 ~= r1 or g4 ~= g1 or b4 ~= b1)
            assert.is_true(r4 ~= r5 or g4 ~= g5 or b4 ~= b5)
        end)
    end)

    describe("LibLootTracker Consumer Integration", function()
        it("logs LibLootTracker LOOT_RECEIVED and DEBUG callbacks into LootTrackTest and respects SetEnabled", function()
            if origCallbackRegistry ~= nil then
                assert.is_true(origCallbackRegistry ~= Lib.callbackRegistry)
            end
            assert.is_nil(next(Lib.callbackRegistry))

            LTT.ChatOutputEnabled = false
            local origEnabled = LTT.Enabled
            LTT.SetEnabled(true)
            Lib:SetDebugMode(true)
            assert.equals(1, #(Lib.callbackRegistry[Lib.EVENT.LOOT_RECEIVED] or {}))

            Lib:FireCallbacks(Lib.EVENT.LOOT_RECEIVED, {
                sourceType = ST.MAIL,
                subSourceType = SST.HIRELING_MAIL,
                sourceName = "Granny Gravius",
                itemName = "Raw Ancestor Silk",
                quantity = 6,
                itemCategory = IC.MATERIAL,
                isStolen = false,
                itemLink = "|H1:item:71198:0:0|h|h",
            })
            Lib:Debug("Consumer debug check")

            assert.equals(1, #LTT.TableRows)
            assert.equals(ST.MAIL, LTT.TableRows[1].sourceType)
            assert.equals(SST.HIRELING_MAIL, LTT.TableRows[1].subSourceType)
            assert.equals("Granny Gravius", LTT.TableRows[1].sourceName)
            assert.equals(6, LTT.TableRows[1].qty)
            assert.equals("Raw Ancestor Silk", LTT.TableRows[1].item)
            assert.equals(2, #LTT.SessionLogText)
            assert.is_not_nil(LTT.SessionLogText[2]:find("Consumer debug check", 1, true))

            LTT.SetEnabled(false)
            Lib:FireCallbacks(Lib.EVENT.LOOT_RECEIVED, {
                sourceType = ST.CONTAINER,
                subSourceType = SST.WORLD_CONTAINER,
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

        it("refreshes the Data Table scroll list on OnPanelResized when in table view", function()
            LTT.SetView("table")
            local setHeightCalls = 0
            local commitCalls = 0
            local savedSetHeight = REAL_G.ZO_ScrollList_SetHeight
            local savedCommit = REAL_G.ZO_ScrollList_Commit
            REAL_G.ZO_ScrollList_SetHeight = function(_, h)
                setHeightCalls = setHeightCalls + 1
                assert.equals(420, h)
            end
            REAL_G.ZO_ScrollList_Commit = function()
                commitCalls = commitCalls + 1
            end

            local mockList = {
                GetHeight = function() return 420 end,
                GetNamedChild = function() return nil end,
            }
            local mockPanel = {
                IsHidden = function() return true end,
                GetNamedChild = function(_, name)
                    if name == "TablePane" then
                        return {
                            SetHidden = function() end,
                            GetNamedChild = function(_, n2)
                                if n2 == "ListBackdrop" then
                                    return {
                                        GetNamedChild = function(_, n3)
                                            if n3 == "List" then return mockList end
                                            return nil
                                        end
                                    }
                                end
                                return nil
                            end
                        }
                    elseif name == "LogPane" then
                        return { SetHidden = function() end }
                    end
                    return nil
                end
            }

            local ok, err = pcall(LTT.OnPanelResized, mockPanel)
            REAL_G.ZO_ScrollList_SetHeight = savedSetHeight
            REAL_G.ZO_ScrollList_Commit = savedCommit

            assert(ok, err)
            assert.equals(1, setHeightCalls)
            assert.equals(1, commitCalls)
        end)

        it("ignores non-link strings in ShowItemTooltip without calling SetLink", function()
            local savedTooltip = REAL_G.ItemTooltip
            local savedInit = REAL_G.InitializeTooltip
            local setLinkCalls = {}
            local initCalls = 0
            REAL_G.InitializeTooltip = function()
                initCalls = initCalls + 1
            end
            REAL_G.ItemTooltip = {
                SetLink = function(_, link)
                    table.insert(setLinkCalls, link)
                end
            }

            LTT.ShowItemTooltip({}, "Preserved Heart")
            LTT.ShowItemTooltip({}, "")
            assert.equals(0, initCalls)
            assert.equals(0, #setLinkCalls)

            LTT.ShowItemTooltip({}, "|H0:item:114894:30:1:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h")
            REAL_G.ItemTooltip = savedTooltip
            REAL_G.InitializeTooltip = savedInit

            assert.equals(1, initCalls)
            assert.equals(1, #setLinkCalls)
        end)

        it("renders StolenIcon, clean Item text, and red row colors in SetupRow", function()
            local function MakeMockRow()
                local children = {}
                local function GetChild(name)
                    if not children[name] then
                        local child = {
                            text = nil,
                            color = nil,
                            hidden = nil,
                            mouseEnabled = nil,
                            SetText = function(self, t) self.text = t end,
                            SetColor = function(self, r, g, b, a) self.color = { r, g, b, a } end,
                            SetAlpha = function() end,
                            SetHidden = function(self, h) self.hidden = h end,
                            SetTexture = function() end,
                            SetMouseEnabled = function(self, m) self.mouseEnabled = m end,
                            SetHandler = function() end,
                        }
                        children[name] = child
                    end
                    return children[name]
                end
                return {
                    children = children,
                    GetNamedChild = function(_, name) return GetChild(name) end,
                    SetHandler = function() end,
                }
            end

            LTT.ChatOutputEnabled = false
            LTT.AddLog(ST.CONTAINER, SST.OWNED_CONTAINER, "Barrel", "Rice", 3, IC.MATERIAL, true, "|H1:item:28610:0:0|h|h")
            LTT.AddLog(ST.CORPSE, SST.CORPSE, "Goldyn Dalvani", "Argonian Reading Glass", 1, IC.TREASURE, true, "|H1:item:62714:0:0|h|h")
            LTT.AddLog(ST.CONTAINER, SST.WORLD_CONTAINER, "Crate", "Apples", 2, IC.MATERIAL, false, "|H1:item:34311:0:0|h|h")

            local row1 = MakeMockRow()
            LTT.SetupRow(row1, LTT.TableRows[1])
            assert.is_false(row1.children.StolenIcon.hidden)
            assert.is_true(row1.children.StolenIcon.mouseEnabled)
            assert.equals(0.98, row1.children.StolenIcon.color[1])
            assert.equals(0.36, row1.children.StolenIcon.color[2])
            assert.equals(0.36, row1.children.StolenIcon.color[3])
            assert.equals("Rice", row1.children.Item.text)
            assert.equals(1.0, row1.children.Item.color[1])
            assert.equals(0.45, row1.children.Item.color[2])
            assert.equals(0.40, row1.children.Item.color[3])

            local row2 = MakeMockRow()
            LTT.SetupRow(row2, LTT.TableRows[2])
            assert.is_false(row2.children.StolenIcon.hidden)
            assert.equals("Argonian Reading Glass", row2.children.Item.text)
            assert.equals(0.88, row2.children.Item.color[1])
            assert.equals(0.35, row2.children.Item.color[2])
            assert.equals(0.45, row2.children.Item.color[3])

            local row3 = MakeMockRow()
            LTT.SetupRow(row3, LTT.TableRows[3])
            assert.is_true(row3.children.StolenIcon.hidden)
            assert.equals("Apples", row3.children.Item.text)
            assert.equals(0.88, row3.children.Item.color[1])
            assert.equals(0.85, row3.children.Item.color[2])
            assert.equals(0.76, row3.children.Item.color[3])
        end)
    end)
end)
