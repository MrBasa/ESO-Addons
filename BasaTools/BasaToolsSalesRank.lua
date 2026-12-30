local ADDON_NAME = "SalesRank"

SalesRank = SalesRank or {}

local DAY_SECONDS = 86400
local WEEK_SECONDS = 7 * DAY_SECONDS
-- Unix epoch (1970-01-01 00:00:00 UTC) was Thursday.
-- Next Tuesday is +5 days (432000s):
--   EU Megaserver trader flip: Tuesday 14:00 UTC -> 432000 + 50400 = 482400
--   NA Megaserver trader flip: Tuesday 19:00 UTC -> 432000 + 68400 = 500400
local EU_FLIP_ANCHOR = 5 * DAY_SECONDS + 14 * 3600
local NA_FLIP_ANCHOR = 5 * DAY_SECONDS + 19 * 3600

local COL_HEADER = { 0.93, 0.86, 0.55 }
local COL_OK = { 0.35, 0.85, 0.35 }
local COL_INFO = { 0.55, 0.82, 0.98 }
local COL_WARN = { 1, 0.52, 0.35 }
local COL_BAD = { 1, 0.45, 0.45 }
local COL_MUTED = { 0.72, 0.72, 0.68 }

local outputSink = nil
local activeRunId = 0
local activeProcessors = {}
local boundPanel = nil
local guildListReady = false
local copyViewMode = false
local lastReport = nil
local lastPlainText = ""
local themeListenerBound = false
local activePeriodKey = "week"

local function GetLogger()
    return BasaTools.GetLogger(ADDON_NAME)
end

SalesRank.GetLogger = GetLogger

function SalesRank.SetOutputSink(fn)
    if fn == nil or type(fn) == "function" then
        outputSink = fn
    end
end

local function Emit(msg, r, g, b)
    if type(outputSink) == "function" then
        outputSink(msg, r, g, b)
    elseif CHAT_ROUTER and type(CHAT_ROUTER.AddSystemMessage) == "function" then
        CHAT_ROUTER:AddSystemMessage(msg)
    elseif type(d) == "function" then
        d(msg)
    end
end

local function FormatNumber(amount)
    local n = math.floor((tonumber(amount) or 0) + 0.5)
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    end
    local s = tostring(n)
    local out = s
    while true do
        local nextStr, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
        out = nextStr
        if k == 0 then
            break
        end
    end
    return sign .. out
end

local function FormatGold(amount)
    return FormatNumber(amount) .. "g"
end

--- Normalize ESO account display names so "@MrBasa" and "MrBasa" match identically.
local function NormalizeAccountKey(name)
    if type(name) ~= "string" then
        return ""
    end
    local s = string.gsub(name, "^%s*(.-)%s*$", "%1")
    s = string.gsub(s, "^@", "")
    return string.lower(s)
end

local function FormatAccountName(name)
    if type(name) ~= "string" then
        return ""
    end
    local s = string.gsub(name, "^%s*(.-)%s*$", "%1")
    if s == "" then
        return ""
    end
    if string.sub(s, 1, 1) ~= "@" then
        return "@" .. s
    end
    return s
end

local function FormatDate(ts)
    if not ts or ts <= 0 then
        return "?"
    end
    if type(GetDateStringFromTimestamp) == "function" then
        local ok, s = pcall(GetDateStringFromTimestamp, ts)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return tostring(ts)
end

local function GetFlipAnchor(worldName)
    local world = worldName
    if not world and type(GetWorldName) == "function" then
        world = GetWorldName()
    end
    if type(world) == "string" and string.find(string.lower(world), "eu", 1, true) then
        return EU_FLIP_ANCHOR
    end
    return NA_FLIP_ANCHOR
end

