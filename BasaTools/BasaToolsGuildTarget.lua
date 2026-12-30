local ADDON_NAME = "BasaTools"
local EVENT_NS = ADDON_NAME .. "GuildTarget"
local LABEL_SUFFIX = "BasaToolsGuildTag"
local BG_SUFFIX = "BasaToolsGuildTagBG"
local GUILD_ICON = "|t18:18:EsoUI/Art/MainMenu/menuBar_guilds_up.dds|t "
local DEFAULT_R, DEFAULT_G, DEFAULT_B = 0.43, 0.91, 0.66
local MAX_TAG_WIDTH = 360

BasaTools = BasaTools or {}
BasaTools.GuildTarget = BasaTools.GuildTarget or {}

local GuildTarget = BasaTools.GuildTarget

local saved = nil
local rosterByAccount = {}
local rosterBuilt = false
local eventsRegistered = false
local themeListenerBound = false

local function TweaksTable()
    if not saved then
        return nil
    end
    if type(saved.uiTweaks) ~= "table" then
        saved.uiTweaks = {}
    end
    return saved.uiTweaks
end

function GuildTarget.IsEnabled()
    local tweaks = TweaksTable()
    return tweaks and tweaks.guildTargetTag and true or false
end

function GuildTarget.NormalizeAccount(name)
    if type(name) ~= "string" or name == "" then
        return ""
    end
    local trimmed = string.gsub(name, "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    if string.sub(trimmed, 1, 1) == "@" then
        trimmed = string.sub(trimmed, 2)
    end
    return string.lower(trimmed)
end

function GuildTarget.RebuildRoster()
    local map = {}
    local getNumGuilds = rawget(_G, "GetNumGuilds")
    local getGuildId = rawget(_G, "GetGuildId")
    local getGuildName = rawget(_G, "GetGuildName")
    local getNumMembers = rawget(_G, "GetNumGuildMembers")
    local getMemberInfo = rawget(_G, "GetGuildMemberInfo")

    if type(getNumGuilds) ~= "function"
        or type(getGuildId) ~= "function"
        or type(getGuildName) ~= "function"
        or type(getNumMembers) ~= "function"
        or type(getMemberInfo) ~= "function"
    then
        rosterByAccount = map
        rosterBuilt = false
        return map
    end

    local numGuilds = getNumGuilds() or 0
    for g = 1, numGuilds do
        local guildId = getGuildId(g)
        local guildName = guildId and getGuildName(guildId)
        if type(guildName) == "string" and guildName ~= "" then
            local memberCount = getNumMembers(guildId) or 0
            for m = 1, memberCount do
                local displayName = getMemberInfo(guildId, m)
                local key = GuildTarget.NormalizeAccount(displayName)
                if key ~= "" then
                    local list = map[key]
                    if not list then
                        list = {}
                        map[key] = list
                    end
                    list[#list + 1] = guildName
                end
            end
        end
    end

    rosterByAccount = map
    rosterBuilt = true
    return map
end

function GuildTarget.GetSharedGuilds(displayName)
    if not rosterBuilt then
        GuildTarget.RebuildRoster()
    end
    local key = GuildTarget.NormalizeAccount(displayName)
    if key == "" then
        return nil
    end
    local guilds = rosterByAccount[key]
    if not guilds or #guilds == 0 then
        return nil
    end
    return guilds
end

function GuildTarget.FormatGuildTag(guilds)
    if type(guilds) ~= "table" or #guilds == 0 then
        return ""
    end
    return GUILD_ICON .. "<" .. table.concat(guilds, " · ") .. ">"
end

local function GetGuildTagRGB()
    if BasaTools.GetTheme and BasaTools.HexToRGB then
        local theme = BasaTools.GetTheme()
        if theme and theme.guildTag then
            return BasaTools.HexToRGB(theme.guildTag)
        end
    end
    return DEFAULT_R, DEFAULT_G, DEFAULT_B
end

local function IsPillEnabled()
    local tweaks = TweaksTable()
    if not tweaks then
        return true
    end
    return tweaks.guildTargetPill ~= false
end

local function EnsureTagBackdrop(parentFrame, label)
    if not parentFrame or not label or type(parentFrame.GetNamedChild) ~= "function" then
        return nil
    end
    local bg = parentFrame:GetNamedChild(BG_SUFFIX)
    if bg then
        return bg
    end
    local wm = rawget(_G, "WINDOW_MANAGER")
    local ctBackdrop = rawget(_G, "CT_BACKDROP")
    if not wm or not ctBackdrop or type(wm.CreateControl) ~= "function" or type(parentFrame.GetName) ~= "function" then
        return nil
    end
    bg = wm:CreateControl(parentFrame:GetName() .. BG_SUFFIX, parentFrame, ctBackdrop)
    if not bg then
        return nil
    end
    if bg.SetEdgeSize then
        bg:SetEdgeSize(1)
    end
    if bg.SetMouseEnabled then
        bg:SetMouseEnabled(false)
    end
    if bg.SetDrawTier and DT_HIGH then
        bg:SetDrawTier(DT_HIGH)
    end
    if bg.SetDrawLevel then
        bg:SetDrawLevel(0)
    end
    if label.SetDrawLevel then
        label:SetDrawLevel(1)
    end
    bg:SetAnchor(TOPLEFT, label, TOPLEFT, -8, -2)
    bg:SetAnchor(BOTTOMRIGHT, label, BOTTOMRIGHT, 8, 2)
    bg:SetHidden(true)
    return bg
end

local function EnsureTagLabel(parentFrame)
    if not parentFrame or type(parentFrame.GetNamedChild) ~= "function" then
        return nil
    end
    local label = parentFrame:GetNamedChild(LABEL_SUFFIX)
    if label then
        return label
    end
    local wm = rawget(_G, "WINDOW_MANAGER")
    if not wm or type(wm.CreateControl) ~= "function" or type(parentFrame.GetName) ~= "function" then
        return nil
    end
    label = wm:CreateControl(parentFrame:GetName() .. LABEL_SUFFIX, parentFrame, CT_LABEL)
    label:SetFont("ZoFontGameShadow")
    label:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
    label:SetVerticalAlignment(TEXT_ALIGN_TOP)
    local r, g, b = GetGuildTagRGB()
    label:SetColor(r, g, b, 1)
    if label.SetDimensionConstraints then
        label:SetDimensionConstraints(0, 0, MAX_TAG_WIDTH, 0)
    end
    if label.SetWrapMode and TEXT_WRAP_MODE_ELLIPSIS then
        label:SetWrapMode(TEXT_WRAP_MODE_ELLIPSIS)
    end
    if label.SetMouseEnabled then
        label:SetMouseEnabled(false)
    end
    if label.SetDrawTier and DT_HIGH then
        label:SetDrawTier(DT_HIGH)
    end
    label:SetHidden(true)
    return label
end

local function AnchorDefaultFrameLabel(frame, label)
    local caption = frame:GetNamedChild("Caption")
    local anchorTarget = frame
    if caption and type(caption.IsHidden) == "function" and not caption:IsHidden() then
        local txt = type(caption.GetText) == "function" and caption:GetText() or ""
        if type(txt) == "string" and txt ~= "" then
            anchorTarget = caption
        end
    end
    if label.ClearAnchors then
        label:ClearAnchors()
    end
    label:SetAnchor(TOP, anchorTarget, BOTTOM, 0, 4)
end

local function AnchorBuiFrameLabel(frame, label)
    local lplate = frame.lplate or frame:GetNamedChild("LPlate") or frame
    if label.ClearAnchors then
        label:ClearAnchors()
    end
    label:SetAnchor(TOP, lplate, BOTTOM, 0, 4)
end

local function ApplyTagToFrame(frame, anchorFn, text)
    if not frame then
        return
    end
    if text == "" then
        local existing = type(frame.GetNamedChild) == "function" and frame:GetNamedChild(LABEL_SUFFIX)
        if existing then
            existing:SetText("")
            existing:SetHidden(true)
        end
        local existingBg = type(frame.GetNamedChild) == "function" and frame:GetNamedChild(BG_SUFFIX)
        if existingBg then
            existingBg:SetHidden(true)
        end
        return
    end
    local label = EnsureTagLabel(frame)
    if not label then
        return
    end
    local r, g, b = GetGuildTagRGB()
    if label.SetColor then
        label:SetColor(r, g, b, 1)
    end
    anchorFn(frame, label)
    label:SetText(text)
    label:SetHidden(false)
    local bg = EnsureTagBackdrop(frame, label)
    if bg then
        if IsPillEnabled() then
            if BasaTools.ApplyBackdropStyle then
                BasaTools.ApplyBackdropStyle(bg, "pill")
            end
            bg:SetHidden(false)
        else
            bg:SetHidden(true)
        end
    end
end

function GuildTarget.ResolveTargetGuildText()
    if not GuildTarget.IsEnabled() then
        return ""
    end
    local doesExist = rawget(_G, "DoesUnitExist")
    local isPlayer = rawget(_G, "IsUnitPlayer")
    local getDisplay = rawget(_G, "GetUnitDisplayName")
    if type(doesExist) ~= "function" or type(isPlayer) ~= "function" or type(getDisplay) ~= "function" then
        return ""
    end
    if not doesExist("reticleover") or not isPlayer("reticleover") then
        return ""
    end
    local areEqual = rawget(_G, "AreUnitsEqual")
    if type(areEqual) == "function" and areEqual("player", "reticleover") then
        return ""
    end
    local displayName = getDisplay("reticleover")
    local getSelf = rawget(_G, "GetDisplayName")
    if type(getSelf) == "function" then
        local selfKey = GuildTarget.NormalizeAccount(getSelf())
        if selfKey ~= "" and selfKey == GuildTarget.NormalizeAccount(displayName) then
            return ""
        end
    end
    local guilds = GuildTarget.GetSharedGuilds(displayName)
    return GuildTarget.FormatGuildTag(guilds)
end

function GuildTarget.UpdateTarget()
    local text = GuildTarget.ResolveTargetGuildText()
    local defaultFrame = rawget(_G, "ZO_TargetUnitFramereticleover")
    local buiFrame = rawget(_G, "BUI_TargetFrame")

    ApplyTagToFrame(defaultFrame, AnchorDefaultFrameLabel, text)
    ApplyTagToFrame(buiFrame, AnchorBuiFrameLabel, text)
end

local function RegisterEvents()
    if eventsRegistered then
        return
    end
    local em = rawget(_G, "EVENT_MANAGER")
    if type(em) ~= "table" or type(em.RegisterForEvent) ~= "function" then
        return
    end
    eventsRegistered = true

    local function OnRosterChanged()
        GuildTarget.RebuildRoster()
        GuildTarget.UpdateTarget()
    end

    local rosterEvents = {
        "EVENT_PLAYER_ACTIVATED",
        "EVENT_GUILD_MEMBER_ADDED",
        "EVENT_GUILD_MEMBER_REMOVED",
        "EVENT_GUILD_SELF_JOINED_GUILD",
        "EVENT_GUILD_SELF_LEFT_GUILD",
        "EVENT_GUILD_DATA_LOADED",
    }
    for i = 1, #rosterEvents do
        local ev = rawget(_G, rosterEvents[i])
        if ev ~= nil then
            em:RegisterForEvent(EVENT_NS .. rosterEvents[i], ev, OnRosterChanged)
        end
    end

    local reticleEvent = rawget(_G, "EVENT_RETICLE_TARGET_CHANGED")
    if reticleEvent ~= nil then
        em:RegisterForEvent(EVENT_NS .. "Reticle", reticleEvent, function()
            GuildTarget.UpdateTarget()
        end)
    end
end

function GuildTarget.Initialize(savedVars)
    saved = savedVars
    local tweaks = TweaksTable()
    if tweaks then
        if tweaks.guildTargetTag == nil then
            tweaks.guildTargetTag = true
        end
        if tweaks.guildTargetPill == nil then
            tweaks.guildTargetPill = true
        end
    end
    if not themeListenerBound and BasaTools.RegisterThemeListener then
        themeListenerBound = true
        BasaTools.RegisterThemeListener(function()
            GuildTarget.UpdateTarget()
        end)
    end
    RegisterEvents()
    GuildTarget.RebuildRoster()
end

GuildTarget._test = {
    SnapshotState = function()
        return {
            saved = saved,
            rosterByAccount = rosterByAccount,
            rosterBuilt = rosterBuilt,
            eventsRegistered = eventsRegistered,
        }
    end,
    RestoreState = function(snap)
        saved = snap.saved
        rosterByAccount = snap.rosterByAccount
        rosterBuilt = snap.rosterBuilt
        eventsRegistered = snap.eventsRegistered
    end,
}
