local ADDON_NAME = "DungeonDash"
local TICK_EVENT = ADDON_NAME .. "Tick"
local ARMED_TICK_EVENT = ADDON_NAME .. "ArmedTick"
local EVENT_TAG = ADDON_NAME
local STATE_IDLE = "IDLE"
local STATE_ARMED = "ARMED"
local STATE_RUNNING = "RUNNING"
local STATE_FINISHED = "FINISHED"

local COL_GREEN = { 0.15, 0.95, 0.25 }
local COL_YELLOW = { 1.00, 0.85, 0.15 }
local COL_RED = { 1.00, 0.25, 0.25 }

local SOUND_START_KEY = "BATTLEGROUND_FINAL_ROUND_STARTING"
local SOUND_WARNING_KEY = "BATTLEGROUND_ONE_MINUTE_WARNING"
local SOUND_EXPIRED_KEY = "BATTLEGROUND_COUNTDOWN_FINISH"

local TICK_MS_NORMAL = 200

local TEX_CHECK = "EsoUI/Art/Buttons/accept_up.dds"
local TEX_CROSS = "EsoUI/Art/Buttons/decline_up.dds"

DungeonDash = DungeonDash or {}
local saved = nil
local lamPanel = nil
local hudFragment = nil
local tickRegistered = false
local armedPollRegistered = false
local achievementCache = {}
local generalMinutesText = ""
local previewActive = false

local pulseState = {
    active = false,
    r = 1,
    g = 0.85,
    b = 0.15,
    durationMs = 2000,
    lastDurationMs = 2000,
    nativeTimeline = nil,
    nativeAnims = nil,
    nativePlaying = false,
}

local state = {
    mode = STATE_IDLE,
    zoneId = 0,
    zoneName = "",
    difficulty = 0,
    isTrial = false,
    isGeneral = false,
    limitMinutes = nil,
    limitSource = "None",
    achievementId = nil,
    achievementLink = nil,
    achievementCompleted = false,
    startTimeS = nil,
    endTimeS = nil,
    stopped = false,
    warned = false,
    expiredSoundPlayed = false,
}

local function L()
    return DungeonDash.L or {}
end

local function Child(parent, name)
    if parent and parent.GetNamedChild then
        return parent:GetNamedChild(name)
    end
    return nil
end

local function SetControlHidden(control, hidden)
    if control and control.SetHidden then
        control:SetHidden(hidden and true or false)
    end
end

local function ChatSystem(msg)
    if CHAT_ROUTER and type(CHAT_ROUTER.AddSystemMessage) == "function" then
        CHAT_ROUTER:AddSystemMessage(msg)
    elseif type(d) == "function" then
        d(msg)
    end
end

local function NormalizeThreshold(val)
    local n = tonumber(val)
    if not n then
        return 20
    end
    local stepped = math.floor((n + 2.5) / 5) * 5
    if stepped < 0 then
        stepped = 0
    elseif stepped > 50 then
        stepped = 50
    end
    return stepped
end

local function SRTable()
    if not saved then
        return nil
    end
    local sr = saved
    if sr.enabled == nil then
        sr.enabled = true
    end
    if sr.incompleteOnly == nil then
        sr.incompleteOnly = true
    end
    if sr.lockHud == nil then
        sr.lockHud = false
    end
    if sr.enableSounds == nil then
        sr.enableSounds = true
    end
    if sr.enableStartSound == nil then
        sr.enableStartSound = sr.enableSounds and true or false
    end
    if sr.enableWarningSound == nil then
        sr.enableWarningSound = sr.enableSounds and true or false
    end
    if sr.enableExpiredSound == nil then
        sr.enableExpiredSound = sr.enableSounds and true or false
    end
    if sr.enablePulse == nil then
        sr.enablePulse = true
    end
    sr.warningThreshold = NormalizeThreshold(sr.warningThreshold)
    if type(sr.hudAlpha) ~= "number" then
        sr.hudAlpha = 0.95
    end
    if sr.hudAlpha < 0.2 then
        sr.hudAlpha = 0.2
    elseif sr.hudAlpha > 1.0 then
        sr.hudAlpha = 1.0
    end
    if type(sr.hudPos) ~= "table" then
        sr.hudPos = { x = 400, y = 120 }
    end
    return sr
end

local function GetHud()
    return rawget(_G, "DungeonDashHud")
end

local function FormatTimeMMSS(totalSeconds)
    local s = math.floor(math.abs(totalSeconds) + 0.5)
    local mins = math.floor(s / 60)
    local secs = s % 60
    return string.format("%02d:%02d", mins, secs)
end

local function FormatMinutesLabel(minutes)
    if type(minutes) ~= "number" then
        return L().STATUS_NONE or "None"
    end
    return FormatTimeMMSS(minutes * 60)
end

local function Lerp(a, b, t)
    return a + (b - a) * t
end

local function CountdownColor(remainingS, totalS, warnFrac)
    if remainingS <= 0 or totalS <= 0 then
        return COL_RED[1], COL_RED[2], COL_RED[3]
    end
    local frac = remainingS / totalS
    if frac > 1 then
        frac = 1
    end
    if not warnFrac or warnFrac <= 0 then
        local t = 1 - frac
        return Lerp(COL_GREEN[1], COL_RED[1], t), Lerp(COL_GREEN[2], COL_RED[2], t), Lerp(COL_GREEN[3], COL_RED[3], t)
    end
    if frac >= warnFrac then
        local t = (1 - frac) / (1 - warnFrac)
        return Lerp(COL_GREEN[1], COL_YELLOW[1], t), Lerp(COL_GREEN[2], COL_YELLOW[2], t), Lerp(COL_GREEN[3], COL_YELLOW[3], t)
    end
    local t = (warnFrac - frac) / warnFrac
    return Lerp(COL_YELLOW[1], COL_RED[1], t), Lerp(COL_YELLOW[2], COL_RED[2], t), Lerp(COL_YELLOW[3], COL_RED[3], t)
end

local function StopTick()
    if tickRegistered and EVENT_MANAGER and EVENT_MANAGER.UnregisterForUpdate then
        EVENT_MANAGER:UnregisterForUpdate(TICK_EVENT)
        tickRegistered = false
    end
end

local function StopArmedPoll()
    if armedPollRegistered and EVENT_MANAGER and EVENT_MANAGER.UnregisterForUpdate then
        EVENT_MANAGER:UnregisterForUpdate(ARMED_TICK_EVENT)
        armedPollRegistered = false
    end
end

local function NormalizeText(text)
    if DungeonDash.Catalog and DungeonDash.Catalog.NormalizeName then
        return DungeonDash.Catalog.NormalizeName(text)
    end
    if type(text) ~= "string" then
        return ""
    end
    return string.lower(text)
end

local function ContainsAny(haystack, needles)
    if type(needles) ~= "table" then
        return false
    end
    for i = 1, #needles do
        local needle = needles[i]
        if type(needle) == "string" and needle ~= "" and string.find(haystack, needle, 1, true) then
            return true
        end
    end
    return false
end