--- Compute [startTime, endTime) (Unix seconds) for a named period or "<N>d".
---@param period string|nil
---@param nowTs integer|nil
---@param worldName string|nil
---@return integer|nil startTime
---@return integer|nil endTime
---@return string|nil label
---@return string|nil err
local function ComputeRange(period, nowTs, worldName)
    local now = nowTs
    if not now then
        if type(GetTimeStamp) == "function" then
            now = GetTimeStamp()
        else
            now = 0
        end
    end
    local raw = tostring(period or "")
    raw = string.gsub(raw, "^%s*(.-)%s*$", "%1")
    local key = string.lower(raw)

    local anchor = GetFlipAnchor(worldName)
    local weekStart = now - ((now - anchor) % WEEK_SECONDS)

    if key == "" or key == "week" or key == "thisweek" then
        return weekStart, now + 1, "This Trading Week", nil
    elseif key == "lastweek" or key == "prevweek" then
        return weekStart - WEEK_SECONDS, weekStart, "Last Trading Week", nil
    elseif key == "1d" or key == "24h" or key == "today" then
        return now - DAY_SECONDS, now + 1, "Last 24 Hours", nil
    elseif key == "7d" then
        return now - 7 * DAY_SECONDS, now + 1, "Last 7 Days", nil
    elseif key == "14d" then
        return now - 14 * DAY_SECONDS, now + 1, "Last 14 Days", nil
    elseif key == "30d" then
        return now - 30 * DAY_SECONDS, now + 1, "Last 30 Days", nil
    end

    local daysStr = string.match(key, "^(%d+)d?$")
    if daysStr then
        local days = tonumber(daysStr)
        if days and days >= 1 and days <= 365 then
            local lbl = (days == 1) and "Last 1 Day" or string.format("Last %d Days", days)
            return now - days * DAY_SECONDS, now + 1, lbl, nil
        end
    end

    return nil, nil, nil, "Unknown period '" .. raw .. "'. Use: week, lastweek, 1d, 7d, 14d, 30d, or <N>d (1-365)."
end

