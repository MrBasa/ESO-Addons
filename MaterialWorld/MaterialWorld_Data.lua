-- MaterialWorld data layer: compact rows, LibDataEncode persist, day/char keys.
local C = MaterialWorld.C
local S = MaterialWorld._

function MaterialWorld.Child(parent, name)
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

function MaterialWorld.GetLogger()
    if S.logger then
        return S.logger
    end
    local lib = rawget(_G, "LibDebugLogger")
    if type(lib) == "function" then
        S.logger = lib(C.ADDON_NAME)
    elseif type(lib) == "table" and type(lib.Create) == "function" then
        S.logger = lib.Create(C.ADDON_NAME)
    else
        S.logger = {
            Debug = function(_, ...) end,
            Info = function(_, ...) end,
            Warn = function(_, msg, ...)
                if type(d) == "function" then
                    d(C.ADDON_NAME .. ": " .. tostring(msg))
                end
            end,
            Error = function(_, msg, ...)
                if type(d) == "function" then
                    d(C.ADDON_NAME .. " ERROR: " .. tostring(msg))
                end
            end,
        }
    end
    return S.logger
end

function MaterialWorld.GetPanel()
    return S.boundPanel
end

function MaterialWorld.IsPanelVisible()
    return S.boundPanel and S.boundPanel.IsHidden and not S.boundPanel:IsHidden()
end

function MaterialWorld.LogTable()
    if type(S.log) ~= "table" then
        S.log = {}
    end
    return S.log
end

function MaterialWorld.MarkLogDirty()
    S.logDirty = true
    MaterialWorld.ScheduleEncode()
end

function MaterialWorld.ScheduleEncode()
    if not S.saved then
        return
    end
    S.encodeToken = (S.encodeToken or 0) + 1
    local token = S.encodeToken
    local delay = C.ENCODE_DEBOUNCE_MS
    local function apply()
        if token ~= S.encodeToken then
            return
        end
        MaterialWorld.PersistLog()
    end
    if type(zo_callLater) == "function" then
        zo_callLater(apply, delay)
    else
        apply()
    end
end

function MaterialWorld.PersistLog()
    if not S.saved or not S.logDirty then
        return
    end
    local lde = rawget(_G, "LibDataEncode")
    if type(lde) ~= "table" or type(lde.Encode) ~= "function" then
        return
    end
    local encoded = lde.Encode(S.log, true, C.LDE_GLOBAL_DICT)
    S.saved.encoded = encoded
    S.saved.legacyData = nil
    S.logDirty = false
end

function MaterialWorld.LoadLogFromSaved()
    S.log = {}
    if not S.saved then
        return
    end
    -- Only encoded is supported (plain compact import was one-shot / removed).
    S.saved.legacyData = nil
    local encoded = S.saved.encoded
    if type(encoded) ~= "table" or #encoded == 0 then
        return
    end
    local lde = rawget(_G, "LibDataEncode")
    if type(lde) ~= "table" or type(lde.Decode) ~= "function" then
        return
    end
    local data = lde.Decode(encoded, C.LDE_GLOBAL_DICT)
    if type(data) == "table" then
        S.log = data
    end
end

function MaterialWorld.GetAnchorTime()
    local offset = 0
    if TIMED_ACTIVITIES_MANAGER and TIMED_ACTIVITIES_MANAGER.GetTimedActivityTypeTimeRemainingSeconds then
        offset = TIMED_ACTIVITIES_MANAGER:GetTimedActivityTypeTimeRemainingSeconds(TIMED_ACTIVITY_TYPE_WEEKLY) or 0
    end
    if offset == 0 and type(GetTimeUntilNextDailyLoginRewardClaimS) == "function" then
        offset = GetTimeUntilNextDailyLoginRewardClaimS() or 0
    end
    return zo_round((GetTimeStamp() + offset) / 120) * 120
end

function MaterialWorld.PreviousResetTime()
    local intervals = zo_floor((GetTimeStamp() - MaterialWorld.GetAnchorTime()) / C.DAY_LENGTH)
    return MaterialWorld.GetAnchorTime() + intervals * C.DAY_LENGTH
