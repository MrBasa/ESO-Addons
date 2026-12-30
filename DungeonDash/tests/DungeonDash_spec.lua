if not Taneth then return end

local REAL_G = _G

Taneth("DungeonDash", function()
    local DD = DungeonDash
    local T = DD._test
    local snap
    local activeStubs
    local nowS
    local epochS
    local playedSounds
    local registeredUpdates

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function NewScratchSaved()
        return {
            enabled = true,
            incompleteOnly = true,
            lockHud = false,
            enableSounds = false,
            enablePulse = true,
            warningThreshold = 20,
            hudAlpha = 0.95,
            hudPos = { x = 400, y = 120 },
        }
    end

    local function MakeMockLabel()
        local obj = { text = nil, color = nil, hidden = false, anchors = {} }
        obj.SetText = function(self, t) self.text = t end
        obj.GetText = function(self) return self.text end
        obj.SetColor = function(self, r, g, b, a) self.color = { r, g, b, a } end
        obj.SetHidden = function(self, h) self.hidden = h end
        obj.SetAlpha = function(self, a) self.alpha = a end
        obj.SetTexture = function(self, tex) self.texture = tex end
        obj.SetLinkEnabled = function() end
        obj.ClearAnchors = function(self) self.anchors = {} end
        obj.SetAnchor = function(self, ...) table.insert(self.anchors, { ... }) end
        obj.SetEdgeColor = function(self, r, g, b, a) self.edgeColor = { r, g, b, a } end
        return obj
    end

    local function MakeMockHud()
        local children = {
            BG = MakeMockLabel(),
            Glow1 = MakeMockLabel(),
            Glow2 = MakeMockLabel(),
            Glow3 = MakeMockLabel(),
            StatusIcon = MakeMockLabel(),
            Title = MakeMockLabel(),
            Timer = MakeMockLabel(),
            ProgressTrack = MakeMockLabel(),
            ProgressFill = MakeMockLabel(),
        }
        children.ProgressTrack.width = 236
        children.ProgressTrack.GetWidth = function(self) return self.width end
        children.ProgressFill.SetWidth = function(self, w) self.width = w end
        local hud = {
            hidden = true,
            alpha = 1,
            movable = true,
            left = 250,
            top = 350,
            anchors = {},
            children = children,
        }
        hud.GetNamedChild = function(_, name) return children[name] end
        hud.SetHidden = function(self, h) self.hidden = h end
        hud.IsHidden = function(self) return self.hidden end
        hud.SetAlpha = function(self, a) self.alpha = a end
        hud.SetMovable = function(self, m) self.movable = m end
        hud.GetLeft = function(self) return self.left end
        hud.GetTop = function(self) return self.top end
        hud.ClearAnchors = function(self) self.anchors = {} end
        hud.SetAnchor = function(self, ...) table.insert(self.anchors, { ... }) end
        return hud
    end

    local function MakeMockAnimationManager()
        local stats = { plays = 0, stops = 0, durations = {} }
        local mgr = {
            CreateTimeline = function()
                local anims = {}
                local tl = {
                    SetPlaybackType = function() end,
                    InsertAnimation = function()
                        local anim = {
                            SetAlphaValues = function() end,
                            SetDuration = function(_, ms) table.insert(stats.durations, ms) end,
                            SetEasingFunction = function() end,
                        }
                        table.insert(anims, anim)
                        return anim
                    end,
                    PlayFromStart = function() stats.plays = stats.plays + 1 end,
                    Stop = function() stats.stops = stats.stops + 1 end,
                }
                return tl
            end,
        }
        return mgr, stats
    end

    before_each(function()
        snap = T.SnapshotState()
        activeStubs = {}
        nowS = 100
        epochS = 10000
        playedSounds = {}
        registeredUpdates = {}
        T.ClearAchievementCache()
        StubGlobal("GetFrameTimeSeconds", function() return nowS end)
        StubGlobal("GetTimeStamp", function() return epochS end)
        StubGlobal("SOUNDS", {
            BATTLEGROUND_FINAL_ROUND_STARTING = "start_sfx",
            BATTLEGROUND_ONE_MINUTE_WARNING = "warn_sfx",
            BATTLEGROUND_COUNTDOWN_FINISH = "expired_sfx",
        })
        StubGlobal("PlaySound", function(key) table.insert(playedSounds, key) end)
        StubGlobal("EVENT_MANAGER", {
            RegisterForUpdate = function(_, name, ms, fn)
                registeredUpdates[name] = { ms = ms, fn = fn }
            end,
            UnregisterForUpdate = function(_, name)
                registeredUpdates[name] = nil
            end,
            RegisterForEvent = function() end,
            UnregisterForEvent = function() end,
        })
        StubGlobal("DUNGEON_DIFFICULTY_NORMAL", 1)
        StubGlobal("DUNGEON_DIFFICULTY_VETERAN", 2)
        StubGlobal("ZO_SimpleSceneFragment", nil)
        StubGlobal("HUD_SCENE", nil)
        StubGlobal("HUD_UI_SCENE", nil)
        StubGlobal("DungeonDashHud", nil)
        StubGlobal("DungeonDashLamStatus", nil)
        StubGlobal("BasaTools", nil)
        StubGlobal("CALLBACK_MANAGER", nil)
        T.SetSaved(NewScratchSaved())
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        T.RestoreState(snap)
    end)

    describe("Catalog, Defaults & Helpers", function()
        it("looks up base-game, DLC, and aliased dungeon durations", function()
            local min1 = DD.LookupCatalog(nil, "Fungal Grotto I")
            assert.equals(20, min1)

            local min2 = DD.LookupCatalog(nil, "THE BANISHED CELLS II^n")
            assert.equals(20, min2)

            local min3 = DD.LookupCatalog(nil, "Black Drake Villa")
            assert.equals(25, min3)

            local min4 = DD.LookupCatalog(nil, "Fang Lair")
            assert.equals(30, min4)

            assert.equals(30, DD.LookupCatalog(nil, "City of Ash II"))
            assert.equals(30, DD.LookupCatalog(nil, "Crypt of Hearts II"))
            assert.equals(45, DD.LookupCatalog(nil, "Imperial City Prison"))
            assert.equals(35, DD.LookupCatalog(nil, "Lair of Maarselok"))
            assert.equals(35, DD.LookupCatalog(nil, "The Cauldron"))
            assert.equals(25, DD.LookupCatalog(nil, "Coral Aerie"))
            assert.equals(30, DD.LookupCatalog(nil, "Naj-Caldeesh"))
            assert.equals(30, DD.LookupCatalog(nil, "Black Gem Foundry"))

            assert.is_nil(DD.LookupCatalog(nil, "Totally Unknown Zone"))

            local origAliases = DD.L.DUNGEON_NAMES
            DD.L.DUNGEON_NAMES = { ["festung grauenfrost"] = "direfrost keep" }
            local aliasMin = DD.LookupCatalog(nil, "Festung Grauenfrost")
            DD.L.DUNGEON_NAMES = origAliases
            assert.equals(20, aliasMin)
        end)

        it("normalizes warning thresholds to multiples of 5 clamped to 0..50", function()
            assert.equals(20, T.NormalizeThreshold(nil))
            assert.equals(20, T.NormalizeThreshold("bad"))
            assert.equals(0, T.NormalizeThreshold(-10))
            assert.equals(0, T.NormalizeThreshold(2))
            assert.equals(5, T.NormalizeThreshold(3))
            assert.equals(25, T.NormalizeThreshold(24))
            assert.equals(50, T.NormalizeThreshold(99))
        end)

        it("SRTable backfills defaults and clamps hudAlpha to 0.2..1.0", function()
            T.SetSaved({ hudAlpha = 0.05, warningThreshold = 23 })
            local sr = T.SRTable()
            assert.is_true(sr.enabled)
            assert.is_true(sr.incompleteOnly)
            assert.is_false(sr.lockHud)
            assert.is_true(sr.enableSounds)
            assert.is_true(sr.enablePulse)
            assert.equals(0.2, sr.hudAlpha)
            assert.equals(25, sr.warningThreshold)
            assert.equals(400, sr.hudPos.x)
            assert.equals(120, sr.hudPos.y)

            T.SetSaved({ hudAlpha = 5.0 })
            assert.equals(1.0, T.SRTable().hudAlpha)

            T.SetSaved({ hudAlpha = "bad" })
            assert.equals(0.95, T.SRTable().hudAlpha)

            T.SetSaved(nil)
            assert.is_nil(T.SRTable())
        end)

        it("formats MM:SS durations and nil minute labels", function()
            assert.equals("00:00", T.FormatTimeMMSS(0))
            assert.equals("01:05", T.FormatTimeMMSS(65))
            assert.equals("25:00", T.FormatTimeMMSS(1500))
            assert.equals("01:00", T.FormatTimeMMSS(-60))
            assert.equals("None", T.FormatMinutesLabel(nil))
            assert.equals("20:00", T.FormatMinutesLabel(20))
        end)

        it("interpolates countdown colors across green, yellow, and red", function()
            local r1, g1, b1 = T.CountdownColor(100, 100, 0.2)
            assert.is_true(g1 > r1 and g1 > 0.9)
            assert.is_true(b1 > 0.2)

            local r2, g2, b2 = T.CountdownColor(20, 100, 0.2)
            assert.is_true(math.abs(r2 - 1.0) < 0.01)
            assert.is_true(math.abs(g2 - 0.85) < 0.01)
            assert.is_true(math.abs(b2 - 0.15) < 0.01)

            local r3, g3 = T.CountdownColor(0, 100, 0.2)
            assert.is_true(math.abs(r3 - 1.0) < 0.01)
            assert.is_true(g3 < 0.3)

            -- When warnFrac is 0, midpoint lerps straight between green and red.
            local rm, gm = T.CountdownColor(50, 100, 0)
            assert.is_true(rm > 0.5 and rm < 0.65)
            assert.is_true(gm > 0.55 and gm < 0.65)
        end)
    end)

    describe("Achievement Matching, Discovery & Eligibility", function()
        it("matches timed speedrun descriptions and rejects no-death achievements", function()
            local ok1, exact1 = T.MatchesSpeedrunDescription(
                "defeat all bosses in fang lair within 30 minutes.",
                "fang lair",
                "30"
            )
            assert.is_true(ok1)
            assert.is_true(exact1)

            local ok2 = T.MatchesSpeedrunDescription(
                "complete fang lair within 30 minutes without suffering a death.",
                "fang lair",
                "30"
            )
            assert.is_false(ok2)

            local ok3 = T.MatchesSpeedrunDescription(
                "defeat the final boss in fang lair.",
                "fang lair",
                "30"
            )
            assert.is_false(ok3)
        end)

        it("scans top-level and subcategory achievements, preferring exact limit match and caching", function()
            local scanCalls = 0
            local achs = {
                [101] = "Complete Fang Lair within 30 minutes without suffering a death.",
                [102] = "Complete Fang Lair within 45 minutes.",
                [103] = "Defeat all bosses in Fang Lair within 30 minutes.",
            }
            StubGlobal("GetNumAchievementCategories", function()
                scanCalls = scanCalls + 1
                return 1
            end)
            StubGlobal("GetAchievementCategoryInfo", function() return "", 1, 1 end)
            StubGlobal("GetAchievementSubCategoryInfo", function() return "", 2 end)
            StubGlobal("GetAchievementId", function(_, subIdx, achIdx)
                if subIdx == nil then return 101 end
                return achIdx == 1 and 102 or 103
            end)
            StubGlobal("GetAchievementInfo", function(id) return "Name", achs[id] or "" end)

            local id = T.LookupSpeedrunAchievementId("Fang Lair", 30)
            assert.equals(103, id)
            assert.equals(1, scanCalls)

            -- Cached lookup does not re-scan
            assert.equals(103, T.LookupSpeedrunAchievementId("Fang Lair", 30))
            assert.equals(1, scanCalls)

            -- Cached miss returns nil without re-scanning
            assert.is_nil(T.LookupSpeedrunAchievementId("No Such Dungeon", 20))
            assert.equals(2, scanCalls)
            assert.is_nil(T.LookupSpeedrunAchievementId("No Such Dungeon", 20))
            assert.equals(2, scanCalls)
        end)

        it("resolves Trial target time from raidTargetMs and parses achievement minutes for uncataloged dungeons", function()
            local mins, src = T.ResolveZoneSpeedrun({
                zoneId = 9999,
                zoneName = "Custom Trial Zone",
                raidTargetMs = 2400000,
            })
            assert.equals(40, mins)
            assert.equals("Trial", src)

            -- Uncataloged future DLC dungeon falls back to parsing minutes from Achievement Journal description
            StubGlobal("GetNumAchievementCategories", function() return 1 end)
            StubGlobal("GetAchievementCategoryInfo", function() return "", 0, 1 end)
            StubGlobal("GetAchievementId", function() return 5555 end)
            StubGlobal("GetAchievementInfo", function()
                return "Future Speedrun", "Defeat all bosses in Future DLC Dungeon within 25 minutes."
            end)
            local fMins, fSrc, fId = T.ResolveZoneSpeedrun({
                zoneId = 9998,
                zoneName = "Future DLC Dungeon",
                raidTargetMs = 0,
            })
            assert.equals(25, fMins)
            assert.equals("Achievement", fSrc)
            assert.equals(5555, fId)
        end)

        it("enforces enabled, Veteran difficulty, Trial eligibility, and incompleteOnly checks", function()
            StubGlobal("IsAchievementComplete", function(id) return id == 777 end)
            StubGlobal("GetNumAchievementCategories", function() return 0 end)

            local sv = T.GetSaved()
            local info = {
                zoneId = 0,
                zoneName = "Black Drake Villa",
                difficulty = 2,
                inDungeon = true,
                raidTargetMs = 1500000,
                raidInProgress = true,
            }

            sv.enabled = false
            local okDisabled = T.IsZoneEligible(info)
            assert.is_false(okDisabled)

            sv.enabled = true
            local normInfo = {
                zoneId = 0,
                zoneName = "Black Drake Villa",
                difficulty = 1,
                inDungeon = true,
                raidTargetMs = 0,
                raidInProgress = false,
            }
            assert.is_false(T.IsZoneEligible(normInfo))

            -- No achievement found -> ineligible
            assert.is_false(T.IsZoneEligible(info))

            local origLookup = DD.LookupCatalog
            DD.LookupCatalog = function() return 25, 777 end
            sv.incompleteOnly = true
            local okComplete = T.IsZoneEligible(info)
            assert.is_false(okComplete)

            sv.incompleteOnly = false
            local okAllowed = T.IsZoneEligible(info)
            assert.is_true(okAllowed)

            -- Trial eligible even if inDungeon is false
            local trialInfo = {
                zoneId = 900,
                zoneName = "Trial",
                difficulty = 1,
                inDungeon = false,
                raidTargetMs = 1800000,
                raidInProgress = false,
            }
            local okTrial, isTrial = T.IsZoneEligible(trialInfo)
            DD.LookupCatalog = origLookup
            assert.is_true(okTrial)
            assert.is_true(isTrial)
        end)
    end)

    describe("Speedrun State Machine, Combat, Reload Recovery & Completion", function()
        local function SetupVetDungeon(zoneId, zoneName, achId, mins, opts)
            opts = opts or {}
            StubGlobal("GetUnitZoneIndex", function() return 1 end)
            StubGlobal("GetZoneId", function() return zoneId end)
            StubGlobal("GetZoneNameById", function() return zoneName end)
            StubGlobal("GetCurrentZoneDungeonDifficulty", function() return opts.difficulty or 2 end)
            StubGlobal("IsUnitInDungeon", function() return opts.inDungeon ~= false end)
            StubGlobal("GetRaidTargetTime", function() return opts.raidTargetMs or 0 end)
            StubGlobal("IsRaidInProgress", function() return opts.raidInProgress or false end)
            StubGlobal("IsAchievementComplete", function() return false end)
            StubGlobal("IsUnitInCombat", function(tag)
                if opts.combatTag then return tag == opts.combatTag end
                return opts.inCombat or false
            end)
            StubGlobal("GetGroupSize", function() return opts.groupSize or 0 end)
            StubGlobal("GetGroupUnitTagByIndex", function(i) return "group" .. i end)
            local origLookup = DD.LookupCatalog
            DD.LookupCatalog = function() return mins, achId end
            return origLookup
        end

        it("arms on zone entry, displays Ready, starts on combat, saves activeRun, and plays start sound", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            T.GetSaved().enableSounds = true
            local origLookup = SetupVetDungeon(1228, "Black Drake Villa", 500, 25)

            T.EvaluateZone(false)
            DD.LookupCatalog = origLookup

            local st = T.GetState()
            assert.equals("ARMED", st.mode)
            assert.equals(1228, st.zoneId)
            assert.is_not_nil(registeredUpdates["DungeonDashArmedTick"])
            assert.equals("Ready (25:00)", hud.children.Timer.text)
            assert.is_false(hud.hidden)

            -- Group member in combat triggers start via BeginRunning
            StubGlobal("IsUnitInCombat", function(tag) return tag == "group2" end)
            StubGlobal("GetGroupSize", function() return 3 end)
            assert.is_true(T.IsGroupInCombat())

            T.BeginRunning()
            assert.equals("RUNNING", st.mode)
            assert.is_nil(registeredUpdates["DungeonDashArmedTick"])
            assert.is_not_nil(registeredUpdates["DungeonDashTick"])
            assert.is_not_nil(T.GetSaved().activeRun)
            assert.equals(1228, T.GetSaved().activeRun.zoneId)
            assert.equals("start_sfx", playedSounds[1])

            -- Calling BeginRunning again while RUNNING is a no-op
            local prevStart = st.startTimeS
            nowS = 200
            T.BeginRunning()
            assert.equals(prevStart, st.startTimeS)
        end)

        it("recovers activeRun on reload within maxAgeS and discards stale or mismatched activeRun", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            local origLookup = SetupVetDungeon(1228, "Black Drake Villa", 500, 25)

            T.GetSaved().activeRun = {
                zoneId = 1228,
                difficulty = 2,
                startEpochS = epochS - 300,
                warned = true,
                expiredSoundPlayed = false,
            }
            T.EvaluateZone(true)
            local st = T.GetState()
            assert.equals("RUNNING", st.mode)
            assert.is_true(st.warned)
            assert.is_true(math.abs((nowS - st.startTimeS) - 300) < 0.01)

            -- Stale activeRun (> limit + 1800s) is cleared and re-armed
            T.GetSaved().activeRun = {
                zoneId = 1228,
                difficulty = 2,
                startEpochS = epochS - 10000,
                warned = true,
                expiredSoundPlayed = true,
            }
            T.EvaluateZone(true)
            assert.equals("ARMED", st.mode)
            assert.is_nil(T.GetSaved().activeRun)
            DD.LookupCatalog = origLookup
        end)

        it("starts immediately in RUNNING when entering a Trial already in progress", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            local origLookup = SetupVetDungeon(1000, "Cloudrest", 600, 15, {
                inDungeon = false,
                raidTargetMs = 900000,
                raidInProgress = true,
            })
            T.EvaluateZone(false)
            DD.LookupCatalog = origLookup
            assert.equals("RUNNING", T.GetState().mode)
            assert.is_true(T.GetState().isTrial)
        end)

        it("freezes elapsed time on FinishActiveRun, resets inside/outside, and keeps general timer on zone exit", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            StubGlobal("CHAT_ROUTER", { AddSystemMessage = function() end, AddDebugMessage = rawget(REAL_G, "CHAT_ROUTER") and rawget(REAL_G, "CHAT_ROUTER").AddDebugMessage or function() end })
            local origLookup = SetupVetDungeon(1228, "Black Drake Villa", 500, 10)

            T.EvaluateZone(false)
            T.BeginRunning()
            nowS = nowS + 120
            T.FinishActiveRun()
            assert.equals("FINISHED", T.GetState().mode)
            assert.is_nil(T.GetSaved().activeRun)
            assert.is_nil(registeredUpdates["DungeonDashTick"])
            assert.equals("08:00", hud.children.Timer.text)

            -- Advancing clock does not change frozen FINISHED readout
            nowS = nowS + 60
            T.UpdateHudDisplay()
            assert.equals("08:00", hud.children.Timer.text)

            -- Reset inside eligible zone re-arms
            DD.Reset()
            assert.equals("ARMED", T.GetState().mode)

            -- Leaving eligible zone resets speedrun to IDLE
            StubGlobal("IsUnitInDungeon", function() return false end)
            StubGlobal("GetRaidTargetTime", function() return 0 end)
            T.EvaluateZone(false)
            assert.equals("IDLE", T.GetState().mode)

            -- General timer persists when outside eligible instance
            DD.StartGeneral(5)
            T.EvaluateZone(false)
            assert.equals("RUNNING", T.GetState().mode)
            assert.is_true(T.GetState().isGeneral)
            DD.LookupCatalog = origLookup
        end)
    end)

    describe("Warning Threshold, Expiry, Pulse & Sound Triggers", function()
        it("triggers warning sound & pulse once, accelerates pulse, and triggers expired sound & negative time", function()
            local hud = MakeMockHud()
            local animMgr, stats = MakeMockAnimationManager()
            StubGlobal("DungeonDashHud", hud)
            StubGlobal("ANIMATION_MANAGER", animMgr)
            StubGlobal("ANIMATION_PLAYBACK_PING_PONG", 1)
            StubGlobal("LOOP_INDEFINITELY", -1)
            StubGlobal("ANIMATION_ALPHA", 1)
            StubGlobal("ZO_EaseInOutQuadratic", function(p) return p end)

            local sv = T.GetSaved()
            sv.enableSounds = true
            sv.enablePulse = true
            sv.warningThreshold = 20

            DD.StartGeneral(10) -- 600s; warn window <= 120s
            assert.equals(0, #playedSounds)
            assert.is_false(T.GetPulseState().active)
            assert.is_true(hud.children.Glow1.hidden)

            -- Enter warning window (100s remaining)
            nowS = nowS + 500
            T.UpdateHudDisplay()
            assert.equals(1, #playedSounds)
            assert.equals("warn_sfx", playedSounds[1])
            assert.is_true(T.GetState().warned)
            assert.is_true(T.GetPulseState().active)
            assert.is_false(hud.children.Glow1.hidden)
            assert.equals(1, stats.plays)
            local firstDuration = T.GetPulseState().durationMs

            -- Second tick in warning window does not replay warning sound; pulse speeds up
            nowS = nowS + 60 -- 40s remaining
            T.UpdateHudDisplay()
            assert.equals(1, #playedSounds)
            assert.is_true(T.GetPulseState().durationMs < firstDuration)

            -- Cross expiry (-15s remaining)
            nowS = nowS + 55
            T.UpdateHudDisplay()
            assert.equals(2, #playedSounds)
            assert.equals("expired_sfx", playedSounds[2])
            assert.is_true(T.GetState().expiredSoundPlayed)
            assert.equals("-00:15", hud.children.Timer.text)
            assert.is_false(T.GetPulseState().active)
            assert.is_true(hud.children.Glow1.hidden)
            assert.equals(1, stats.stops)

            -- Repeat tick past expiry does not replay expired sound
            nowS = nowS + 10
            T.UpdateHudDisplay()
            assert.equals(2, #playedSounds)
        end)

        it("suppresses pulse when enablePulse=false or warningThreshold=0 and suppresses sounds when enableSounds=false", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            local sv = T.GetSaved()
            sv.enableSounds = false
            sv.enablePulse = false
            sv.warningThreshold = 20

            DD.StartGeneral(10)
            nowS = nowS + 550 -- 50s remaining
            T.UpdateHudDisplay()
            assert.equals(0, #playedSounds)
            assert.is_false(T.GetPulseState().active)
            assert.is_true(hud.children.Glow1.hidden)

            sv.enablePulse = true
            sv.warningThreshold = 0
            T.UpdateHudDisplay()
            assert.is_false(T.GetPulseState().active)
        end)
    end)

    describe("HUD Formatting, Alpha, Lock, Position & General Timer", function()
        it("starts general countdown or stopwatch and stops cleanly", function()
            StubGlobal("CHAT_ROUTER", { AddSystemMessage = function() end, AddDebugMessage = rawget(REAL_G, "CHAT_ROUTER") and rawget(REAL_G, "CHAT_ROUTER").AddDebugMessage or function() end })
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            DD.StartGeneral(10)
            local st = T.GetState()
            assert.equals("RUNNING", st.mode)
            assert.is_true(st.isGeneral)
            assert.equals(10, st.limitMinutes)
            assert.equals("General", st.limitSource)
            assert.equals("Timer", hud.children.Title.text)
            assert.is_true(hud.children.StatusIcon.hidden)

            DD.StartGeneral("")
            st = T.GetState()
            assert.equals("RUNNING", st.mode)
            assert.is_nil(st.limitMinutes)
            assert.equals("Stopwatch", st.limitSource)
            assert.equals("Stopwatch", hud.children.Title.text)

            DD.Stop()
            st = T.GetState()
            assert.is_true(st.stopped)
            assert.is_true(hud.hidden)
        end)

        it("renders speedrun HUD achievement link fallback and completion status icon", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            local st = T.GetState()
            st.mode = "RUNNING"
            st.stopped = false
            st.isGeneral = false
            st.isTrial = false
            st.zoneName = "Fang Lair"
            st.difficulty = 2
            st.limitMinutes = 30
            st.startTimeS = nowS
            st.achievementId = 1234
            st.achievementLink = nil
            st.achievementCompleted = false

            T.UpdateHudDisplay()
            assert.is_false(hud.children.StatusIcon.hidden)
            assert.is_not_nil(hud.children.StatusIcon.texture:find("decline_up", 1, true))
            assert.equals("Fang Lair (Vet)", hud.children.Title.text)

            st.achievementCompleted = true
            st.achievementLink = "|H1:achievement:1234:0:0|h|h"
            T.UpdateHudDisplay()
            assert.is_not_nil(hud.children.StatusIcon.texture:find("accept_up", 1, true))
            assert.equals("|H1:achievement:1234:0:0|h|h", hud.children.Title.text)
        end)

        it("applies HUD alpha, lock, save position, reset position, and preview toggle", function()
            StubGlobal("CHAT_ROUTER", { AddSystemMessage = function() end, AddDebugMessage = rawget(REAL_G, "CHAT_ROUTER") and rawget(REAL_G, "CHAT_ROUTER").AddDebugMessage or function() end })
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)
            local sv = T.GetSaved()

            sv.hudAlpha = 0.65
            T.ApplyHudAlpha()
            assert.equals(1, hud.alpha)
            assert.equals(0.65, hud.children.BG.alpha)

            sv.lockHud = true
            T.ApplyHudLock()
            assert.is_false(hud.movable)
            sv.lockHud = false
            T.ApplyHudLock()
            assert.is_true(hud.movable)

            T.SaveHudPos()
            assert.equals(250, sv.hudPos.x)
            assert.equals(350, sv.hudPos.y)

            sv.hudPos = { x = 900, y = 700 }
            DD.ResetHudPosition()
            assert.equals(400, sv.hudPos.x)
            assert.equals(120, sv.hudPos.y)
            assert.equals(1, #hud.anchors)

            local st = T.GetState()
            st.mode = "IDLE"
            st.stopped = false
            assert.is_false(T.IsPreviewActive())
            DD.TogglePreview()
            assert.is_true(T.IsPreviewActive())
            assert.is_false(hud.hidden)
            assert.equals("15:00", hud.children.Timer.text)
            assert.is_true(hud.children.StatusIcon.hidden)
            DD.TogglePreview()
            assert.is_false(T.IsPreviewActive())

            st.mode = "RUNNING"
            st.stopped = false
            DD.TogglePreview()
            assert.is_false(T.IsPreviewActive())
        end)
    end)

    describe("Slash Commands & LAM Contract", function()
        it("dispatches /dungeondash subcommands cleanly inside and outside eligible instances", function()
            local messages = {}
            local opened = 0
            local resets = 0
            local stops = 0
            local origOpen = DD.OpenSettings
            local origReset = DD.Reset
            local origStop = DD.Stop
            DD.OpenSettings = function() opened = opened + 1 end
            DD.Reset = function() resets = resets + 1 end
            DD.Stop = function() stops = stops + 1 end
            StubGlobal("CHAT_ROUTER", {
                AddSystemMessage = function(_, msg) table.insert(messages, msg) end,
                AddDebugMessage = rawget(REAL_G, "CHAT_ROUTER") and rawget(REAL_G, "CHAT_ROUTER").AddDebugMessage or function() end,
            })
            StubGlobal("IsUnitInDungeon", function() return false end)
            StubGlobal("GetRaidTargetTime", function() return 0 end)
            StubGlobal("IsRaidInProgress", function() return false end)

            T.HandleSlashCommand("")
            T.HandleSlashCommand("  SETTINGS  ")
            assert.equals(2, opened)

            T.HandleSlashCommand("help")
            assert.is_not_nil(messages[1]:find("usage", 1, true))

            T.HandleSlashCommand("reset")
            T.HandleSlashCommand("stop")
            assert.equals(1, resets)
            assert.equals(1, stops)

            T.HandleSlashCommand("start")
            assert.is_true(T.GetState().isGeneral)
            assert.is_nil(T.GetState().limitMinutes)

            T.HandleSlashCommand("start 15")
            assert.equals(15, T.GetState().limitMinutes)

            T.HandleSlashCommand("25")
            assert.equals(25, T.GetState().limitMinutes)

            T.HandleSlashCommand("0")
            T.HandleSlashCommand("-5")
            T.HandleSlashCommand("start 0")
            assert.equals(25, T.GetState().limitMinutes)
            assert.is_not_nil(messages[#messages]:find("positive", 1, true))

            T.HandleSlashCommand("foobar")
            assert.is_not_nil(messages[#messages]:find("usage", 1, true))

            -- Inside eligible instance, start 15 does not override
            local origLookup = DD.LookupCatalog
            DD.LookupCatalog = function() return 20, 999 end
            StubGlobal("GetUnitZoneIndex", function() return 1 end)
            StubGlobal("GetZoneId", function() return 10 end)
            StubGlobal("GetZoneNameById", function() return "Fungal Grotto I" end)
            StubGlobal("GetCurrentZoneDungeonDifficulty", function() return 2 end)
            StubGlobal("IsUnitInDungeon", function() return true end)
            StubGlobal("IsAchievementComplete", function() return false end)
            local prevCount = #messages
            T.HandleSlashCommand("start 15")
            DD.LookupCatalog = origLookup
            DD.OpenSettings = origOpen
            DD.Reset = origReset
            DD.Stop = origStop
            assert.equals(prevCount + 1, #messages)
            assert.is_not_nil(messages[#messages]:find("disabled inside eligible", 1, true))
        end)

        it("disables Pulse checkbox when warningThreshold is 0 in GetLamOptions", function()
            local opts = DD.GetLamOptions()
            local pulseOpt = nil
            local hasStatus = false
            for i = 1, #opts do
                if opts[i].reference == "DungeonDashLamStatus" then
                    hasStatus = true
                end
                if opts[i].name == (DD.L.CHECK_PULSE_LABEL or "Pulse HUD border in warning window") then
                    pulseOpt = opts[i]
                end
            end
            assert.is_true(hasStatus)
            assert.is_not_nil(pulseOpt)

            local sv = T.GetSaved()
            sv.warningThreshold = 0
            assert.is_true(pulseOpt.disabled())
            sv.warningThreshold = 20
            assert.is_false(pulseOpt.disabled())
        end)

        it("evaluates GetStatusText and every dynamic LAM callback without error", function()
            local status = T.GetStatusText()
            assert.equals("string", type(status))
            assert.is_true(status ~= "")

            local function EvalAll(list)
                for i = 1, #list do
                    local opt = list[i]
                    if type(opt.text) == "function" then
                        opt.text()
                    end
                    if type(opt.disabled) == "function" then
                        opt.disabled()
                    end
                    if type(opt.getFunc) == "function" then
                        opt.getFunc()
                    end
                    if type(opt.controls) == "table" then
                        EvalAll(opt.controls)
                    end
                end
            end
            assert.has_no_error(function()
                EvalAll(DD.GetLamOptions())
            end)

            local opts = DD.GetLamOptions()
            local last = opts[#opts]
            assert.equals("submenu", last.type)
            assert.equals(DD.L.SUBMENU_HOW_TO_USE or "How to Use", last.name)
        end)

        it("supports split sound flags, legacy enableSounds migration, preview-on-check, and progress bar updates", function()
            local hud = MakeMockHud()
            StubGlobal("DungeonDashHud", hud)

            -- Legacy enableSounds = true migrates all 3 split sound flags
            local legacySv = NewScratchSaved()
            legacySv.enableSounds = true
            legacySv.enableStartSound = nil
            legacySv.enableWarningSound = nil
            legacySv.enableExpiredSound = nil
            T.SetSaved(legacySv)

            local opts = DD.GetLamOptions()
            local soundOpts = {}
            for i = 1, #opts do
                if opts[i].name == (DD.L.CHECK_START_SOUND_LABEL or "Play start sound") then
                    soundOpts.start = opts[i]
                elseif opts[i].name == (DD.L.CHECK_WARNING_SOUND_LABEL or "Play warning sound") then
                    soundOpts.warn = opts[i]
                elseif opts[i].name == (DD.L.CHECK_EXPIRED_SOUND_LABEL or "Play time-up sound") then
                    soundOpts.expired = opts[i]
                end
            end
            assert.is_not_nil(soundOpts.start)
            assert.is_not_nil(soundOpts.warn)
            assert.is_not_nil(soundOpts.expired)
            assert.is_true(soundOpts.start.getFunc())
            assert.is_true(soundOpts.warn.getFunc())
            assert.is_true(soundOpts.expired.getFunc())

            -- Unchecking does not play sound; re-checking plays preview sound
            playedSounds = {}
            soundOpts.warn.setFunc(false)
            assert.is_false(legacySv.enableWarningSound)
            assert.equals(0, #playedSounds)

            soundOpts.warn.setFunc(true)
            assert.is_true(legacySv.enableWarningSound)
            assert.equals("warn_sfx", playedSounds[1])

            soundOpts.start.setFunc(false)
            soundOpts.start.setFunc(true)
            assert.equals("start_sfx", playedSounds[2])

            soundOpts.expired.setFunc(false)
            soundOpts.expired.setFunc(true)
            assert.equals("expired_sfx", playedSounds[3])

            -- Unchecking all disables aggregate enableSounds
            soundOpts.start.setFunc(false)
            soundOpts.warn.setFunc(false)
            soundOpts.expired.setFunc(false)
            assert.is_false(legacySv.enableSounds)

            -- Progress bar updates width on countdown timer (barMaxW = 236 - 2 = 234) and hides in stopwatch mode
            DD.StartGeneral(10)
            nowS = nowS + 300 -- 50% remaining
            T.UpdateHudDisplay()
            assert.is_false(hud.children.ProgressTrack.hidden)
            assert.equals(117, hud.children.ProgressFill.width)

            DD.StartGeneral("") -- stopwatch
            T.UpdateHudDisplay()
            assert.is_true(hud.children.ProgressTrack.hidden)
        end)
    end)
end)
