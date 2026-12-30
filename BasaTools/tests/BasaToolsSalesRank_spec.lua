-- Unit tests for BasaToolsSalesRank (SalesRank)
if not Taneth then
    return
end

local REAL_G = _G

Taneth("BasaTools SalesRank", function()
    local SR = SalesRank
    local T = SR and SR._test

    local savedGlobals = {}
    local snapshot = nil

    local function StubGlobal(name, val)
        if savedGlobals[name] == nil then
            local cur = rawget(REAL_G, name)
            savedGlobals[name] = (cur == nil) and "__NIL__" or cur
        end
        rawset(REAL_G, name, val)
    end

    local function RestoreGlobals()
        for k, v in pairs(savedGlobals) do
            if v == "__NIL__" then
                rawset(REAL_G, k, nil)
            else
                rawset(REAL_G, k, v)
            end
        end
        savedGlobals = {}
    end

    before_each(function()
        snapshot = T.SnapshotState()
        if T.ClearBoundPanel then
            T.ClearBoundPanel()
        end
    end)

    after_each(function()
        RestoreGlobals()
        if snapshot then
            T.RestoreState(snapshot)
            snapshot = nil
        end
    end)

    describe("Formatting & Time Ranges", function()
        it("FormatGold formats integers with thousands separators and g suffix", function()
            assert.equals("0g", T.FormatGold(0))
            assert.equals("950g", T.FormatGold(950))
            assert.equals("1,250,000g", T.FormatGold(1250000))
            assert.equals("-5,000g", T.FormatGold(-5000))
        end)

        it("ComputeRange aligns NA and EU trading weeks to Tuesday flip UTC", function()
            -- Anchor: 1970-01-06 19:00 UTC (Tuesday) = 500400
            local naFlip = 5 * 86400 + 19 * 3600
            local euFlip = 5 * 86400 + 14 * 3600

            -- 2 hours after NA flip
            local nowNA = naFlip + 7200
            local s1, e1, l1, err1 = T.ComputeRange("week", nowNA, "NA Megaserver")
            assert.is_nil(err1)
            assert.equals(naFlip, s1)
            assert.equals(nowNA + 1, e1)
            assert.equals("This Trading Week", l1)

            -- 1 second before NA flip -> previous week
            local beforeNA = naFlip - 1
            local s2, e2 = T.ComputeRange("week", beforeNA, "NA Megaserver")
            assert.equals(naFlip - 7 * 86400, s2)
            assert.equals(beforeNA + 1, e2)

            -- Last week on NA
            local s3, e3, l3 = T.ComputeRange("lastweek", nowNA, "NA Megaserver")
            assert.equals(naFlip - 7 * 86400, s3)
            assert.equals(naFlip, e3)
            assert.equals("Last Trading Week", l3)

            -- EU flip at Tuesday 14:00 UTC
            local nowEU = euFlip + 3600
            local s4 = T.ComputeRange("week", nowEU, "EU Megaserver")
            assert.equals(euFlip, s4)
        end)

        it("ComputeRange parses rolling windows and rejects invalid periods", function()
            local now = 1700000000
            local s7, e7, l7 = T.ComputeRange("7d", now, "NA Megaserver")
            assert.equals(now - 7 * 86400, s7)
            assert.equals(now + 1, e7)
            assert.equals("Last 7 Days", l7)

            local s10, e10, l10 = T.ComputeRange("10d", now, "NA Megaserver")
            assert.equals(now - 10 * 86400, s10)
            assert.equals(now + 1, e10)
            assert.equals("Last 10 Days", l10)

            local sBad, _, _, err = T.ComputeRange("nonsense", now, "NA Megaserver")
            assert.is_nil(sBad)
            assert.is_not_nil(err)
        end)
    end)

    describe("Seller Aggregation & Ranking", function()
        it("filters redacted and non-sale events, merges case-insensitively, and ranks sellers", function()
            StubGlobal("GUILD_HISTORY_TRADER_EVENT_ITEM_SOLD", 1)

            local guildRes = { sellers = {}, oldestTs = nil, newestTs = nil }
            local function MakeEvent(info)
                return {
                    GetEventInfo = function()
                        return info
                    end,
                }
            end

            -- Live ESO trader events omit leading "@", while GetDisplayName() includes "@".
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 1, sellerDisplayName = "Alice", price = 500000, tax = 35000, timestampS = 1000,
            }))
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 1, sellerDisplayName = "MrBasa", price = 200000, tax = 14000, timestampS = 1100,
            }))
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 1, sellerDisplayName = "@mrbasa", price = 150000, tax = 10500, timestampS = 1200,
            }))
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 1, sellerDisplayName = "Bob", price = 350000, tax = 24500, timestampS = 1300,
            }))
            -- Redacted event must be ignored
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 1, isRedacted = true, sellerDisplayName = "@Bob", price = 9999999, tax = 0, timestampS = 1400,
            }))
            -- Non-sale event must be ignored
            T.RecordTraderEvent(guildRes, MakeEvent({
                eventType = 99, sellerDisplayName = "@Bob", price = 9999999, tax = 0, timestampS = 1500,
            }))

            assert.equals(1000, guildRes.oldestTs)
            assert.equals(1300, guildRes.newestTs)

            -- @MrBasa and @Bob tie at 350,000g, but @MrBasa has 2 sales vs 1 -> #2 ahead of @Bob (#3)
            local summary = T.RankSellers(guildRes.sellers, "@MrBasa")
            assert.equals(3, summary.sellerCount)
            assert.equals(1200000, summary.guildGold)
            assert.equals(4, summary.guildCount)
            assert.equals("@Alice", summary.ranked[1].name)
            assert.equals(1, summary.ranked[1].rank)
            assert.equals(2, summary.me.rank)
            assert.equals(350000, summary.me.gold)
            assert.equals(2, summary.me.count)
            assert.equals(24500, summary.me.tax)
            assert.equals("@Bob", summary.ranked[3].name)
        end)
    end)

    describe("Async LibHistoire Scan & Output", function()
        it("streams multi-guild cached events, computes ranks and grand total, and cancels prior runs", function()
            local lines = {}
            SR.SetOutputSink(function(msg)
                lines[#lines + 1] = msg
            end)

            StubGlobal("GUILD_HISTORY_EVENT_CATEGORY_TRADER", 3)
            StubGlobal("GUILD_HISTORY_TRADER_EVENT_ITEM_SOLD", 1)
            StubGlobal("GUILD_PRIVILEGE_TRADING_HOUSE", 2)
            StubGlobal("GetTimeStamp", function() return 1700000000 end)
            StubGlobal("GetWorldName", function() return "NA Megaserver" end)
            StubGlobal("GetDisplayName", function() return "@MrBasa" end)
            StubGlobal("GetDateStringFromTimestamp", function(ts) return "D" .. tostring(ts) end)
            StubGlobal("GetNumGuilds", function() return 3 end)
            StubGlobal("GetGuildId", function(i) return i * 10 end)
            StubGlobal("GetGuildName", function(id)
                if id == 10 then return "Trade Guild One" end
                if id == 20 then return "Trade Guild Two" end
                return "No Trader Guild"
            end)
            StubGlobal("DoesGuildHavePrivilege", function(id)
                return id ~= 30
            end)
            StubGlobal("GetGuildOwnedKioskInfo", function(id)
                if id == 10 then return "Vivec City" end
                return nil
            end)

            local stoppedCount = 0
            local pendingCallbacks = {}
            local mockLib = {
                StopReason = {
                    ITERATION_COMPLETED = "done",
                    LAST_CACHED_EVENT_REACHED = "last",
                    MANUAL_STOP = "manual",
                },
                IsReady = function() return true end,
                IsGuildHistorySystemDisabled = function() return false end,
                IsCategoryLinked = function(_, guildId) return guildId == 10 end,
                CreateGuildHistoryProcessor = function(_, guildId)
                    return {
                        Stop = function()
                            stoppedCount = stoppedCount + 1
                        end,
                        StartIteratingTimeRange = function(_, _s, _e, onEv, onDone)
                            pendingCallbacks[#pendingCallbacks + 1] = {
                                guildId = guildId,
                                onEv = onEv,
                                onDone = onDone,
                            }
                            return true
                        end,
                    }
                end,
            }
            StubGlobal("LibHistoire", mockLib)

            -- Start first scan then immediately start a second scan -> first processors are stopped
            assert.is_true(SR.Run("7d"))
            assert.equals(2, #pendingCallbacks)
            pendingCallbacks = {}

            assert.is_true(SR.Run("7d"))
            assert.equals(2, stoppedCount)
            assert.equals(2, #pendingCallbacks)

            -- Feed events for Guild 10 (seller name WITHOUT leading @, matching live ESO)
            pendingCallbacks[1].onEv({
                GetEventInfo = function()
                    return { eventType = 1, sellerDisplayName = "MrBasa", price = 100000, tax = 7000, timestampS = 1699990000 }
                end,
            })
            pendingCallbacks[1].onEv({
                GetEventInfo = function()
                    return { eventType = 1, sellerDisplayName = "Rival", price = 40000, tax = 2800, timestampS = 1699991000 }
                end,
            })
            pendingCallbacks[1].onDone("done")

            -- Feed events for Guild 20 (@MrBasa has 0 sales, no public trader, unlinked cache)
            pendingCallbacks[2].onEv({
                GetEventInfo = function()
                    return { eventType = 1, sellerDisplayName = "Whale", price = 500000, tax = 35000, timestampS = 1699992000 }
                end,
            })
            pendingCallbacks[2].onDone("last")

            local joined = table.concat(lines, "\n")
            assert.is_not_nil(joined:find("Total (@MrBasa): 100,000g", 1, true))
            assert.is_not_nil(joined:find("(1/3 guilds)", 1, true))
            assert.is_not_nil(joined:find("Trade Guild One  (Trader: Vivec City)", 1, true))
            assert.is_not_nil(joined:find("#1 of 2 sellers", 1, true))
            assert.is_not_nil(joined:find("Lead over #2 (@Rival): +60,000g", 1, true))
            assert.is_not_nil(joined:find("Trade Guild Two  (No guild trader)  [syncing]", 1, true))
            assert.is_not_nil(joined:find("Unranked (0g)", 1, true))
            assert.is_not_nil(joined:find("No Trader Guild — No guild store", 1, true))

            -- Option B dashboard report & copy-view preservation of [syncing]
            local report = T.GetLastReport()
            assert.is_not_nil(report)
            assert.equals(100000, report.grandMyGold)
            assert.equals(1, report.grandMyCount)
            assert.equals(7000, report.grandMyTax)
            assert.equals(1, report.guildsWithMySales)
            assert.equals(3, #report.cards)

            local plain = T.GetLastPlainText()
            assert.is_not_nil(plain:find("[syncing]", 1, true))
            assert.is_false(T.IsCopyViewMode())
            T.SetCopyViewMode(true)
            assert.is_true(T.IsCopyViewMode())
        end)

        it("warns cleanly when LibHistoire is missing", function()
            local lines = {}
            SR.SetOutputSink(function(msg) lines[#lines + 1] = msg end)
            StubGlobal("LibHistoire", nil)
            assert.is_false(SR.Run("week"))
            assert.is_not_nil(lines[#lines]:find("LibHistoire is not loaded", 1, true))
        end)
    end)
end)
