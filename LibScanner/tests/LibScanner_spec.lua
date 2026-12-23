if not Taneth then return end

local REAL_G = _G

Taneth("LibScanner", function()
    local LS = LibScanner
    local T = LS._test
    local snap
    local activeStubs

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function MakeMockAddOnManager(addons)
        return {
            GetNumAddOns = function()
                return #addons
            end,
            GetAddOnInfo = function(_, idx)
                local a = addons[idx]
                return a.folder, a.title, a.author or "Author", a.desc or "", a.enabled, a.state or 0
            end,
            GetAddOnVersion = function(_, idx)
                return addons[idx].version or "1.0.0"
            end,
            GetAddOnNumDependencies = function(_, idx)
                return #(addons[idx].deps or {})
            end,
            GetAddOnDependencyInfo = function(_, idx, depIdx)
                local dep = addons[idx].deps[depIdx]
                return dep.name, dep.exists, dep.active, dep.minVer or 0, dep.ver or 0, dep.isLib
            end,
            GetAddOnRootDirectoryPath = function()
                return ""
            end,
        }
    end

    before_each(function()
        snap = T.SnapshotState()
        activeStubs = {}
        T.SetSavedVars({
            lastExport = "",
            lastExportChunks = {},
            lastExportChunkCount = 0,
            lastExportVersion = 0,
            showDebug = false,
            activeTab = "Libs",
            window = {},
        })
        LS.SetHost({})
        LS.SetOutputSink(nil)
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        T.RestoreState(snap)
    end)

    describe("Parsing & Markup Helpers", function()
        it("splits manifest dependency tokens and strips version constraints", function()
            local set = {}
            T.AddManifestDependencyTokensToSet("LibAddonMenu-2.0>=38 LibCustomMenu>=730 LibFoo(optional)", set)
            assert.is_true(set["LibAddonMenu-2.0"])
            assert.is_true(set["LibCustomMenu"])
            assert.is_true(set["LibFoo"])
            assert.is_nil(set["LibMissing"])
        end)

        it("sanitizes pipe markup and colorizes lines cleanly", function()
            local s1 = T.SanitizeMarkup("|cFFFFFFFFHello|r |world| [tag]", { stripItemLinks = false, editBoxStrict = true })
            assert.equals("Hello  world  (tag)", s1)

            local s2 = T.SanitizeMarkup("/cFF00FF00Trim Me/r", { stripItemLinks = false, editBoxStrict = true })
            assert.equals("Trim Me", s2)

            local colored = T.ColorizeLine("Test", 1, 0, 0)
            assert.is_not_nil(colored:find("Test", 1, true))
        end)
    end)

    describe("Scan, Detection, Sorting & Export", function()
        it("detects broken deps, unused enabled Lib* folders, and writes chunked TSV export", function()
            local addons = {
                {
                    folder = "LibUsed",
                    title = "LibUsed",
                    enabled = true,
                    state = 0,
                    version = "2.0",
                    deps = {},
                },
                {
                    folder = "LibUnused",
                    title = "LibUnused",
                    enabled = true,
                    state = 0,
                    version = "1.0",
                    deps = {},
                },
                {
                    folder = "ZetaAddon",
                    title = "Zeta Addon",
                    enabled = true,
                    state = 0,
                    version = "1.2.3",
                    deps = {
                        { name = "LibUsed", exists = true, active = true },
                    },
                },
                {
                    folder = "AlphaAddon",
                    title = "Alpha Addon",
                    enabled = true,
                    state = 1, -- out of date
                    version = "0.9.0",
                    deps = {
                        { name = "LibMissing", exists = false, active = false },
                    },
                },
            }
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)
            StubGlobal("ADDON_STATE_ENABLED", 0)
            StubGlobal("ADDON_STATE_OUT_OF_DATE", 1)

            local ok = T.RunScan()
            assert.is_true(ok)

            local data = T.GetAddonData()
            assert.equals(2, #data) -- only enabled non-Lib add-ons

            local unused = T.GetLatestUnusedLibs()
            local sawUnused = false
            local sawUsed = false
            for i = 1, #unused do
                if unused[i] == "LibUnused" then sawUnused = true end
                if unused[i] == "LibUsed" then sawUsed = true end
            end
            assert.is_true(sawUnused)
            assert.is_false(sawUsed)

            local broken = T.GetLatestBrokenDeps()
            assert.is_true(#broken >= 1)

            local sv = T.GetSavedVars()
            assert.is_true(sv.lastExportChunkCount >= 1)
            for i = 1, #sv.lastExportChunks do
                assert.is_true(#sv.lastExportChunks[i] <= 1800)
            end
            assert.is_not_nil(sv.lastExportChunks[1]:find("AlphaAddon", 1, true))
            assert.is_not_nil(sv.lastExportChunks[1]:find("ZetaAddon", 1, true))

            -- Default sort is name ascending; first click toggles to descending, second back to ascending.
            LibScanner_SortBy("name")
            local sorted = T.GetAddonData()
            assert.equals("Zeta Addon", sorted[1].name)
            LibScanner_SortBy("name")
            sorted = T.GetAddonData()
            assert.equals("Alpha Addon", sorted[1].name)
        end)

        it("toggles debug state via SetDebug and IsDebug", function()
            assert.is_false(LS.IsDebug())
            LS.SetDebug(true)
            assert.is_true(LS.IsDebug())
            LS.SetDebug(false)
            assert.is_false(LS.IsDebug())
        end)
    end)
end)
