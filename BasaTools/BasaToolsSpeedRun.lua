local ADDON_NAME = "BasaTools"
local TICK_EVENT = ADDON_NAME .. "SpeedRunTick"
local ARMED_TICK_EVENT = ADDON_NAME .. "SpeedRunArmedTick"
local EVENT_TAG = ADDON_NAME .. "SpeedRun"
local TAB_ICON = "EsoUI/Art/Icons/achievements_indexicon_dungeons_up.dds"

local STATE_IDLE = "IDLE"
local STATE_ARMED = "ARMED"
local STATE_RUNNING = "RUNNING"
local STATE_FINISHED = "FINISHED"

local YELLOW_FRACTION = 0.25
local COL_GREEN = { 0.15, 0.95, 0.25 }
local COL_YELLOW = { 1.00, 0.85, 0.15 }
local COL_RED = { 1.00, 0.25, 0.25 }

local SOUND_START_KEY = "BATTLEGROUND_FINAL_ROUND_STARTING"
local SOUND_WARNING_KEY = "BATTLEGROUND_ONE_MINUTE_WARNING"
local SOUND_EXPIRED_KEY = "BATTLEGROUND_COUNTDOWN_FINISH"

local TICK_MS_NORMAL = 200
local TICK_MS_PULSE = 50

BasaTools = BasaTools or {}
BasaTools.SpeedRun = BasaTools.SpeedRun or {}

local SpeedRun = BasaTools.SpeedRun
local saved = nil
local hudFragment = nil
local tickRegistered = false
local armedPollRegistered = false
local sliderBound = false
local pulseState = {
    active = false,
    r = 1,
    g = 0.85,
    b = 0.15,
    durationMs = 2000,
    lastDurationMs = 2000,
    testUntilS = 0,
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
    startTimeS = nil,
    endTimeS = nil,
    stopped = false,
    warned = false,
    expiredSoundPlayed = false,
}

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

local function SRTable()
    if not saved then
        return nil
    end
    if type(saved.speedRun) ~= "table" then
        saved.speedRun = {}
    end
    local sr = saved.speedRun
    if sr.enabled == nil then
        sr.enabled = true
    end
    if sr.vetOnly == nil then
        sr.vetOnly = true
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
    if type(sr.customDurations) ~= "table" then
        sr.customDurations = {}
    end
    return sr
end

local function GetHud()
    return rawget(_G, "BasaToolsSpeedRunHud")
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
        return "None"
    end
    return FormatTimeMMSS(minutes * 60)
end

local function Lerp(a, b, t)
    return a + (b - a) * t
end

local function CountdownColor(remainingS, totalS)
    if remainingS <= 0 or totalS <= 0 then
        return COL_RED[1], COL_RED[2], COL_RED[3]
    end
    local frac = remainingS / totalS
    if frac > 1 then
        frac = 1
    end
    if frac >= YELLOW_FRACTION then
        local t = (1 - frac) / (1 - YELLOW_FRACTION)
        return Lerp(COL_GREEN[1], COL_YELLOW[1], t), Lerp(COL_GREEN[2], COL_YELLOW[2], t), Lerp(COL_GREEN[3], COL_YELLOW[3], t)
    end
    local t = (YELLOW_FRACTION - frac) / YELLOW_FRACTION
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

local function ResolveDuration(info)
    local sr = SRTable()
    if sr and info.zoneId > 0 and type(sr.customDurations[info.zoneId]) == "number" then
        return sr.customDurations[info.zoneId], "Saved"
    end
    if BasaTools.LookupSpeedRunCatalog then
        local catMin = BasaTools.LookupSpeedRunCatalog(info.zoneId, info.zoneName)
        if type(catMin) == "number" then
            return catMin, "Catalog"
        end
    end
    if info.raidTargetMs and info.raidTargetMs > 0 then
        return info.raidTargetMs / 60000, "Trial"
    end
    return nil, "Unknown"
end

