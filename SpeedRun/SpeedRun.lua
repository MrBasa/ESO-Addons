local ADDON_NAME = "SpeedRun"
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

SpeedRun = SpeedRun or {}
local saved = nil
local hudFragment = nil
local tickRegistered = false
local armedPollRegistered = false
local boundSliders = {}
local boundButtons = {}
local achievementCache = {}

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
    return SpeedRun.L or {}
end

local function Child(parent, name)
    if BasaTools.Child then
        return BasaTools.Child(parent, name)
    end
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
    return rawget(_G, "SpeedRunHud")
end

local function GetPanel()
    local win = BasaTools.GetWindow and BasaTools.GetWindow()
    return Child(win, "PanelSpeedRun")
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
    if SpeedRun.Catalog and SpeedRun.Catalog.NormalizeName then
        return SpeedRun.Catalog.NormalizeName(text)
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

local function ResolveZoneSpeedrun(info)
    local lang = L()
    local limitMinutes, limitSource, achievementId = nil, lang.SOURCE_UNKNOWN or "Unknown", nil
    if SpeedRun.LookupCatalog then
        local catMin, catAchId = SpeedRun.LookupCatalog(info.zoneId, info.zoneName)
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

local function RestoreHudPos()
    local hud = GetHud()
    local sr = SRTable()
    if not hud or not sr then
        return
    end
    local x = type(sr.hudPos.x) == "number" and sr.hudPos.x or 400
    local y = type(sr.hudPos.y) == "number" and sr.hudPos.y or 120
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
    local panel = GetPanel()
    if not panel or (panel.IsHidden and panel:IsHidden()) then
        return
    end
    local info = GetCurrentZoneInfo()
    local inInstance = IsZoneEligible(info)

    SetControlHidden(Child(panel, "MinutesLabel"), inInstance)
    SetControlHidden(Child(panel, "MinutesBackdrop"), inInstance)
    SetControlHidden(Child(panel, "StartTimer"), inInstance)
    SetControlHidden(Child(panel, "GenReset"), inInstance)
    SetControlHidden(Child(panel, "GenStop"), inInstance)

    SetControlHidden(Child(panel, "Reset"), not inInstance)
    SetControlHidden(Child(panel, "Stop"), not inInstance)
    SetControlHidden(Child(panel, "Status"), not inInstance)

    if inInstance then
        local statusLabel = Child(panel, "Status")
        if statusLabel and statusLabel.SetText then
            local lang = L()
            local zoneText = info.zoneName ~= "" and info.zoneName or (lang.STATUS_INSTANCE or "Instance")
            local limitText = state.limitMinutes
                and string.format(lang.LIMIT_FORMAT or "%.2g min (%s)", state.limitMinutes, state.limitSource)
                or (lang.STATUS_NONE or "None")
            local modeText = state.stopped and (lang.STATUS_STOPPED or "STOPPED") or state.mode
            statusLabel:SetText(string.format(lang.STATUS_FORMAT or "Zone: %s\nLimit: %s  |  State: %s", zoneText, limitText, modeText))
        end
    end
end

local function PlayTimerSound(soundKey)
    local sr = SRTable()
    if not sr or not sr.enableSounds then
        return
    end
    local soundsTbl = rawget(_G, "SOUNDS")
    if type(soundsTbl) == "table" and soundKey and soundsTbl[soundKey] and type(PlaySound) == "function" then
        PlaySound(soundsTbl[soundKey])
    end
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
        bg:SetEdgeColor(0.227, 0.251, 0.282, 0.8)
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
    local show = sr and sr.enabled and state.mode ~= STATE_IDLE and not state.stopped
    SetHudEnabled(show)
    if not show then
        pulseState.active = false
        SetHudBorderDefault(hud)
        return
    end
    ApplyHudAlpha()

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

        if state.mode == STATE_RUNNING then
            if remainingS <= 0 then
                if not state.expiredSoundPlayed then
                    state.expiredSoundPlayed = true
                    state.warned = true
                    if sr and sr.activeRun then
                        sr.activeRun.warned = true
                        sr.activeRun.expiredSoundPlayed = true
                    end
                    PlayTimerSound(SOUND_EXPIRED_KEY)
                end
            elseif warnFrac > 0 and remainingS <= (totalS * warnFrac) then
                if not state.warned then
                    state.warned = true
                    if sr and sr.activeRun then
                        sr.activeRun.warned = true
                    end
                    PlayTimerSound(SOUND_WARNING_KEY)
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
    PlayTimerSound(SOUND_START_KEY)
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