local function MatchesSpeedrunDescription(descLower, normZone, limitStr)
    if descLower == "" or not string.find(descLower, normZone, 1, true) then
        return false, false
    end
    local timeKeywords = L().ACHIEVEMENT_TIME_KEYWORDS or { "minute" }
    local excludeKeywords = L().ACHIEVEMENT_EXCLUDE_KEYWORDS or { "without dying", "without suffering a death" }
    if not ContainsAny(descLower, timeKeywords) or ContainsAny(descLower, excludeKeywords) then
        return false, false
    end
    local exactLimit = limitStr ~= nil and string.find(descLower, limitStr, 1, true) ~= nil
    return true, exactLimit
end

local function LookupSpeedrunAchievementId(zoneName, limitMinutes)
    local normZone = NormalizeText(zoneName)
    if normZone == "" then
        return nil
    end
    local limitStr = type(limitMinutes) == "number" and tostring(math.floor(limitMinutes + 0.5)) or nil
    local cacheKey = normZone .. ":" .. (limitStr or "")
    local cached = achievementCache[cacheKey]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    if type(GetNumAchievementCategories) ~= "function"
        or type(GetAchievementCategoryInfo) ~= "function"
        or type(GetAchievementId) ~= "function"
        or type(GetAchievementInfo) ~= "function"
    then
        achievementCache[cacheKey] = false
        return nil
    end

    local fallbackId = nil
    local numCats = GetNumAchievementCategories() or 0
    for topIdx = 1, numCats do
        local _, numSubCats, numTopAchs = GetAchievementCategoryInfo(topIdx)
        for achIdx = 1, (numTopAchs or 0) do
            local achId = GetAchievementId(topIdx, nil, achIdx)
            if achId and achId > 0 then
                local _, desc = GetAchievementInfo(achId)
                local ok, exact = MatchesSpeedrunDescription(NormalizeText(desc), normZone, limitStr)
                if ok then
                    if exact or not limitStr then
                        achievementCache[cacheKey] = achId
                        return achId
                    elseif not fallbackId then
                        fallbackId = achId
                    end
                end
            end
        end
        if type(GetAchievementSubCategoryInfo) == "function" then
            for subIdx = 1, (numSubCats or 0) do
                local _, numSubAchs = GetAchievementSubCategoryInfo(topIdx, subIdx)
                for achIdx = 1, (numSubAchs or 0) do
                    local achId = GetAchievementId(topIdx, subIdx, achIdx)
                    if achId and achId > 0 then
                        local _, desc = GetAchievementInfo(achId)
                        local ok, exact = MatchesSpeedrunDescription(NormalizeText(desc), normZone, limitStr)
                        if ok then
                            if exact or not limitStr then
                                achievementCache[cacheKey] = achId
                                return achId
                            elseif not fallbackId then
                                fallbackId = achId
                            end
                        end
                    end
                end
            end
        end
    end

    achievementCache[cacheKey] = fallbackId or false
    return fallbackId
end

local function GetCurrentZoneInfo()
    local zoneId = 0
    if type(GetUnitZoneIndex) == "function" and type(GetZoneId) == "function" then
        local idx = GetUnitZoneIndex("player")
        if idx then
            zoneId = GetZoneId(idx) or 0
        end
    end
    local rawName = ""
    if zoneId > 0 and type(GetZoneNameById) == "function" then
        rawName = GetZoneNameById(zoneId) or ""
    elseif type(GetUnitZone) == "function" then
        rawName = GetUnitZone("player") or ""
    end
    local zoneName = rawName
    if type(zo_strformat) == "function" and rawName ~= "" then
        zoneName = zo_strformat("<<1>>", rawName)
    end
    local difficulty = (type(GetCurrentZoneDungeonDifficulty) == "function") and GetCurrentZoneDungeonDifficulty() or 0
    local inDungeon = (type(IsUnitInDungeon) == "function") and IsUnitInDungeon("player") or false
    local raidTargetMs = (type(GetRaidTargetTime) == "function") and GetRaidTargetTime() or 0
    local raidInProgress = (type(IsRaidInProgress) == "function") and IsRaidInProgress() or false
    return {
        zoneId = zoneId,
        zoneName = zoneName,
        difficulty = difficulty,
        inDungeon = inDungeon,
        raidTargetMs = raidTargetMs,
        raidInProgress = raidInProgress,
    }
end