local function IsZoneEligible(info)
    local sr = SRTable()
    if not sr or not sr.enabled then
        return false, false
    end
    local isTrial = (info.raidTargetMs > 0) or info.raidInProgress
    if isTrial then
        return true, true
    end
    if not info.inDungeon then
        return false, false
    end
    if info.difficulty == DUNGEON_DIFFICULTY_VETERAN then
        return true, false
    end
    if not sr.vetOnly and info.difficulty == DUNGEON_DIFFICULTY_NORMAL then
        return true, false
    end
    return false, false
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

    local minLabel = Child(panel, "MinutesLabel")
    if minLabel and minLabel.SetText then
        minLabel:SetText(inInstance and "Override Minutes:" or "Timer Minutes:")
    end

    SetControlHidden(Child(panel, "ApplyMinutes"), not inInstance)
    SetControlHidden(Child(panel, "Reset"), not inInstance)
    SetControlHidden(Child(panel, "Stop"), not inInstance)
    SetControlHidden(Child(panel, "ClearSaved"), not inInstance)
    SetControlHidden(Child(panel, "Status"), not inInstance)

    SetControlHidden(Child(panel, "StartTimer"), inInstance)
    SetControlHidden(Child(panel, "GenReset"), inInstance)
    SetControlHidden(Child(panel, "GenStop"), inInstance)

    if inInstance then
        local statusLabel = Child(panel, "Status")
        if statusLabel and statusLabel.SetText then
            local zoneText = info.zoneName ~= "" and info.zoneName or "Instance"
            local limitText = state.limitMinutes and string.format("%.2g min (%s)", state.limitMinutes, state.limitSource) or "None"
            local modeText = state.stopped and "STOPPED" or state.mode
            statusLabel:SetText(string.format("Zone: %s\nLimit: %s  |  State: %s", zoneText, limitText, modeText))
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
    local testingGlow = pulseState.testUntilS > nowS
    local show = sr and sr.enabled and ((state.mode ~= STATE_IDLE and not state.stopped) or testingGlow)
    SetHudEnabled(show)
    if not show then
        pulseState.active = false
        SetHudBorderDefault(hud)
        return
    end
    ApplyHudAlpha()

    if testingGlow and (state.mode == STATE_IDLE or state.stopped) then
        local titleLabel = Child(hud, "Title")
        local timerLabel = Child(hud, "Timer")
        local progress = 1 - ((pulseState.testUntilS - nowS) / 20.0)
        if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end
        local r = Lerp(COL_YELLOW[1], COL_RED[1], progress)
        local g = Lerp(COL_YELLOW[2], COL_RED[2], progress)
        local b = Lerp(COL_YELLOW[3], COL_RED[3], progress)
        if titleLabel and titleLabel.SetText then
            titleLabel:SetText("Glow Preview")
        end
        if timerLabel and timerLabel.SetText then
            timerLabel:SetColor(r, g, b, 1)
            timerLabel:SetText(FormatTimeMMSS(pulseState.testUntilS - nowS))
        end
        pulseState.active = true
        pulseState.r, pulseState.g, pulseState.b = r, g, b
        pulseState.durationMs = 2000 * (0.125 ^ progress)
        UpdateNativeGlow(hud)
        return
    end

    local titleLabel = Child(hud, "Title")
    local timerLabel = Child(hud, "Timer")
    if titleLabel and titleLabel.SetText then
        if state.isGeneral then
            titleLabel:SetText(state.limitMinutes and "Timer" or "Stopwatch")
        else
            local badge = "(Norm)"
            if state.isTrial then
                badge = "(Trial)"
            elseif state.difficulty == DUNGEON_DIFFICULTY_VETERAN then
                badge = "(Vet)"
            end
            local name = state.zoneName ~= "" and state.zoneName or "Dungeon"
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
            timerLabel:SetText("Ready (" .. FormatMinutesLabel(state.limitMinutes) .. ")")
        else
            timerLabel:SetText("Ready (No limit)")
        end
        return
    end

    local curS = (state.mode == STATE_FINISHED and state.endTimeS) or nowS
    local elapsedS = math.max(0, curS - (state.startTimeS or curS))
    local wantPulse = false

    if state.limitMinutes then
        local totalS = state.limitMinutes * 60
        local remainingS = totalS - elapsedS
        local r, g, b = CountdownColor(remainingS, totalS)
        timerLabel:SetColor(r, g, b, 1)

        if state.mode == STATE_RUNNING then
            if remainingS <= 0 then
                if not state.expiredSoundPlayed then
                    state.expiredSoundPlayed = true
                    state.warned = true
                    PlayTimerSound(SOUND_EXPIRED_KEY)
                end
            elseif remainingS <= (totalS * YELLOW_FRACTION) then
                if not state.warned then
                    state.warned = true
                    PlayTimerSound(SOUND_WARNING_KEY)
                end
                if sr and sr.enablePulse then
                    wantPulse = true
                    local progress = 1 - (remainingS / (totalS * YELLOW_FRACTION))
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
    local testingGlow = pulseState.testUntilS > GetFrameTimeSeconds()
    if state.mode ~= STATE_RUNNING and not testingGlow then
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