--- Rank seller totals descending by gold, tie-breaking by sale count desc then name asc.
---@param sellerMap table<string, { name: string, lower: string, gold: number, count: number, tax: number }>
---@param playerDisplayName string|nil
local function RankSellers(sellerMap, playerDisplayName)
    local ranked = {}
    local guildGold = 0
    local guildCount = 0
    local guildTax = 0

    for _, entry in pairs(sellerMap) do
        ranked[#ranked + 1] = entry
        guildGold = guildGold + entry.gold
        guildCount = guildCount + entry.count
        guildTax = guildTax + entry.tax
    end

    table.sort(ranked, function(a, b)
        if a.gold ~= b.gold then
            return a.gold > b.gold
        end
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.lower < b.lower
    end)

    local playerLower = NormalizeAccountKey(playerDisplayName)
    local me = nil
    for i = 1, #ranked do
        ranked[i].rank = i
        if playerLower ~= "" and ranked[i].lower == playerLower then
            me = ranked[i]
        end
    end

    return {
        ranked = ranked,
        me = me,
        guildGold = guildGold,
        guildCount = guildCount,
        guildTax = guildTax,
        sellerCount = #ranked,
    }
end

local function StopActiveProcessors()
    for i = 1, #activeProcessors do
        local proc = activeProcessors[i]
        if proc and type(proc.Stop) == "function" then
            pcall(function()
                proc:Stop()
            end)
        end
    end
    activeProcessors = {}
end

local function IsNormalStopReason(lib, reason)
    if reason == nil then
        return true
    end
    local sr = lib and lib.StopReason
    if type(sr) ~= "table" then
        return true
    end
    return reason == sr.ITERATION_COMPLETED or reason == sr.LAST_CACHED_EVENT_REACHED
end

local function FormatGuildHeader(guildResult)
    local parts = { guildResult.guildName }
    if guildResult.hasGuildStore == false then
        parts[#parts + 1] = "(No guild store)"
    elseif type(guildResult.kioskName) == "string" and guildResult.kioskName ~= "" then
        parts[#parts + 1] = "(Trader: " .. guildResult.kioskName .. ")"
    else
        parts[#parts + 1] = "(No guild trader)"
    end
    if guildResult.isLinked == false then
        parts[#parts + 1] = "[syncing]"
    end
    return table.concat(parts, "  ")
end

local function RenderGuildReport(guildResult, summary, playerDisplayName, lib)
    local header = FormatGuildHeader(guildResult)

    if guildResult.errorMsg then
        Emit(header, COL_HEADER[1], COL_HEADER[2], COL_HEADER[3])
        Emit("• " .. guildResult.errorMsg, COL_BAD[1], COL_BAD[2], COL_BAD[3])
        return
    end

    if summary.guildCount == 0 then
        if guildResult.hasGuildStore == false then
            Emit(guildResult.guildName .. " — No guild store", COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])
        elseif not guildResult.kioskName or guildResult.kioskName == "" then
            Emit(guildResult.guildName .. " — No guild trader (0 sales in this window)", COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])
        else
            Emit(header .. " — No sales in this window", COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])
        end
        return
    end

    Emit(header, COL_HEADER[1], COL_HEADER[2], COL_HEADER[3])

    local me = summary.me
    local topParts = {}
    local topN = math.min(3, #summary.ranked)
    for idx = 1, topN do
        local r = summary.ranked[idx]
        topParts[#topParts + 1] = string.format("#%d %s (%s)", r.rank, FormatAccountName(r.name), FormatGold(r.gold))
    end

    if me then
        local pct = (summary.guildGold > 0) and (100 * me.gold / summary.guildGold) or 0
        Emit(
            string.format(
                "• Rank: #%d of %s sellers (%.1f%% of guild)  ·  %s  ·  %s sale%s  ·  %s tax",
                me.rank,
                FormatNumber(summary.sellerCount),
                pct,
                FormatGold(me.gold),
                FormatNumber(me.count),
                me.count == 1 and "" or "s",
                FormatGold(me.tax)
            ),
            COL_OK[1],
            COL_OK[2],
            COL_OK[3]
        )
        if me.rank == 1 and summary.sellerCount >= 2 then
            local second = summary.ranked[2]
            local lead = math.max(0, me.gold - second.gold)
            Emit(
                string.format("• Lead over #2 (%s): +%s", FormatAccountName(second.name), FormatGold(lead)),
                COL_INFO[1],
                COL_INFO[2],
                COL_INFO[3]
            )
        elseif me.rank > 1 then
            local ahead = summary.ranked[me.rank - 1]
            local first = summary.ranked[1]
            local gapNext = math.max(0, ahead.gold - me.gold)
            if me.rank == 2 then
                Emit(
                    string.format("• Gap to #1 (%s): +%s", FormatAccountName(first.name), FormatGold(gapNext)),
                    COL_INFO[1],
                    COL_INFO[2],
                    COL_INFO[3]
                )
            else
                Emit(
                    string.format(
                        "• Next rank (#%d %s): +%s  ·  #1 (%s): %s",
                        ahead.rank,
                        FormatAccountName(ahead.name),
                        FormatGold(gapNext),
                        FormatAccountName(first.name),
                        FormatGold(first.gold)
                    ),
                    COL_INFO[1],
                    COL_INFO[2],
                    COL_INFO[3]
                )
            end
        end
        Emit(
            string.format(
                "• Guild: %s  ·  %s sale%s  ·  %s seller%s",
                FormatGold(summary.guildGold),
                FormatNumber(summary.guildCount),
                summary.guildCount == 1 and "" or "s",
                FormatNumber(summary.sellerCount),
                summary.sellerCount == 1 and "" or "s"
            ),
            0.88,
            0.88,
            0.84
        )
    else
        Emit(
            string.format(
                "• Unranked (0g)  ·  Guild: %s (%s sale%s, %s seller%s)",
                FormatGold(summary.guildGold),
                FormatNumber(summary.guildCount),
                summary.guildCount == 1 and "" or "s",
                FormatNumber(summary.sellerCount),
                summary.sellerCount == 1 and "" or "s"
            ),
            COL_MUTED[1],
            COL_MUTED[2],
            COL_MUTED[3]
        )
    end

    if #topParts > 0 then
        Emit("• Top " .. tostring(topN) .. ": " .. table.concat(topParts, "  ·  "), COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])
    end

    if not IsNormalStopReason(lib, guildResult.stopReason) then
        Emit("• Note: stopped early (" .. tostring(guildResult.stopReason) .. ").", COL_WARN[1], COL_WARN[2], COL_WARN[3])
    elseif guildResult.isLinked == false and guildResult.oldestTs then
        Emit(
            string.format("• Note: earliest cached sale is %s (history still syncing).", FormatDate(guildResult.oldestTs)),
            COL_WARN[1],
            COL_WARN[2],
            COL_WARN[3]
        )
    end
end

local function BuildGuildCardData(entry, lib)
    local gr = entry.result
    local summary = entry.summary
    local traderText
    if gr.hasGuildStore == false then
        traderText = "No guild store"
    elseif type(gr.kioskName) == "string" and gr.kioskName ~= "" then
        traderText = "Trader: " .. gr.kioskName
    else
        traderText = "No guild trader"
    end
    local nameLine = gr.guildName .. "  |c8E94AA- " .. traderText .. "|r"
    if gr.isLinked == false then
        nameLine = nameLine .. "  |cFF8E58[syncing]|r"
    end

    local badgeText = "Unranked"
    local badgeColor = COL_MUTED
    local metrics = ""
    local topLine = ""

    if gr.errorMsg then
        badgeText = "Error"
        badgeColor = COL_BAD
        metrics = gr.errorMsg
    elseif summary.guildCount == 0 then
        metrics = "No sales in this window"
    else
        local me = summary.me
        if me then
            local pct = (summary.guildGold > 0) and (100 * me.gold / summary.guildGold) or 0
            badgeText = string.format("#%d / %s (%.1f%%)", me.rank, FormatNumber(summary.sellerCount), pct)
            badgeColor = COL_OK
            local gapText = ""
            if me.rank == 1 and summary.sellerCount >= 2 then
                local second = summary.ranked[2]
                gapText = string.format("  ·  Lead: +%s", FormatGold(math.max(0, me.gold - second.gold)))
            elseif me.rank > 1 then
                local ahead = summary.ranked[me.rank - 1]
                gapText = string.format("  ·  Next (#%d): +%s", ahead.rank, FormatGold(math.max(0, ahead.gold - me.gold)))
            end
            metrics = string.format(
                "|cEEDB8C%s|r  ·  %s sale%s  ·  Tax: %s%s",
                FormatGold(me.gold),
                FormatNumber(me.count),
                me.count == 1 and "" or "s",
                FormatGold(me.tax),
                gapText
            )
        else
            metrics = string.format(
                "Unranked (0g)  ·  Guild: %s (%s sale%s, %s seller%s)",
                FormatGold(summary.guildGold),
                FormatNumber(summary.guildCount),
                summary.guildCount == 1 and "" or "s",
                FormatNumber(summary.sellerCount),
                summary.sellerCount == 1 and "" or "s"
            )
        end

        local topParts = {}
        local topN = math.min(3, #summary.ranked)
        for idx = 1, topN do
            local r = summary.ranked[idx]
            topParts[#topParts + 1] = string.format("#%d %s (%s)", r.rank, FormatAccountName(r.name), FormatGold(r.gold))
        end
        if #topParts > 0 then
            topLine = "Top " .. tostring(topN) .. ": " .. table.concat(topParts, "  ·  ")
        end
        if not IsNormalStopReason(lib, gr.stopReason) then
            topLine = topLine .. "  |cFF8E58(stopped early)|r"
        elseif gr.isLinked == false and gr.oldestTs then
            topLine = topLine .. string.format("  |cFF8E58(cached since %s)|r", FormatDate(gr.oldestTs))
        end
    end

    return {
        nameLine = nameLine,
        badgeText = badgeText,
        badgeColor = badgeColor,
        metrics = metrics,
        topLine = topLine,
    }
end

local function ApplySalesRankTheme()
    if not boundPanel or not BasaTools or not BasaTools.ApplyBackdropStyle then
        return
    end
    local t = BasaTools.GetTheme and BasaTools.GetTheme() or nil
    local dash = BasaTools.Child(boundPanel, "DashboardPane")
    local kpi = BasaTools.Child(dash, "KpiStrip")
    if kpi then
        for i = 1, 4 do
            local card = BasaTools.Child(kpi, "Card" .. i)
            BasaTools.ApplyBackdropStyle(card, "card", t)
        end
    end
    local copyPane = BasaTools.Child(boundPanel, "CopyPane")
    BasaTools.ApplyBackdropStyle(BasaTools.Child(copyPane, "Backdrop"), "card", t)
end

local function LayoutKpiStrip()
    if not boundPanel then
        return
    end
    local dash = BasaTools.Child(boundPanel, "DashboardPane")
    local kpi = BasaTools.Child(dash, "KpiStrip")
    if not kpi or not kpi.GetWidth then
        return
    end
    local w = kpi:GetWidth()
    if not w or w < 200 then
        local pw = (boundPanel.GetWidth and boundPanel:GetWidth()) or 600
        w = (pw >= 200) and pw or 600
    end
    local gap = 8
    local cardW = math.floor((w - gap * 3) / 4)
    for i = 1, 4 do
        local card = BasaTools.Child(kpi, "Card" .. i)
        if card and card.SetWidth then
            card:SetWidth(math.max(100, cardW))
        end
    end
end

local function RefreshDashboardView()
    if not boundPanel then
        return
    end
    local dash = BasaTools.Child(boundPanel, "DashboardPane")
    local copyPane = BasaTools.Child(boundPanel, "CopyPane")
    local copyBtn = BasaTools.Child(boundPanel, "CopyToggle")
    local status = BasaTools.Child(boundPanel, "Status")

    if dash and dash.SetHidden then dash:SetHidden(copyViewMode) end
    if copyPane and copyPane.SetHidden then copyPane:SetHidden(not copyViewMode) end
    if copyBtn and copyBtn.SetText then
        copyBtn:SetText(copyViewMode and "Dashboard" or "Copy Text")
    end

    if copyViewMode then
        local edit = BasaTools.Child(BasaTools.Child(copyPane, "Backdrop"), "Edit")
        if edit then
            if edit.SetAllowMarkupType and ALLOW_MARKUP_TYPE_COLOR_ONLY then
                edit:SetAllowMarkupType(ALLOW_MARKUP_TYPE_COLOR_ONLY)
            end
            if edit.SetText then
                edit:SetText(lastPlainText or "")
            end
            if edit.SetCursorPosition then
                edit:SetCursorPosition(0)
            end
        end
        return
    end

    LayoutKpiStrip()
    if not lastReport then
        if status and status.SetText then
            status:SetText("Select a period above to scan LibHistoire trader sales history.")
        end
        return
    end

    if status and status.SetText then
        status:SetText(lastReport.statusLine or "")
    end

    local kpi = BasaTools.Child(dash, "KpiStrip")
    if kpi then
        local vals = {
            FormatGold(lastReport.grandMyGold),
            FormatNumber(lastReport.grandMyCount),
            FormatGold(lastReport.grandMyTax),
            string.format("%d / %d", lastReport.guildsWithMySales, #lastReport.cards),
        }
        for i = 1, 4 do
            local card = BasaTools.Child(kpi, "Card" .. i)
            local lbl = BasaTools.Child(card, "Value")
            if lbl and lbl.SetText then
                lbl:SetText(vals[i])
            end
        end
    end

    local list = BasaTools.Child(dash, "GuildList")
    if list and type(ZO_ScrollList_AddDataType) == "function" then
        if not guildListReady then
            ZO_ScrollList_AddDataType(list, 1, "SalesRankGuildRow", 70, function(control, data)
                if BasaTools and BasaTools.ApplyBackdropStyle then
                    BasaTools.ApplyBackdropStyle(BasaTools.Child(control, "BG"), "card")
                end
                local nameLbl = BasaTools.Child(control, "GuildName")
                local badgeLbl = BasaTools.Child(control, "RankBadge")
                local metricsLbl = BasaTools.Child(control, "Metrics")
                local topLbl = BasaTools.Child(control, "TopLine")
                if nameLbl and nameLbl.SetText then nameLbl:SetText(data.nameLine or "") end
                if badgeLbl then
                    if badgeLbl.SetText then badgeLbl:SetText(data.badgeText or "") end
                    if badgeLbl.SetColor and data.badgeColor then
                        badgeLbl:SetColor(data.badgeColor[1], data.badgeColor[2], data.badgeColor[3], 1)
                    end
                end
                if metricsLbl and metricsLbl.SetText then metricsLbl:SetText(data.metrics or "") end
                if topLbl and topLbl.SetText then topLbl:SetText(data.topLine or "") end
            end)
            guildListReady = true
        end
        if BasaTools and BasaTools.CommitScrollList then
            BasaTools.CommitScrollList(list, lastReport.cards, 1, true)
        end
    end
end

function SalesRank.ToggleCopyView()
    copyViewMode = not copyViewMode
    RefreshDashboardView()
end

function SalesRank.BindPanel(panel)
    if panel then
        boundPanel = panel
    end
    if not boundPanel then
        return
    end
    ApplySalesRankTheme()
    if not themeListenerBound and BasaTools and BasaTools.RegisterThemeListener then
        themeListenerBound = true
        BasaTools.RegisterThemeListener(ApplySalesRankTheme)
    end
    RefreshDashboardView()
end

local function RenderFullReport(runState, lib)
    local plainLines = {}
    local prevSink = outputSink
    local captureSink = function(msg, r, g, b)
        local clean = BasaTools and BasaTools.SanitizeMarkup
            and BasaTools.SanitizeMarkup(msg, { stripItemLinks = true, editBoxStrict = false, preserveBrackets = true })
            or tostring(msg or "")
        plainLines[#plainLines + 1] = clean
        if type(prevSink) == "function" then
            prevSink(msg, r, g, b)
        end
    end

    if BasaTools and type(BasaTools.ClearOutput) == "function" and type(outputSink) == "function" then
        BasaTools.ClearOutput()
    end

    local entries = {}
    local grandMyGold = 0
    local grandMyCount = 0
    local grandMyTax = 0
    local guildsWithMySales = 0

    for i = 1, #runState.results do
        local gr = runState.results[i]
        local summary = RankSellers(gr.sellers, runState.playerDisplayName)
        if summary.me then
            grandMyGold = grandMyGold + summary.me.gold
            grandMyCount = grandMyCount + summary.me.count
            grandMyTax = grandMyTax + summary.me.tax
            guildsWithMySales = guildsWithMySales + 1
        end
        entries[#entries + 1] = {
            slot = i,
            result = gr,
            summary = summary,
            myGold = (summary.me and summary.me.gold) or 0,
            guildGold = summary.guildGold,
        }
    end

    -- Show guilds where you had sales first (highest sales first), then active guilds, then no-sales guilds.
    table.sort(entries, function(a, b)
        if a.myGold ~= b.myGold then
            return a.myGold > b.myGold
        end
        if a.guildGold ~= b.guildGold then
            return a.guildGold > b.guildGold
        end
        return a.slot < b.slot
    end)

    local rangeDates = string.format("%s to %s", FormatDate(runState.startTime), FormatDate(runState.endTime - 1))
    local oldSink = outputSink
    outputSink = captureSink

    Emit(
        string.format("SalesRank — %s (%s)", runState.label, rangeDates),
        COL_HEADER[1],
        COL_HEADER[2],
        COL_HEADER[3]
    )
    local displayMe = FormatAccountName(runState.playerDisplayName)
    if displayMe == "" then
        displayMe = "You"
    end
    local totalColor = (grandMyGold > 0) and COL_OK or COL_MUTED
    Emit(
        string.format(
            "Total (%s): %s  ·  %s sale%s  ·  %s tax  (%d/%d guild%s)",
            displayMe,
            FormatGold(grandMyGold),
            FormatNumber(grandMyCount),
            grandMyCount == 1 and "" or "s",
            FormatGold(grandMyTax),
            guildsWithMySales,
            #entries,
            #entries == 1 and "" or "s"
        ),
        totalColor[1],
        totalColor[2],
        totalColor[3]
    )
    Emit("--------------------------------------------------------", COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])

    local cards = {}
    for i = 1, #entries do
        Emit("")
        RenderGuildReport(entries[i].result, entries[i].summary, runState.playerDisplayName, lib)
        cards[#cards + 1] = BuildGuildCardData(entries[i], lib)
    end

    outputSink = oldSink
    lastPlainText = table.concat(plainLines, "\n")
    lastReport = {
        statusLine = string.format("%s  (%s)  ·  %s", runState.label, rangeDates, displayMe),
        grandMyGold = grandMyGold,
        grandMyCount = grandMyCount,
        grandMyTax = grandMyTax,
        guildsWithMySales = guildsWithMySales,
        cards = cards,
    }
    RefreshDashboardView()
end

local function RecordTraderEvent(guildResult, event)
    if type(event) ~= "table" then
        return
    end
    local info = nil
    if type(event.GetEventInfo) == "function" then
        info = event:GetEventInfo()
    elseif type(event.eventInfo) == "table" then
        info = event.eventInfo
    end
    if type(info) ~= "table" or info.isRedacted then
        return
    end

    local itemSoldType = rawget(_G, "GUILD_HISTORY_TRADER_EVENT_ITEM_SOLD")
    if itemSoldType ~= nil and info.eventType ~= nil and info.eventType ~= itemSoldType then
        return
    end

    local seller = info.sellerDisplayName
    if type(seller) ~= "string" or seller == "" then
        return
    end

    local price = tonumber(info.price) or 0
    local tax = tonumber(info.tax) or 0
    local ts = tonumber(info.timestampS) or 0

    if ts > 0 then
        if not guildResult.oldestTs or ts < guildResult.oldestTs then
            guildResult.oldestTs = ts
        end
        if not guildResult.newestTs or ts > guildResult.newestTs then
            guildResult.newestTs = ts
        end
    end

    local key = NormalizeAccountKey(seller)
    if key == "" then
        return
    end
    local rec = guildResult.sellers[key]
    if not rec then
        rec = {
            name = FormatAccountName(seller),
            lower = key,
            gold = 0,
            count = 0,
            tax = 0,
        }
        guildResult.sellers[key] = rec
    end
    rec.gold = rec.gold + price
    rec.count = rec.count + 1
    rec.tax = rec.tax + tax
end

local function StartScan(lib, period)
    local startTime, endTime, label, err = ComputeRange(period)
    if err then
        Emit("SalesRank: " .. err, COL_BAD[1], COL_BAD[2], COL_BAD[3])
        return false
    end

    if type(lib.IsGuildHistorySystemDisabled) == "function" and lib:IsGuildHistorySystemDisabled() then
        Emit("SalesRank: ESO guild history system is currently disabled.", COL_WARN[1], COL_WARN[2], COL_WARN[3])
        return false
    end

    local numGuilds = (type(GetNumGuilds) == "function" and GetNumGuilds()) or 0
    if numGuilds <= 0 then
        Emit("SalesRank: you are not a member of any guilds.", COL_MUTED[1], COL_MUTED[2], COL_MUTED[3])
        return false
    end

    StopActiveProcessors()
    activeRunId = activeRunId + 1
    local myRunId = activeRunId

    local playerDisplayName = (type(GetDisplayName) == "function" and GetDisplayName()) or ""
    local traderCategory = rawget(_G, "GUILD_HISTORY_EVENT_CATEGORY_TRADER")

    local runState = {
        runId = myRunId,
        startTime = startTime,
        endTime = endTime,
        label = label,
        playerDisplayName = playerDisplayName,
        remaining = numGuilds,
        results = {},
    }

    activePeriodKey = (tostring(period or "") == "") and "week" or tostring(period)
    if boundPanel then
        local status = BasaTools.Child(boundPanel, "Status")
        if status and status.SetText then
            status:SetText(string.format("Scanning %d guild(s) for %s...", numGuilds, label))
        end
    end
    Emit(string.format("SalesRank — scanning %d guild(s) for %s…", numGuilds, label), COL_INFO[1], COL_INFO[2], COL_INFO[3])

    local function OnGuildFinished()
        if runState.runId ~= activeRunId then
            return
        end
        runState.remaining = runState.remaining - 1
        if runState.remaining <= 0 then
            activeProcessors = {}
            RenderFullReport(runState, lib)
        end
    end

    for i = 1, numGuilds do
        local guildId = GetGuildId(i)
        local guildName = (type(GetGuildName) == "function" and GetGuildName(guildId)) or ("Guild #" .. tostring(guildId))
        local isLinked = nil
        if type(lib.IsCategoryLinked) == "function" then
            isLinked = lib:IsCategoryLinked(guildId, traderCategory)
        end

        local hasGuildStore = nil
        local tradingHousePriv = rawget(_G, "GUILD_PRIVILEGE_TRADING_HOUSE")
        if type(DoesGuildHavePrivilege) == "function" and tradingHousePriv ~= nil then
            hasGuildStore = DoesGuildHavePrivilege(guildId, tradingHousePriv) and true or false
        end

        local kioskName = nil
        if type(GetGuildOwnedKioskInfo) == "function" then
            local k = GetGuildOwnedKioskInfo(guildId)
            if type(k) == "string" and k ~= "" then
                kioskName = k
            end
        end

        local guildResult = {
            guildId = guildId,
            guildName = guildName,
            isLinked = isLinked,
            hasGuildStore = hasGuildStore,
            kioskName = kioskName,
            sellers = {},
            oldestTs = nil,
            newestTs = nil,
            stopReason = nil,
            errorMsg = nil,
        }
        runState.results[i] = guildResult

        if hasGuildStore == false then
            OnGuildFinished()
        else
            local proc = nil
            if type(lib.CreateGuildHistoryProcessor) == "function" then
                proc = lib:CreateGuildHistoryProcessor(guildId, traderCategory, "BasaToolsSalesRank")
            end

            if not proc or type(proc.StartIteratingTimeRange) ~= "function" then
                guildResult.errorMsg = "No LibHistoire trader cache available for this guild."
                OnGuildFinished()
            else
                activeProcessors[#activeProcessors + 1] = proc
                local started = proc:StartIteratingTimeRange(
                    startTime,
                    endTime,
                    function(event)
                        if runState.runId ~= activeRunId then
                            return
                        end
                        RecordTraderEvent(guildResult, event)
                    end,
                    function(reason)
                        if runState.runId ~= activeRunId then
                            return
                        end
                        guildResult.stopReason = reason
                        OnGuildFinished()
                    end
                )
                if not started then
                    guildResult.errorMsg = "Could not start LibHistoire processor (cache not ready)."
                    OnGuildFinished()
                end
            end
        end
    end

    return true
end

function SalesRank.Run(period)
    local lib = rawget(_G, "LibHistoire")
    if type(lib) ~= "table" then
        Emit("SalesRank: LibHistoire is not loaded.", COL_BAD[1], COL_BAD[2], COL_BAD[3])
        return false
    end
    if type(lib.IsReady) == "function" and not lib:IsReady() then
        if type(lib.OnReady) == "function" then
            Emit("SalesRank: waiting for LibHistoire to initialize…", COL_INFO[1], COL_INFO[2], COL_INFO[3])
            lib:OnReady(function(readyLib)
                StartScan(readyLib or lib, period)
            end)
            return true
        end
        Emit("SalesRank: LibHistoire is not ready yet.", COL_WARN[1], COL_WARN[2], COL_WARN[3])
        return false
    end
    return StartScan(lib, period)
end

function SalesRank.GetHelpEntries()
    return {
        intro = {
            { text = "SalesRank — calculate your guild trader sales total and rank from ESO's native guild history cache via LibHistoire." },
            { text = "Requires LibHistoire v2+. Uses zero SavedVariables storage and queries cached history on demand." },
            { text = "Trading weeks align to ESO's Tuesday kiosk flip (19:00 UTC NA / 14:00 UTC EU)." },
        },
        rows = {
            { action = "This Week", slash = "/salesrank week", effect = "Current trading week sales & rank per guild (default)" },
            { action = "Last Week", slash = "/salesrank lastweek", effect = "Previous completed trading week" },
            { action = "Rolling Window", slash = "/salesrank 7d", effect = "Rolling window: 1d, 7d, 14d, 30d, or any <N>d (1-365)" },
            { action = "Short Alias", slash = "/srank [period]", effect = "Opens the SalesRank tab and runs the requested period" },
        },
    }
end

function SalesRank.GetHelpText()
    local entries = SalesRank.GetHelpEntries()
    local lines = {}
    for i = 1, #entries.intro do
        lines[#lines + 1] = entries.intro[i].text
    end
    lines[#lines + 1] = ""
    for i = 1, #entries.rows do
        local row = entries.rows[i]
        lines[#lines + 1] = string.format("%s  %s  %s", row.action, row.slash, row.effect)
    end
    return table.concat(lines, "\n")
end

local function OnSlash(args)
    local period = string.gsub(tostring(args or ""), "^%s*(.-)%s*$", "%1")
    if BasaTools and type(BasaTools.Show) == "function" and type(BasaTools.SetTab) == "function" and type(BasaTools.RunSalesRank) == "function" then
        BasaTools.Show()
        BasaTools.SetTab("SalesRank")
        BasaTools.RunSalesRank(period)
    else
        SalesRank.Run(period)
    end
end

local function InitSalesRank()
    if SLASH_COMMANDS then
        SLASH_COMMANDS["/salesrank"] = OnSlash
        SLASH_COMMANDS["/srank"] = OnSlash
    end
    GetLogger():Info("loaded")
end

SalesRank._test = {
    FormatNumber = FormatNumber,
    FormatGold = FormatGold,
    NormalizeAccountKey = NormalizeAccountKey,
    FormatAccountName = FormatAccountName,
    GetFlipAnchor = GetFlipAnchor,
    ComputeRange = ComputeRange,
    RankSellers = RankSellers,
    RecordTraderEvent = RecordTraderEvent,
    RenderGuildReport = RenderGuildReport,
    RenderFullReport = RenderFullReport,
    StopActiveProcessors = StopActiveProcessors,
    GetLastReport = function()
        return lastReport
    end,
    GetLastPlainText = function()
        return lastPlainText
    end,
    IsCopyViewMode = function()
        return copyViewMode
    end,
    SetCopyViewMode = function(flag)
        copyViewMode = flag and true or false
    end,
    ClearBoundPanel = function()
        boundPanel = nil
    end,
    SnapshotState = function()
        return {
            outputSink = outputSink,
            activeRunId = activeRunId,
            activeProcessors = activeProcessors,
            lastReport = lastReport,
            lastPlainText = lastPlainText,
            copyViewMode = copyViewMode,
            boundPanel = boundPanel,
            activePeriodKey = activePeriodKey,
        }
    end,
    RestoreState = function(snap)
        outputSink = snap.outputSink
        activeRunId = snap.activeRunId
        activeProcessors = snap.activeProcessors
        lastReport = snap.lastReport
        lastPlainText = snap.lastPlainText
        copyViewMode = snap.copyViewMode or false
        boundPanel = snap.boundPanel
        activePeriodKey = snap.activePeriodKey or "week"
    end,
}

BasaTools = BasaTools or {}
if type(BasaTools.RegisterTab) == "function" then
    BasaTools.RegisterTab({
        id = "SalesRank",
        title = "SalesRank",
        tooltip = "Calculate guild trader sales totals and ranks from LibHistoire.",
        texture = "EsoUI/Art/TradingHouse/tradinghouse_listings_tabicon_up.dds",
        panelTemplate = "BasaToolsSalesRankPanel",
        usesOutput = false,
        fillPanel = true,
        available = function()
            return type(rawget(_G, "LibHistoire")) == "table"
        end,
        onInit = function()
            if type(rawget(_G, "LibHistoire")) == "table" then
                InitSalesRank()
            end
        end,
        buildPanel = function(panel)
            SalesRank.BindPanel(panel)
        end,
        onShown = function(panel)
            SalesRank.BindPanel(panel)
        end,
        onResize = function()
            LayoutKpiStrip()
        end,
    })
end
