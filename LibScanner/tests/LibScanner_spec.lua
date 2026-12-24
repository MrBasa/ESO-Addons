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
            GetAddOnRootDirectoryPath = function(_, idx)
                return (addons[idx] and addons[idx].root) or ""
            end,
        }
    end

    local function MakeMockIo(files)
        return {
            open = function(path, _mode)
                local content = files[path]
                if not content then
                    return nil
                end
                return {
                    read = function() return content end,
                    close = function() end,
                }
            end,
        }
    end

    local function OutputContains(needle)
        local lines = T.GetLibsOutputLines()
        for i = 1, #lines do
            if lines[i]:find(needle, 1, true) then
                return true
            end
        end
        return false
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
        StubGlobal("ADDON_STATE_ENABLED", 0)
        StubGlobal("ADDON_STATE_VERSION_MISMATCH", 2)
    end)

    after_each(function()
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        T.RestoreState(snap)
    end)

    describe("Manifest Parsing & Dependency Tokens", function()
        it("splits manifest dependency tokens and strips version constraints and empty/invalid inputs", function()
            local set = {}
            T.AddManifestDependencyTokensToSet("LibAddonMenu-2.0>=38   LibCustomMenu>=730 LibFoo(optional)", set)
            assert.is_true(set["LibAddonMenu-2.0"])
            assert.is_true(set["LibCustomMenu"])
            assert.is_true(set["LibFoo"])
            assert.is_nil(set["LibMissing"])

            -- Safe no-ops
            T.AddManifestDependencyTokensToSet("", set)
            T.AddManifestDependencyTokensToSet(nil, set)
            assert.has_no_error(function()
                T.AddManifestDependencyTokensToSet("LibBar", nil)
            end)
        end)

        it("ReadManifestDependsOptional parses DependsOn/OptionalDependsOn/PCDependsOn, fallbacks, and nil io", function()
            -- nil io
            StubGlobal("io", nil)
            local d0, o0, ok0 = T.ReadManifestDependsOptional(MakeMockAddOnManager({}), 1, "Foo")
            assert.equals("", d0)
            assert.equals("", o0)
            assert.is_false(ok0)

            -- Valid .txt with backslashes, mixed case, and multiple lines
            StubGlobal("io", MakeMockIo({
                ["C:/AddOns/Foo/Foo.txt"] = "## Title: Foo\n## dependson: LibA>=1\n## PCDependsOn: LibB\n## OptionalDependsOn: LibC\n## optionaldependson: LibD>=2\n",
                ["C:/AddOns/Bar/Bar.addon"] = "## Title: Bar\n## DependsOn: LibAddon\n",
                ["C:/AddOns/Baz/manifest.txt"] = "## Title: Baz\n## DependsOn: LibManifest\n",
                ["C:/AddOns/Bad/Bad.txt"] = "not a manifest header",
            }))
            local mgr = MakeMockAddOnManager({
                { folder = "Foo", root = "C:\\AddOns\\Foo" },
                { folder = "Bar", root = "C:/AddOns/Bar/" },
                { folder = "Baz", root = "C:/AddOns/Baz/" },
                { folder = "Bad", root = "C:/AddOns/Bad/" },
                { folder = "NoRoot", root = "" },
            })

            local d1, o1, ok1 = T.ReadManifestDependsOptional(mgr, 1, "Foo")
            assert.is_true(ok1)
            assert.equals("LibA>=1 LibB", d1)
            assert.equals("LibC LibD>=2", o1)

            local d2, _, ok2 = T.ReadManifestDependsOptional(mgr, 2, "Bar")
            assert.is_true(ok2)
            assert.equals("LibAddon", d2)

            local d3, _, ok3 = T.ReadManifestDependsOptional(mgr, 3, "Baz")
            assert.is_true(ok3)
            assert.equals("LibManifest", d3)

            local _, _, ok4 = T.ReadManifestDependsOptional(mgr, 4, "Bad")
            assert.is_false(ok4)

            local _, _, ok5 = T.ReadManifestDependsOptional(mgr, 5, "NoRoot")
            assert.is_false(ok5)
        end)
    end)

    describe("Broken Dependencies, Lib* Buckets & Live-Mode Warning", function()
        it("flags missing, disabled, and below-minimum required deps while skipping satisfied, optional-missing, and disabled addons", function()
            StubGlobal("io", MakeMockIo({
                ["/addons/TestAddon/TestAddon.txt"] = "## Title: Test\n## DependsOn: LibMissing LibDisabled LibOld LibOk\n## OptionalDependsOn: LibOptMissing LibOptDisabled\n",
            }))
            local addons = {
                {
                    folder = "DisabledAddon",
                    title = "Disabled",
                    enabled = false,
                    state = 0,
                    version = "1.0",
                    root = "/addons/DisabledAddon",
                    deps = {
                        { name = "LibFromDisabled", exists = false, active = false },
                    },
                },
                {
                    folder = "TestAddon",
                    title = "Test Addon",
                    enabled = true,
                    state = 0,
                    version = "2.0",
                    root = "/addons/TestAddon",
                    deps = {
                        { name = "LibMissing", exists = false, active = false },
                        { name = "LibDisabled", exists = true, active = false },
                        { name = "LibOld", exists = true, active = true, minVer = 10, ver = 5 },
                        { name = "LibOk", exists = true, active = true, minVer = 5, ver = 5 },
                        { name = "LibOptMissing", exists = false, active = false },
                        { name = "LibOptDisabled", exists = true, active = false },
                    },
                },
            }
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)

            assert.is_true(T.RunScan())
            local data = T.GetAddonData()
            assert.equals(1, #data)

            local md = data[1].missingDepsStr
            assert.is_not_nil(md:find("LibMissing (missing)", 1, true))
            assert.is_not_nil(md:find("LibDisabled (disabled)", 1, true))
            assert.is_not_nil(md:find("LibOld (version below manifest minimum)", 1, true))
            assert.is_not_nil(md:find("LibOptDisabled (disabled)", 1, true))
            assert.is_nil(md:find("LibOk", 1, true))
            assert.is_nil(md:find("LibOptMissing", 1, true))
            assert.is_nil(md:find("LibFromDisabled", 1, true))
        end)

        it("classifies Lib* required, optional-only, both, unused, and excludes LibScanner itself when manifests are readable", function()
            StubGlobal("io", MakeMockIo({
                ["/addons/MyAddon/MyAddon.txt"] = "## Title: MyAddon\n## DependsOn: LibRequired LibBoth\n## OptionalDependsOn: LibOptOnly LibBoth\n",
            }))
            local addons = {
                { folder = "LibScanner", title = "LibScanner", enabled = true, state = 0 },
                { folder = "LibRequired", title = "LibRequired", enabled = true, state = 0 },
                { folder = "LibOptOnly", title = "LibOptOnly", enabled = true, state = 0 },
                { folder = "LibBoth", title = "LibBoth", enabled = true, state = 0 },
                { folder = "LibUnused", title = "LibUnused", enabled = true, state = 0 },
                {
                    folder = "MyAddon",
                    title = "MyAddon",
                    enabled = true,
                    state = 0,
                    root = "/addons/MyAddon",
                    deps = {},
                },
            }
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)

            assert.is_true(T.RunScan())
            assert.equals(1, T.GetLastManifestReadCount())
            assert.is_false(OutputContains("WARNING: Manifest lines could not be read"))

            local opt = T.GetLatestOptionalLibs()
            assert.equals(1, #opt)
            assert.equals("LibOptOnly", opt[1])

            local unused = T.GetLatestUnusedLibs()
            assert.equals(1, #unused)
            assert.equals("LibUnused", unused[1])
        end)

        it("detects broken deps, unused enabled Lib* folders, and emits live-mode warning when io is nil", function()
            StubGlobal("io", nil)
            local addons = {
                { folder = "LibUsed", title = "LibUsed", enabled = true, state = 0, version = "2.0", deps = {} },
                { folder = "LibUnused", title = "LibUnused", enabled = true, state = 0, version = "1.0", deps = {} },
                {
                    folder = "ZetaAddon",
                    title = "Zeta Addon",
                    enabled = true,
                    state = 0,
                    version = "1.2.3",
                    deps = { { name = "LibUsed", exists = true, active = true } },
                },
                {
                    folder = "AlphaAddon",
                    title = "Alpha Addon",
                    enabled = true,
                    state = 2, -- ADDON_STATE_VERSION_MISMATCH
                    version = "0.9.0",
                    deps = { { name = "LibMissing", exists = false, active = false } },
                },
            }
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)

            local ok = T.RunScan()
            assert.is_true(ok)
            assert.equals(0, T.GetLastManifestReadCount())
            assert.is_true(OutputContains("WARNING: Manifest lines could not be read"))
            assert.equals(0, #T.GetLatestOptionalLibs())

            local data = T.GetAddonData()
            assert.equals(2, #data) -- only enabled non-Lib add-ons

            local unused = T.GetLatestUnusedLibs()
            local sawUnused, sawUsed = false, false
            for i = 1, #unused do
                if unused[i] == "LibUnused" then sawUnused = true end
                if unused[i] == "LibUsed" then sawUsed = true end
            end
            assert.is_true(sawUnused)
            assert.is_false(sawUsed)

            local broken = T.GetLatestBrokenDeps()
            assert.is_true(#broken >= 1)

            local sv = T.GetSavedVars()
            assert.equals(2, sv.lastExportVersion)
            assert.equals("chunks:1 rows:2", sv.lastExport)
            assert.equals(1, sv.lastExportChunkCount)
            assert.is_not_nil(sv.lastExportChunks[1]:find("folder\ttitle\tout_of_date\tversion\tmissing_deps", 1, true))
            assert.is_not_nil(sv.lastExportChunks[1]:find("AlphaAddon\tAlpha Addon\tyes\t0.9.0", 1, true))
            assert.is_not_nil(sv.lastExportChunks[1]:find("ZetaAddon\tZeta Addon\tno\t1.2.3", 1, true))

            -- Default sort is name ascending; first click toggles to descending, second back to ascending.
            LibScanner_SortBy("name")
            local sorted = T.GetAddonData()
            assert.equals("Zeta Addon", sorted[1].name)
            LibScanner_SortBy("name")
            sorted = T.GetAddonData()
            assert.equals("Alpha Addon", sorted[1].name)
        end)
    end)

    describe("API-Version Status, Sorting, Chunked TSV Export & Error Guards", function()
        it("assigns status buckets, strips color codes from titles, and sorts by status/version/name", function()
            StubGlobal("io", nil)
            local addons = {
                { folder = "A", title = "|cFFFF00FFBeta|r", enabled = true, state = 0, version = "2.0" },
                { folder = "B", title = "Outdated One", enabled = true, state = 2, version = "1.0" },
                { folder = "C", title = "Alpha", enabled = true, state = 0, version = "1.0" },
            }
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)
            assert.is_true(T.RunScan())

            local byFolder = {}
            for _, row in ipairs(T.GetAddonData()) do
                byFolder[row.folder] = row
            end
            assert.equals("Beta", byFolder["A"].name)
            assert.equals(2, byFolder["A"].status)
            assert.equals("|c33FF33Yes|r", byFolder["A"].statusText)
            assert.equals(1, byFolder["B"].status)
            assert.equals("|cFF3333No|r", byFolder["B"].statusText)

            LibScanner_SortBy("status")
            assert.equals("Outdated One", T.GetAddonData()[1].name)
            LibScanner_SortBy("version")
            -- Both Alpha and Outdated One are 1.0; tie-break by lowercase name -> Alpha first
            assert.equals("Alpha", T.GetAddonData()[1].name)
        end)

        it("chunks large TSV exports <= 1800 bytes and preserves all rows when rejoined", function()
            StubGlobal("io", nil)
            local addons = {}
            for i = 1, 65 do
                addons[i] = {
                    folder = string.format("SampleAddOn_%02d_WithLongName", i),
                    title = string.format("Sample AddOn %02d With A Long Descriptive Title", i),
                    enabled = true,
                    state = (i % 3 == 0) and 2 or 0,
                    version = "1.0." .. tostring(i),
                    deps = {},
                }
            end
            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager(addons) end)

            assert.is_true(T.RunScan())
            local sv = T.GetSavedVars()
            assert.is_true(sv.lastExportChunkCount >= 2)
            assert.equals(sv.lastExportChunkCount, #sv.lastExportChunks)
            for i = 1, #sv.lastExportChunks do
                assert.is_true(#sv.lastExportChunks[i] <= 1800)
            end
            local rejoined = table.concat(sv.lastExportChunks, "\n")
            assert.is_not_nil(rejoined:find("SampleAddOn_01_WithLongName", 1, true))
            assert.is_not_nil(rejoined:find("SampleAddOn_65_WithLongName", 1, true))
        end)

        it("guards missing GetAddOnManager, nil manager, and 0 add-ons", function()
            StubGlobal("GetAddOnManager", nil)
            assert.is_false(T.RunScan())
            assert.is_true(OutputContains("GetAddOnManager() unavailable"))

            StubGlobal("GetAddOnManager", function() return nil end)
            assert.is_false(T.RunScan())
            assert.is_true(OutputContains("AddOn manager unavailable"))

            StubGlobal("GetAddOnManager", function() return MakeMockAddOnManager({}) end)
            assert.is_false(T.RunScan())
            assert.is_true(OutputContains("API returned 0 addons"))
        end)

        it("handles Run(scan|export|debug|unknown) and toggles debug state", function()
            local emitted = {}
            LS.SetOutputSink(function(msg) table.insert(emitted, msg) end)
            StubGlobal("io", nil)
            StubGlobal("GetAddOnManager", function()
                return MakeMockAddOnManager({
                    { folder = "One", title = "One", enabled = true, state = 0, version = "1.0", deps = {} },
                })
            end)
            local origShow = LS.ShowWindow
            LS.ShowWindow = function() end

            assert.is_false(LS.IsDebug())
            LS.SetDebug(true)
            assert.is_true(LS.IsDebug())
            LS.SetDebug(false)
            assert.is_false(LS.IsDebug())

            local function Quiet(fn)
                local origD = rawget(REAL_G, "d")
                REAL_G.d = function() end
                local ok, err = pcall(fn)
                REAL_G.d = origD
                if not ok then error(err, 0) end
            end

            Quiet(function() LS.Run("scan") end)
            assert.is_true(#emitted >= 1)
            Quiet(function() LS.Run("export") end)
            local sawExport = false
            for _, m in ipairs(emitted) do
                if m:find("TSV export chunks=", 1, true) then sawExport = true end
            end
            assert.is_true(sawExport)

            Quiet(function() LS.Run("debug") end)
            assert.is_true(LS.IsDebug())

            emitted = {}
            Quiet(function() LS.Run("bogus") end)
            assert.is_not_nil(emitted[1]:find("unknown op", 1, true))
            LS.ShowWindow = origShow
        end)
    end)

    describe("Markup Sanitization & Chat Copy Helpers", function()
        it("sanitizes pipe markup, item links, /c codes, and colorizes lines cleanly", function()
            assert.equals("", T.SanitizeMarkup(nil))
            assert.equals("", T.ColorizeLine("", 1, 0, 0))

            local s1 = T.SanitizeMarkup("|cFFFFFFFFHello|r |world| [tag]", { stripItemLinks = false, editBoxStrict = true })
            assert.equals("Hello  world  (tag)", s1)

            local s2 = T.SanitizeMarkup("/cFF00FF00Trim Me/r", { stripItemLinks = false, editBoxStrict = true })
            assert.equals("Trim Me", s2)

            local s3 = T.SanitizeMarkup("  /cFF00FF00Keep Me/r  ", { stripItemLinks = false, editBoxStrict = false })
            assert.equals("  /cFF00FF00Keep Me/r  ", s3)

            -- stripItemLinks with GetItemLinkName, inner fallback, and empty fallback
            StubGlobal("GetItemLinkName", function(link)
                if link:find("111", 1, true) then return "Named Sword" end
                return ""
            end)
            assert.equals("Got Named Sword", T.SanitizeMarkup("Got |H1:item:111:0:0|h(ignored)|h", { stripItemLinks = true }))
            assert.equals("Got InnerName", T.SanitizeMarkup("Got |H1:item:222:0:0|hInnerName|h", { stripItemLinks = true }))
            assert.equals("Got (item)", T.SanitizeMarkup("Got |H1:item:333:0:0|h|h", { stripItemLinks = true }))

            StubGlobal("ZO_ColorDef", nil)
            local colored = T.ColorizeLine("Test", 1, 0, 0)
            assert.equals("|cFFFF0000Test|r", colored)
        end)

        it("copies comma-separated folder names to chat input and handles empty list", function()
            local sentText = nil
            StubGlobal("IsChatSystemAvailableForCurrentPlatform", function() return true end)
            StubGlobal("ZO_GetChatSystem", function()
                return {
                    StartTextEntry = function(_, body) sentText = body end,
                }
            end)

            local function Quiet(fn)
                local origD = rawget(REAL_G, "d")
                REAL_G.d = function() end
                local ok, err = pcall(fn)
                REAL_G.d = origD
                if not ok then error(err, 0) end
            end

            Quiet(function() T.PutCommaSeparatedFolderNamesInChat({}, "Empty") end)
            assert.is_nil(sentText)

            Quiet(function() T.PutCommaSeparatedFolderNamesInChat({ "LibA,One", "|cFFFFFFFFLibB|r" }, "Test") end)
            assert.equals("LibA One, LibB", sentText)

            -- Fallback to StartChatInput
            sentText = nil
            StubGlobal("IsChatSystemAvailableForCurrentPlatform", function() return false end)
            StubGlobal("StartChatInput", function(body) sentText = body end)
            Quiet(function() T.PutCommaSeparatedFolderNamesInChat({ "LibFoo" }, "Fallback") end)
            assert.equals("LibFoo", sentText)
        end)
    end)
end)