local function ArmForZone(info, isTrial)
    StopTick()
    StopArmedPoll()
    local limitMinutes, limitSource = ResolveDuration(info)
    state.mode = STATE_ARMED
    state.zoneId = info.zoneId
    state.zoneName = info.zoneName
    state.difficulty = info.difficulty
    state.isTrial = isTrial
    state.isGeneral = false
    state.limitMinutes = limitMinutes
    state.limitSource = limitSource
    state.startTimeS = nil
    state.endTimeS = nil
    state.stopped = false
    state.warned = false
    state.expiredSoundPlayed = false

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
    state.mode = STATE_IDLE
    state.zoneId = 0
    state.zoneName = ""
    state.difficulty = 0
    state.isTrial = false
    state.isGeneral = false
    state.limitMinutes = nil
    state.limitSource = "None"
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
    local eligible, isTrial = IsZoneEligible(info)
    if not eligible then
        if not state.isGeneral then
            ResetToIdle()
        else
            UpdatePanelMode()
        end
        return
    end
    if forceRearm or state.mode == STATE_IDLE or state.isGeneral or info.zoneId ~= state.zoneId then
        ArmForZone(info, isTrial)
    else
        UpdateHudDisplay()
        UpdatePanelMode()
    end
end

function SpeedRun.SetMinutes(minutes)
    local m = tonumber(minutes)
    if not m or m <= 0 then
        ChatSystem("BasaTools SpeedRun: enter a positive number of minutes (e.g. /speedrun 25).")
        return false
    end
    local sr = SRTable()
    local info = GetCurrentZoneInfo()
    local eligible, isTrial = IsZoneEligible(info)
    if not eligible then
        SpeedRun.StartGeneral(m)
        return true
    end
    if sr and info.zoneId > 0 then
        sr.customDurations[info.zoneId] = m
    end
    if state.mode == STATE_IDLE then
        ArmForZone(info, isTrial)
    end
    state.limitMinutes = m
    state.limitSource = "Saved"
    state.stopped = false
    UpdateHudDisplay()
    UpdatePanelMode()
    ChatSystem(string.format("BasaTools SpeedRun: timer set to %.2g min for %s.", m, info.zoneName ~= "" and info.zoneName or "current zone"))
    return true
end

function SpeedRun.StartGeneral(minutes)
    local m = tonumber(minutes)
    if m and m <= 0 then
        m = nil
    end
    StopTick()
    StopArmedPoll()
    state.mode = STATE_RUNNING
    state.zoneId = 0
    state.zoneName = ""
    state.difficulty = 0
    state.isTrial = false
    state.isGeneral = true
    state.limitMinutes = m
    state.limitSource = m and "General" or "Stopwatch"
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
    local info = GetCurrentZoneInfo()
    local eligible, isTrial = IsZoneEligible(info)
    if not eligible then
        ResetToIdle()
        return
    end
    ArmForZone(info, isTrial)
    ChatSystem("BasaTools SpeedRun: timer reset (waiting for combat).")
end

function SpeedRun.Stop()
    StopTick()
    StopArmedPoll()
    state.stopped = true
    if state.mode == STATE_RUNNING then
        state.mode = STATE_FINISHED
        state.endTimeS = GetFrameTimeSeconds()
    end
    UpdateHudDisplay()
    UpdatePanelMode()
    ChatSystem("BasaTools SpeedRun: timer stopped.")
end

function SpeedRun.ClearSaved()
    local sr = SRTable()
    local info = GetCurrentZoneInfo()
    if sr and info.zoneId > 0 then
        sr.customDurations[info.zoneId] = nil
    end
    local limitMinutes, limitSource = ResolveDuration(info)
    state.limitMinutes = limitMinutes
    state.limitSource = limitSource
    UpdateHudDisplay()
    UpdatePanelMode()
    ChatSystem("BasaTools SpeedRun: cleared saved custom duration for current zone.")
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
end