local function ParseMinutesFromDescription(desc)
    if type(desc) ~= "string" or desc == "" then
        return nil
    end
    local lower = NormalizeText(desc)
    local timeKeywords = L().ACHIEVEMENT_TIME_KEYWORDS or { "minute" }
    for i = 1, #timeKeywords do
        local kw = timeKeywords[i]
        if type(kw) == "string" and kw ~= "" then
            local escaped = string.gsub(kw, "([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
            local num = string.match(lower, "(%d+)%s+" .. escaped)
            if num then
                local mins = tonumber(num)
                if mins and mins > 0 then
                    return mins
                end
            end
        end
    end
    return nil
end

local function ResolveZoneSpeedrun(info)
    local lang = L()
    local limitMinutes, limitSource, achievementId = nil, lang.SOURCE_UNKNOWN or "Unknown", nil
    if DungeonDash.LookupCatalog then
        local catMin, catAchId = DungeonDash.LookupCatalog(info.zoneId, info.zoneName)
        if type(catMin) == "number" then
            limitMinutes = catMin
            limitSource = lang.SOURCE_CATALOG or "Catalog"
        end
        if type(catAchId) == "number" then
            achievementId = catAchId
        end
    end
    if not limitMinutes and info.raidTargetMs and info.raidTargetMs > 0 then
        limitMinutes = info.raidTargetMs / 60000
        limitSource = lang.SOURCE_TRIAL or "Trial"
    end
    if not achievementId then
        achievementId = LookupSpeedrunAchievementId(info.zoneName, limitMinutes)
    end
    if not limitMinutes and type(achievementId) == "number" and type(GetAchievementInfo) == "function" then
        local _, desc = GetAchievementInfo(achievementId)
        local parsed = ParseMinutesFromDescription(desc)
        if parsed then
            limitMinutes = parsed
            limitSource = lang.SOURCE_ACHIEVEMENT or "Achievement"
        end
    end
    return limitMinutes, limitSource, achievementId
end

local function IsZoneEligible(info)
    local sr = SRTable()
    if not sr or not sr.enabled then
        return false, false, nil, L().SOURCE_UNKNOWN or "Unknown", nil
    end
    local isTrial = (info.raidTargetMs > 0) or info.raidInProgress
    if not isTrial and (not info.inDungeon or info.difficulty ~= DUNGEON_DIFFICULTY_VETERAN) then
        return false, false, nil, L().SOURCE_UNKNOWN or "Unknown", nil
    end
    local limitMinutes, limitSource, achievementId = ResolveZoneSpeedrun(info)
    if not achievementId then
        return false, isTrial, limitMinutes, limitSource, nil
    end
    if sr.incompleteOnly and type(IsAchievementComplete) == "function" and IsAchievementComplete(achievementId) then
        return false, isTrial, limitMinutes, limitSource, achievementId
    end
    return true, isTrial, limitMinutes, limitSource, achievementId
end

local function IsInEligibleInstance()
    local info = GetCurrentZoneInfo()
    return IsZoneEligible(info)
end

local function GetStatusText()
    local lang = L()
    local info = GetCurrentZoneInfo()
    local zoneText = info.zoneName ~= "" and info.zoneName or (lang.STATUS_INSTANCE or "Instance")
    local modeText
    if previewActive and state.mode == STATE_IDLE then
        modeText = lang.STATUS_PREVIEW or "PREVIEW"
    elseif state.stopped then
        modeText = lang.STATUS_STOPPED or "STOPPED"
    else
        modeText = state.mode
    end
    local limitText = state.limitMinutes
        and string.format(lang.LIMIT_FORMAT or "%.2g min (%s)", state.limitMinutes, state.limitSource)
        or (lang.STATUS_NONE or "None")
    return string.format(lang.STATUS_FORMAT or "Zone: %s\nLimit: %s  |  State: %s", zoneText, limitText, modeText)
end

local function EnsureHudFragment()
    local hud = GetHud()
    if not hud then
        return nil
    end
    if hudFragment then
        return hudFragment
    end
    if not ZO_SimpleSceneFragment or type(ZO_SimpleSceneFragment.New) ~= "function" then
        return nil
    end
    hudFragment = ZO_SimpleSceneFragment:New(hud)
    return hudFragment
end

local function SetHudEnabled(enable)
    local hud = GetHud()
    local fragment = EnsureHudFragment()
    if hud then
        hud:SetHidden(not enable)
    end
    if not fragment then
        return
    end
    local scenes = { HUD_SCENE, HUD_UI_SCENE }
    for i = 1, #scenes do
        local scene = scenes[i]
        if scene then
            if enable and scene.AddFragment then
                scene:AddFragment(fragment)
            elseif (not enable) and scene.RemoveFragment then
                scene:RemoveFragment(fragment)
            end
        end
    end
end

local function ApplyHudAlpha()
    local hud = GetHud()
    local sr = SRTable()
    if not hud or not sr then
        return
    end
    if hud.SetAlpha then
        hud:SetAlpha(1)
    end
    local bg = Child(hud, "BG")
    if bg and bg.SetAlpha then
        bg:SetAlpha(sr.hudAlpha)
    end
end

local function SaveHudPos()
    local hud = GetHud()
    local sr = SRTable()
    if not hud or not sr then
        return
    end
    sr.hudPos.x = hud:GetLeft()
    sr.hudPos.y = hud:GetTop()
end

local function ClampHudCoords(x, y, hud)
    local root = rawget(_G, "GuiRoot")
    if root and type(root.GetDimensions) == "function" then
        local rw, rh = root:GetDimensions()
        if type(rw) == "number" and rw > 0 and type(rh) == "number" and rh > 0 then
            local hw, hh = 236, 56
            if hud and type(hud.GetDimensions) == "function" then
                local w, h = hud:GetDimensions()
                if type(w) == "number" and w > 0 then hw = w end
                if type(h) == "number" and h > 0 then hh = h end
            end
            x = math.max(0, math.min(x, math.max(0, rw - hw)))
            y = math.max(0, math.min(y, math.max(0, rh - hh)))
        end
    end
    return x, y
end

local function RestoreHudPos()
    local hud = GetHud()
    local sr = SRTable()
    if not hud or not sr then
        return
    end
    local x = type(sr.hudPos.x) == "number" and sr.hudPos.x or 400
    local y = type(sr.hudPos.y) == "number" and sr.hudPos.y or 120
    x, y = ClampHudCoords(x, y, hud)
    sr.hudPos.x = x
    sr.hudPos.y = y
    if hud.ClearAnchors then
        hud:ClearAnchors()
    end
    hud:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, x, y)
end

local function ApplyHudLock()
    local hud = GetHud()
    local sr = SRTable()
    if not hud or not sr then
        return
    end
    if hud.SetMovable then
        hud:SetMovable(not sr.lockHud)
    end
end

local function UpdatePanelMode()
    local statusCtrl = rawget(_G, "DungeonDashLamStatus")
    if statusCtrl and statusCtrl.desc and statusCtrl.desc.SetText then
        statusCtrl.desc:SetText(GetStatusText())
    end
    if lamPanel and lamPanel.IsHidden and not lamPanel:IsHidden()
        and CALLBACK_MANAGER and type(CALLBACK_MANAGER.FireCallbacks) == "function"
    then
        CALLBACK_MANAGER:FireCallbacks("LAM-RefreshPanel", lamPanel)
    end
    local bt = rawget(_G, "BasaTools")
    if type(bt) == "table" and type(bt.RefreshOptionsTab) == "function" then
        bt.RefreshOptionsTab("DungeonDash")
    end
end

local function PreviewSoundKey(soundKey)
    local soundsTbl = rawget(_G, "SOUNDS")
    if type(soundsTbl) == "table" and soundKey and soundsTbl[soundKey] and type(PlaySound) == "function" then
        PlaySound(soundsTbl[soundKey])
    end
end

local function PlayTimerSound(soundKey, kind)
    local sr = SRTable()
    if not sr then
        return
    end
    local allow
    if kind == "start" then
        allow = sr.enableStartSound
    elseif kind == "warning" then
        allow = sr.enableWarningSound
    elseif kind == "expired" then
        allow = sr.enableExpiredSound
    else
        allow = sr.enableSounds
    end
    if not allow then
        return
    end
    PreviewSoundKey(soundKey)
end

local function StopNativePulse()
    if pulseState.nativeTimeline and pulseState.nativePlaying then
        pulseState.nativeTimeline:Stop()
        pulseState.nativePlaying = false
    end
end

local function SetHudBorderDefault(hud)
    StopNativePulse()
    local bg = Child(hud, "BG")
    if bg and bg.SetEdgeColor then
        bg:SetEdgeColor(0.204, 0.227, 0.322, 0.85)
    end
    for i = 1, 3 do
        local g = Child(hud, "Glow" .. i)
        if g then
            if g.SetAlpha then
                g:SetAlpha(1)
            end
            if g.SetHidden then
                g:SetHidden(true)
            end
        end
    end
end

local function UpdateProgressBar(hud, frac, r, g, b)
    local track = Child(hud, "ProgressTrack")
    local fill = Child(hud, "ProgressFill")
    if not track or not fill then
        return
    end
    if frac == nil then
        SetControlHidden(track, true)
        SetControlHidden(fill, true)
        return
    end
    local clamped = math.max(0, math.min(1, frac))
    local hudW = (hud.GetWidth and hud:GetWidth()) or 236
    local barMaxW = math.max(1, hudW - 2)
    SetControlHidden(track, false)
    SetControlHidden(fill, clamped <= 0)
    if fill.SetWidth then
        fill:SetWidth(math.max(1, math.floor(barMaxW * clamped + 0.5)))
    end
    if fill.SetColor then
        fill:SetColor(r, g, b, 1)
    end
end