end

function MaterialWorld.CurrentDayKey()
    return tostring(MaterialWorld.PreviousResetTime())
end

function MaterialWorld.FormatDayKey(dayKey)
    local ts = tonumber(dayKey)
    if not ts then
        return tostring(dayKey or "")
    end
    if dayKey == MaterialWorld.CurrentDayKey() then
        if type(GetDateStringFromTimestamp) == "function" then
            return "Today (" .. GetDateStringFromTimestamp(ts) .. ")"
        end
        return "Today"
    end
    if type(GetDateStringFromTimestamp) == "function" then
        return GetDateStringFromTimestamp(ts)
    end
    return tostring(dayKey)
end

function MaterialWorld.CharName()
    if type(GetUnitName) == "function" then
        local name = GetUnitName("player")
        if type(name) == "string" and name ~= "" then
            return name
        end
    end
    return "Unknown"
end

function MaterialWorld.MailKey(mailId)
    if type(Id64ToString) == "function" then
        return Id64ToString(mailId)
    end
    return tostring(mailId)
end

function MaterialWorld.NormalizeSource(source)
    if source == C.SOURCE_WRIT or source == C.SOURCE_HIRELING or source == C.SOURCE_WORLD then
        return source
    end
    return C.SOURCE_HIRELING
end

function MaterialWorld.SourceCode(source)
    return C.SOURCE_CODE[MaterialWorld.NormalizeSource(source)] or "h"
end

function MaterialWorld.SourceFromKey(key)
    if type(key) ~= "string" then
        return C.SOURCE_HIRELING
    end
    local code = string.match(key, "^([who]):")
    return C.SOURCE_FROM_CODE[code] or C.SOURCE_HIRELING
end

function MaterialWorld.ItemIdFromLink(link)
    if type(link) == "string" and link ~= "" and type(GetItemLinkItemId) == "function" then
        local itemId = GetItemLinkItemId(link)
        if itemId and itemId ~= 0 then
            return itemId
        end
    end
    return nil
end

function MaterialWorld.ItemIdFromKey(key)
    if type(key) ~= "string" then
        return nil
    end
    local id = string.match(key, "^[who]:(%d+)$")
    return id and tonumber(id) or nil
end

function MaterialWorld.CompactKey(link, source, itemId)
    if type(itemId) ~= "number" or itemId <= 0 then
        itemId = MaterialWorld.ItemIdFromLink(link)
    end
    if not itemId then
        return nil
    end
    return MaterialWorld.SourceCode(source) .. ":" .. tostring(itemId)
end

function MaterialWorld.KindEnum(kind)
    if type(kind) == "number" then
        return kind
    end
    return C.KIND_FROM_NAME[kind] or C.KIND_MATERIAL
end

function MaterialWorld.KindName(kind)
    if type(kind) == "string" then
        return kind
    end
    return C.KIND_TO_NAME[kind] or "material"
end

-- Zeroed-quality link rebuilt from item id (matches prior stored form).
function MaterialWorld.LinkFromItemId(itemId)
    if type(itemId) ~= "number" or itemId <= 0 then
        return nil
    end
    return string.format("|H0:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h", itemId)
end

function MaterialWorld.RowLink(key, row)
    local itemId = MaterialWorld.ItemIdFromKey(key)
    if itemId then
        return MaterialWorld.LinkFromItemId(itemId)
    end
    return nil
end

function MaterialWorld.SanitizeItemName(name)
    if type(name) ~= "string" or name == "" then
        return name
    end
    local formatted
    if SI_TOOLTIP_ITEM_NAME then
        if type(ZO_CachedStrFormat) == "function" then
            formatted = ZO_CachedStrFormat(SI_TOOLTIP_ITEM_NAME, name)
        elseif type(zo_strformat) == "function" then
            formatted = zo_strformat(SI_TOOLTIP_ITEM_NAME, name)
        end
    elseif type(zo_strformat) == "function" then
        formatted = zo_strformat("<<C:1>>", name)
    end
    if type(formatted) == "string" and formatted ~= "" then
        return formatted
    end
    return string.gsub(name, "%^[A-Za-z]+", "")
