local ADDON_NAME = "PortAuthority"
local DIALOG_NOTE = "PORTAUTHORITY_NOTE_DIALOG"
local DIALOG_HOUSE = "PORTAUTHORITY_HOUSE_DIALOG"
local STAR_TEXTURE = "EsoUI/Art/Collections/Favorite_StarOnly.dds"
local WAYSHRINE_ICON = "EsoUI/Art/Icons/poi/poi_wayshrine_complete.dds"
local HOUSE_ICON = "EsoUI/Art/WorldMap/map_indexIcon_housing_up.dds"
local QUEST_ICON = "EsoUI/Art/Compass/quest_icon_assisted.dds"
local QUEST_OBJECTIVE_KEY = "special:quest_objective"

local LOC_FAV_HEADER_TYPE = 100
local LOC_FAV_ROW_TYPE = 101
local LOC_FAV_ROW_NOTE_TYPE = 102
local LOC_FAV_DIVIDER_TYPE = 103

local PANEL_ROW_TYPE = 1
local PANEL_DIVIDER_TYPE = 2

PortAuthority = PortAuthority or {}

local saved = nil
local lamPanel = nil
local mountedViews = {}
local mountedViewCount = 0
local locationsTypesReady = false
local hooksInstalled = false
local dialogRegistered = false
local pendingQuestTravel = nil
local boundTruncatedTips = {}

local nodesByKey = {}
local nodesByName = {}
local nodesByIndex = {}
local nodesByPOI = {}
local cacheBuilt = false

local function Child(parent, name)
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

local function CommitMixedScrollList(list, entries, resetToTop)
    if not list or type(ZO_ScrollList_Clear) ~= "function" then
        return
    end
    ZO_ScrollList_Clear(list)
    local scrollData = ZO_ScrollList_GetDataList(list)
    for i = 1, #entries do
        local item = entries[i]
        table.insert(scrollData, ZO_ScrollList_CreateDataEntry(item.typeId, item.data))
    end
    ZO_ScrollList_Commit(list)
    if resetToTop ~= false and type(ZO_ScrollList_ResetToTop) == "function" then
        ZO_ScrollList_ResetToTop(list)
    end
end