local function EnsureNativeTimeline(hud)
    if pulseState.nativeTimeline or not ANIMATION_MANAGER or type(ANIMATION_MANAGER.CreateTimeline) ~= "function" then
        return pulseState.nativeTimeline
    end
    local tl = ANIMATION_MANAGER:CreateTimeline()
    tl:SetPlaybackType(ANIMATION_PLAYBACK_PING_PONG, LOOP_INDEFINITELY)
    local anims = {}
    local specs = {
        { name = "Glow1", minA = 0.12, maxA = 0.95 },
        { name = "Glow2", minA = 0.06, maxA = 0.65 },
        { name = "Glow3", minA = 0.02, maxA = 0.35 },
    }
    for i = 1, #specs do
        local s = specs[i]
        local target = Child(hud, s.name)
        if target then
            local anim = tl:InsertAnimation(ANIMATION_ALPHA, target, 0)
            anim:SetAlphaValues(s.minA, s.maxA)
            anim:SetDuration(2000)
            anim:SetEasingFunction(ZO_EaseInOutQuadratic)
            anims[#anims + 1] = anim
        end
    end
    pulseState.nativeTimeline = tl
    pulseState.nativeAnims = anims
    pulseState.lastDurationMs = 2000
    return tl
end

local function UpdateNativeGlow(hud)
    local r, g, b = pulseState.r, pulseState.g, pulseState.b
    for i = 1, 3 do
        local glow = Child(hud, "Glow" .. i)
        if glow then
            if glow.SetHidden then
                glow:SetHidden(false)
            end
            if glow.SetEdgeColor then
                glow:SetEdgeColor(r, g, b, 0.75)
            end
        end
    end
    local tl = EnsureNativeTimeline(hud)
    if tl then
        local desiredMs = math.floor(pulseState.durationMs + 0.5)
        if math.abs(desiredMs - pulseState.lastDurationMs) >= 40 and pulseState.nativeAnims then
            for i = 1, #pulseState.nativeAnims do
                pulseState.nativeAnims[i]:SetDuration(desiredMs)
            end
            pulseState.lastDurationMs = desiredMs
        end
        if not pulseState.nativePlaying then
            tl:PlayFromStart()
            pulseState.nativePlaying = true
        end
    end
end

local UpdateTick

local function UpdateHudDisplay()
    local hud = GetHud()
    if not hud then
        return
    end
    local sr = SRTable()
    local nowS = GetFrameTimeSeconds()
    local isTimerActive = state.mode ~= STATE_IDLE and not state.stopped
    local showPreview = previewActive and not isTimerActive
    local show = sr and sr.enabled and (isTimerActive or showPreview)
    SetHudEnabled(show)
    if not show then
        pulseState.active = false
        SetHudBorderDefault(hud)
        return
    end
    ApplyHudAlpha()

    if showPreview then
        pulseState.active = false
        SetHudBorderDefault(hud)
        local lang = L()
        local statusIcon = Child(hud, "StatusIcon")
        local titleLabel = Child(hud, "Title")
        local timerLabel = Child(hud, "Timer")
        if statusIcon then
            SetControlHidden(statusIcon, true)
        end
        if titleLabel and titleLabel.SetText then
            if titleLabel.ClearAnchors and titleLabel.SetAnchor then
                titleLabel:ClearAnchors()
                titleLabel:SetAnchor(TOPLEFT, hud, TOPLEFT, 8, 4)
                titleLabel:SetAnchor(TOPRIGHT, hud, TOPRIGHT, -8, 4)
            end
            titleLabel:SetText(lang.HUD_PREVIEW_TITLE or "Dungeon Dash Preview")
        end
        if timerLabel and timerLabel.SetText then
            timerLabel:SetColor(COL_GREEN[1], COL_GREEN[2], COL_GREEN[3], 1)
            timerLabel:SetText(lang.HUD_PREVIEW_TIME or "15:00")
        end
        UpdateProgressBar(hud, 1.0, COL_GREEN[1], COL_GREEN[2], COL_GREEN[3])
        return
    end

    local lang = L()
    local statusIcon = Child(hud, "StatusIcon")
    local titleLabel = Child(hud, "Title")
    local timerLabel = Child(hud, "Timer")
    local showStatusIcon = (not state.isGeneral) and state.achievementId ~= nil
    if statusIcon then
        SetControlHidden(statusIcon, not showStatusIcon)
        if showStatusIcon then
            if state.achievementCompleted then
                if statusIcon.SetTexture then
                    statusIcon:SetTexture(TEX_CHECK)
                end
                if statusIcon.SetColor then
                    statusIcon:SetColor(COL_GREEN[1], COL_GREEN[2], COL_GREEN[3], 1)
                end
            else
                if statusIcon.SetTexture then
                    statusIcon:SetTexture(TEX_CROSS)
                end
                if statusIcon.SetColor then
                    statusIcon:SetColor(COL_RED[1], COL_RED[2], COL_RED[3], 1)
                end
            end
        end
    end
    if titleLabel and titleLabel.SetText then
        if titleLabel.ClearAnchors and titleLabel.SetAnchor then
            titleLabel:ClearAnchors()
            if showStatusIcon and statusIcon then
                titleLabel:SetAnchor(TOPLEFT, statusIcon, TOPRIGHT, 4, -1)
            else
                titleLabel:SetAnchor(TOPLEFT, hud, TOPLEFT, 8, 4)
            end
            titleLabel:SetAnchor(TOPRIGHT, hud, TOPRIGHT, -8, 4)
        end
        if titleLabel.SetLinkEnabled then
            titleLabel:SetLinkEnabled(true)
        end
        if state.isGeneral then
            titleLabel:SetText(state.limitMinutes and (lang.HUD_TITLE_TIMER or "Timer") or (lang.HUD_TITLE_STOPWATCH or "Stopwatch"))
        elseif state.achievementLink and state.achievementLink ~= "" then
            titleLabel:SetText(state.achievementLink)
        else
            local badge = lang.HUD_BADGE_NORM or "(Norm)"
            if state.isTrial then
                badge = lang.HUD_BADGE_TRIAL or "(Trial)"
            elseif state.difficulty == DUNGEON_DIFFICULTY_VETERAN then
                badge = lang.HUD_BADGE_VET or "(Vet)"
            end
            local name = state.zoneName ~= "" and state.zoneName or (lang.HUD_FALLBACK_DUNGEON or "Dungeon")
            titleLabel:SetText(string.format("%s %s", name, badge))
        end
    end

    if not timerLabel or not timerLabel.SetText then
        return
    end

    if state.mode == STATE_ARMED then
        pulseState.active = false
        SetHudBorderDefault(hud)
        timerLabel:SetColor(0.82, 0.86, 0.90, 1)
        if state.limitMinutes then
            timerLabel:SetText(string.format(lang.HUD_READY_FORMAT or "Ready (%s)", FormatMinutesLabel(state.limitMinutes)))
        else
            timerLabel:SetText(lang.HUD_READY_NO_LIMIT or "Ready (No limit)")
        end
        UpdateProgressBar(hud, state.limitMinutes and 1.0 or nil, 0.82, 0.86, 0.90)
        return
    end

    local curS = (state.mode == STATE_FINISHED and state.endTimeS) or nowS
    local elapsedS = math.max(0, curS - (state.startTimeS or curS))
    local wantPulse = false

    if state.limitMinutes then
        local totalS = state.limitMinutes * 60
        local remainingS = totalS - elapsedS
        local warnFrac = (sr and sr.warningThreshold or 0) / 100
        local r, g, b = CountdownColor(remainingS, totalS, warnFrac)
        timerLabel:SetColor(r, g, b, 1)
        UpdateProgressBar(hud, (totalS > 0) and (remainingS / totalS) or 0, r, g, b)

        if state.mode == STATE_RUNNING then
            if remainingS <= 0 then
                if not state.expiredSoundPlayed then
                    state.expiredSoundPlayed = true
                    state.warned = true
                    if sr and sr.activeRun then
                        sr.activeRun.warned = true
                        sr.activeRun.expiredSoundPlayed = true
                    end
                    PlayTimerSound(SOUND_EXPIRED_KEY, "expired")
                end
            elseif warnFrac > 0 and remainingS <= (totalS * warnFrac) then
                if not state.warned then
                    state.warned = true
                    if sr and sr.activeRun then
                        sr.activeRun.warned = true
                    end
                    PlayTimerSound(SOUND_WARNING_KEY, "warning")
                end
                if sr and sr.enablePulse then
                    wantPulse = true
                    local progress = 1 - (remainingS / (totalS * warnFrac))
                    pulseState.active = true
                    pulseState.r, pulseState.g, pulseState.b = r, g, b
                    pulseState.durationMs = 2000 * (0.125 ^ progress)
                    UpdateNativeGlow(hud)
                end
            end
        end

        if remainingS < 0 then
            timerLabel:SetText("-" .. FormatTimeMMSS(remainingS))
        else
            timerLabel:SetText(FormatTimeMMSS(remainingS))
        end
    else
        timerLabel:SetColor(0.85, 0.92, 1.0, 1)
        timerLabel:SetText(FormatTimeMMSS(elapsedS))
        UpdateProgressBar(hud, nil, 0.85, 0.92, 1.0)
    end

    if not wantPulse then
        pulseState.active = false
        SetHudBorderDefault(hud)
    end
end

UpdateTick = function()
    if state.mode ~= STATE_RUNNING then
        StopTick()
        UpdateHudDisplay()
        return
    end
    UpdateHudDisplay()
end

local function StartTick()
    if not tickRegistered and EVENT_MANAGER and EVENT_MANAGER.RegisterForUpdate then
        EVENT_MANAGER:RegisterForUpdate(TICK_EVENT, TICK_MS_NORMAL, UpdateTick)
        tickRegistered = true
    end
end

local function IsGroupInCombat()
    if type(IsUnitInCombat) ~= "function" then
        return false
    end
    if IsUnitInCombat("player") then
        return true
    end
    if type(GetGroupSize) == "function" then
        local size = GetGroupSize() or 0
        for i = 1, size do
            local unitTag = type(GetGroupUnitTagByIndex) == "function" and GetGroupUnitTagByIndex(i) or ("group" .. i)
            if unitTag and IsUnitInCombat(unitTag) then
                return true
            end
        end
    end
    return false
end

local function ClearActiveRun()
    local sr = SRTable()
    if sr then
        sr.activeRun = nil
    end
end

local function SaveActiveRun()
    local sr = SRTable()
    if not sr or state.isGeneral or state.mode ~= STATE_RUNNING or state.stopped then
        return
    end
    if type(GetTimeStamp) ~= "function" then
        return
    end
    local elapsed = math.floor(math.max(0, GetFrameTimeSeconds() - (state.startTimeS or GetFrameTimeSeconds())) + 0.5)
    sr.activeRun = {
        zoneId = state.zoneId,
        difficulty = state.difficulty,
        startEpochS = GetTimeStamp() - elapsed,
        warned = state.warned and true or false,
        expiredSoundPlayed = state.expiredSoundPlayed and true or false,
    }
end

local function BeginRunning()
    if state.mode ~= STATE_ARMED or state.stopped then
        return
    end
    StopArmedPoll()
    state.mode = STATE_RUNNING
    state.startTimeS = GetFrameTimeSeconds()
    state.endTimeS = nil
    state.warned = false
    state.expiredSoundPlayed = false
    SaveActiveRun()
    PlayTimerSound(SOUND_START_KEY, "start")
    StartTick()
    UpdateHudDisplay()
    UpdatePanelMode()
end

local function StartArmedPoll()
    if not armedPollRegistered and EVENT_MANAGER and EVENT_MANAGER.RegisterForUpdate then
        EVENT_MANAGER:RegisterForUpdate(ARMED_TICK_EVENT, 250, function()
            if state.mode ~= STATE_ARMED or state.stopped then
                StopArmedPoll()
                return
            end
            if IsGroupInCombat() then
                BeginRunning()
            end
        end)
        armedPollRegistered = true
    end
end

local function FormatAchievementLink(achievementId)
    if type(achievementId) == "number" and achievementId > 0 and type(GetAchievementLink) == "function" then
        return GetAchievementLink(achievementId, LINK_STYLE_DEFAULT)
    end
    return nil
end

local function ArmForZone(info, isTrial, limitMinutes, limitSource, achievementId)
    previewActive = false
    StopTick()
    StopArmedPoll()
    state.mode = STATE_ARMED
    state.zoneId = info.zoneId
    state.zoneName = info.zoneName
    state.difficulty = info.difficulty
    state.isTrial = isTrial
    state.isGeneral = false
    state.limitMinutes = limitMinutes
    state.limitSource = limitSource or (L().SOURCE_UNKNOWN or "Unknown")
    state.achievementId = achievementId
    state.achievementLink = FormatAchievementLink(achievementId)
    state.achievementCompleted = (type(achievementId) == "number" and type(IsAchievementComplete) == "function")
        and (IsAchievementComplete(achievementId) and true or false)
        or false
    state.startTimeS = nil
    state.endTimeS = nil
    state.stopped = false
    state.warned = false
    state.expiredSoundPlayed = false

    local sr = SRTable()
    local savedRun = sr and sr.activeRun
    if type(savedRun) == "table"
        and savedRun.zoneId == info.zoneId
        and savedRun.difficulty == info.difficulty
        and type(savedRun.startEpochS) == "number"
        and type(GetTimeStamp) == "function"
    then
        local elapsed = GetTimeStamp() - savedRun.startEpochS
        local maxAgeS = ((limitMinutes or 60) * 60) + 1800
        if elapsed >= 0 and elapsed <= maxAgeS then
            state.mode = STATE_RUNNING
            state.startTimeS = GetFrameTimeSeconds() - elapsed
            state.warned = savedRun.warned and true or false
            state.expiredSoundPlayed = savedRun.expiredSoundPlayed and true or false
            StartTick()
            UpdateHudDisplay()
            UpdatePanelMode()
            return
        end
    end
    ClearActiveRun()

    if isTrial and info.raidInProgress then
        BeginRunning()
    elseif IsGroupInCombat() then
        BeginRunning()
    else
        StartArmedPoll()
        UpdateHudDisplay()
        UpdatePanelMode()
    end
end

local function ResetToIdle()
    StopTick()
    StopArmedPoll()
    ClearActiveRun()
    state.mode = STATE_IDLE
    state.zoneId = 0
    state.zoneName = ""
    state.difficulty = 0
    state.isTrial = false
    state.isGeneral = false
    state.limitMinutes = nil
    state.limitSource = L().STATUS_NONE or "None"
    state.achievementId = nil
    state.achievementLink = nil
    state.achievementCompleted = false
    state.startTimeS = nil
    state.endTimeS = nil
    state.stopped = false
    state.warned = false
    state.expiredSoundPlayed = false
    UpdateHudDisplay()
    UpdatePanelMode()
end

local function EvaluateZone(forceRearm)
    local info = GetCurrentZoneInfo()
    local eligible, isTrial, limitMinutes, limitSource, achievementId = IsZoneEligible(info)
    if not eligible then
        if not state.isGeneral then
            ResetToIdle()
        else
            UpdatePanelMode()
        end
        return
    end
    if forceRearm or state.mode == STATE_IDLE or state.isGeneral or info.zoneId ~= state.zoneId then
        ArmForZone(info, isTrial, limitMinutes, limitSource, achievementId)
    else
        UpdateHudDisplay()
        UpdatePanelMode()
    end
end

function DungeonDash.StartGeneral(minutes)
    previewActive = false
    local m = tonumber(minutes)
    if m and m <= 0 then
        m = nil
    end
    local lang = L()
    StopTick()
    StopArmedPoll()
    state.mode = STATE_RUNNING
    state.zoneId = 0
    state.zoneName = ""
    state.difficulty = 0
    state.isTrial = false
    state.isGeneral = true
    state.limitMinutes = m
    state.limitSource = m and (lang.SOURCE_GENERAL or "General") or (lang.SOURCE_STOPWATCH or "Stopwatch")
    state.achievementId = nil
    state.achievementLink = nil
    state.achievementCompleted = false
    state.startTimeS = GetFrameTimeSeconds()
    state.endTimeS = nil
    state.stopped = false
    state.warned = false
    state.expiredSoundPlayed = false
    StartTick()
    UpdateHudDisplay()
    UpdatePanelMode()
end

function DungeonDash.Reset()
    previewActive = false
    ClearActiveRun()
    local info = GetCurrentZoneInfo()
    local eligible, isTrial, limitMinutes, limitSource, achievementId = IsZoneEligible(info)
    if not eligible then
        ResetToIdle()
        return
    end
    ArmForZone(info, isTrial, limitMinutes, limitSource, achievementId)
    ChatSystem(L().CHAT_RESET or "DungeonDash: timer reset (waiting for combat).")
end

function DungeonDash.Stop()
    previewActive = false
    StopTick()
    StopArmedPoll()
    ClearActiveRun()
    state.stopped = true
    if state.mode == STATE_RUNNING then
        state.mode = STATE_FINISHED
        state.endTimeS = GetFrameTimeSeconds()
    end
    UpdateHudDisplay()
    UpdatePanelMode()
    ChatSystem(L().CHAT_STOPPED or "DungeonDash: timer stopped.")
end

function DungeonDash.ResetHudPosition()
    local sr = SRTable()
    if not sr then
        return
    end
    sr.hudPos = { x = 400, y = 120 }
    RestoreHudPos()
    ChatSystem(L().CHAT_POS_RESET or "DungeonDash: HUD position reset to default.")
end

function DungeonDash.TogglePreview()
    if state.mode ~= STATE_IDLE and not state.stopped then
        return
    end
    previewActive = not previewActive
    UpdateHudDisplay()
    UpdatePanelMode()
end

local function InitHudControl()
    local hud = GetHud()
    if not hud then
        return
    end
    RestoreHudPos()
    ApplyHudLock()
    ApplyHudAlpha()
    if hud.SetHandler then
        hud:SetHandler("OnMoveStop", function()
            SaveHudPos()
        end)
        hud:SetHandler("OnMouseEnter", function(self)
            if type(ZO_Tooltips_ShowTextTooltip) == "function" then
                local lang = L()
                local hint = lang.HUD_TOOLTIP_HINT or "Drag to reposition  |  Right-click for quick menu"
                ZO_Tooltips_ShowTextTooltip(self, TOP, "Dungeon Dash\n" .. GetStatusText() .. "\n" .. hint)
            end
        end)
        hud:SetHandler("OnMouseExit", function()
            if type(ZO_Tooltips_HideTextTooltip) == "function" then
                ZO_Tooltips_HideTextTooltip()
            end
        end)
        hud:SetHandler("OnMouseUp", function(self, button, upInside)
            if upInside and button == MOUSE_BUTTON_INDEX_RIGHT
                and type(ClearMenu) == "function"
                and type(AddCustomMenuItem) == "function"
                and type(ShowMenu) == "function"
            then
                local lang = L()
                local sr = SRTable()
                ClearMenu()
                AddCustomMenuItem(lang.MENU_RESET or "Reset Timer", function()
                    DungeonDash.Reset()
                end)
                AddCustomMenuItem(lang.MENU_STOP or "Stop Timer", function()
                    DungeonDash.Stop()
                end)
                AddCustomMenuItem(
                    (sr and sr.lockHud) and (lang.MENU_UNLOCK or "Unlock HUD") or (lang.MENU_LOCK or "Lock HUD"),
                    function()
                        local cur = SRTable()
                        if cur then
                            cur.lockHud = not cur.lockHud
                            ApplyHudLock()
                            UpdatePanelMode()
                        end
                    end
                )
                AddCustomMenuItem(lang.MENU_SETTINGS or "Open Settings", function()
                    DungeonDash.OpenSettings()
                end)
                ShowMenu(self)
            end
        end)
    end
    local titleLabel = Child(hud, "Title")
    if titleLabel then
        if titleLabel.SetMouseEnabled then
            titleLabel:SetMouseEnabled(true)
        end
        if titleLabel.SetLinkEnabled then
            titleLabel:SetLinkEnabled(true)
        end
        if titleLabel.SetHandler then
            titleLabel:SetHandler("OnLinkClicked", function(control, _, button, _, _, arg6)
                if state.achievementLink and type(ZO_LinkHandler_OnLinkClicked) == "function" then
                    local btn = type(button) == "number" and button or (type(arg6) == "number" and arg6 or MOUSE_BUTTON_INDEX_LEFT)
                    ZO_LinkHandler_OnLinkClicked(state.achievementLink, btn, control)
                end
            end)
        end
    end
end

function DungeonDash.GetLamOptions()
    local lang = L()
    return {
        {
            type = "header",
            name = lang.HEADER_HUD_SETTINGS or "HUD & Alerts",
        },
        {
            type = "checkbox",
            name = lang.CHECK_ENABLED_LABEL or "Enable Speedrun Timer HUD",
            tooltip = lang.CHECK_ENABLED_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.enabled and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.enabled = checked and true or false
                    EvaluateZone(false)
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_INCOMPLETE_ONLY_LABEL or "Only activate when achievement is incomplete",
            tooltip = lang.CHECK_INCOMPLETE_ONLY_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.incompleteOnly and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.incompleteOnly = checked and true or false
                    EvaluateZone(true)
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_LOCK_HUD_LABEL or "Lock HUD timer position",
            tooltip = lang.CHECK_LOCK_HUD_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.lockHud and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.lockHud = checked and true or false
                    ApplyHudLock()
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_START_SOUND_LABEL or "Play start sound",
            tooltip = lang.CHECK_START_SOUND_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.enableStartSound and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.enableStartSound = checked and true or false
                    sr.enableSounds = (sr.enableStartSound or sr.enableWarningSound or sr.enableExpiredSound) and true or false
                    if sr.enableStartSound then
                        PreviewSoundKey(SOUND_START_KEY)
                    end
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_WARNING_SOUND_LABEL or "Play warning sound",
            tooltip = lang.CHECK_WARNING_SOUND_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.enableWarningSound and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.enableWarningSound = checked and true or false
                    sr.enableSounds = (sr.enableStartSound or sr.enableWarningSound or sr.enableExpiredSound) and true or false
                    if sr.enableWarningSound then
                        PreviewSoundKey(SOUND_WARNING_KEY)
                    end
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_EXPIRED_SOUND_LABEL or "Play time-up sound",
            tooltip = lang.CHECK_EXPIRED_SOUND_TOOLTIP,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.enableExpiredSound and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.enableExpiredSound = checked and true or false
                    sr.enableSounds = (sr.enableStartSound or sr.enableWarningSound or sr.enableExpiredSound) and true or false
                    if sr.enableExpiredSound then
                        PreviewSoundKey(SOUND_EXPIRED_KEY)
                    end
                end
            end,
        },
        {
            type = "checkbox",
            name = lang.CHECK_PULSE_LABEL or "Pulse HUD border in warning window",
            tooltip = lang.CHECK_PULSE_TOOLTIP,
            disabled = function()
                local sr = SRTable()
                return not sr or (sr.warningThreshold or 0) <= 0
            end,
            getFunc = function()
                local sr = SRTable()
                return sr and sr.enablePulse and true or false
            end,
            setFunc = function(checked)
                local sr = SRTable()
                if sr then
                    sr.enablePulse = checked and true or false
                    UpdateHudDisplay()
                end
            end,
        },
        {
            type = "slider",
            name = lang.ALPHA_LABEL or "HUD Opacity",
            min = 20,
            max = 100,
            step = 5,
            format = "%d%%",
            getFunc = function()
                local sr = SRTable()
                return sr and math.floor(sr.hudAlpha * 100 + 0.5) or 95
            end,
            setFunc = function(v)
                local sr = SRTable()
                if sr then
                    sr.hudAlpha = v / 100
                    ApplyHudAlpha()
                end
            end,
        },
        {
            type = "slider",
            name = lang.WARNING_THRESHOLD_LABEL or "Warning Threshold",
            min = 0,
            max = 50,
            step = 5,
            format = "%d%%",
            getFunc = function()
                local sr = SRTable()
                return sr and sr.warningThreshold or 20
            end,
            setFunc = function(v)
                local sr = SRTable()
                if sr then
                    sr.warningThreshold = NormalizeThreshold(v)
                    UpdateHudDisplay()
                end
            end,
        },
        {
            type = "button",
            name = lang.BTN_RESET_POS or "Reset HUD Position",
            tooltip = lang.BTN_RESET_POS_TOOLTIP,
            width = "half",
            func = function()
                DungeonDash.ResetHudPosition()
            end,
        },
        {
            type = "button",
            name = lang.BTN_PREVIEW_HUD or "Toggle HUD Preview",
            tooltip = lang.BTN_PREVIEW_HUD_TOOLTIP,
            width = "half",
            disabled = function()
                local sr = SRTable()
                return (not sr or not sr.enabled) or (state.mode ~= STATE_IDLE and not state.stopped)
            end,
            func = function()
                DungeonDash.TogglePreview()
            end,
        },
        {
            type = "header",
            name = lang.HEADER_TIMER_CONTROLS or "Timer Controls",
        },
        {
            type = "description",
            reference = "DungeonDashLamStatus",
            text = function()
                return GetStatusText()
            end,
        },
        {
            type = "editbox",
            name = lang.MINUTES_LABEL_GENERAL or "Timer Minutes",
            tooltip = lang.MINUTES_TOOLTIP,
            isNumeric = true,
            maxInputChars = 8,
            disabled = function()
                return IsInEligibleInstance()
            end,
            getFunc = function()
                return generalMinutesText
            end,
            setFunc = function(val)
                generalMinutesText = string.gsub(tostring(val or ""), "%s+", "")
            end,
        },
        {
            type = "button",
            name = lang.BTN_START_TIMER or "Start Timer",
            tooltip = lang.BTN_START_TIMER_TOOLTIP,
            width = "full",
            disabled = function()
                return IsInEligibleInstance()
            end,
            func = function()
                DungeonDash.StartGeneral(generalMinutesText)
            end,
        },
        {
            type = "button",
            name = lang.BTN_RESET or "Reset Timer",
            tooltip = lang.BTN_RESET_TOOLTIP,
            width = "half",
            func = function()
                if IsInEligibleInstance() then
                    DungeonDash.Reset()
                else
                    DungeonDash.StartGeneral(generalMinutesText)
                end
            end,
        },
        {
            type = "button",
            name = lang.BTN_STOP or "Stop Timer",
            tooltip = lang.BTN_STOP_TOOLTIP,
            width = "half",
            func = function()
                DungeonDash.Stop()
            end,
        },
        {
            type = "submenu",
            name = lang.SUBMENU_HOW_TO_USE or "How to Use",
            controls = {
                {
                    type = "description",
                    text = table.concat(lang.HELP_LINES or {}, "\n\n"),
                },
            },
        },
    }
end

function DungeonDash.OpenSettings()
    local lam = rawget(_G, "LibAddonMenu2")
    if lam and lamPanel and type(lam.OpenToPanel) == "function" then
        lam:OpenToPanel(lamPanel)
    end
end

local function RegisterLamPanel()
    local lam = rawget(_G, "LibAddonMenu2")
    if not lam or type(lam.RegisterAddonPanel) ~= "function" then
        return
    end
    lamPanel = lam:RegisterAddonPanel("DungeonDashSettingsPanel", {
        type = "panel",
        name = "Dungeon Dash",
        displayName = "Dungeon Dash",
        author = "MrBasa",
        version = "1.0.0",
        slashCommand = "/dungeondash",
        website = "https://github.com/MrBasa/ESO-Addons",
        feedback = "https://github.com/MrBasa/ESO-Addons/issues",
        donation = "https://ko-fi.com/mrbasa",
        registerForRefresh = true,
        registerForDefaults = false,
    })
    lam:RegisterOptionControls("DungeonDashSettingsPanel", DungeonDash.GetLamOptions())
end

local function HandleSlashCommand(arg)
    local lang = L()
    local text = string.lower(string.gsub(tostring(arg or ""), "^%s*(.-)%s*$", "%1"))
    if text == "" or text == "settings" then
        DungeonDash.OpenSettings()
        return
    end
    if text == "help" then
        ChatSystem(lang.CHAT_USAGE or "DungeonDash usage: /dungeondash [settings | help | reset | stop | start [minutes] | <minutes>]")
        return
    end
    if text == "reset" then
        DungeonDash.Reset()
        return
    end
    if text == "stop" then
        DungeonDash.Stop()
        return
    end
    if text == "start" then
        if IsInEligibleInstance() then
            ChatSystem(lang.CHAT_DISABLED_IN_INSTANCE or "Dungeon Dash: general timer commands are disabled inside eligible Veteran dungeons and Trials.")
            return
        end
        DungeonDash.StartGeneral(nil)
        return
    end
    local startArg = string.match(text, "^start%s+(.+)$")
    local num = tonumber(startArg or text)
    if num then
        if num <= 0 then
            ChatSystem(lang.CHAT_INVALID_MINUTES or "Dungeon Dash: enter a positive number of minutes (e.g. /dungeondash 25).")
            return
        end
        if IsInEligibleInstance() then
            ChatSystem(lang.CHAT_DISABLED_IN_INSTANCE or "Dungeon Dash: general timer commands are disabled inside eligible Veteran dungeons and Trials.")
            return
        end
        DungeonDash.StartGeneral(num)
        return
    end
    ChatSystem(lang.CHAT_USAGE or "DungeonDash usage: /dungeondash [settings | help | reset | stop | start [minutes] | <minutes>]")
end

local function FinishActiveRun()
    ClearActiveRun()
    if state.mode == STATE_RUNNING then
        state.mode = STATE_FINISHED
        state.endTimeS = GetFrameTimeSeconds()
        StopTick()
        UpdateHudDisplay()
        UpdatePanelMode()
    end
end

function DungeonDash.Initialize(savedVars)
    saved = savedVars
    SRTable()
    InitHudControl()
    RegisterLamPanel()

    if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_PLAYER_ACTIVATED, function()
            EvaluateZone(false)
        end)

        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_PLAYER_COMBAT_STATE, function(_, inCombat)
            if inCombat and state.mode == STATE_ARMED then
                BeginRunning()
            end
        end)

        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_RAID_TRIAL_STARTED, function()
            local info = GetCurrentZoneInfo()
            if state.mode == STATE_IDLE then
                local eligible, isTrial, limitMinutes, limitSource, achievementId = IsZoneEligible(info)
                if eligible then
                    ArmForZone(info, isTrial, limitMinutes, limitSource, achievementId)
                end
            elseif state.isTrial and info.raidTargetMs > 0 then
                state.limitMinutes = info.raidTargetMs / 60000
                state.limitSource = L().SOURCE_TRIAL or "Trial"
            end
            if state.mode == STATE_ARMED then
                BeginRunning()
            end
        end)

        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_RAID_TRIAL_COMPLETE, FinishActiveRun)
        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_RAID_TRIAL_FAILED, FinishActiveRun)
        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_ACTIVITY_FINDER_ACTIVITY_COMPLETE, function()
            if not state.isGeneral then
                FinishActiveRun()
            end
        end)

        EVENT_MANAGER:RegisterForEvent(EVENT_TAG, EVENT_ACHIEVEMENT_AWARDED, function(_, _, _, achId, link)
            if not state.isGeneral and state.achievementId and achId == state.achievementId then
                state.achievementCompleted = true
                state.achievementLink = FormatAchievementLink(state.achievementId) or link or state.achievementLink
                if state.mode == STATE_RUNNING then
                    FinishActiveRun()
                else
                    UpdateHudDisplay()
                    UpdatePanelMode()
                end
            end
        end)

        if rawget(_G, "EVENT_SCREEN_RESIZED") ~= nil then
            EVENT_MANAGER:RegisterForEvent(EVENT_TAG .. "Resize", EVENT_SCREEN_RESIZED, function()
                RestoreHudPos()
            end)
        end
    end

    if SLASH_COMMANDS then
        SLASH_COMMANDS["/dungeondash"] = HandleSlashCommand
        SLASH_COMMANDS["/ddash"] = HandleSlashCommand
    end