function SpeedRun.StartGeneral(minutes)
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

function SpeedRun.Reset()
    ClearActiveRun()
    local info = GetCurrentZoneInfo()
    local eligible, isTrial, limitMinutes, limitSource, achievementId = IsZoneEligible(info)
    if not eligible then
        ResetToIdle()
        return
    end
    ArmForZone(info, isTrial, limitMinutes, limitSource, achievementId)
    ChatSystem(L().CHAT_RESET or "SpeedRun: timer reset (waiting for combat).")
end

function SpeedRun.Stop()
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
    ChatSystem(L().CHAT_STOPPED or "SpeedRun: timer stopped.")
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

local function UpdatePulseCheckboxState(panel)
    local sr = SRTable()
    local checkPulse = Child(panel, "CheckPulse")
    if sr and checkPulse and type(ZO_CheckButton_SetEnableState) == "function" then
        ZO_CheckButton_SetEnableState(checkPulse, sr.warningThreshold > 0)
    end
end

local function BindSlider(panel, sliderName, labelName, minVal, maxVal, step, getVal, setVal)
    local slider = Child(panel, sliderName)
    local valLabel = Child(panel, labelName)
    if not slider then
        return
    end
    local current = getVal()
    if not boundSliders[slider] then
        if slider.SetMinMax then
            slider:SetMinMax(minVal, maxVal)
        end
        if slider.SetValueStep then
            slider:SetValueStep(step)
        end
        if slider.SetHandler then
            slider:SetHandler("OnValueChanged", function(_, value)
                local v = math.floor(((tonumber(value) or current) + step * 0.5) / step) * step
                if v < minVal then
                    v = minVal
                elseif v > maxVal then
                    v = maxVal
                end
                setVal(v)
                if valLabel and valLabel.SetText then
                    valLabel:SetText(v .. "%")
                end
            end)
        end
        boundSliders[slider] = true
    end
    if slider.SetValue then
        slider:SetValue(current)
    end
    if valLabel and valLabel.SetText then
        valLabel:SetText(current .. "%")
    end
end

local function BindButton(panel, name, text, tooltip)
    local btn = Child(panel, name)
    if not btn then
        return
    end
    if btn.SetText and text then
        btn:SetText(text)
    end
    if tooltip and not boundButtons[btn] and btn.SetHandler then
        btn:SetHandler("OnMouseEnter", function()
            ZO_Tooltips_ShowTextTooltip(btn, TOP, tooltip)
        end)
        btn:SetHandler("OnMouseExit", function()
            ZO_Tooltips_HideTextTooltip()
        end)
        boundButtons[btn] = true
    end
end