local function BindAlphaSlider(panel)
    local slider = Child(panel, "AlphaSlider")
    local valLabel = Child(panel, "AlphaValue")
    local sr = SRTable()
    if not slider or not sr then
        return
    end
    local pct = math.floor(sr.hudAlpha * 100 + 0.5)
    if not sliderBound then
        if slider.SetMinMax then
            slider:SetMinMax(20, 100)
        end
        if slider.SetValueStep then
            slider:SetValueStep(5)
        end
        if slider.SetHandler then
            slider:SetHandler("OnValueChanged", function(_, value)
                local v = math.floor((tonumber(value) or 95) + 0.5)
                if v < 20 then
                    v = 20
                elseif v > 100 then
                    v = 100
                end
                sr.hudAlpha = v / 100
                if valLabel and valLabel.SetText then
                    valLabel:SetText(v .. "%")
                end
                ApplyHudAlpha()
            end)
        end
        sliderBound = true
    end
    if slider.SetValue then
        slider:SetValue(pct)
    end
    if valLabel and valLabel.SetText then
        valLabel:SetText(pct .. "%")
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

    BasaTools.BindCheck(
        Child(panel, "CheckEnabled"),
        "Enable Speedrun Timer HUD",
        "Show the speedrun timer HUD when entering an eligible Veteran 4-person dungeon or Trial.",
        function()
            return sr.enabled and true or false
        end,
        function(checked)
            sr.enabled = checked and true or false
            EvaluateZone(false)
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckVetOnly"),
        "Veteran dungeons only (4-person)",
        "Only arm in Veteran 4-person dungeons. Uncheck to also arm in Normal dungeons for practice.",
        function()
            return sr.vetOnly and true or false
        end,
        function(checked)
            sr.vetOnly = checked and true or false
            EvaluateZone(true)
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckLockHud"),
        "Lock HUD timer position",
        "Prevent dragging the speedrun timer HUD.",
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
        "Play timer sounds",
        "Play audio cues when the timer auto-starts, reaches 25% warning, and expires.",
        function()
            return sr.enableSounds and true or false
        end,
        function(checked)
            sr.enableSounds = checked and true or false
        end
    )
    BasaTools.BindCheck(
        Child(panel, "CheckPulse"),
        "Pulse HUD border in warning window",
        "Gently pulse the HUD border from 25% remaining until 0, increasing speed as time runs out.",
        function()
            return sr.enablePulse and true or false
        end,
        function(checked)
            sr.enablePulse = checked and true or false
            UpdateHudDisplay()
        end
    )

    BindAlphaSlider(panel)

    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    if minEdit and minEdit.SetText and state.limitMinutes then
        minEdit:SetText(tostring(state.limitMinutes))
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
            local eligible, isTrial = IsZoneEligible(info)
            if eligible then
                ArmForZone(info, isTrial)
            end
        elseif state.isTrial and info.raidTargetMs > 0 and state.limitSource ~= "Saved" then
            state.limitMinutes = info.raidTargetMs / 60000
            state.limitSource = "Trial"
        end
        if state.mode == STATE_ARMED then
            BeginRunning()
        end
    end)

    local function FinishActiveRun()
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

    SLASH_COMMANDS["/speedrun"] = function(arg)
        local text = string.lower(string.gsub(tostring(arg or ""), "^%s*(.-)%s*$", "%1"))
        if text == "reset" then
            SpeedRun.Reset()
            return
        end
        if text == "stop" then
            SpeedRun.Stop()
            return
        end
        if text == "clear" then
            SpeedRun.ClearSaved()
            return
        end
        local num = tonumber(text)
        if num then
            SpeedRun.SetMinutes(num)
            return
        end
        ChatSystem("BasaTools /speedrun usage: /speedrun <minutes> | reset | stop | clear")
    end
end

function BasaTools_SpeedRunApplyMinutes()
    local panel = GetPanel()
    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    if not minEdit or not minEdit.GetText then
        return
    end
    SpeedRun.SetMinutes(minEdit:GetText())
end

function BasaTools_SpeedRunStartGeneral()
    local panel = GetPanel()
    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    local text = minEdit and minEdit.GetText and minEdit:GetText() or ""
    SpeedRun.StartGeneral(text)
end

function BasaTools_SpeedRunResetGeneral()
    local panel = GetPanel()
    local minEdit = Child(Child(panel, "MinutesBackdrop"), "Edit")
    local text = minEdit and minEdit.GetText and minEdit:GetText() or ""
    SpeedRun.StartGeneral(text)
end

function BasaTools_SpeedRunReset()
    SpeedRun.Reset()
end

function BasaTools_SpeedRunStop()
    SpeedRun.Stop()
end

function BasaTools_SpeedRunClear()
    SpeedRun.ClearSaved()
end

function BasaTools_SpeedRunTestGlow()
    pulseState.testUntilS = GetFrameTimeSeconds() + 20.0
    StartTick()
    UpdateHudDisplay()
end

BasaTools.RegisterTab({
    id = "SpeedRun",
    title = "SpeedRun",
    tooltip = "Dungeon & Trial speedrun timer, or general-purpose timer.",
    texture = TAB_ICON,
    panelTemplate = "BasaToolsSpeedRunPanel",
    usesOutput = false,
    fillPanel = true,
    available = function()
        return true
    end,
    buildPanel = function(panel)
        SpeedRun.BindPanel(panel)
    end,
    onShown = function(panel)
        SpeedRun.OnPanelShown(panel)
    end,
    getHelp = function()
        return table.concat({
            "In Veteran 4-person dungeons and Trials, SpeedRun arms on entry and starts when you or any group member enters combat (ignoring 1-HP critters).",
            "Color shifts smoothly from Green (100%) to Yellow (25%) to Red (0%), then counts up negatively (-MM:SS) after expiration.",
            "Trials and Dungeon Finder (LFG) runs stop automatically on completion. Note: exiting the instance resets the timer.",
            "Outside a dungeon/trial, use Start Timer with optional minutes for a general-purpose countdown or stopwatch.",
        }, "\n")
    end,
    onInit = function(savedVars)
        SpeedRun.Initialize(savedVars)
    end,
})