end

DungeonDash._test = {
    NormalizeThreshold = NormalizeThreshold,
    FormatTimeMMSS = FormatTimeMMSS,
    FormatMinutesLabel = FormatMinutesLabel,
    CountdownColor = CountdownColor,
    MatchesSpeedrunDescription = MatchesSpeedrunDescription,
    ParseMinutesFromDescription = ParseMinutesFromDescription,
    ResolveZoneSpeedrun = ResolveZoneSpeedrun,
    IsZoneEligible = IsZoneEligible,
    GetStatusText = GetStatusText,
    SRTable = SRTable,
    LookupSpeedrunAchievementId = LookupSpeedrunAchievementId,
    IsGroupInCombat = IsGroupInCombat,
    EvaluateZone = EvaluateZone,
    ArmForZone = ArmForZone,
    BeginRunning = BeginRunning,
    FinishActiveRun = FinishActiveRun,
    ResetToIdle = ResetToIdle,
    UpdateHudDisplay = UpdateHudDisplay,
    ApplyHudAlpha = ApplyHudAlpha,
    ApplyHudLock = ApplyHudLock,
    RestoreHudPos = RestoreHudPos,
    SaveHudPos = SaveHudPos,
    HandleSlashCommand = HandleSlashCommand,
    GetPulseState = function()
        return pulseState
    end,
    ClearAchievementCache = function()
        achievementCache = {}
    end,
    GetSaved = function()
        return saved
    end,
    SetSaved = function(s)
        saved = s
    end,
    GetState = function()
        return state
    end,
    IsPreviewActive = function()
        return previewActive
    end,
    SnapshotState = function()
        local stateCopy = {}
        for k, v in pairs(state) do
            stateCopy[k] = v
        end
        local pulseCopy = {}
        for k, v in pairs(pulseState) do
            pulseCopy[k] = v
        end
        local achCopy = {}
        for k, v in pairs(achievementCache) do
            achCopy[k] = v
        end
        return {
            saved = saved,
            state = stateCopy,
            pulseState = pulseCopy,
            achievementCache = achCopy,
            hudFragment = hudFragment,
            previewActive = previewActive,
            generalMinutesText = generalMinutesText,
        }
    end,
    RestoreState = function(snap)
        StopTick()
        StopArmedPoll()
        saved = snap.saved
        for k in pairs(state) do
            state[k] = nil
        end
        for k, v in pairs(snap.state) do
            state[k] = v
        end
        for k in pairs(pulseState) do
            pulseState[k] = nil
        end
        for k, v in pairs(snap.pulseState) do
            pulseState[k] = v
        end
        achievementCache = snap.achievementCache
        hudFragment = snap.hudFragment
        previewActive = snap.previewActive
        generalMinutesText = snap.generalMinutesText
    end,
}

if EVENT_MANAGER and EVENT_MANAGER.RegisterForEvent then
    EVENT_MANAGER:RegisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED, function(_, addonName)
        if addonName ~= ADDON_NAME then
            return
        end
        EVENT_MANAGER:UnregisterForEvent(ADDON_NAME, EVENT_ADD_ON_LOADED)

        local defaults = {
            enabled = true,
            incompleteOnly = true,
            lockHud = false,
            enableSounds = true,
            enableStartSound = true,
            enableWarningSound = true,
            enableExpiredSound = true,
            enablePulse = true,
            warningThreshold = 20,
            hudAlpha = 0.95,
            hudPos = { x = 400, y = 120 },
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
            sv = ZO_SavedVars:NewAccountWide("DungeonDashSaved", 1, nil, defaults, profile, displayName)
        else
            sv = defaults
        end
        DungeonDash.Initialize(sv)
    end)
end
