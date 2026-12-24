if not Taneth then return end

local REAL_G = _G

Taneth("DungeonDash", function()
    local DD = DungeonDash
    local T = DD._test
    local snap
    local activeStubs
    local nowS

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

    before_each(function()
        snap = T.SnapshotState()
        activeStubs = {}
        nowS = 100
        StubGlobal("GetFrameTimeSeconds", function() return nowS end)
        StubGlobal("PlaySound", function() end)
        StubGlobal("DUNGEON_DIFFICULTY_NORMAL", 1)
        StubGlobal("DUNGEON_DIFFICULTY_VETERAN", 2)
        T.SetSaved(NewScratchSaved())
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        T.RestoreState(snap)
    end)

    describe("Catalog & Helpers", function()
        it("looks up base-game, DLC, and aliased dungeon durations", function()
            local min1 = DD.LookupCatalog(nil, "Fungal Grotto I")
            assert.equals(20, min1)

            local min2 = DD.LookupCatalog(nil, "THE BANISHED CELLS II^n")
            assert.equals(20, min2)

            local min3 = DD.LookupCatalog(nil, "Black Drake Villa")
            assert.equals(25, min3)

            local min4 = DD.LookupCatalog(nil, "Fang Lair")
            assert.equals(30, min4)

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

    describe("Achievement Matching & Eligibility", function()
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

        it("resolves Trial target time from raidTargetMs when not in dungeon catalog", function()
            local mins, src = T.ResolveZoneSpeedrun({
                zoneId = 9999,
                zoneName = "Custom Trial Zone",
                raidTargetMs = 2400000,
            })
            assert.equals(40, mins)
            assert.equals("Trial", src)
        end)

        it("enforces enabled, Veteran difficulty, and incompleteOnly checks", function()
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

            -- Inject an achievementId via catalog fallback test by overriding LookupCatalog
            local origLookup = DD.LookupCatalog
            DD.LookupCatalog = function() return 25, 777 end
            sv.incompleteOnly = true
            local okComplete = T.IsZoneEligible(info)
            assert.is_false(okComplete)

            sv.incompleteOnly = false
            local okAllowed = T.IsZoneEligible(info)
            DD.LookupCatalog = origLookup
            assert.is_true(okAllowed)
        end)
    end)

    describe("General Timer, Preview, Position & LAM Contract", function()
        it("starts general countdown or stopwatch and stops cleanly", function()
            StubGlobal("CHAT_ROUTER", { AddSystemMessage = function() end })
            DD.StartGeneral(10)
            local st = T.GetState()
            assert.equals("RUNNING", st.mode)
            assert.is_true(st.isGeneral)
            assert.equals(10, st.limitMinutes)
            assert.equals("General", st.limitSource)

            DD.StartGeneral("")
            st = T.GetState()
            assert.equals("RUNNING", st.mode)
            assert.is_nil(st.limitMinutes)
            assert.equals("Stopwatch", st.limitSource)

            DD.Stop()
            st = T.GetState()
            assert.is_true(st.stopped)
        end)

        it("resets HUD position and toggles preview only when idle", function()
            StubGlobal("CHAT_ROUTER", { AddSystemMessage = function() end })
            local sv = T.GetSaved()
            sv.hudPos = { x = 900, y = 700 }
            DD.ResetHudPosition()
            assert.equals(400, sv.hudPos.x)
            assert.equals(120, sv.hudPos.y)

            local st = T.GetState()
            st.mode = "IDLE"
            st.stopped = false
            assert.is_false(T.IsPreviewActive())
            DD.TogglePreview()
            assert.is_true(T.IsPreviewActive())
            DD.TogglePreview()
            assert.is_false(T.IsPreviewActive())

            st.mode = "RUNNING"
            st.stopped = false
            DD.TogglePreview()
            assert.is_false(T.IsPreviewActive())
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
        end)
    end)
end)