function SpeedRun.BindPanel(panel)
    if not panel then
        panel = GetPanel()
    end
    if not panel then
        return
    end
    local sr = SRTable()
    if not sr then
        return
    end
    local lang = L()

    BasaTools.BindCheck(
        Child(panel, "CheckEnabled"),
        lang.CHECK_ENABLED_LABEL or "Enable Speedrun Timer HUD",
        lang.CHECK_ENABLED_TOOLTIP or "Show the speedrun timer HUD when entering an eligible Veteran 4-person dungeon or Trial.",
        function()
            return sr.enabled and true or false
        end,
        function(checked)
            sr.enabled = checked and true or false
            EvaluateZone(false)
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckIncompleteOnly"),
        lang.CHECK_INCOMPLETE_ONLY_LABEL or "Only activate when achievement is incomplete",
        lang.CHECK_INCOMPLETE_ONLY_TOOLTIP or "Only arm the speedrun timer if you have not yet completed the zone's speedrun achievement.",
        function()
            return sr.incompleteOnly and true or false
        end,
        function(checked)
            sr.incompleteOnly = checked and true or false
            EvaluateZone(true)
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckLockHud"),
        lang.CHECK_LOCK_HUD_LABEL or "Lock HUD timer position",
        lang.CHECK_LOCK_HUD_TOOLTIP or "Prevent dragging the speedrun timer HUD.",
        function()
            return sr.lockHud and true or false
        end,
        function(checked)
            sr.lockHud = checked and true or false
            ApplyHudLock()
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckSounds"),
        lang.CHECK_SOUNDS_LABEL or "Play timer sounds",
        lang.CHECK_SOUNDS_TOOLTIP or "Play audio cues when the timer auto-starts, reaches the warning threshold, and expires.",
        function()
            return sr.enableSounds and true or false
        end,
        function(checked)
            sr.enableSounds = checked and true or false
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckPulse"),
        lang.CHECK_PULSE_LABEL or "Pulse HUD border in warning window",
        lang.CHECK_PULSE_TOOLTIP or "Gently pulse the HUD border during the warning window until 0, increasing speed as time runs out.",
        function()
            return sr.enablePulse and true or false
        end,
        function(checked)
            sr.enablePulse = checked and true or false
            UpdateHudDisplay()
        end
    )

    local alphaLabel = Child(panel, "AlphaLabel")
    if alphaLabel and alphaLabel.SetText then
        alphaLabel:SetText(lang.ALPHA_LABEL or "HUD Opacity:")
    end
    local warnLabel = Child(panel, "WarningThresholdLabel")
    if warnLabel and warnLabel.SetText then
        warnLabel:SetText(lang.WARNING_THRESHOLD_LABEL or "Warning Threshold:")
    end
    local minLabel = Child(panel, "MinutesLabel")
    if minLabel and minLabel.SetText then
        minLabel:SetText(lang.MINUTES_LABEL_GENERAL or "Timer Minutes:")
    end

    BindSlider(panel, "AlphaSlider", "AlphaValue", 20, 100, 5, function()
        return math.floor(sr.hudAlpha * 100 + 0.5)
    end, function(v)
        sr.hudAlpha = v / 100
        ApplyHudAlpha()
    end)

    BindSlider(panel, "WarningThresholdSlider", "WarningThresholdValue", 0, 50, 5, function()
        return sr.warningThreshold
    end, function(v)
        sr.warningThreshold = v
        UpdatePulseCheckboxState(panel)
        UpdateHudDisplay()
    end)

    UpdatePulseCheckboxState(panel)

    BindButton(panel, "Reset", lang.BTN_RESET, lang.BTN_RESET_TOOLTIP)
    BindButton(panel, "Stop", lang.BTN_STOP, lang.BTN_STOP_TOOLTIP)
    BindButton(panel, "StartTimer", lang.BTN_START_TIMER, lang.BTN_START_TIMER_TOOLTIP)
    BindButton(panel, "GenReset", lang.BTN_GEN_RESET, lang.BTN_GEN_RESET_TOOLTIP)
    BindButton(panel, "GenStop", lang.BTN_GEN_STOP, lang.BTN_GEN_STOP_TOOLTIP)

    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    if minEdit then
        if minEdit.SetTextType and TEXT_TYPE_NUMERIC_UNSIGNED_INT then
            minEdit:SetTextType(TEXT_TYPE_NUMERIC_UNSIGNED_INT)
        end
        if minEdit.SetText and state.isGeneral and state.limitMinutes then
            minEdit:SetText(tostring(state.limitMinutes))
        end
    end
    UpdatePanelMode()
end

function SpeedRun.OnPanelShown(panel)
    SpeedRun.BindPanel(panel)
end

function SpeedRun.Initialize(savedVars)
    saved = savedVars
    SRTable()
    InitHudControl()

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

    SLASH_COMMANDS["/speedrun"] = function(arg)
        local lang = L()
        local text = string.lower(string.gsub(tostring(arg or ""), "^%s*(.-)%s*$", "%1"))
        if text == "reset" then
            SpeedRun.Reset()
            return
        end
        if text == "stop" then
            SpeedRun.Stop()
            return
        end
        local num = tonumber(text)
        if num then
            if num <= 0 then
                ChatSystem(lang.CHAT_INVALID_MINUTES or "SpeedRun: enter a positive number of minutes (e.g. /speedrun 25).")
                return
            end
            local info = GetCurrentZoneInfo()
            if not IsZoneEligible(info) then
                SpeedRun.StartGeneral(num)
                return
            end
        end
        ChatSystem(lang.CHAT_USAGE or "SpeedRun usage: /speedrun <minutes> | reset | stop")
    end
end

function SpeedRun_StartGeneral()
    local panel = GetPanel()
    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    local text = minEdit and minEdit.GetText and minEdit:GetText() or ""
    SpeedRun.StartGeneral(text)
end

function SpeedRun_ResetGeneral()
    local panel = GetPanel()
    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    local text = minEdit and minEdit.GetText and minEdit:GetText() or ""
    SpeedRun.StartGeneral(text)
end

function SpeedRun_Reset()
    SpeedRun.Reset()
end

function SpeedRun_Stop()
    SpeedRun.Stop()
end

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
    local sv = ZO_SavedVars:NewAccountWide("SpeedRunSaved", 1, nil, defaults, profile, displayName)
    SpeedRun.Initialize(sv)
end)