end

function MaterialWorld.ItemName(link, fallback)
    local name
    if type(link) == "string" and link ~= "" and type(GetItemLinkName) == "function" then
        name = GetItemLinkName(link)
    end
    if type(name) ~= "string" or name == "" then
        name = fallback
    end
    name = MaterialWorld.SanitizeItemName(name)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return "Item"
end

function MaterialWorld.PriceGold(link)
    if type(link) ~= "string" or link == "" then
        return nil
    end
    local lib = rawget(_G, "LibPrice")
    if type(lib) ~= "table" or type(lib.ItemLinkToPriceGold) ~= "function" then
        return nil
    end
    local source = (S.saved and S.saved.priceSource) or "npc"
    local gold = lib.ItemLinkToPriceGold(link, source)
    if type(gold) ~= "number" then
        gold = lib.ItemLinkToPriceGold(link)
    end
    if type(gold) == "number" then
        return gold
    end
    return nil
end

function MaterialWorld.FormatGold(amount)
    if type(amount) ~= "number" then
        return ""
    end
    local n = zo_round(amount)
    local num = tostring(n)
    if type(ZO_CommaDelimitNumber) == "function" then
        num = ZO_CommaDelimitNumber(n)
    end
    return num .. " |t16:16:EsoUI/Art/currency/currency_gold.dds|t"
end

function MaterialWorld.HexRGB(rgb)
    local function byte(v)
        local n = zo_round((v or 0) * 255)
        if n < 0 then
            n = 0
        elseif n > 255 then
            n = 255
        end
        return n
    end
    return string.format("%02X%02X%02X", byte(rgb[1]), byte(rgb[2]), byte(rgb[3]))
end

function MaterialWorld.ColorGoldText(text, rgb)
    if type(text) ~= "string" or text == "" then
        return ""
    end
    local num, icon = string.match(text, "^([^|]+)(|t.*)$")
    local hex = MaterialWorld.HexRGB(rgb)
    if num and icon then
        return "|c" .. hex .. num .. "|r" .. icon
    end
    return "|c" .. hex .. text .. "|r"
end

function MaterialWorld.EnsureCharBucket(dayKey, charName)
    local log = MaterialWorld.LogTable()
    if not log then
        return nil
    end
    if type(log[dayKey]) ~= "table" then
        log[dayKey] = {}
    end
    local day = log[dayKey]
    if type(day[charName]) ~= "table" then
        day[charName] = {}
    end
    return day[charName]
end

function MaterialWorld.NowMs()
    if type(GetFrameTimeMilliseconds) == "function" then
        return GetFrameTimeMilliseconds()
    end
    return 0
end

function MaterialWorld.AddItem(link, count, name, source, kind, itemId)
    if type(count) ~= "number" or count == 0 then
        return false
    end
    kind = kind or MaterialWorld.ClassifyLink(link, name)
    if not kind then
        return false
    end
    source = MaterialWorld.NormalizeSource(source)
    local key = MaterialWorld.CompactKey(link, source, itemId)
    if not key then
        return false
    end
    local bucket = MaterialWorld.EnsureCharBucket(MaterialWorld.CurrentDayKey(), MaterialWorld.CharName())
    if not bucket then
        return false
    end
    local row = bucket[key]
    if type(row) ~= "table" then
        row = { c = 0, k = MaterialWorld.KindEnum(kind) }
        bucket[key] = row
    end
    row.c = (row.c or 0) + count
    row.k = MaterialWorld.KindEnum(kind)
    MaterialWorld.MarkLogDirty()
    return true
end