local function BuildDisplayEntries(ordered, rowTypeFn, dividerType)
    local entries = {}
    local count = #ordered
    if count == 0 then
        return entries
    end
    local questFirst = (count >= 2 and ordered[1].kind == "quest")
    local questLast = (count >= 2 and ordered[count].kind == "quest")
    for i = 1, count do
        if questLast and i == count then
            entries[#entries + 1] = { typeId = dividerType, data = {} }
        end
        local row = ordered[i]
        entries[#entries + 1] = { typeId = rowTypeFn(row), data = row }
        if questFirst and i == 1 then
            entries[#entries + 1] = { typeId = dividerType, data = {} }
        end
    end
    return entries
end

local function BindTruncatedTooltip(label)
    if not label or boundTruncatedTips[label] or not label.SetHandler then
        return
    end
    if label.SetMouseEnabled then
        label:SetMouseEnabled(true)
    end
    label:SetHandler("OnMouseEnter", function(ctrl)
        if ctrl.WasTruncated and ctrl:WasTruncated() and ctrl.GetText then
            local text = ctrl:GetText()
            if type(text) == "string" and text ~= "" and type(ZO_Tooltips_ShowTextTooltip) == "function" then
                ZO_Tooltips_ShowTextTooltip(ctrl, TOP, text)
            end
        end
    end)
    label:SetHandler("OnMouseExit", function()
        if type(ZO_Tooltips_HideTextTooltip) == "function" then
            ZO_Tooltips_HideTextTooltip()
        end
    end)
    boundTruncatedTips[label] = true
end

local function Trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", ""))
end

local function NormalizeOwner(owner)
    local trimmed = Trim(owner)
    if trimmed == "" then
        return nil
    end
    if type(GetDisplayName) == "function" then
        local selfName = GetDisplayName()
        if type(selfName) == "string" and selfName ~= "" and string.lower(trimmed) == string.lower(selfName) then
            return nil
        end
    end
    return trimmed
end

local function SettingsTable()
    if not saved then
        return nil
    end
    if type(saved.settings) ~= "table" then
        saved.settings = {}
    end
    local st = saved.settings
    if st.bypassTravelConfirm == nil then
        st.bypassTravelConfirm = false
    end
    if st.showMapStars == nil then
        st.showMapStars = true
    end
    if st.sortByMostRecent == nil then
        st.sortByMostRecent = false
    end
    if st.enableQuestTravel == nil then
        st.enableQuestTravel = true
    end
    if st.questUseNearestHouse == nil then
        st.questUseNearestHouse = true
    end
    return st
end

local function FavoritesList()
    if not saved then
        return nil
    end
    if type(saved.favorites) ~= "table" then
        saved.favorites = {}
    end
    return saved.favorites
end

local function FormatZoneName(zoneId)
    if type(zoneId) ~= "number" or zoneId <= 0 or type(GetZoneNameById) ~= "function" then
        return ""
    end
    local raw = GetZoneNameById(zoneId)
    if type(raw) ~= "string" or raw == "" then
        return ""
    end
    if type(zo_strformat) == "function" and SI_ZONE_NAME then
        return zo_strformat(SI_ZONE_NAME, raw)
    end
    return raw
end

local function FormatNodeName(rawName)
    if type(rawName) ~= "string" or rawName == "" then
        return ""
    end
    if type(zo_strformat) == "function" and SI_WORLD_MAP_LOCATION_NAME then
        return zo_strformat(SI_WORLD_MAP_LOCATION_NAME, rawName)
    end
    return rawName
end

local function MakeKey(kind, zoneId, rawName, houseId, owner)
    if kind == "house" and type(houseId) == "number" and houseId > 0 then
        local normOwner = NormalizeOwner(owner)
        if normOwner then
            return "house:" .. tostring(houseId) .. ":" .. string.lower(normOwner)
        end
        return "house:" .. tostring(houseId)
    end
    return "ws:" .. tostring(zoneId or 0) .. ":" .. tostring(rawName or "")
end

local function ResolveHouseMetadata(houseId)
    if type(houseId) ~= "number" or houseId <= 0 then
        return nil
    end
    local rawName = ""
    local owned = false
    if type(GetCollectibleIdForHouse) == "function" then
        local collectibleId = GetCollectibleIdForHouse(houseId)
        if collectibleId and collectibleId > 0 then
            if type(GetCollectibleName) == "function" then
                rawName = GetCollectibleName(collectibleId) or ""
            end
            if type(IsCollectibleUnlocked) == "function" then
                owned = IsCollectibleUnlocked(collectibleId) and true or false
            end
        end
    end
    local zoneId = (type(GetHouseFoundInZoneId) == "function" and GetHouseFoundInZoneId(houseId)) or 0
    return {
        houseId = houseId,
        rawName = rawName,
        displayName = FormatNodeName(rawName),
        zoneId = zoneId,
        zoneName = FormatZoneName(zoneId),
        owned = owned,
    }
end

local function RefreshNodeCache()
    nodesByKey = {}
    nodesByName = {}
    nodesByIndex = {}
    nodesByPOI = {}
    if type(GetNumFastTravelNodes) ~= "function" or type(GetFastTravelNodeInfo) ~= "function" then
        cacheBuilt = true
        return
    end
    local count = GetNumFastTravelNodes()
    for i = 1, count do
        local known, rawName, _, _, icon, _, poiType = GetFastTravelNodeInfo(i)
        if type(rawName) == "string" and rawName ~= "" then
            local houseId = (type(GetFastTravelNodeHouseId) == "function" and GetFastTravelNodeHouseId(i)) or 0
            local kind = (houseId > 0 or poiType == POI_TYPE_HOUSE) and "house" or "wayshrine"
            if kind == "wayshrine" and poiType ~= POI_TYPE_WAYSHRINE and poiType ~= nil then
                -- Skip non-wayshrine / non-house fast travel POIs (e.g. dungeons/trials).
            else
                local zoneIndex, poiIndex
                if type(GetFastTravelNodePOIIndicies) == "function" then
                    zoneIndex, poiIndex = GetFastTravelNodePOIIndicies(i)
                end
                local zoneId = (zoneIndex and type(GetZoneId) == "function" and GetZoneId(zoneIndex)) or 0
                if houseId > 0 and zoneId == 0 and type(GetHouseFoundInZoneId) == "function" then
                    zoneId = GetHouseFoundInZoneId(houseId) or 0
                end
                local owned = known and true or false
                if kind == "house" and houseId > 0 and type(GetCollectibleIdForHouse) == "function" and type(IsCollectibleUnlocked) == "function" then
                    local collectibleId = GetCollectibleIdForHouse(houseId)
                    if collectibleId and collectibleId > 0 then
                        owned = IsCollectibleUnlocked(collectibleId) and true or false
                    end
                end
                local key = MakeKey(kind, zoneId, rawName, houseId, nil)
                local entry = {
                    nodeIndex = i,
                    key = key,
                    kind = kind,
                    known = known and true or false,
                    owned = owned,
                    rawName = rawName,
                    displayName = FormatNodeName(rawName),
                    zoneId = zoneId,
                    zoneName = FormatZoneName(zoneId),
                    houseId = houseId,
                    icon = icon,
                    poiType = poiType,
                }
                nodesByKey[key] = entry
                nodesByIndex[i] = entry
                if not nodesByName[rawName] then
                    nodesByName[rawName] = entry
                end
                if zoneIndex and poiIndex then
                    nodesByPOI[tostring(zoneIndex) .. ":" .. tostring(poiIndex)] = entry
                end
            end
        end
    end
    cacheBuilt = true
end

local function EnsureNodeCache()
    if not cacheBuilt then
        RefreshNodeCache()
    end
end

local function ResolveLiveNode(fav)
    if type(fav) ~= "table" then
        return nil
    end
    EnsureNodeCache()
    local owner = NormalizeOwner(fav.owner)
    if owner and fav.kind == "house" and type(fav.houseId) == "number" and fav.houseId > 0 then
        local ownKey = MakeKey("house", fav.zoneId, fav.name, fav.houseId, nil)
        local cached = nodesByKey[ownKey]
        local meta = ResolveHouseMetadata(fav.houseId)
        return {
            nodeIndex = cached and cached.nodeIndex or nil,
            key = MakeKey("house", fav.zoneId, fav.name, fav.houseId, owner),
            kind = "house",
            known = true,
            owned = meta and meta.owned or false,
            owner = owner,
            rawName = (meta and meta.rawName ~= "" and meta.rawName) or (cached and cached.rawName) or fav.name or "",
            displayName = (meta and meta.displayName ~= "" and meta.displayName) or (cached and cached.displayName) or FormatNodeName(fav.name),
            zoneId = (meta and meta.zoneId and meta.zoneId > 0 and meta.zoneId) or (cached and cached.zoneId) or fav.zoneId or 0,
            zoneName = (meta and meta.zoneName ~= "" and meta.zoneName) or (cached and cached.zoneName) or fav.zoneName or "",
            houseId = fav.houseId,
        }
    end
    if fav.key and nodesByKey[fav.key] then
        return nodesByKey[fav.key]
    end
    local key = MakeKey(fav.kind, fav.zoneId, fav.name, fav.houseId, owner)
    if nodesByKey[key] then
        return nodesByKey[key]
    end
    if fav.kind == "house" and type(fav.houseId) == "number" and fav.houseId > 0 then
        local meta = ResolveHouseMetadata(fav.houseId)
        if meta then
            return {
                key = key,
                kind = "house",
                known = meta.owned,
                owned = meta.owned,
                rawName = meta.rawName,
                displayName = meta.displayName,
                zoneId = meta.zoneId,
                zoneName = meta.zoneName,
                houseId = fav.houseId,
            }
        end
    end
    if fav.name and nodesByName[fav.name] then
        return nodesByName[fav.name]
    end
    return nil
end

local function FormatFavoriteTitle(fav, live)
    if fav and (fav.kind == "quest" or fav.key == QUEST_OBJECTIVE_KEY) then
        return "Travel to Quest Objective"
    end
    local zoneName = (live and live.zoneName ~= "" and live.zoneName)
        or (fav.zoneName and fav.zoneName ~= "" and fav.zoneName)
        or FormatZoneName(fav.zoneId)
    local placeName = (live and live.displayName ~= "" and live.displayName)
        or FormatNodeName(fav.name)
        or fav.name
        or "Unknown"
    local owner = NormalizeOwner(fav.owner or (live and live.owner))
    if owner then
        placeName = owner .. "'s " .. placeName
    end
    if zoneName ~= "" then
        return zoneName .. ": " .. placeName
    end
    return placeName
end

local function FormatDisplayNote(fav, kind, live)
    local rawNote = Trim((fav and fav.note) or "")
    local owner = NormalizeOwner(fav and fav.owner)
    if kind == "house" and not owner and (not live or live.owned) then
        local prefix = (fav and fav.jumpOutside) and "(Outside)" or "(Inside)"
        if rawNote ~= "" then
            return prefix .. " " .. rawNote
        end
        return prefix
    end
    return rawNote
end

local function FindFavoriteIndex(key)
    local list = FavoritesList()
    if not list or not key then
        return nil
    end
    for i = 1, #list do
        if list[i].key == key then
            return i
        end
    end
    return nil
end

local function GetFavoriteByKey(key)
    local idx = FindFavoriteIndex(key)
    if idx then
        return FavoritesList()[idx], idx
    end
    return nil, nil
end

local function IsQuestEntry(fav)
    return type(fav) == "table" and (fav.kind == "quest" or fav.key == QUEST_OBJECTIVE_KEY)
end

local function EnsureQuestObjectiveEntry()
    local list = FavoritesList()
    if not list then
        return
    end
    if not FindFavoriteIndex(QUEST_OBJECTIVE_KEY) then
        table.insert(list, 1, {
            key = QUEST_OBJECTIVE_KEY,
            kind = "quest",
        })
    end
end

local function GetAssistedQuestInfo()
    if type(GetNumJournalQuests) ~= "function" or type(GetTrackedIsAssisted) ~= "function" then
        return nil
    end
    local count = GetNumJournalQuests()
    for i = 1, count do
        if GetTrackedIsAssisted(TRACK_TYPE_QUEST, i) then
            local questName = (type(GetJournalQuestInfo) == "function" and GetJournalQuestInfo(i)) or ""
            local zoneName = ""
            if type(GetJournalQuestLocationInfo) == "function" then
                local rawZone = GetJournalQuestLocationInfo(i)
                if type(rawZone) == "string" and rawZone ~= "" then
                    zoneName = (type(zo_strformat) == "function" and SI_ZONE_NAME)
                        and zo_strformat(SI_ZONE_NAME, rawZone)
                        or rawZone
                end
            end
            return {
                questIndex = i,
                questName = questName,
                zoneName = zoneName,
            }
        end
    end
    return nil
end

local function ResolvePinNode(pin)
    if not pin then
        return nil
    end
    EnsureNodeCache()
    if pin.IsFastTravelWayShrine and pin:IsFastTravelWayShrine() then
        local nodeIndex = pin.GetFastTravelNodeIndex and pin:GetFastTravelNodeIndex()
        if nodeIndex and nodesByIndex[nodeIndex] then
            return nodesByIndex[nodeIndex]
        end
    end
    if pin.IsPOI and pin:IsPOI() and pin.GetPOIType then
        local poiType = pin:GetPOIType()
        if poiType == POI_TYPE_WAYSHRINE or poiType == POI_TYPE_HOUSE then
            local zoneIndex = pin.GetPOIZoneIndex and pin:GetPOIZoneIndex()
            local poiIndex = pin.GetPOIIndex and pin:GetPOIIndex()
            if zoneIndex and poiIndex then
                return nodesByPOI[tostring(zoneIndex) .. ":" .. tostring(poiIndex)]
            end
        end
    end
    return nil
end

local function HidePinStar(pin)
    if pin and pin.portAuthorityStar and pin.portAuthorityStar.SetHidden then
        pin.portAuthorityStar:SetHidden(true)
    end
end

local function UpdatePinStar(pin)
    if not pin or not pin.GetControl then
        return
    end
    local st = SettingsTable()
    if not (st and st.showMapStars) then
        HidePinStar(pin)
        return
    end
    local node = ResolvePinNode(pin)
    if not node or not FindFavoriteIndex(node.key) then
        HidePinStar(pin)
        return
    end
    local ctrl = pin:GetControl()
    if not ctrl then
        return
    end
    local star = pin.portAuthorityStar
    if not star then
        if not WINDOW_MANAGER or not WINDOW_MANAGER.CreateControl then
            return
        end
        star = WINDOW_MANAGER:CreateControl(ctrl:GetName() .. "PortAuthorityStar", ctrl, CT_TEXTURE)
        if not star then
            return
        end
        star:SetTexture(STAR_TEXTURE)
        star:SetDimensions(24, 24)
        star:SetAnchor(TOPRIGHT, ctrl, TOPRIGHT, 4, -4)
        if star.SetMouseEnabled then
            star:SetMouseEnabled(false)
        end
        pin.portAuthorityStar = star
    end
    if star.SetDrawTier then
        local tier = (ctrl.GetDrawTier and ctrl:GetDrawTier()) or 0
        if pin.backgroundControl and pin.backgroundControl.GetDrawTier then
            tier = math.max(tier, pin.backgroundControl:GetDrawTier() or 0)
        end
        if DT_HIGH then
            tier = math.max(tier, DT_HIGH)
        end
        star:SetDrawTier(tier)
    end
    if star.SetDrawLayer and DL_OVERLAY then
        star:SetDrawLayer(DL_OVERLAY)
    end
    local baseLevel = math.max((ctrl.GetDrawLevel and ctrl:GetDrawLevel()) or 0, 10)
    if pin.backgroundControl and pin.backgroundControl.GetDrawLevel then
        baseLevel = math.max(baseLevel, pin.backgroundControl:GetDrawLevel() or 0)
    end
    if pin.labelControl and pin.labelControl.GetDrawLevel then
        baseLevel = math.max(baseLevel, pin.labelControl:GetDrawLevel() or 0)
    end
    if star.SetDrawLevel then
        star:SetDrawLevel(baseLevel + 5)
    end
    star:SetHidden(false)
end

function PortAuthority.RefreshVisibleMapPinStars()
    if type(ZO_WorldMap_GetPinManager) ~= "function" then
        return
    end
    local pinManager = ZO_WorldMap_GetPinManager()
    if not pinManager or type(pinManager.GetActiveObjects) ~= "function" then
        return
    end
    local active = pinManager:GetActiveObjects()
    if type(active) ~= "table" then
        return
    end
    for _, pin in pairs(active) do
        UpdatePinStar(pin)
    end
end

local function GetOrderedFavorites()
    local list = FavoritesList() or {}
    local st = SettingsTable()
    local sortByRecent = st and st.sortByMostRecent and true or false
    local showQuest = st and st.enableQuestTravel and true or false
    if showQuest then
        EnsureQuestObjectiveEntry()
    end
    local questInfo = showQuest and GetAssistedQuestInfo() or nil
    local rows = {}
    for i = 1, #list do
        local fav = list[i]
        if IsQuestEntry(fav) then
            if showQuest then
                local subtitle = "(no active quest)"
                if questInfo then
                    if questInfo.zoneName ~= "" and questInfo.questName ~= "" then
                        subtitle = questInfo.zoneName .. ": " .. questInfo.questName
                    elseif questInfo.questName ~= "" then
                        subtitle = questInfo.questName
                    end
                end
                rows[#rows + 1] = {
                    fav = fav,
                    live = nil,
                    questInfo = questInfo,
                    sortByRecent = sortByRecent,
                    lastUsed = tonumber(fav.lastUsed) or 0,
                    title = "Travel to Quest Objective",
                    note = subtitle,
                    displayNote = subtitle,
                    kind = "quest",
                    owner = nil,
                }
            end
        else
            local live = ResolveLiveNode(fav)
            local kind = fav.kind or (live and live.kind) or "wayshrine"
            rows[#rows + 1] = {
                fav = fav,
                live = live,
                sortByRecent = sortByRecent,
                lastUsed = tonumber(fav.lastUsed) or 0,
                title = FormatFavoriteTitle(fav, live),
                note = Trim(fav.note or ""),
                displayNote = FormatDisplayNote(fav, kind, live),
                kind = kind,
                owner = NormalizeOwner(fav.owner),
            }
        end
    end
    local total = #rows
    for i = 1, total do
        rows[i].index = i
        rows[i].total = total
    end
    if sortByRecent then
        table.sort(rows, function(a, b)
            if a.lastUsed ~= b.lastUsed then
                return a.lastUsed > b.lastUsed
            end
            return a.index < b.index
        end)
        for i = 1, total do
            rows[i].index = i
        end
    end
    return rows
end

local function IsLocationFavType(typeId)
    return typeId == LOC_FAV_HEADER_TYPE
        or typeId == LOC_FAV_ROW_TYPE
        or typeId == LOC_FAV_ROW_NOTE_TYPE
        or typeId == LOC_FAV_DIVIDER_TYPE
end

local function ApplyFavoritesToLocationsList(locObj)
    if not locObj or not locObj.list then
        return
    end
    local listCtrl = locObj.list
    if not listCtrl.portAuthorityWidened and listCtrl.ClearAnchors and listCtrl.SetAnchor and locObj.control then
        listCtrl:ClearAnchors()
        listCtrl:SetAnchor(TOPLEFT, locObj.control, TOPLEFT, 4, 0)
        listCtrl:SetAnchor(BOTTOMRIGHT, locObj.control, BOTTOMRIGHT, 0, 0)
        listCtrl.portAuthorityWidened = true
    end
    if not locationsTypesReady and type(ZO_ScrollList_AddDataType) == "function" then
        ZO_ScrollList_AddDataType(listCtrl, LOC_FAV_HEADER_TYPE, "PortAuthority_HeaderRow", 26, function(control, data)
            PortAuthority.SetupLocationHeader(control, data)
        end)
        ZO_ScrollList_AddDataType(listCtrl, LOC_FAV_ROW_TYPE, "PortAuthority_LocationRow", 28, function(control, data)
            PortAuthority.SetupLocationRow(control, data)
        end)
        ZO_ScrollList_AddDataType(listCtrl, LOC_FAV_ROW_NOTE_TYPE, "PortAuthority_LocationNoteRow", 40, function(control, data)
            PortAuthority.SetupLocationRow(control, data)
        end)
        ZO_ScrollList_AddDataType(listCtrl, LOC_FAV_DIVIDER_TYPE, "PortAuthority_DividerRow", 10, function() end)
        locationsTypesReady = true
    end

    local scrollData = ZO_ScrollList_GetDataList(listCtrl)
    if type(scrollData) ~= "table" then
        return
    end

    local remaining = {}
    for i = 1, #scrollData do
        local entry = scrollData[i]
        if entry and not IsLocationFavType(entry.typeId) then
            remaining[#remaining + 1] = entry
        end
    end

    for i = #scrollData, 1, -1 do
        scrollData[i] = nil
    end

    local ordered = GetOrderedFavorites()
    if #ordered > 0 then
        scrollData[#scrollData + 1] = ZO_ScrollList_CreateDataEntry(LOC_FAV_HEADER_TYPE, { text = "Favorite Wayshrines & Houses" })
        local displayEntries = BuildDisplayEntries(ordered, function(row)
            return (row.displayNote ~= "") and LOC_FAV_ROW_NOTE_TYPE or LOC_FAV_ROW_TYPE
        end, LOC_FAV_DIVIDER_TYPE)
        for i = 1, #displayEntries do
            local item = displayEntries[i]
            scrollData[#scrollData + 1] = ZO_ScrollList_CreateDataEntry(item.typeId, item.data)
        end
        scrollData[#scrollData + 1] = ZO_ScrollList_CreateDataEntry(LOC_FAV_DIVIDER_TYPE, {})
    end

    for i = 1, #remaining do
        scrollData[#scrollData + 1] = remaining[i]
    end

    ZO_ScrollList_Commit(listCtrl)
end

function PortAuthority.RefreshLocationsList()
    local locObj = rawget(_G, "WORLD_MAP_LOCATIONS")
    if locObj then
        ApplyFavoritesToLocationsList(locObj)
    end
end

local function NotifyHostRefresh()
    local bt = rawget(_G, "BasaTools")
    if type(bt) == "table" and type(bt.RefreshOptionsTab) == "function" then
        bt.RefreshOptionsTab("PortAuthority")
    end
end

function PortAuthority.RefreshPanelList()
    local ordered = GetOrderedFavorites()
    local st = SettingsTable()
    local sortByRecent = st and st.sortByMostRecent and true or false
    local displayEntries = BuildDisplayEntries(ordered, function()
        return PANEL_ROW_TYPE
    end, PANEL_DIVIDER_TYPE)
    for _, entry in pairs(mountedViews) do
        local listCtrl = entry.listCtrl
        if listCtrl then
            if entry.headerLabel and entry.headerLabel.SetText then
                entry.headerLabel:SetText(string.format("Saved Favorites (%d)", #ordered))
            end
            if entry.sortBadge and entry.sortBadge.SetHidden then
                entry.sortBadge:SetHidden(not sortByRecent)
            end
            if entry.emptyLabel and entry.emptyLabel.SetHidden then
                entry.emptyLabel:SetHidden(#ordered > 0)
            end
            if entry.sortBtn and entry.sortBtn.SetEnabled then
                entry.sortBtn:SetEnabled((not sortByRecent) and (#ordered >= 2))
            end
            if type(ZO_ScrollList_SetHeight) == "function" then
                local containerH = (entry.container and entry.container.GetHeight and entry.container:GetHeight()) or 0
                local h = (listCtrl.GetHeight and listCtrl:GetHeight()) or 0
                if containerH >= 150 then
                    h = math.max(h, containerH - 34)
                elseif h < 120 then
                    h = 326
                end
                ZO_ScrollList_SetHeight(listCtrl, h)
            end
            CommitMixedScrollList(listCtrl, displayEntries, false)
        end
    end
end

local function RefreshAllViews()
    PortAuthority.RefreshVisibleMapPinStars()
    PortAuthority.RefreshLocationsList()
    PortAuthority.RefreshPanelList()
    NotifyHostRefresh()
end

local function SaveFavoriteFromDialog(dialog, includeJumpOutside)
    local data = dialog and dialog.data
    if not data then
        return
    end
    local note = ""
    if type(ZO_Dialogs_GetEditBoxText) == "function" then
        note = Trim(ZO_Dialogs_GetEditBoxText(dialog))
    end
    local jumpOutside = nil
    if includeJumpOutside then
        local selectedBtn = dialog.radioButtonGroup and dialog.radioButtonGroup.GetClickedButton and dialog.radioButtonGroup:GetClickedButton()
        jumpOutside = (selectedBtn and selectedBtn.data) and true or false
    end
    local list = FavoritesList()
    if not list then
        return
    end
    local existing = GetFavoriteByKey(data.key)
    if existing then
        existing.note = note
        if includeJumpOutside then
            existing.jumpOutside = jumpOutside
        end
        if data.zoneName and data.zoneName ~= "" then
            existing.zoneName = data.zoneName
        end
    else
        list[#list + 1] = {
            key = data.key,
            kind = data.kind,
            zoneId = data.zoneId or 0,
            houseId = data.houseId or 0,
            owner = NormalizeOwner(data.owner),
            jumpOutside = jumpOutside,
            name = data.rawName,
            zoneName = data.zoneName or "",
            note = note,
        }
    end
    RefreshAllViews()
end

local function EnsureNoteDialog()
    if dialogRegistered or type(ZO_Dialogs_RegisterCustomDialog) ~= "function" then
        return
    end
    ZO_Dialogs_RegisterCustomDialog(DIALOG_NOTE, {
        canQueue = true,
        title = {
            text = "<<1>>",
        },
        mainText = {
            text = "<<1>>\n\nEnter an optional short note:",
        },
        editBox = {
            maxInputCharacters = 64,
            defaultText = "Optional short note...",
        },
        setup = function(dialog)
            local editBox = dialog and dialog.GetNamedChild and dialog:GetNamedChild("EditBox")
            if editBox and editBox.TakeFocus then
                editBox:TakeFocus()
            end
        end,
        buttons = {
            {
                keybind = "DIALOG_PRIMARY",
                text = SI_DIALOG_CONFIRM,
                callback = function(dialog)
                    SaveFavoriteFromDialog(dialog, false)
                end,
            },
            {
                keybind = "DIALOG_NEGATIVE",
                text = SI_DIALOG_CANCEL,
            },
        },
    })

    ZO_Dialogs_RegisterCustomDialog(DIALOG_HOUSE, {
        canQueue = true,
        title = {
            text = "<<1>>",
        },
        mainText = {
            text = "<<1>>\n\nEnter an optional short note and choose arrival:",
        },
        editBox = {
            maxInputCharacters = 64,
            defaultText = "Optional short note...",
        },
        radioButtons = {
            { text = "Inside", data = false },
            { text = "Outside", data = true },
        },
        setup = function(dialog)
            local editBox = dialog and dialog.GetNamedChild and dialog:GetNamedChild("EditBox")
            if editBox and editBox.TakeFocus then
                editBox:TakeFocus()
            end
        end,
        buttons = {
            {
                keybind = "DIALOG_PRIMARY",
                text = SI_DIALOG_CONFIRM,
                callback = function(dialog)
                    SaveFavoriteFromDialog(dialog, true)
                end,
            },
            {
                keybind = "DIALOG_NEGATIVE",
                text = SI_DIALOG_CANCEL,
            },
        },
    })
    dialogRegistered = true
end

local function ShowAddOrEditDialog(favData)
    EnsureNoteDialog()
    if type(ZO_Dialogs_ShowDialog) ~= "function" then
        return
    end
    local existing = GetFavoriteByKey(favData.key)
    local isEdit = existing ~= nil
    local owner = NormalizeOwner(favData.owner)
    local isOwnHouse = (favData.kind == "house" and not owner)
    local dialogName = isOwnHouse and DIALOG_HOUSE or DIALOG_NOTE
    local titleStr
    if isEdit then
        titleStr = isOwnHouse and "Edit Favorite" or "Edit Favorite Note"
    else
        titleStr = "Add Favorite"
    end
    local labelStr = FormatFavoriteTitle(
        {
            kind = favData.kind,
            zoneId = favData.zoneId,
            houseId = favData.houseId,
            owner = owner,
            name = favData.rawName,
            zoneName = favData.zoneName,
        },
        nil
    )
    local dialog = ZO_Dialogs_ShowDialog(dialogName, favData, {
        titleParams = { titleStr },
        mainTextParams = { labelStr },
        initialEditText = existing and (existing.note or "") or "",
    })
    if isOwnHouse and dialog and dialog.radioButtonPool and dialog.radioButtonGroup and dialog.radioButtonPool.GetActiveObjects then
        local targetOutside = (existing and existing.jumpOutside) and true or false
        for _, rb in pairs(dialog.radioButtonPool:GetActiveObjects()) do
            if (rb.data and true or false) == targetOutside then
                dialog.radioButtonGroup:SetClickedButton(rb)
                break
            end
        end
    end
end

local function RemoveFavoriteByKey(key)
    local list = FavoritesList()
    local idx = FindFavoriteIndex(key)
    if list and idx then
        table.remove(list, idx)
        RefreshAllViews()
    end
end

local function MoveFavorite(key, delta, toEdge)
    local list = FavoritesList()
    if not list or #list < 2 then
        return
    end
    local st = SettingsTable()
    local showQuest = st and st.enableQuestTravel and true or false
    local visibleIndices = {}
    local visPos = nil
    for i = 1, #list do
        local fav = list[i]
        if showQuest or not IsQuestEntry(fav) then
            visibleIndices[#visibleIndices + 1] = i
            if fav.key == key then
                visPos = #visibleIndices
            end
        end
    end
    if not visPos or #visibleIndices < 2 then
        return
    end
    local targetVisPos
    if toEdge then
        targetVisPos = (delta < 0) and 1 or #visibleIndices
    else
        targetVisPos = visPos + delta
    end
    if targetVisPos < 1 then
        targetVisPos = 1
    elseif targetVisPos > #visibleIndices then
        targetVisPos = #visibleIndices
    end
    if targetVisPos == visPos then
        return
    end
    local srcIdx = visibleIndices[visPos]
    local dstIdx = visibleIndices[targetVisPos]
    local item = table.remove(list, srcIdx)
    table.insert(list, dstIdx, item)
    RefreshAllViews()
end

local function SortFavoritesAlphabetically()
    local list = FavoritesList()
    if not list or #list < 2 then
        return
    end
    table.sort(list, function(a, b)
        local la = string.lower(FormatFavoriteTitle(a, ResolveLiveNode(a)))
        local lb = string.lower(FormatFavoriteTitle(b, ResolveLiveNode(b)))
        if la ~= lb then
            return la < lb
        end
        return tostring(a.key or "") < tostring(b.key or "")
    end)
    RefreshAllViews()
end

local function RecordFavoriteUsedByKey(key)
    if not key then
        return
    end
    local fav = GetFavoriteByKey(key)
    if not fav then
        return
    end
    local now = (type(GetTimeStamp) == "function" and GetTimeStamp()) or 0
    if now <= 0 then
        now = (tonumber(fav.lastUsed) or 0) + 1
    end
    fav.lastUsed = now
    local st = SettingsTable()
    if st and st.sortByMostRecent then
        RefreshAllViews()
    end
end

local function CanRecallCheck()
    if type(IsInCampaign) == "function" and IsInCampaign() then
        return false, "Cannot fast-travel while inside an AvA campaign."
    end
    if type(CanLeaveCurrentLocationViaTeleport) == "function" and not CanLeaveCurrentLocationViaTeleport() then
        return false, "Cannot fast-travel from your current location."
    end
    if type(IsUnitDead) == "function" and IsUnitDead("player") then
        return false, "Cannot fast-travel while dead."
    end
    return true, nil
end

local function AlertError(msg)
    if type(ZO_Alert) == "function" and UI_ALERT_CATEGORY_ERROR and SOUNDS then
        ZO_Alert(UI_ALERT_CATEGORY_ERROR, SOUNDS.NEGATIVE_CLICK, msg)
    elseif CHAT_ROUTER and CHAT_ROUTER.AddSystemMessage then
        CHAT_ROUTER:AddSystemMessage("Port Authority: " .. tostring(msg))
    end
end

local function TravelToOtherHouse(houseId, owner)
    local st = SettingsTable()
    local bypass = st and st.bypassTravelConfirm and true or false
    local isAtWayshrine = (type(ZO_Map_GetFastTravelNode) == "function" and ZO_Map_GetFastTravelNode() ~= nil)
    if not isAtWayshrine then
        local ok, reason = CanRecallCheck()
        if not ok then
            AlertError(reason)
            return
        end
    end
    if bypass then
        if type(JumpToSpecificHouse) == "function" then
            JumpToSpecificHouse(owner, houseId, false)
            if SCENE_MANAGER and SCENE_MANAGER.ShowBaseScene then
                SCENE_MANAGER:ShowBaseScene()
            end
        end
    elseif HOUSING_SOCIAL_MANAGER and type(HOUSING_SOCIAL_MANAGER.ShowVisitHouseLinkConfirmationDialog) == "function" then
        HOUSING_SOCIAL_MANAGER:ShowVisitHouseLinkConfirmationDialog(houseId, owner)
    elseif type(ZO_Dialogs_ShowPlatformDialog) == "function" and ZO_HOUSING_LINK_JUMP_CONFIRMATION_DIALOG_NAME then
        ZO_Dialogs_ShowPlatformDialog(ZO_HOUSING_LINK_JUMP_CONFIRMATION_DIALOG_NAME, {
            accountName = owner,
            houseId = houseId,
        }, {
            mainTextParams = { owner },
        })
    end
end

local function TravelToOwnHouse(houseId, rawName, jumpOutside, owned)
    local st = SettingsTable()
    local bypass = st and st.bypassTravelConfirm and true or false
    local isAtWayshrine = (type(ZO_Map_GetFastTravelNode) == "function" and ZO_Map_GetFastTravelNode() ~= nil)
    if not isAtWayshrine then
        local ok, reason = CanRecallCheck()
        if not ok then
            AlertError(reason)
            return
        end
    end
    local outside = jumpOutside and true or false
    if not owned then
        outside = false
    end
    if bypass then
        if type(RequestJumpToHouse) == "function" then
            RequestJumpToHouse(houseId, outside)
            if SCENE_MANAGER and SCENE_MANAGER.ShowBaseScene then
                SCENE_MANAGER:ShowBaseScene()
            end
        end
    else
        if type(ZO_Dialogs_ReleaseDialog) == "function" then
            ZO_Dialogs_ReleaseDialog("FAST_TRAVEL_CONFIRM")
            ZO_Dialogs_ReleaseDialog("RECALL_CONFIRM")
            ZO_Dialogs_ReleaseDialog("TRAVEL_TO_HOUSE_CONFIRM")
        end
        if type(ZO_Dialogs_ShowPlatformDialog) == "function" then
            ZO_Dialogs_ShowPlatformDialog("TRAVEL_TO_HOUSE_CONFIRM", {
                houseId = houseId,
                travelOutside = outside,
            }, {
                mainTextParams = { rawName },
            })
        end
    end
end

local function TravelToWayshrineNode(nodeIndex, rawName)
    if type(GetFastTravelNodeOutboundOnlyInfo) == "function" then
        local isOutboundOnly, errId = GetFastTravelNodeOutboundOnlyInfo(nodeIndex)
        if isOutboundOnly then
            local msg = (type(GetErrorString) == "function" and GetErrorString(errId)) or "Cannot travel to this wayshrine."
            AlertError(msg)
            return
        end
    end

    local st = SettingsTable()
    local bypass = st and st.bypassTravelConfirm and true or false
    local isAtWayshrine = (type(ZO_Map_GetFastTravelNode) == "function" and ZO_Map_GetFastTravelNode() ~= nil)

    if isAtWayshrine then
        if bypass then
            if type(PlaySound) == "function" and SOUNDS and SOUNDS.MAP_WAYSHRINE_TELEPORT then
                PlaySound(SOUNDS.MAP_WAYSHRINE_TELEPORT)
            end
            if type(FastTravelToNode) == "function" then
                FastTravelToNode(nodeIndex)
            end
            if SCENE_MANAGER and SCENE_MANAGER.ShowBaseScene then
                SCENE_MANAGER:ShowBaseScene()
            end
        else
            if type(ZO_Dialogs_ReleaseDialog) == "function" then
                ZO_Dialogs_ReleaseDialog("FAST_TRAVEL_CONFIRM")
                ZO_Dialogs_ReleaseDialog("RECALL_CONFIRM")
                ZO_Dialogs_ReleaseDialog("TRAVEL_TO_HOUSE_CONFIRM")
            end
            if type(ZO_Dialogs_ShowPlatformDialog) == "function" then
                ZO_Dialogs_ShowPlatformDialog("FAST_TRAVEL_CONFIRM", {
                    nodeIndex = nodeIndex,
                }, {
                    mainTextParams = { rawName },
                })
            end
        end
        return
    end

    local ok, reason = CanRecallCheck()
    if not ok then
        AlertError(reason)
        return
    end

    local _, premiumTimeLeft = 0, 0
    if type(GetRecallCooldown) == "function" then
        _, premiumTimeLeft = GetRecallCooldown()
    end
    if (premiumTimeLeft or 0) > 0 then
        if type(ZO_FormatTimeMilliseconds) == "function" and SI_FAST_TRAVEL_RECALL_COOLDOWN and type(zo_strformat) == "function" then
            AlertError(zo_strformat(
                SI_FAST_TRAVEL_RECALL_COOLDOWN,
                rawName,
                ZO_FormatTimeMilliseconds(premiumTimeLeft, TIME_FORMAT_STYLE_DESCRIPTIVE, TIME_FORMAT_PRECISION_SECONDS)
            ))
        else
            AlertError("Fast-travel is on cooldown.")
        end
        return
    end

    if bypass then
        local cost = (type(GetRecallCost) == "function" and GetRecallCost(nodeIndex)) or 0
        if cost > 0 and type(GetRecallCurrency) == "function" and type(GetCurrencyAmount) == "function" then
            local currency = GetRecallCurrency(nodeIndex)
            if cost > GetCurrencyAmount(currency, CURRENCY_LOCATION_CHARACTER) then
                AlertError("Not enough gold to fast-travel.")
                return
            end
        end
        if type(FastTravelToNode) == "function" then
            FastTravelToNode(nodeIndex)
        end
        if SCENE_MANAGER and SCENE_MANAGER.ShowBaseScene then
            SCENE_MANAGER:ShowBaseScene()
        end
    else
        if type(ZO_Dialogs_ReleaseDialog) == "function" then
            ZO_Dialogs_ReleaseDialog("FAST_TRAVEL_CONFIRM")
            ZO_Dialogs_ReleaseDialog("RECALL_CONFIRM")
            ZO_Dialogs_ReleaseDialog("TRAVEL_TO_HOUSE_CONFIRM")
        end
        if type(ZO_Dialogs_ShowPlatformDialog) == "function" then
            ZO_Dialogs_ShowPlatformDialog("RECALL_CONFIRM", {
                nodeIndex = nodeIndex,
            }, {
                mainTextParams = { rawName },
            })
        end
    end
end

local function RestoreMapId(mapId)
    if mapId and type(SetMapToMapId) == "function" and type(GetCurrentMapId) == "function" and GetCurrentMapId() ~= mapId then
        SetMapToMapId(mapId)
    end
end

local function CancelPendingQuestTravel()
    if not pendingQuestTravel then
        return
    end
    local req = pendingQuestTravel
    pendingQuestTravel = nil
    if req.taskId and type(CancelRequestJournalQuestConditionAssistance) == "function" then
        CancelRequestJournalQuestConditionAssistance(req.taskId)
    end
    RestoreMapId(req.prevMapId)
end

local function IsDungeonOrTrialNode(nodeIndex, poiType)
    if poiType == POI_TYPE_GROUP_DUNGEON then
        return true
    end
    if type(GetFastTravelNodePOIIndicies) == "function" and type(GetPOIInstanceType) == "function" then
        local zIdx, pIdx = GetFastTravelNodePOIIndicies(nodeIndex)
        if zIdx and pIdx then
            local instanceType = GetPOIInstanceType(zIdx, pIdx)
            if instanceType == INSTANCE_TYPE_GROUP or instanceType == INSTANCE_TYPE_RAID then
                return true
            end
        end
    end
    if type(GetFastTravelNodeZoneDisplayType) == "function" then
        local zdt = GetFastTravelNodeZoneDisplayType(nodeIndex)
        if zdt == ZONE_DISPLAY_TYPE_DUNGEON or zdt == ZONE_DISPLAY_TYPE_RAID or zdt == ZONE_DISPLAY_TYPE_ENDLESS_DUNGEON then
            return true
        end
    end
    return false
end

local function IsDungeonOrTrialZoneDisplayType(zdt)
    return zdt == ZONE_DISPLAY_TYPE_DUNGEON
        or zdt == ZONE_DISPLAY_TYPE_RAID
        or zdt == ZONE_DISPLAY_TYPE_ENDLESS_DUNGEON
end

local function FindDungeonOrTrialNodeByMapName(rawMapName)
    if type(rawMapName) ~= "string" or rawMapName == "" then
        return nil
    end
    if type(GetNumFastTravelNodes) ~= "function" or type(GetFastTravelNodeInfo) ~= "function" then
        return nil
    end
    local targetLower = string.lower(FormatNodeName(rawMapName))
    local rawLower = string.lower(rawMapName)
    local count = GetNumFastTravelNodes()
    for i = 1, count do
        local known, rawName, _, _, _, _, poiType, _, linkedCollectibleIsLocked = GetFastTravelNodeInfo(i)
        if known and not linkedCollectibleIsLocked and type(rawName) == "string" and rawName ~= "" and IsDungeonOrTrialNode(i, poiType) then
            local outboundOnly = (type(GetFastTravelNodeOutboundOnlyInfo) == "function" and GetFastTravelNodeOutboundOnlyInfo(i)) or false
            if not outboundOnly then
                local nodeLower = string.lower(FormatNodeName(rawName))
                local nodeRawLower = string.lower(rawName)
                local nodeAfterColon = nodeLower:match("^[^:]+:%s*(.+)$")
                if nodeLower == targetLower
                    or nodeRawLower == rawLower
                    or (nodeAfterColon and (nodeAfterColon == targetLower or nodeAfterColon == rawLower)) then
                    return { kind = "dungeon", nodeIndex = i, rawName = rawName }
                end
            end
        end
    end
    return nil
end

local function FindNearestFastTravelNode(targetX, targetY, includeOwnedHouses, allowDungeonMatch)
    if type(GetNumFastTravelNodes) ~= "function" or type(GetFastTravelNodeInfo) ~= "function" then
        return nil
    end
    local best = nil
    local bestDistSq = nil
    local bestDungeon = nil
    local bestDungeonDistSq = nil
    local count = GetNumFastTravelNodes()
    for i = 1, count do
        local known, rawName, nx, ny, _, _, poiType, isLocatedInCurrentMap, linkedCollectibleIsLocked = GetFastTravelNodeInfo(i)
        if isLocatedInCurrentMap and type(nx) == "number" and type(ny) == "number" then
            local dx = nx - targetX
            local dy = ny - targetY
            local distSq = dx * dx + dy * dy
            local houseId = (type(GetFastTravelNodeHouseId) == "function" and GetFastTravelNodeHouseId(i)) or 0
            if houseId > 0 or poiType == POI_TYPE_HOUSE then
                if includeOwnedHouses and houseId > 0 and type(GetCollectibleIdForHouse) == "function" and type(IsCollectibleUnlocked) == "function" then
                    local collectibleId = GetCollectibleIdForHouse(houseId)
                    if collectibleId and collectibleId > 0 and IsCollectibleUnlocked(collectibleId) then
                        if bestDistSq == nil or distSq < bestDistSq then
                            bestDistSq = distSq
                            best = { kind = "house", houseId = houseId, nodeIndex = i, rawName = rawName }
                        end
                    end
                end
            elseif poiType == POI_TYPE_WAYSHRINE and known and not linkedCollectibleIsLocked then
                local outboundOnly = (type(GetFastTravelNodeOutboundOnlyInfo) == "function" and GetFastTravelNodeOutboundOnlyInfo(i)) or false
                if not outboundOnly then
                    if bestDistSq == nil or distSq < bestDistSq then
                        bestDistSq = distSq
                        best = { kind = "wayshrine", nodeIndex = i, rawName = rawName }
                    end
                end
            elseif allowDungeonMatch and known and not linkedCollectibleIsLocked and IsDungeonOrTrialNode(i, poiType) then
                local outboundOnly = (type(GetFastTravelNodeOutboundOnlyInfo) == "function" and GetFastTravelNodeOutboundOnlyInfo(i)) or false
                if not outboundOnly then
                    if bestDungeonDistSq == nil or distSq < bestDungeonDistSq then
                        bestDungeonDistSq = distSq
                        bestDungeon = { kind = "dungeon", nodeIndex = i, rawName = rawName }
                    end
                end
            end
        end
    end
    -- Prefer a direct dungeon/trial instance port when the objective breadcrumb sits on that entrance (within ~2% map width).
    if bestDungeon and bestDungeonDistSq and bestDungeonDistSq <= 0.0004 then
        return bestDungeon
    end
    return best
end

local function OnQuestPositionRequestComplete(_, taskId, _, xLoc, yLoc)
    if not pendingQuestTravel or pendingQuestTravel.taskId ~= taskId then
        return
    end
    local req = pendingQuestTravel
    pendingQuestTravel = nil

    if req.mapId and type(SetMapToMapId) == "function" and type(GetCurrentMapId) == "function" and GetCurrentMapId() ~= req.mapId then
        SetMapToMapId(req.mapId)
    end

    local st = SettingsTable()
    local includeHouses = st and st.questUseNearestHouse and true or false
    local validPos = type(xLoc) == "number" and type(yLoc) == "number" and (xLoc ~= 0 or yLoc ~= 0)
    local best = validPos and FindNearestFastTravelNode(xLoc, yLoc, includeHouses, req.allowDungeonMatch) or nil

    RestoreMapId(req.prevMapId)

    if not validPos then
        AlertError("Could not locate quest objective coordinates on the map.")
        return
    end
    if not best then
        AlertError(includeHouses
            and "No discovered wayshrines or owned houses found in this quest's zone."
            or "No discovered wayshrines found in this quest's zone.")
        return
    end

    RecordFavoriteUsedByKey(QUEST_OBJECTIVE_KEY)
    if best.kind == "house" then
        TravelToOwnHouse(best.houseId, best.rawName, true, true)
    else
        TravelToWayshrineNode(best.nodeIndex, best.rawName)
    end
end

local function TravelToQuestObjective()
    local questInfo = GetAssistedQuestInfo()
    if not questInfo then
        AlertError("No active quest selected.")
        return
    end
    if type(RequestJournalQuestConditionAssistance) ~= "function" then
        AlertError("Quest location assistance is unavailable.")
        return
    end

    CancelPendingQuestTravel()

    local questIndex = questInfo.questIndex
    local prevMapId = (type(GetCurrentMapId) == "function" and GetCurrentMapId()) or nil
    local result = SET_MAP_RESULT_FAILED
    local targetStep = QUEST_MAIN_STEP_INDEX or 1
    local targetCond = 1

    local numSteps = (type(GetJournalQuestNumSteps) == "function" and GetJournalQuestNumSteps(questIndex)) or 0
    for stepIndex = (QUEST_MAIN_STEP_INDEX or 1), numSteps do
        local numConds = (type(GetJournalQuestNumConditions) == "function" and GetJournalQuestNumConditions(questIndex, stepIndex)) or 0
        for conditionIndex = 1, numConds do
            local _, _, isFail, isComplete, _, isVisible = GetJournalQuestConditionValues(questIndex, stepIndex, conditionIndex)
            if (isVisible ~= false) and not isFail and not isComplete then
                result = SetMapToQuestCondition(questIndex, stepIndex, conditionIndex)
                if result ~= SET_MAP_RESULT_FAILED then
                    targetStep = stepIndex
                    targetCond = conditionIndex
                    break
                end
            end
        end
        if result ~= SET_MAP_RESULT_FAILED then
            break
        end
        if type(IsJournalQuestStepEnding) == "function" and IsJournalQuestStepEnding(questIndex, stepIndex) then
            result = SetMapToQuestStepEnding(questIndex, stepIndex)
            if result ~= SET_MAP_RESULT_FAILED then
                targetStep = stepIndex
                targetCond = 1
                break
            end
        end
    end

    if result == SET_MAP_RESULT_FAILED then
        for stepIndex = (QUEST_MAIN_STEP_INDEX or 1), numSteps do
            local numConds = (type(GetJournalQuestNumConditions) == "function" and GetJournalQuestNumConditions(questIndex, stepIndex)) or 0
            for conditionIndex = 1, numConds do
                result = SetMapToQuestCondition(questIndex, stepIndex, conditionIndex)
                if result ~= SET_MAP_RESULT_FAILED then
                    targetStep = stepIndex
                    targetCond = conditionIndex
                    break
                end
            end
            if result ~= SET_MAP_RESULT_FAILED then
                break
            end
        end
    end

    if result == SET_MAP_RESULT_FAILED and type(SetMapToQuestZone) == "function" then
        result = SetMapToQuestZone(questIndex)
        targetStep = QUEST_MAIN_STEP_INDEX or 1
        targetCond = 1
    end

    if result == SET_MAP_RESULT_FAILED then
        RestoreMapId(prevMapId)
        AlertError("Could not locate a map position for the active quest.")
        return
    end

    local origMapContentType = (type(GetMapContentType) == "function" and GetMapContentType()) or nil
    local origMapName = (type(GetMapName) == "function" and GetMapName()) or ""
    local questZdt = (type(GetJournalQuestZoneDisplayType) == "function" and GetJournalQuestZoneDisplayType(questIndex)) or nil
    local isDungeonContext = (origMapContentType == MAP_CONTENT_DUNGEON) or IsDungeonOrTrialZoneDisplayType(questZdt)

    if isDungeonContext then
        local directInstance = FindDungeonOrTrialNodeByMapName(origMapName)
        if directInstance then
            RestoreMapId(prevMapId)
            RecordFavoriteUsedByKey(QUEST_OBJECTIVE_KEY)
            TravelToWayshrineNode(directInstance.nodeIndex, directInstance.rawName)
            return
        end
    end

    local guard = 0
    while type(GetMapType) == "function" and GetMapType() == MAPTYPE_SUBZONE and guard < 5 do
        if type(MapZoomOut) ~= "function" or MapZoomOut() == SET_MAP_RESULT_FAILED then
            break
        end
        guard = guard + 1
    end

    local questMapId = (type(GetCurrentMapId) == "function" and GetCurrentMapId()) or nil
    local taskId = RequestJournalQuestConditionAssistance(questIndex, targetStep, targetCond)
    if not taskId then
        RestoreMapId(prevMapId)
        AlertError("Could not request quest objective coordinates.")
        return
    end

    local req = {
        taskId = taskId,
        questIndex = questIndex,
        prevMapId = prevMapId,
        mapId = questMapId,
        allowDungeonMatch = isDungeonContext,
    }
    pendingQuestTravel = req
    if type(zo_callLater) == "function" then
        zo_callLater(function()
            if pendingQuestTravel == req then
                CancelPendingQuestTravel()
                AlertError("Timed out locating quest objective.")
            end
        end, 2000)
    end
end

local function TravelToFavorite(row, overrideJumpOutside)
    if not row then
        return
    end
    local fav = row.fav
    if IsQuestEntry(fav) or row.kind == "quest" then
        TravelToQuestObjective()
        return
    end
    local owner = NormalizeOwner(fav.owner)
    if owner and (fav.kind == "house" or row.kind == "house") and type(fav.houseId) == "number" and fav.houseId > 0 then
        TravelToOtherHouse(fav.houseId, owner)
        return
    end

    local live = ResolveLiveNode(fav)
    if not live then
        AlertError("Could not find fast-travel node for " .. tostring(row.title) .. ".")
        return
    end

    if live.kind == "house" and live.houseId and live.houseId > 0 then
        local jumpOutside = overrideJumpOutside
        if jumpOutside == nil then
            jumpOutside = (fav and fav.jumpOutside) and true or false
        end
        TravelToOwnHouse(live.houseId, live.rawName, jumpOutside, live.owned)
        return
    end

    if not live.known then
        AlertError("Wayshrine not yet discovered on this character.")
        return
    end

    TravelToWayshrineNode(live.nodeIndex, live.rawName)
end

local function ShowRowContextMenu(ownerCtrl, row)
    if not row or row.kind == "quest" or IsQuestEntry(row.fav) or type(ClearMenu) ~= "function" or type(ShowMenu) ~= "function" then
        return
    end
    local fav = row.fav
    local owner = NormalizeOwner(fav.owner)
    local live = row.live or ResolveLiveNode(fav)
    ClearMenu()
    if row.kind == "house" and not owner and live and live.owned then
        AddCustomMenuItem("Travel Inside House", function()
            TravelToFavorite(row, false)
        end)
        AddCustomMenuItem("Travel Outside House", function()
            TravelToFavorite(row, true)
        end)
    end
    AddCustomMenuItem((row.kind == "house" and not owner) and "Edit Favorite" or "Edit Favorite Note", function()
        ShowAddOrEditDialog({
            key = fav.key,
            kind = row.kind,
            zoneId = fav.zoneId,
            houseId = fav.houseId,
            owner = owner,
            rawName = fav.name,
            zoneName = fav.zoneName,
        })
    end)
    AddCustomMenuItem("Remove from Favorites", function()
        RemoveFavoriteByKey(fav.key)
    end)
    ShowMenu(ownerCtrl)
end

function PortAuthority.SetupLocationHeader(control, data)
    local label = Child(control, "Label")
    if label and label.SetText then
        label:SetText((data and data.text) or "Favorite Wayshrines & Houses")
    end
    local manageBtn = Child(control, "Manage")
    if manageBtn and manageBtn.SetHandler then
        manageBtn:SetHandler("OnClicked", function()
            PortAuthority.OpenSettings()
        end)
        manageBtn:SetHandler("OnMouseEnter", function()
            if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                ZO_Tooltips_ShowTextTooltip(manageBtn, TOP, "Manage Favorites & Settings (/portauth)")
            end
        end)
        manageBtn:SetHandler("OnMouseExit", function()
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
        end)
    end
end

function PortAuthority.SetupLocationRow(control, data)
    local iconCtrl = Child(control, "Icon")
    local highlight = Child(control, "Highlight")
    local label = Child(control, "Label")
    local noteCtrl = Child(control, "Note")
    if highlight and highlight.SetAlpha then
        highlight:SetAlpha(0)
    end
    local live = data.live or ResolveLiveNode(data.fav)
    data.live = live

    local isQuest = (data.kind == "quest")
    local isHouse = (data.kind == "house")
    local owner = data.owner
    local available
    if isQuest then
        available = data.questInfo ~= nil
    else
        available = isHouse or (live and live.known)
    end
    local iconPath = isQuest and QUEST_ICON or (isHouse and HOUSE_ICON or WAYSHRINE_ICON)
    if iconCtrl and iconCtrl.SetTexture then
        iconCtrl:SetTexture(iconPath)
        if iconCtrl.SetDesaturation then
            iconCtrl:SetDesaturation(available and 0 or 1)
        end
        if iconCtrl.SetAlpha then
            iconCtrl:SetAlpha(available and 1 or 0.55)
        end
    end
    if label and label.SetText then
        label:SetText(data.title)
        if label.SetColor then
            if isQuest and available then
                label:SetColor(0.93, 0.86, 0.55, 1)
            elseif available then
                label:SetColor(0.90, 0.90, 0.85, 1)
            else
                label:SetColor(0.55, 0.55, 0.55, 1)
            end
        end
    end
    if noteCtrl and noteCtrl.SetText then
        noteCtrl:SetText(data.displayNote or data.note or "")
    end

    if control.SetHandler then
        control:SetHandler("OnMouseUp", function(_, button, upInside)
            if not upInside then
                return
            end
            if button == MOUSE_BUTTON_INDEX_LEFT then
                if isQuest then
                    TravelToQuestObjective()
                elseif available then
                    TravelToFavorite(data, nil)
                else
                    AlertError("Wayshrine not yet discovered on this character.")
                end
            elseif button == MOUSE_BUTTON_INDEX_RIGHT and not isQuest then
                ShowRowContextMenu(control, data)
            end
        end)
        control:SetHandler("OnMouseEnter", function()
            if highlight and highlight.SetAlpha then
                highlight:SetAlpha(0.10)
            end
            if type(ZO_Tooltips_ShowTextTooltip) ~= "function" then
                return
            end
            local lines = { data.title }
            if isQuest then
                if data.questInfo then
                    lines[#lines + 1] = "Active Quest: " .. (data.displayNote or data.questInfo.questName or "")
                    local st = SettingsTable()
                    if st and st.questUseNearestHouse then
                        lines[#lines + 1] = "Click to travel to the nearest discovered wayshrine or owned house."
                    else
                        lines[#lines + 1] = "Click to travel to the nearest discovered wayshrine."
                    end
                else
                    lines[#lines + 1] = "|cFF8888No active quest selected.|r"
                end
                ZO_Tooltips_ShowTextTooltip(control, LEFT, table.concat(lines, "\n"))
                return
            end
            if (data.displayNote or "") ~= "" then
                lines[#lines + 1] = "Note: " .. data.displayNote
            elseif data.note ~= "" then
                lines[#lines + 1] = "Note: " .. data.note
            end
            if isHouse then
                if owner then
                    lines[#lines + 1] = "Click to visit " .. owner .. "'s house."
                elseif live and live.owned then
                    local arrival = (data.fav and data.fav.jumpOutside) and "outside" or "inside"
                    lines[#lines + 1] = "Click to travel " .. arrival .. " house (free)."
                else
                    lines[#lines + 1] = "Click to preview house."
                end
            elseif not available then
                lines[#lines + 1] = "|cFF8888Not yet discovered on this character.|r"
            else
                local isAtWayshrine = (type(ZO_Map_GetFastTravelNode) == "function" and ZO_Map_GetFastTravelNode() ~= nil)
                if isAtWayshrine then
                    lines[#lines + 1] = "Click to fast-travel (free)."
                elseif live and type(GetRecallCost) == "function" then
                    local cost = GetRecallCost(live.nodeIndex) or 0
                    lines[#lines + 1] = string.format("Click to recall (%d gold).", cost)
                end
            end
            lines[#lines + 1] = "|c99AAAA(Right-click to edit or remove)|r"
            ZO_Tooltips_ShowTextTooltip(control, LEFT, table.concat(lines, "\n"))
        end)
        control:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then
                highlight:SetAlpha(0)
            end
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
        end)
    end
end

function PortAuthority.SetupPanelRow(control, data)
    local moveUpBtn = Child(control, "MoveUp")
    local moveDownBtn = Child(control, "MoveDown")
    local iconCtrl = Child(control, "Icon")
    local highlight = Child(control, "Highlight")
    local titleCtrl = Child(control, "Title")
    local noteCtrl = Child(control, "Note")
    if highlight and highlight.SetAlpha then
        highlight:SetAlpha(0)
    end
    local travelBtn = Child(control, "Travel")
    local editBtn = Child(control, "Edit")
    local removeBtn = Child(control, "Remove")

    local live = (not IsQuestEntry(data.fav)) and (data.live or ResolveLiveNode(data.fav)) or nil
    data.live = live
    local isQuest = (data.kind == "quest")
    local isHouse = (data.kind == "house")
    local owner = data.owner
    local available
    if isQuest then
        available = data.questInfo ~= nil
    else
        available = isHouse or (live and live.known)
    end
    local shownNote = data.displayNote or data.note or ""
    local sortByRecent = data.sortByRecent and true or false
    local canMoveUp = (not sortByRecent) and ((data.index or 1) > 1)
    local canMoveDown = (not sortByRecent) and ((data.index or 1) < (data.total or 1))

    if moveUpBtn then
        if moveUpBtn.SetEnabled then
            moveUpBtn:SetEnabled(canMoveUp)
        end
        if moveUpBtn.SetHandler then
            moveUpBtn:SetHandler("OnClicked", function()
                if data.sortByRecent then
                    return
                end
                local toEdge = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) and true or false
                MoveFavorite(data.fav.key, -1, toEdge)
            end)
            moveUpBtn:SetHandler("OnMouseEnter", function()
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    local tip = data.sortByRecent
                        and "Manual reordering is disabled while 'Order favorites by most-recent usage' is enabled."
                        or "Move up (Shift-click to move to top)"
                    ZO_Tooltips_ShowTextTooltip(moveUpBtn, TOP, tip)
                end
            end)
            moveUpBtn:SetHandler("OnMouseExit", function()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end)
        end
    end
    if moveDownBtn then
        if moveDownBtn.SetEnabled then
            moveDownBtn:SetEnabled(canMoveDown)
        end
        if moveDownBtn.SetHandler then
            moveDownBtn:SetHandler("OnClicked", function()
                if data.sortByRecent then
                    return
                end
                local toEdge = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) and true or false
                MoveFavorite(data.fav.key, 1, toEdge)
            end)
            moveDownBtn:SetHandler("OnMouseEnter", function()
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    local tip = data.sortByRecent
                        and "Manual reordering is disabled while 'Order favorites by most-recent usage' is enabled."
                        or "Move down (Shift-click to move to bottom)"
                    ZO_Tooltips_ShowTextTooltip(moveDownBtn, TOP, tip)
                end
            end)
            moveDownBtn:SetHandler("OnMouseExit", function()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end)
        end
    end

    if iconCtrl and iconCtrl.SetTexture then
        iconCtrl:SetTexture(isQuest and QUEST_ICON or (isHouse and HOUSE_ICON or WAYSHRINE_ICON))
        if iconCtrl.SetDesaturation then
            iconCtrl:SetDesaturation(available and 0 or 1)
        end
    end
    if titleCtrl and titleCtrl.SetText then
        titleCtrl:SetText(data.title)
        if titleCtrl.SetColor then
            if isQuest and available then
                titleCtrl:SetColor(0.93, 0.86, 0.55, 1)
            elseif available then
                titleCtrl:SetColor(0.92, 0.92, 0.88, 1)
            else
                titleCtrl:SetColor(0.55, 0.55, 0.55, 1)
            end
        end
        BindTruncatedTooltip(titleCtrl)
    end
    if control.SetHandler then
        control:SetHandler("OnMouseEnter", function()
            if highlight and highlight.SetAlpha then
                highlight:SetAlpha(0.10)
            end
        end)
        control:SetHandler("OnMouseExit", function()
            if highlight and highlight.SetAlpha then
                highlight:SetAlpha(0)
            end
        end)
        control:SetHandler("OnMouseDoubleClick", function(_, button)
            if button == MOUSE_BUTTON_INDEX_LEFT and available then
                TravelToFavorite(data, nil)
            end
        end)
    end
    if noteCtrl and noteCtrl.SetText then
        if shownNote ~= "" then
            noteCtrl:SetText(shownNote)
            if noteCtrl.SetColor then
                noteCtrl:SetColor(0.75, 0.82, 0.72, 1)
            end
        else
            noteCtrl:SetText("(no note)")
            if noteCtrl.SetColor then
                noteCtrl:SetColor(0.45, 0.48, 0.45, 1)
            end
        end
        BindTruncatedTooltip(noteCtrl)
    end
    if travelBtn then
        if travelBtn.SetEnabled then
            travelBtn:SetEnabled(available and true or false)
        end
        if travelBtn.SetAlpha then
            travelBtn:SetAlpha(available and 1 or 0.45)
        end
        if travelBtn.SetHandler then
            travelBtn:SetHandler("OnClicked", function()
                if not available then
                    return
                end
                TravelToFavorite(data, nil)
            end)
            travelBtn:SetHandler("OnMouseEnter", function()
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    if isQuest then
                        if not available then
                            ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, "No active quest selected.")
                        else
                            local st = SettingsTable()
                            local tip = (st and st.questUseNearestHouse)
                                and "Travel to the nearest discovered wayshrine or owned house for your active quest."
                                or "Travel to the nearest discovered wayshrine for your active quest."
                            ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, tip)
                        end
                    elseif not available then
                        ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, "Not yet discovered on this character.")
                    elseif isHouse and owner then
                        ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, "Visit " .. owner .. "'s house.")
                    elseif isHouse then
                        local arrival = (data.fav and data.fav.jumpOutside) and "outside" or "inside"
                        ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, (live and live.owned) and ("Jump " .. arrival .. " this house (free).") or "Preview this house.")
                    else
                        ZO_Tooltips_ShowTextTooltip(travelBtn, TOP, "Fast-travel to this wayshrine.")
                    end
                end
            end)
            travelBtn:SetHandler("OnMouseExit", function()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end)
        end
    end
    if editBtn then
        if editBtn.SetHidden then
            editBtn:SetHidden(isQuest)
        end
        if not isQuest and editBtn.SetHandler then
            editBtn:SetHandler("OnClicked", function()
                ShowAddOrEditDialog({
                    key = data.fav.key,
                    kind = data.kind,
                    zoneId = data.fav.zoneId,
                    houseId = data.fav.houseId,
                    owner = owner,
                    rawName = data.fav.name,
                    zoneName = data.fav.zoneName,
                })
            end)
            editBtn:SetHandler("OnMouseEnter", function()
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    ZO_Tooltips_ShowTextTooltip(editBtn, TOP, (isHouse and not owner) and "Edit favorite note & arrival" or "Edit note")
                end
            end)
            editBtn:SetHandler("OnMouseExit", function()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end)
        end
    end
    if removeBtn then
        if removeBtn.SetHidden then
            removeBtn:SetHidden(isQuest)
        end
        if not isQuest and removeBtn.SetHandler then
            removeBtn:SetHandler("OnClicked", function()
                RemoveFavoriteByKey(data.fav.key)
            end)
            removeBtn:SetHandler("OnMouseEnter", function()
                if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                    ZO_Tooltips_ShowTextTooltip(removeBtn, TOP, "Remove from favorites")
                end
            end)
            removeBtn:SetHandler("OnMouseExit", function()
                if type(ZO_Tooltips_HideTextTooltip) == "function" then
                    ZO_Tooltips_HideTextTooltip()
                end
            end)
        end
    end
end

local function FindMouseOverTargetPin()
    if WORLD_MAP_MANAGER and type(WORLD_MAP_MANAGER.GetFoundTooltipMouseOverPins) == "function" then
        local pins = WORLD_MAP_MANAGER:GetFoundTooltipMouseOverPins()
        if type(pins) == "table" then
            for i = 1, #pins do
                local node = ResolvePinNode(pins[i])
                if node then
                    return node
                end
            end
        end
    end
    if type(ZO_WorldMap_GetPinManager) == "function" and WINDOW_MANAGER and type(WINDOW_MANAGER.MouseIsOver) == "function" then
        local pinManager = ZO_WorldMap_GetPinManager()
        if pinManager and type(pinManager.GetActiveObjects) == "function" then
            local active = pinManager:GetActiveObjects()
            if type(active) == "table" then
                for _, pin in pairs(active) do
                    local ctrl = pin.GetControl and pin:GetControl()
                    if ctrl and (not ctrl.IsHidden or not ctrl:IsHidden()) and WINDOW_MANAGER:MouseIsOver(ctrl) then
                        local node = ResolvePinNode(pin)
                        if node then
                            return node
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function TryShowMapPinContextMenu()
    if type(IsInGamepadPreferredMode) == "function" and IsInGamepadPreferredMode() then
        return false
    end
    local node = FindMouseOverTargetPin()
    if not node then
        return false
    end
    if type(ClearMenu) ~= "function" or type(ShowMenu) ~= "function" then
        return false
    end

    local fav = GetFavoriteByKey(node.key)
    local label = FormatFavoriteTitle(
        { kind = node.kind, zoneId = node.zoneId, houseId = node.houseId, name = node.rawName, zoneName = node.zoneName },
        node
    )

    ClearMenu()
    if fav then
        AddCustomMenuItem((node.kind == "house" and "Edit Favorite: " or "Edit Favorite Note: ") .. label, function()
            ShowAddOrEditDialog(node)
        end)
        AddCustomMenuItem("Remove from Favorites", function()
            RemoveFavoriteByKey(node.key)
        end)
    else
        AddCustomMenuItem("Add to Favorites: " .. label, function()
            ShowAddOrEditDialog(node)
        end)
    end
    ShowMenu(rawget(_G, "ZO_WorldMapContainer") or rawget(_G, "GuiRoot"))
    return true
end

local function ParseHousingLink(link)
    if type(link) ~= "string" or link == "" or type(ZO_LinkHandler_ParseLink) ~= "function" then
        return nil
    end
    local _, _, linkType, houseIdStr, accountName = ZO_LinkHandler_ParseLink(link)
    if linkType ~= (HOUSING_LINK_TYPE or "housing") then
        return nil
    end
    local houseId = (type(zo_parseUnsignedInteger) == "function" and zo_parseUnsignedInteger(houseIdStr))
        or tonumber(houseIdStr)
    if not houseId or houseId <= 0 then
        return nil
    end
    local owner = NormalizeOwner(accountName)
    local meta = ResolveHouseMetadata(houseId)
    local rawName = (meta and meta.rawName ~= "" and meta.rawName) or ("House #" .. tostring(houseId))
    local zoneId = (meta and meta.zoneId) or 0
    local zoneName = (meta and meta.zoneName) or FormatZoneName(zoneId)
    return {
        key = MakeKey("house", zoneId, rawName, houseId, owner),
        kind = "house",
        zoneId = zoneId,
        zoneName = zoneName,
        houseId = houseId,
        owner = owner,
        rawName = rawName,
    }
end

local function ShowHousingLinkContextMenu(ownerCtrl, linkInfo)
    if not linkInfo or type(ClearMenu) ~= "function" or type(ShowMenu) ~= "function" then
        return false
    end
    local fav = GetFavoriteByKey(linkInfo.key)
    local label = FormatFavoriteTitle(linkInfo, nil)

    ClearMenu()
    AddCustomMenuItem("Visit House: " .. label, function()
        if linkInfo.owner then
            TravelToOtherHouse(linkInfo.houseId, linkInfo.owner)
        elseif HOUSING_SOCIAL_MANAGER and type(HOUSING_SOCIAL_MANAGER.OnHouseLinkClicked) == "function" then
            HOUSING_SOCIAL_MANAGER:OnHouseLinkClicked(nil, linkInfo.houseId, nil)
        end
    end)
    if fav then
        AddCustomMenuItem((not linkInfo.owner and "Edit Favorite: " or "Edit Favorite Note: ") .. label, function()
            ShowAddOrEditDialog(linkInfo)
        end)
        AddCustomMenuItem("Remove from Favorites", function()
            RemoveFavoriteByKey(linkInfo.key)
        end)
    else
        AddCustomMenuItem("Add to Favorites: " .. label, function()
            ShowAddOrEditDialog(linkInfo)
        end)
    end
    ShowMenu(ownerCtrl or rawget(_G, "GuiRoot"))
    return true
end

local function TryHandleHousingLinkRightClick(link, button, control)
    if button ~= MOUSE_BUTTON_INDEX_RIGHT then
        return false
    end
    local linkInfo = ParseHousingLink(link)
    if not linkInfo then
        return false
    end
    return ShowHousingLinkContextMenu(control, linkInfo)
end

local function ExtractLinkAndButton(ctrl, ...)
    local linkInfo, rawLink, button
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" and not linkInfo then
            local parsed = ParseHousingLink(v)
            if parsed then
                linkInfo = parsed
                rawLink = v
            end
        elseif type(v) == "number" and not button then
            button = v
        end
    end
    return linkInfo, rawLink, button, ctrl
end

local function HookGuildHomeLinks()
    local gh = rawget(_G, "GUILD_HOME")
    if type(gh) ~= "table" or type(ZO_PreHookHandler) ~= "function" then
        return
    end
    local boxes = { gh.motd, gh.description }
    for i = 1, #boxes do
        local box = boxes[i]
        local display = box and box.display
        if display and not display.portAuthorityLinkHooked then
            display.portAuthorityLinkHooked = true
            ZO_PreHookHandler(display, "OnLinkClicked", function(ctrl, ...)
                local linkInfo, _, button = ExtractLinkAndButton(ctrl, ...)
                if linkInfo and button == MOUSE_BUTTON_INDEX_RIGHT then
                    return ShowHousingLinkContextMenu(ctrl, linkInfo)
                end
                return false
            end)
            ZO_PreHookHandler(display, "OnLinkMouseUp", function(ctrl, ...)
                local linkInfo, _, button = ExtractLinkAndButton(ctrl, ...)
                if linkInfo and button == MOUSE_BUTTON_INDEX_RIGHT then
                    return ShowHousingLinkContextMenu(ctrl, linkInfo)
                end
                return false
            end)
        end
    end
end

local function InstallHooks()
    if hooksInstalled then
        return
    end
    hooksInstalled = true

    if WORLD_MAP_MANAGER and type(WORLD_MAP_MANAGER.HandleRightMouseClicked) == "function" then
        local origHandleRight = WORLD_MAP_MANAGER.HandleRightMouseClicked
        WORLD_MAP_MANAGER.HandleRightMouseClicked = function(self, ...)
            if TryShowMapPinContextMenu() then
                return true
            end
            return origHandleRight(self, ...)
        end
    end

    if type(ZO_PreHook) == "function" then
        ZO_PreHook("ZO_LinkHandler_OnLinkMouseUp", function(link, button, control)
            return TryHandleHousingLinkRightClick(link, button, control)
        end)
        ZO_PreHook("ZO_LinkHandler_OnLinkClicked", function(link, button, control)
            return TryHandleHousingLinkRightClick(link, button, control)
        end)
    end

    HookGuildHomeLinks()

    if type(SecurePostHook) == "function" then
        if ZO_MapPin then
            SecurePostHook(ZO_MapPin, "SetData", function(pin)
                UpdatePinStar(pin)
            end)
            SecurePostHook(ZO_MapPin, "ClearData", function(pin)
                HidePinStar(pin)
            end)
            SecurePostHook(ZO_MapPin, "Reset", function(pin)
                HidePinStar(pin)
            end)
        end

        local locObj = rawget(_G, "WORLD_MAP_LOCATIONS")
        if locObj and type(locObj.BuildLocationList) == "function" then
            SecurePostHook(locObj, "BuildLocationList", function(self)
                ApplyFavoritesToLocationsList(self)
            end)
        end

        if type(FastTravelToNode) == "function" then
            SecurePostHook("FastTravelToNode", function(nodeIndex)
                EnsureNodeCache()
                local node = nodeIndex and nodesByIndex[nodeIndex]
                if node then
                    RecordFavoriteUsedByKey(node.key)
                end
            end)
        end
        if type(RequestJumpToHouse) == "function" then
            SecurePostHook("RequestJumpToHouse", function(houseId)
                if type(houseId) == "number" and houseId > 0 then
                    RecordFavoriteUsedByKey(MakeKey("house", 0, "", houseId, nil))
                end
            end)
        end
        if type(JumpToSpecificHouse) == "function" then
            SecurePostHook("JumpToSpecificHouse", function(displayName, houseId)
                if type(houseId) == "number" and houseId > 0 then
                    RecordFavoriteUsedByKey(MakeKey("house", 0, "", houseId, displayName))
                end
            end)
        end
    end

    if FOCUSED_QUEST_TRACKER and type(FOCUSED_QUEST_TRACKER.RegisterCallback) == "function" then
        FOCUSED_QUEST_TRACKER:RegisterCallback("QuestTrackerAssistStateChanged", function()
            local st = SettingsTable()
            if st and st.enableQuestTravel then
                PortAuthority.RefreshLocationsList()
                PortAuthority.RefreshPanelList()
            end
        end)
    end
end

local HELP_TEXT = table.concat({
    "Right-click any wayshrine or player house icon on the World Map—or any housing link in Guild MOTD, Guild About Us, Chat, or Mail—to add it to Favorites with an optional short note.",
    "When adding or editing one of your own houses, choose Inside or Outside arrival; the choice appears at the start of the note.",
    "Favorited wayshrines and own houses appear with a gold star badge on the World Map and under 'Favorite Wayshrines & Houses' at the top of the map's Locations tab.",
    "Left-click an entry in Locations (or click the Travel icon below) to travel. Right-click a Locations entry to edit or remove it.",
    "Use the Up/Down arrow buttons to reorder favorites (Shift-click to move to top/bottom), click Sort A-Z, or enable 'Order favorites by most-recent usage' to automatically float recently visited favorites to the top.",
    "Enable 'Travel to Quest Objective' (on by default) to include an uneditable entry that fast-travels to the nearest discovered wayshrine (or special fast-travel spot like The Harborage), ports directly into a Group Dungeon / Trial instance when the objective is inside one, or jumps outside the nearest owned house if closer.",
    "Favorites are saved account-wide; wayshrines not yet discovered on an alt character appear dimmed.",
}, "\n\n")

function PortAuthority.MountFavoritesList(container)
    if not container or mountedViews[container] then
        if container and mountedViews[container] then
            PortAuthority.RefreshPanelList()
        end
        return
    end
    if not WINDOW_MANAGER or type(WINDOW_MANAGER.CreateControlFromVirtual) ~= "function" then
        return
    end
    if container.SetResizeToFitDescendents then
        container:SetResizeToFitDescendents(false)
    end
    mountedViewCount = mountedViewCount + 1
    local baseName = (container.GetName and container:GetName() or "PortAuthorityHost") .. "View" .. tostring(mountedViewCount)
    local view = WINDOW_MANAGER:CreateControlFromVirtual(baseName, container, "PortAuthority_ListView")
    if not view then
        return
    end
    view:ClearAnchors()
    view:SetAnchorFill(container)

    local listCtrl = Child(view, "List")
    local emptyLabel = Child(view, "Empty")
    local sortBtn = Child(view, "SortAlpha")
    local headerLabel = Child(view, "ListHeader")
    local sortBadge = Child(view, "SortBadge")

    if listCtrl and type(ZO_ScrollList_AddDataType) == "function" then
        ZO_ScrollList_AddDataType(listCtrl, PANEL_ROW_TYPE, "PortAuthority_PanelRow", 42, function(control, data)
            PortAuthority.SetupPanelRow(control, data)
        end)
        ZO_ScrollList_AddDataType(listCtrl, PANEL_DIVIDER_TYPE, "PortAuthority_DividerRow", 10, function() end)
    end

    if sortBtn and sortBtn.SetHandler then
        sortBtn:SetHandler("OnClicked", function()
            local cur = SettingsTable()
            if cur and cur.sortByMostRecent then
                return
            end
            SortFavoritesAlphabetically()
        end)
        sortBtn:SetHandler("OnMouseEnter", function()
            if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                local cur = SettingsTable()
                local tip = (cur and cur.sortByMostRecent)
                    and "Disabled while 'Order favorites by most-recent usage' is enabled."
                    or "Sort saved favorites alphabetically (A-Z)."
                ZO_Tooltips_ShowTextTooltip(sortBtn, TOP, tip)
            end
        end)
        sortBtn:SetHandler("OnMouseExit", function()
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
        end)
    end

    mountedViews[container] = {
        container = container,
        view = view,
        listCtrl = listCtrl,
        emptyLabel = emptyLabel,
        sortBtn = sortBtn,
        headerLabel = headerLabel,
        sortBadge = sortBadge,
    }
    if view.SetHandler then
        view:SetHandler("OnEffectivelyShown", function()
            PortAuthority.RefreshPanelList()
        end)
    end
    PortAuthority.RefreshPanelList()
end

function PortAuthority.GetLamOptions()
    return {
        {
            type = "header",
            name = "Travel & Map Settings",
        },
        {
            type = "description",
            text = "Right-click any wayshrine, house pin, or housing link (Chat, Mail, Guild MOTD, or Guild About Us) to add or edit favorites.",
        },
        {
            type = "checkbox",
            name = "Bypass fast-travel confirmation dialog",
            tooltip = "When enabled, clicking a favorite wayshrine or house travels immediately without the confirmation popup (recall gold cost & cooldown checks still apply).",
            getFunc = function()
                local st = SettingsTable()
                return st and st.bypassTravelConfirm and true or false
            end,
            setFunc = function(val)
                local st = SettingsTable()
                if st then
                    st.bypassTravelConfirm = val and true or false
                end
            end,
        },
        {
            type = "checkbox",
            name = "Show favorite star on map icons",
            tooltip = "Display a gold star badge on favorited wayshrine and house pins on the World Map.",
            getFunc = function()
                local st = SettingsTable()
                return st and st.showMapStars and true or false
            end,
            setFunc = function(val)
                local st = SettingsTable()
                if st then
                    st.showMapStars = val and true or false
                    PortAuthority.RefreshVisibleMapPinStars()
                end
            end,
        },
        {
            type = "checkbox",
            name = "Order favorites by most-recent usage",
            tooltip = "Automatically keep your most recently visited favorites at the top of the list. Disabling restores your manual order.",
            getFunc = function()
                local st = SettingsTable()
                return st and st.sortByMostRecent and true or false
            end,
            setFunc = function(val)
                local st = SettingsTable()
                if st then
                    st.sortByMostRecent = val and true or false
                    RefreshAllViews()
                end
            end,
        },
        {
            type = "checkbox",
            name = "Show 'Travel to Quest Objective' in favorites list",
            tooltip = "Include an uneditable 'Travel to Quest Objective' entry in Favorites and the World Map Locations tab that travels to the nearest discovered wayshrine for your active quest.",
            getFunc = function()
                local st = SettingsTable()
                return st and st.enableQuestTravel and true or false
            end,
            setFunc = function(val)
                local st = SettingsTable()
                if st then
                    st.enableQuestTravel = val and true or false
                    RefreshAllViews()
                end
            end,
        },
        {
            type = "checkbox",
            name = "Travel to nearest owned house if closer (outside)",
            tooltip = "When using 'Travel to Quest Objective', jump outside one of your owned houses if it is closer than the nearest discovered wayshrine.",
            disabled = function()
                local st = SettingsTable()
                return not (st and st.enableQuestTravel)
            end,
            getFunc = function()
                local st = SettingsTable()
                return st and st.questUseNearestHouse and true or false
            end,
            setFunc = function(val)
                local st = SettingsTable()
                if st then
                    st.questUseNearestHouse = val and true or false
                end
            end,
        },
        {
            type = "header",
            name = "Favorites",
        },
        {
            type = "custom",
            reference = "PortAuthorityLamListHost",
            width = "full",
            height = 360,
            fillRemaining = true,
            mountFunc = PortAuthority.MountFavoritesList,
            refreshFunc = function()
                PortAuthority.RefreshPanelList()
            end,
        },
        {
            type = "submenu",
            name = "How to Use",
            controls = {
                {
                    type = "description",
                    text = HELP_TEXT,
                },
            },
        },
    }
end

function PortAuthority.OpenSettings()
    local lam = rawget(_G, "LibAddonMenu2")
    if lam and lamPanel and type(lam.OpenToPanel) == "function" then
        lam:OpenToPanel(lamPanel)
    end
end

local function SizeLamHostControl(host, targetHeight)
    if not host then
        return
    end
    local h = targetHeight or 360
    local minW, _, maxW = 0, 0, 0
    if host.GetDimensionConstraints then
        minW, _, maxW = host:GetDimensionConstraints()
    end
    local curW = (host.GetWidth and host:GetWidth()) or 0
    local w = math.max(minW or 0, maxW or 0, curW or 0)
    if w <= 0 then
        local parent = host.GetParent and host:GetParent()
        local pw = (parent and parent.GetWidth and parent:GetWidth()) or 0
        w = (pw > 60) and (pw - 60) or 510
    end
    if host.SetResizeToFitDescendents then
        host:SetResizeToFitDescendents(false)
    end
    if host.SetDimensionConstraints then
        host:SetDimensionConstraints(w, h, w, h)
    end
    if host.SetDimensions then
        host:SetDimensions(w, h)
    else
        if host.SetWidth then
            host:SetWidth(w)
        end
        if host.SetHeight then
            host:SetHeight(h)
        end
    end
end

local function RegisterLamPanel()
    local lam = rawget(_G, "LibAddonMenu2")
    if not lam or type(lam.RegisterAddonPanel) ~= "function" then
        return
    end
    lamPanel = lam:RegisterAddonPanel("PortAuthoritySettingsPanel", {
        type = "panel",
        name = "Port Authority",
        displayName = "Port Authority",
        author = "MrBasa",
        version = "1.0.0",
        slashCommand = "/portauth",
        website = "https://github.com/MrBasa/ESO-Addons",
        feedback = "https://github.com/MrBasa/ESO-Addons/issues",
        donation = "https://ko-fi.com/mrbasa",
        registerForRefresh = true,
        registerForDefaults = false,
    })
    lam:RegisterOptionControls("PortAuthoritySettingsPanel", PortAuthority.GetLamOptions())
    if CALLBACK_MANAGER and type(CALLBACK_MANAGER.RegisterCallback) == "function" then
        CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", function(panel)
            if panel ~= lamPanel then
                return
            end
            local host = rawget(_G, "PortAuthorityLamListHost")
            if host then
                SizeLamHostControl(host, 360)
                PortAuthority.MountFavoritesList(host)
                if panel and panel.container and type(ZO_Scroll_UpdateScrollBar) == "function" then
                    ZO_Scroll_UpdateScrollBar(panel.container)
                end
                if type(zo_callLater) == "function" then
                    zo_callLater(function()
                        SizeLamHostControl(host, 360)
                        PortAuthority.RefreshPanelList()
                        if panel and panel.container and type(ZO_Scroll_UpdateScrollBar) == "function" then
                            ZO_Scroll_UpdateScrollBar(panel.container)
                        end
                    end, 50)
                end
            end
        end)
    end
end

function PortAuthority.Initialize(savedVars)
    saved = savedVars
    SettingsTable()
    FavoritesList()
    if SettingsTable().enableQuestTravel then
        EnsureQuestObjectiveEntry()
    end
    RegisterLamPanel()

    if SLASH_COMMANDS then
        SLASH_COMMANDS["/portauthority"] = PortAuthority.OpenSettings
        SLASH_COMMANDS["/portauth"] = PortAuthority.OpenSettings
    end

    local evTag = ADDON_NAME
    EVENT_MANAGER:RegisterForEvent(evTag, EVENT_PLAYER_ACTIVATED, function()
        RefreshNodeCache()
        InstallHooks()
        RefreshAllViews()
    end)
    if EVENT_FAST_TRAVEL_NETWORK_UPDATED then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_FAST_TRAVEL_NETWORK_UPDATED, function()
            RefreshNodeCache()
            RefreshAllViews()
        end)
    end
    if EVENT_COLLECTIBLE_UPDATED then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_COLLECTIBLE_UPDATED, function()
            RefreshNodeCache()
            RefreshAllViews()
        end)
    end
    if EVENT_QUEST_POSITION_REQUEST_COMPLETE then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_QUEST_POSITION_REQUEST_COMPLETE, OnQuestPositionRequestComplete)
    end
    local function OnQuestListChanged()
        if SettingsTable().enableQuestTravel then
            PortAuthority.RefreshLocationsList()
            PortAuthority.RefreshPanelList()
        end
    end
    if EVENT_QUEST_ADDED then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_QUEST_ADDED, OnQuestListChanged)
    end
    if EVENT_QUEST_REMOVED then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_QUEST_REMOVED, OnQuestListChanged)
    end
    if EVENT_QUEST_ADVANCED then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_QUEST_ADVANCED, OnQuestListChanged)
    end
    if EVENT_QUEST_COMPLETE then
        EVENT_MANAGER:RegisterForEvent(evTag, EVENT_QUEST_COMPLETE, OnQuestListChanged)
    end
end

PortAuthority._test = {
    MakeKey = MakeKey,
    NormalizeOwner = NormalizeOwner,
    FormatFavoriteTitle = FormatFavoriteTitle,
    FormatDisplayNote = FormatDisplayNote,
    ParseHousingLink = ParseHousingLink,
    GetOrderedFavorites = GetOrderedFavorites,
    FindFavoriteIndex = FindFavoriteIndex,
    GetFavoriteByKey = GetFavoriteByKey,
    MoveFavorite = MoveFavorite,
    SortFavoritesAlphabetically = SortFavoritesAlphabetically,
    RecordFavoriteUsedByKey = RecordFavoriteUsedByKey,
    RemoveFavoriteByKey = RemoveFavoriteByKey,
    FindNearestFastTravelNode = FindNearestFastTravelNode,
    IsDungeonOrTrialNode = IsDungeonOrTrialNode,
    EnsureQuestObjectiveEntry = EnsureQuestObjectiveEntry,
    RefreshNodeCache = RefreshNodeCache,
    SettingsTable = SettingsTable,
    FavoritesList = FavoritesList,
    SaveFavoriteFromDialog = SaveFavoriteFromDialog,
    ResolveLiveNode = ResolveLiveNode,
    ExtractLinkAndButton = ExtractLinkAndButton,
    TryHandleHousingLinkRightClick = TryHandleHousingLinkRightClick,
    FindDungeonOrTrialNodeByMapName = FindDungeonOrTrialNodeByMapName,
    TravelToQuestObjective = TravelToQuestObjective,
    OnQuestPositionRequestComplete = OnQuestPositionRequestComplete,
    CancelPendingQuestTravel = CancelPendingQuestTravel,
    GetPendingQuestTravel = function()
        return pendingQuestTravel
    end,
    CanRecallCheck = CanRecallCheck,
    TravelToWayshrineNode = TravelToWayshrineNode,
    TravelToOwnHouse = TravelToOwnHouse,
    TravelToOtherHouse = TravelToOtherHouse,
    TravelToFavorite = TravelToFavorite,
    BuildDisplayEntries = BuildDisplayEntries,
    SizeLamHostControl = SizeLamHostControl,
    ApplyFavoritesToLocationsList = ApplyFavoritesToLocationsList,
    UpdatePinStar = UpdatePinStar,
    HidePinStar = HidePinStar,
    TryShowMapPinContextMenu = TryShowMapPinContextMenu,
    GetSaved = function()
        return saved
    end,
    SetSaved = function(s)
        saved = s
    end,
    GetQuestObjectiveKey = function()
        return QUEST_OBJECTIVE_KEY
    end,
    ResetCache = function()
        nodesByKey = {}
        nodesByName = {}
        nodesByIndex = {}
        nodesByPOI = {}
        cacheBuilt = false
    end,
    SnapshotState = function()
        return {
            saved = saved,
            pendingQuestTravel = pendingQuestTravel,
            nodesByKey = nodesByKey,
            nodesByName = nodesByName,
            nodesByIndex = nodesByIndex,
            nodesByPOI = nodesByPOI,
            cacheBuilt = cacheBuilt,
            locationsTypesReady = locationsTypesReady,
            mountedViews = mountedViews,
            mountedViewCount = mountedViewCount,
        }
    end,
    RestoreState = function(snap)
        saved = snap.saved
        pendingQuestTravel = snap.pendingQuestTravel
        nodesByKey = snap.nodesByKey
        nodesByName = snap.nodesByName
        nodesByIndex = snap.nodesByIndex
        nodesByPOI = snap.nodesByPOI
        cacheBuilt = snap.cacheBuilt
        locationsTypesReady = snap.locationsTypesReady
        mountedViews = snap.mountedViews
        mountedViewCount = snap.mountedViewCount
    end,
}

if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, function(_, addonName)
        if addonName ~= ADDON_NAME then
            return
        end
        EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)

        local defaults = {
            favorites = {},
            settings = {
                bypassTravelConfirm = false,
                showMapStars = true,
                sortByMostRecent = false,
                enableQuestTravel = true,
                questUseNearestHouse = true,
            },
        }
        local profile = nil
        if type(GetWorldName) == "function" then
            local world = GetWorldName()
            if type(world) == "string" and world ~= "" then
                profile = world
            end
        end
        local displayName = nil
        if type(GetDisplayName) == "function" then
            local name = GetDisplayName()
            if type(name) == "string" and name ~= "" then
                displayName = name
            end
        end
        local sv
        if ZO_SavedVars and type(ZO_SavedVars.NewAccountWide) == "function" and type(GetDisplayName) == "function" then
            sv = ZO_SavedVars:NewAccountWide("PortAuthoritySaved", 1, nil, defaults, profile, displayName)
        else
            sv = defaults
        end
        PortAuthority.Initialize(sv)
    end)
end