-- Dedupe key for writ-source gains. Sealed master writs share a craft-type item id
-- (every blacksmithing sealed writ is 119563), so itemId+count would collapse
-- distinct writs looted seconds apart. Prefer unique id / full link for those.
function MaterialWorld.ItemCreditId(link, name, uniqueId)
    if uniqueId ~= nil then
        return "u:" .. tostring(uniqueId)
    end
    if type(link) == "string" and link ~= "" then
        local itemType = nil
        if type(GetItemLinkItemType) == "function" then
            itemType = GetItemLinkItemType(link)
        end
        if itemType == ITEMTYPE_MASTER_WRIT or MaterialWorld.LooksLikeMasterWritName(name or MaterialWorld.ItemName(link)) then
            return "l:" .. link
        end
    end
    local id = MaterialWorld.ItemIdFromLink(link)
    if id then
        return "i:" .. tostring(id)
    end
    return "n:" .. tostring(MaterialWorld.ItemName(link, name))
end

function MaterialWorld.PruneRecentWritCredit()
    local now = MaterialWorld.NowMs()
    local i = 1
    while i <= #S.recentWritCredit do
        if now - S.recentWritCredit[i].ms > C.WRIT_CREDIT_DEDUPE_MS then
            table.remove(S.recentWritCredit, i)
        else
            i = i + 1
        end
    end
end

function MaterialWorld.AlreadyCreditedWrit(link, count, name, uniqueId)
    MaterialWorld.PruneRecentWritCredit()
    local id = MaterialWorld.ItemCreditId(link, name, uniqueId)
    for i = 1, #S.recentWritCredit do
        local row = S.recentWritCredit[i]
        if row.id == id and row.count == count then
            table.remove(S.recentWritCredit, i)
            return true
        end
    end
    return false
end

function MaterialWorld.NoteWritCredit(link, count, name, uniqueId)
    S.recentWritCredit[#S.recentWritCredit + 1] = {
        id = MaterialWorld.ItemCreditId(link, name, uniqueId),
        count = count,
        ms = MaterialWorld.NowMs(),
    }
end

function MaterialWorld.AddWritItem(link, count, name, itemId, uniqueId)
    if MaterialWorld.AlreadyCreditedWrit(link, count, name, uniqueId) then
        return false
    end
    if MaterialWorld.AddItem(link, count, name, C.SOURCE_WRIT, nil, itemId) then
        MaterialWorld.NoteWritCredit(link, count, name, uniqueId)
        MaterialWorld.NoteBagGain("writ", link, count)
        return true
    end
    return false
end

function MaterialWorld.RefreshIfShown()
    S.refreshToken = (S.refreshToken or 0) + 1
    local token = S.refreshToken
    local function apply()
        if token ~= S.refreshToken then
            return
        end
        if MaterialWorld.IsPanelVisible() then
            MaterialWorld.RefreshReport()
        end
    end
    if type(zo_callLater) == "function" then
        zo_callLater(apply, C.REFRESH_DEBOUNCE_MS)
    else
        apply()
    end
end

function MaterialWorld.PruneOldDays()
    local log = MaterialWorld.LogTable()
    if not log then
        return
    end
    local cutoff = GetTimeStamp() - (C.RETENTION_DAYS * C.DAY_LENGTH)
    local changed = false
    for key in pairs(log) do
        local ts = tonumber(key)
        if ts and ts < cutoff then
            log[key] = nil
            changed = true
        end
    end
    if changed then
        MaterialWorld.MarkLogDirty()
    end
end

function MaterialWorld.SortedDayKeys()
    local log = MaterialWorld.LogTable() or {}
    local keys = {}
    local current = MaterialWorld.CurrentDayKey()
    local seen = false
    for key in pairs(log) do
        keys[#keys + 1] = key
        if key == current then
            seen = true
        end
    end
    if not seen then
        keys[#keys + 1] = current
    end
    table.sort(keys, function(a, b)
        return (tonumber(a) or 0) > (tonumber(b) or 0)
    end)
    local kept = {}
    for i = 1, math.min(#keys, C.RETENTION_DAYS) do
        kept[#kept + 1] = keys[i]
    end
    return kept
end

function MaterialWorld.DayChars(dayKey)
    local log = MaterialWorld.LogTable()
    local day = log and log[dayKey]
    local names = {}
    if type(day) == "table" then
        for name in pairs(day) do
            names[#names + 1] = name
        end
        table.sort(names)
    end
    return names, day
end
