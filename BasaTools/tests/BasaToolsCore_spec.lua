if not Taneth then return end

local REAL_G = _G

Taneth("BasaTools Core", function()
    local BT = BasaTools
    local OH = BT.OptionsHost
    local T = BT._test
    local OHT = OH._test
    local snap
    local themeListenersSnap
    local activeStubs
    local createdControls

    local function StubGlobal(name, val)
        local orig = rawget(REAL_G, name)
        REAL_G[name] = val
        table.insert(activeStubs, { name = name, orig = orig })
    end

    local function StubGlobalIfNil(name, val)
        if rawget(REAL_G, name) == nil then
            StubGlobal(name, val)
        end
    end

    local function MakeMockControl(name, parent, template)
        local children = {}
        local ctrl = {
            name = name,
            parent = parent,
            template = template,
            text = "",
            hidden = false,
            enabled = true,
            checked = false,
            alpha = 1,
            width = 400,
            height = 24,
            focused = false,
            anchors = {},
            handlers = {},
            children = children,
        }
        ctrl.GetName = function(self) return self.name end
        ctrl.GetParent = function(self) return self.parent end
        ctrl.GetNamedChild = function(_, childName) return children[childName] end
        ctrl.SetText = function(self, t) self.text = t end
        ctrl.GetText = function(self) return self.text end
        ctrl.SetHidden = function(self, h) self.hidden = h end
        ctrl.IsHidden = function(self) return self.hidden end
        ctrl.SetEnabled = function(self, e) self.enabled = e end
        ctrl.SetEditEnabled = function(self, e) self.editEnabled = e end
        ctrl.SetAlpha = function(self, a) self.alpha = a end
        ctrl.SetWidth = function(self, w) self.width = w end
        ctrl.GetWidth = function(self) return self.width end
        ctrl.SetHeight = function(self, h) self.height = h end
        ctrl.GetHeight = function(self) return self.height end
        ctrl.GetTextHeight = function(self) return self.textHeight or 20 end
        ctrl.SetDimensions = function(self, w, h) self.width = w; self.height = h end
        ctrl.ClearAnchors = function(self) self.anchors = {} end
        ctrl.SetAnchor = function(self, ...) table.insert(self.anchors, { ... }) end
        ctrl.SetFont = function() end
        ctrl.SetColor = function(self, r, g, b, a) self.color = { r, g, b, a } end
        ctrl.SetTexture = function(self, tex) self.texture = tex end
        ctrl.SetHorizontalAlignment = function() end
        ctrl.SetWrapMode = function() end
        ctrl.SetMouseEnabled = function() end
        ctrl.SetMinMax = function(self, lo, hi) self.minVal = lo; self.maxVal = hi end
        ctrl.SetValueStep = function(self, s) self.step = s end
        ctrl.SetValue = function(self, v)
            self.value = v
            if self.handlers.OnValueChanged then
                self.handlers.OnValueChanged(self, v)
            end
        end
        ctrl.GetValue = function(self) return self.value end
        ctrl.SetMaxInputChars = function() end
        ctrl.SetTextType = function() end
        ctrl.HasFocus = function(self) return self.focused end
        ctrl.LoseFocus = function(self) self.focused = false end
        ctrl.SetHandler = function(self, ev, fn) self.handlers[ev] = fn end
        ctrl.Fire = function(self, ev, ...)
            if self.handlers[ev] then
                return self.handlers[ev](self, ...)
            end
        end
        ctrl.SetDrawTier = function() end
        ctrl.SetDrawLayer = function() end
        ctrl.SetDrawLevel = function() end
        ctrl.SetHitInsets = function() end

        if template == "ZO_CheckButton" then
            ctrl.label = MakeMockControl(name .. "Label", ctrl, nil)
            children["Label"] = ctrl.label
        end
        table.insert(createdControls, ctrl)
        return ctrl
    end

    local function MakeMockWM()
        return {
            CreateControl = function(_, name, parent, _ct)
                return MakeMockControl(name, parent, nil)
            end,
            CreateControlFromVirtual = function(_, name, parent, template)
                return MakeMockControl(name, parent, template)
            end,
        }
    end

    local function MakeOptionsPanel(w, h)
        local scrollChild = MakeMockControl("ScrollChild", nil, nil)
        local scroll = MakeMockControl("ScrollInner", nil, nil)
        scroll.children["Child"] = scrollChild
        local scrollContainer = MakeMockControl("ScrollContainer", nil, nil)
        scrollContainer.children["Scroll"] = scroll
        local panel = MakeMockControl("OptionsPanel", nil, nil)
        panel.width = w or 600
        panel.height = h or 520
        panel.children["Scroll"] = scrollContainer
        return panel, scrollContainer, scrollChild
    end

    before_each(function()
        snap = T.SnapshotState()
        if BT._testShared then
            themeListenersSnap = BT._testShared.SnapshotThemeListeners()
            BT._testShared.SetThemeListeners({})
        end
        activeStubs = {}
        createdControls = {}
        StubGlobal("WINDOW_MANAGER", MakeMockWM())
        StubGlobalIfNil("CT_CONTROL", 1)
        StubGlobalIfNil("CT_LABEL", 2)
        StubGlobalIfNil("CT_TEXTURE", 3)
        StubGlobalIfNil("TOPLEFT", 1)
        StubGlobalIfNil("TOPRIGHT", 2)
        StubGlobalIfNil("BOTTOMLEFT", 3)
        StubGlobalIfNil("BOTTOMRIGHT", 4)
        StubGlobalIfNil("RIGHT", 5)
        StubGlobalIfNil("BOTTOM", 6)
        StubGlobalIfNil("TOP", 7)
        StubGlobalIfNil("TEXT_ALIGN_RIGHT", 2)
        StubGlobalIfNil("MOUSE_BUTTON_INDEX_LEFT", 1)
        StubGlobalIfNil("DT_HIGH", 3)
        StubGlobalIfNil("DL_OVERLAY", 3)
        StubGlobalIfNil("ZO_SCROLL_BAR_WIDTH", 16)
        StubGlobal("ZO_CheckButton_SetLabelText", function(ctrl, text)
            if ctrl.label then ctrl.label:SetText(text) end
        end)
        StubGlobal("ZO_CheckButton_SetToggleFunction", function(ctrl, fn)
            ctrl.toggleFn = fn
        end)
        StubGlobal("ZO_CheckButton_SetChecked", function(ctrl)
            ctrl.checked = true
        end)
        StubGlobal("ZO_CheckButton_SetUnchecked", function(ctrl)
            ctrl.checked = false
        end)
        StubGlobal("ZO_CheckButton_IsChecked", function(ctrl)
            return ctrl.checked
        end)
        StubGlobal("ZO_CheckButton_SetEnableState", function(ctrl, on)
            ctrl.enabled = on
        end)
        StubGlobal("ZO_Scroll_UpdateScrollBar", function() end)
        StubGlobal("ZO_Scroll_ResetToTop", function() end)
        T.SetSaved({ lastTab = nil })
        T.SetRegisteredTabs({})
    end)

    after_each(function()
        OHT.ClearHost("TestOpt")
        OHT.ClearHost("TestAll")
        for i = #activeStubs, 1, -1 do
            local entry = activeStubs[i]
            REAL_G[entry.name] = entry.orig
        end
        if BT._testShared then
            BT._testShared.SetThemeListeners(themeListenersSnap)
            themeListenersSnap = nil
        end
        T.RestoreState(snap)
    end)

    describe("BasaToolsOptionsHost Declarative Controls & Refresh", function()
        it("returns nil for invalid OptionsHost.Build inputs", function()
            assert.is_nil(OH.Build(nil, "TestOpt", {}))
            assert.is_nil(OH.Build(MakeMockControl("Bare", nil, nil), "TestOpt", {}))
            local panel = MakeOptionsPanel()
            assert.is_nil(OH.Build(panel, "TestOpt", "not-a-table"))
        end)

        it("builds and refreshes header, description, checkbox, slider, editbox, button, submenu, and custom controls", function()
            local panel, _sc, _child = MakeOptionsPanel(600, 600)
            local state = {
                headerText = "Header 1",
                descText = "Initial desc",
                checked = true,
                disabledFlag = false,
                sliderVal = 20,
                editVal = "15",
                btnClicks = 0,
                mountInfo = nil,
                customRefreshes = 0,
            }

            local options = {
                { type = "header", name = function() return state.headerText end },
                { type = "description", title = "Title", text = function() return state.descText end },
                {
                    type = "checkbox",
                    name = "Enable Feature",
                    disabled = function() return state.disabledFlag end,
                    getFunc = function() return state.checked end,
                    setFunc = function(v) state.checked = v end,
                },
                {
                    type = "slider",
                    name = "Opacity",
                    min = 10,
                    max = 50,
                    step = 5,
                    format = "%d%%",
                    disabled = function() return state.disabledFlag end,
                    getFunc = function() return state.sliderVal end,
                    setFunc = function(v) state.sliderVal = v end,
                },
                {
                    type = "editbox",
                    name = "Minutes",
                    isNumeric = true,
                    maxInputChars = 4,
                    disabled = function() return state.disabledFlag end,
                    getFunc = function() return state.editVal end,
                    setFunc = function(v) state.editVal = v end,
                },
                {
                    type = "button",
                    name = "Half A",
                    width = "half",
                    disabled = function() return state.disabledFlag end,
                    func = function() state.btnClicks = state.btnClicks + 1 end,
                },
                {
                    type = "button",
                    name = "Half B",
                    width = "half",
                    func = function() state.btnClicks = state.btnClicks + 10 end,
                },
                {
                    type = "submenu",
                    name = "More",
                    controls = {
                        { type = "description", text = "Inside submenu" },
                    },
                },
                {
                    type = "custom",
                    height = 120,
                    fillRemaining = true,
                    mountFunc = function(container, info)
                        state.mountInfo = { container = container, info = info }
                    end,
                    refreshFunc = function()
                        state.customRefreshes = state.customRefreshes + 1
                    end,
                },
            }

            local host = OH.Build(panel, "TestAll", options)
            assert.is_not_nil(host)
            assert.equals(9, #host.items)
            assert.is_not_nil(state.mountInfo)
            assert.equals("BasaTools", state.mountInfo.info.host)
            assert.equals("TestAll", state.mountInfo.info.tabId)
            assert.is_true(state.customRefreshes >= 1)

            -- Header & description dynamic refresh
            local headerItem = host.items[1]
            local descItem = host.items[2]
            state.headerText = "Header 2"
            state.descText = "Updated desc"
            BT.RefreshOptionsTab("TestAll")
            assert.equals("Updated desc", descItem.body.text)
            assert.is_not_nil(headerItem.control)

            -- Checkbox toggle & disabled state
            local checkCtrl = host.items[3].control
            assert.is_true(checkCtrl.checked)
            checkCtrl.toggleFn(checkCtrl, false)
            assert.is_false(state.checked)

            -- Slider snapping & clamping
            local sliderCtrl = host.items[4].sliderCtrl
            sliderCtrl:Fire("OnValueChanged", 23) -- snaps to 25
            assert.equals(25, state.sliderVal)
            sliderCtrl:Fire("OnValueChanged", 999) -- clamps to 50
            assert.equals(50, state.sliderVal)
            sliderCtrl:Fire("OnValueChanged", -5) -- clamps to 10
            assert.equals(10, state.sliderVal)

            -- FormatSliderValue fallback on bad format
            assert.equals("42", OHT.FormatSliderValue({ format = "%z" }, 42))

            -- Find the created EditBox control
            local editBox = nil
            for _, c in ipairs(createdControls) do
                if c.template == "ZO_DefaultEditForBackdrop" then editBox = c end
            end
            assert.is_not_nil(editBox)
            editBox:SetText("30")
            editBox:Fire("OnTextChanged")
            assert.equals("30", state.editVal)
            editBox.focused = true
            editBox:SetText("typing")
            state.editVal = "99"
            BT.RefreshOptionsTab("TestAll")
            assert.equals("typing", editBox.text) -- not overwritten while focused
            editBox.focused = false
            BT.RefreshOptionsTab("TestAll")
            assert.equals("99", editBox.text)

            -- Half-width buttons placed side by side
            local btnA = host.items[6].control
            local btnB = host.items[7].control
            assert.equals(btnA.width, btnB.width)
            btnA:Fire("OnClicked")
            assert.equals(1, state.btnClicks)

            -- Disabled flag disables checkbox, slider, editbox, and button
            state.disabledFlag = true
            BT.RefreshOptionsTab("TestAll")
            assert.is_false(checkCtrl.enabled)
            assert.is_false(sliderCtrl.enabled)
            assert.equals(0.45, editBox.alpha)
            assert.is_false(btnA.enabled)
            btnA:Fire("OnClicked")
            assert.equals(1, state.btnClicks) -- blocked while disabled

            -- Submenu toggles expand/collapse
            local subItem = host.items[8]
            assert.is_true(subItem.bodyContainer.hidden)
            assert.equals("[+] More", subItem.control.text)
            subItem.control:Fire("OnClicked")
            assert.is_false(subItem.bodyContainer.hidden)
            assert.equals("[-] More", subItem.control.text)
            subItem.control:Fire("OnClicked")
            assert.is_true(subItem.bodyContainer.hidden)

            -- Resize triggers relayout on RefreshOptionsTab
            local prevCustom = state.customRefreshes
            panel.width = 720
            BT.RefreshOptionsTab("TestAll")
            assert.equals(720, host.lastWidth)
            assert.is_true(state.customRefreshes > prevCustom)

            -- LayoutOptionsTab invokes custom refreshers
            local beforeLayout = state.customRefreshes
            BT.LayoutOptionsTab("TestAll")
            assert.is_true(state.customRefreshes > beforeLayout)
        end)
    end)

    describe("BasaTools Core: BuildTabs, Error Isolation & Output Helpers", function()
        it("RegisterTab adds, replaces by id, and ignores invalid specs", function()
            BT.RegisterTab(nil)
            BT.RegisterTab({ id = "" })
            BT.RegisterTab({ id = "One", title = "First" })
            BT.RegisterTab({ id = "One", title = "Replaced" })
            local tabs = T.GetRegisteredTabs()
            assert.equals(1, #tabs)
            assert.equals("Replaced", tabs[1].title)
        end)

        it("BuildTabs is idempotent, isolates build errors per tab, and gates on available()", function()
            local win = MakeMockControl("BasaToolsWindow", nil, nil)
            StubGlobal("BasaToolsWindow", win)
            StubGlobal("d", function() end)

            local canShowLate = false
            local buildCounts = { Bad = 0, Good = 0, Late = 0 }
            BT.RegisterTab({
                id = "Bad",
                title = "Bad Tab",
                available = function() return true end,
                buildPanel = function()
                    buildCounts.Bad = buildCounts.Bad + 1
                    error("boom inside Bad tab")
                end,
            })
            BT.RegisterTab({
                id = "Good",
                title = "Good Tab",
                available = function() return true end,
                buildPanel = function()
                    buildCounts.Good = buildCounts.Good + 1
                end,
            })
            BT.RegisterTab({
                id = "Late",
                title = "Late Tab",
                available = function() return canShowLate end,
                buildPanel = function()
                    buildCounts.Late = buildCounts.Late + 1
                end,
            })

            assert.has_no_error(function() T.BuildTabs() end)
            assert.equals(1, buildCounts.Bad)
            assert.equals(1, buildCounts.Good)
            assert.equals(0, buildCounts.Late)

            -- Repeat call does not re-run buildPanel for already-built tabs
            T.BuildTabs()
            assert.equals(1, buildCounts.Bad)
            assert.equals(1, buildCounts.Good)

            -- Making Late available builds only Late
            canShowLate = true
            T.BuildTabs()
            assert.equals(1, buildCounts.Late)
        end)

        it("RefreshTabs falls back to first available tab, hides inactive panels, toggles output chrome, and calls onShown", function()
            local win = MakeMockControl("BasaToolsWindow", nil, nil)
            local outLabel = MakeMockControl("OutputLabel", win, nil)
            local clearBtn = MakeMockControl("ClearOutput", win, nil)
            local outBackdrop = MakeMockControl("OutputBackdrop", win, nil)
            win.children["OutputLabel"] = outLabel
            win.children["ClearOutput"] = clearBtn
            win.children["OutputBackdrop"] = outBackdrop
            StubGlobal("BasaToolsWindow", win)

            local shownFor = nil
            BT.RegisterTab({
                id = "Unavailable",
                title = "No",
                available = function() return false end,
            })
            BT.RegisterTab({
                id = "First",
                title = "First",
                usesOutput = true,
                available = function() return true end,
                onShown = function() shownFor = "First" end,
            })
            BT.RegisterTab({
                id = "Second",
                title = "Second",
                usesOutput = false,
                available = function() return true end,
                onShown = function() shownFor = "Second" end,
            })

            local sv = { lastTab = "Unavailable" }
            T.SetSaved(sv)
            T.RefreshTabs()
            assert.equals("First", sv.lastTab)
            assert.equals("First", shownFor)
            assert.is_false(outLabel.hidden)
            assert.is_false(clearBtn.hidden)
            assert.is_false(outBackdrop.hidden)

            BT.SetTab("Second")
            assert.equals("Second", sv.lastTab)
            assert.equals("Second", shownFor)
            assert.is_true(outLabel.hidden)
            assert.is_true(clearBtn.hidden)
            assert.is_true(outBackdrop.hidden)
            assert.is_true(T.GetRegisteredTabs()[2].panelControl.hidden)
            assert.is_false(T.GetRegisteredTabs()[3].panelControl.hidden)
        end)

        it("InferColor and SanitizeForPanel handle keywords, prefixes, and synthetic item links", function()
            StubGlobal("GetItemLinkName", function(link)
                if link:find("111", 1, true) then return "Iron Sword" end
                return ""
            end)
            assert.equals("Got Iron Sword (x1)", T.SanitizeForPanel("  |cFFFFFFFFGot |H1:item:111:0:0|h[fake]|h [x1]|r  "))

            local rErr, gErr = T.InferColor("ERROR: something failed")
            assert.equals(1, rErr)
            assert.equals(0.45, gErr)

            local rOk, gOk = T.InferColor("Complete")
            assert.equals(0.35, rOk)
            assert.equals(0.85, gOk)

            local rWarn, gWarn = T.InferColor("WARNING: check passive")
            assert.equals(1, rWarn)
            assert.equals(0.52, gWarn)
        end)
    end)

    describe("Taneth Recorder, Error Truncation & Suite List", function()
        it("includes all 11 Taneth suites in OUR_TANETH_SUITES", function()
            local suites = T.GetOurTanethSuites()
            assert.equals(11, #suites)
            local found = {}
            for i = 1, #suites do found[suites[i]] = true end
            assert.is_true(found["LibLootTracker"])
            assert.is_true(found["BasaTools LootTrack"])
            assert.is_true(found["BasaTools WritMatch"])
            assert.is_true(found["BasaTools SalesRank"])
            assert.is_true(found["BasaTools TtcDeals"])
            assert.is_true(found["BasaTools AgsExtras"])
            assert.is_true(found["BasaTools GuildTarget"])
            assert.is_true(found["BasaTools Core"])
            assert.is_true(found["PortAuthority"])
            assert.is_true(found["DungeonDash"])
            assert.is_true(found["MaterialWorld"])
        end)

        it("StripColors removes |cRRGGBB and |r tags and handles non-strings", function()
            assert.equals("", T.StripColors(nil))
            assert.equals("Pass!", T.StripColors("|c59D959Pass!|r"))
        end)

        it("RecordTanethDebugMessage ignores inactive/non-string messages, strips colors, and truncates past 1800 chars", function()
            T.SetTanethCaptureState(false, {})
            T.RecordTanethDebugMessage("ignored")
            local _, errs = T.GetTanethCaptureState()
            assert.equals(0, #errs)

            T.SetTanethCaptureState(true, {})
            T.RecordTanethDebugMessage(12345)
            T.RecordTanethDebugMessage("|cFF0000Boom|r")
            local longMsg = string.rep("x", 2000)
            T.RecordTanethDebugMessage(longMsg)
            _, errs = T.GetTanethCaptureState()
            assert.equals(2, #errs)
            assert.equals("Boom", errs[1])
            assert.equals(1800 + #"..." + #" (truncated)", #errs[2])
            assert.is_not_nil(errs[2]:find("... (truncated)", 1, true))
        end)

        it("HandleTanethResultDialog records tanethLastRun, stops capture, and prints suite summaries", function()
            local chatMsgs = {}
            StubGlobal("CHAT_ROUTER", {
                AddSystemMessage = function(_, msg) table.insert(chatMsgs, msg) end,
                AddDebugMessage = function() end,
            })
            StubGlobal("GetTimeStamp", function() return 1700000000 end)
            StubGlobal("GetDateStringFromTimestamp", function() return "2026-12-24" end)
            StubGlobal("GetTimeString", function() return "10:00:00" end)
            StubGlobal("ESO_Dialogs", {
                Taneth_Result = {
                    mainText = {
                        text = table.concat({
                            "|cFFFFFFResults for suite 'PortAuthority':|r",
                            "25 successes / 0 pending / 0 failures / 0 errors : 0.00 seconds",
                            "Results for suite 'BasaTools WritMatch':",
                            "10 successes / 0 pending / 1 failures / 0 errors : 0.00 seconds",
                            "Failed to run suite 'BrokenSuite':",
                            "syntax error near 'end'",
                        }, "\n"),
                    },
                },
            })

            local sv = {}
            T.SetSaved(sv)
            T.SetTanethCaptureState(true, { "Captured trace 1" })

            -- Non-Taneth dialog is ignored
            T.HandleTanethResultDialog("OTHER_DIALOG")
            local capturing = T.GetTanethCaptureState()
            assert.is_true(capturing)
            assert.is_nil(sv.tanethLastRun)

            T.HandleTanethResultDialog("Taneth_Result")
            capturing = T.GetTanethCaptureState()
            assert.is_false(capturing)
            assert.is_not_nil(sv.tanethLastRun)
            assert.equals(1700000000, sv.tanethLastRun.timestamp)
            assert.equals("2026-12-24 10:00:00", sv.tanethLastRun.dateTime)
            assert.equals(1, #sv.tanethLastRun.errors)
            assert.equals("Captured trace 1", sv.tanethLastRun.errors[1])
            assert.is_nil(sv.tanethLastRun.summary:find("|c", 1, true))

            local joined = table.concat(chatMsgs, "\n")
            assert.is_not_nil(joined:find("PortAuthority", 1, true))
            assert.is_not_nil(joined:find("BasaTools WritMatch", 1, true))
            assert.is_not_nil(joined:find("BrokenSuite", 1, true))
            assert.is_not_nil(joined:find("3 suite(s)", 1, true))
        end)

        it("RunTests runs available add-on suites, handles 'all'/named suites, and warns if Taneth is missing", function()
            local chatMsgs = {}
            StubGlobal("CHAT_ROUTER", {
                AddSystemMessage = function(_, msg) table.insert(chatMsgs, msg) end,
                AddDebugMessage = function() end,
            })

            -- Missing Taneth
            StubGlobal("Taneth", nil)
            assert.is_false(BasaTools.RunTests())
            assert.is_not_nil(chatMsgs[#chatMsgs]:find("Taneth is not loaded", 1, true))

            -- With mock Taneth and selective standalone add-ons loaded
            local ranSuites, ranAll, ranSingle = nil, 0, nil
            StubGlobal("Taneth", {
                RunTestSuites = function(_, list) ranSuites = list end,
                RunAll = function() ranAll = ranAll + 1 end,
                RunTestSuite = function(_, name) ranSingle = name end,
            })
            StubGlobal("PortAuthority", {})
            StubGlobal("DungeonDash", nil)
            StubGlobal("MaterialWorld", {})
            StubGlobal("LibLootTracker", nil)

            assert.is_true(BasaTools.RunTests(""))
            assert.is_not_nil(ranSuites)
            local found = {}
            for i = 1, #ranSuites do found[ranSuites[i]] = true end
            assert.is_true(found["PortAuthority"])
            assert.is_true(found["MaterialWorld"])
            assert.is_true(found["BasaTools Core"])
            assert.is_true(found["BasaTools WritMatch"])
            assert.is_true(found["BasaTools SalesRank"])
            assert.is_nil(found["DungeonDash"])
            assert.is_nil(found["LibLootTracker"])
            assert.is_nil(found["BasaTools LootTrack"])

            assert.is_true(BasaTools.RunTests("all"))
            assert.equals(1, ranAll)

            assert.is_true(BasaTools.RunTests("PortAuthority"))
            assert.equals("PortAuthority", ranSingle)
        end)
    end)

    describe("Hot-Pink Brand Title Styling", function()
        it("tints standalone MrBasa add-ons in AddOnManager masterList and LAM panels without altering third-party add-ons", function()
            local mockMgr = {
                addonTypes = {
                    [false] = {
                        { addOnFileName = "PortAuthority", addOnName = "Port Authority", strippedAddOnName = "Port Authority" },
                        { addOnFileName = "DungeonDash", addOnName = "Dungeon Dash", strippedAddOnName = "Dungeon Dash" },
                        { addOnFileName = "MaterialWorld", addOnName = "Material World", strippedAddOnName = "Material World" },
                        { addOnFileName = "OtherAddon", addOnName = "Other Addon", strippedAddOnName = "Other Addon" },
                    },
                    [true] = {
                        { addOnFileName = "LibLootTracker", addOnName = "LibLootTracker", strippedAddOnName = "LibLootTracker" },
                    },
                },
            }
            BasaTools.TintAddOnManagerMasterList(mockMgr)
            assert.equals("|cFF69B4Port Authority|r", mockMgr.addonTypes[false][1].addOnName)
            assert.equals("Port Authority", mockMgr.addonTypes[false][1].strippedAddOnName)
            assert.equals("|cFF69B4Dungeon Dash|r", mockMgr.addonTypes[false][2].addOnName)
            assert.equals("|cFF69B4Material World|r", mockMgr.addonTypes[false][3].addOnName)
            assert.equals("Other Addon", mockMgr.addonTypes[false][4].addOnName)
            assert.equals("LibLootTracker", mockMgr.addonTypes[true][1].addOnName)

            local labelText = nil
            local mockPanel = {
                GetName = function() return "PortAuthoritySettingsPanel" end,
                data = { name = "Port Authority", displayName = "Port Authority" },
                label = { SetText = function(_, txt) labelText = txt end },
            }
            BasaTools.TintLamPanel(mockPanel)
            assert.equals("|cFF69B4Port Authority|r", mockPanel.data.displayName)
            assert.equals("|cFF69B4Port Authority|r", labelText)
        end)
    end)

    describe("Centralized Theme System, Dropdown Host & Escape Handling", function()
        it("manages THEME_PRESETS, color overrides, opacity clamping, ResetTheme, and listeners", function()
            local sv = {}
            T.SetSaved(sv)
            local notified = {}
            BT.RegisterThemeListener(function(t)
                table.insert(notified, t)
            end)

            assert.is_true(#BT.THEME_PRESETS >= 5)
            local base = BT.GetTheme()
            assert.equals("basa-pink-slate", base.id)
            assert.equals("FF69B4", base.accent)

            BT.SetThemePreset("fury-indigo")
            assert.equals("fury-indigo", BT.GetTheme().id)
            assert.equals("7C8CFF", BT.GetTheme().accent)
            assert.is_true(#notified >= 1)

            assert.is_true(BT.SetThemeColor("accent", "#12ab34"))
            assert.equals("12AB34", BT.GetTheme().accent)
            assert.is_false(BT.SetThemeColor("accent", "not-hex"))
            assert.is_false(BT.SetThemeColor("invalidKey", "FFFFFF"))

            assert.is_true(BT.SetThemeOpacity(50))
            assert.equals(70, BT.GetTheme().opacity)
            assert.is_true(BT.SetThemeOpacity(120))
            assert.equals(100, BT.GetTheme().opacity)

            BT.ResetTheme()
            assert.equals("7C8CFF", BT.GetTheme().accent)
            assert.equals(94, BT.GetTheme().opacity)
        end)

        it("builds and refreshes dropdown LAM controls in BasaToolsOptionsHost", function()
            local panel = MakeOptionsPanel(600, 400)
            local selectedVal = "two"
            local comboStub = {
                items = {},
                selected = nil,
                enabled = true,
                SetSortsItems = function() end,
                ClearItems = function(self) self.items = {} end,
                CreateItemEntry = function(_, text, cb) return { text = text, cb = cb } end,
                AddItem = function(self, entry) table.insert(self.items, entry) end,
                SetSelectedItem = function(self, text) self.selected = text end,
                SetEnabled = function(self, e) self.enabled = e end,
            }
            StubGlobal("ZO_ComboBox_ObjectFromContainer", function() return comboStub end)

            local host = OH.Build(panel, "TestOpt", {
                {
                    type = "dropdown",
                    name = "Preset",
                    choices = { "One", "Two" },
                    choicesValues = { "one", "two" },
                    getFunc = function() return selectedVal end,
                    setFunc = function(v) selectedVal = v end,
                },
            })
            assert.is_not_nil(host)
            assert.equals(2, #comboStub.items)
            assert.equals("Two", comboStub.selected)

            comboStub.items[1].cb()
            assert.equals("one", selectedVal)
            assert.equals("One", comboStub.selected)
        end)

        it("clamps window geometry to GuiRoot bounds and exposes top-level registration state", function()
            StubGlobal("GuiRoot", {
                GetDimensions = function() return 1366, 768 end,
            })
            local w, h, left, top = T.ClampWindowGeom(960, 700, 1200, 700)
            assert.equals(960, w)
            assert.equals(700, h)
            assert.is_true(left >= 0 and left + w <= 1366)
            assert.is_true(top >= 0 and top + h <= 768)

            local w2, h2, left2, top2 = T.ClampWindowGeom(1800, 900, -50, -30)
            assert.is_true(left2 >= 0)
            assert.is_true(top2 >= 0)
            assert.is_true(w2 <= 1366)
            assert.is_true(h2 <= 768)

            T.SetTopLevelRegistered(false, false)
            local snapNow = T.SnapshotState()
            assert.is_false(snapNow.winTopLevelRegistered)
            assert.is_false(snapNow.helpTopLevelRegistered)
        end)

        it("isolates sidebarChrome per window owner and never clobbers pre-existing engine constants", function()
            local sentinel = { isLiveHeader = true }
            T.RestoreState({
                saved = { lastTab = nil },
                registeredTabs = {},
                outputLines = {},
                tanethCapturing = false,
                tanethCapturedErrors = {},
                winTopLevelRegistered = false,
                helpTopLevelRegistered = false,
                sidebarChrome = { owner = {}, toolsHeader = sentinel, addonsSep = nil, addonsHeader = nil },
                hoveredTabId = nil,
            })
            local mockWin = MakeMockControl("BasaToolsWindow", nil, nil)
            StubGlobal("BasaToolsWindow", mockWin)
            BT.RegisterTab({ id = "Solo", title = "Solo", available = function() return true end })
            T.RefreshTabs()
            local afterState = T.SnapshotState()
            assert.equals(mockWin, afterState.sidebarChrome.owner)
            assert.is_true(sentinel ~= afterState.sidebarChrome.toolsHeader)

            -- Verify StubGlobalIfNil preserved any pre-existing global TOPLEFT value
            local origTopLeft = rawget(REAL_G, "TOPLEFT")
            StubGlobal("TOPLEFT", 99)
            StubGlobalIfNil("TOPLEFT", 1)
            assert.equals(99, rawget(REAL_G, "TOPLEFT"))
            REAL_G["TOPLEFT"] = origTopLeft
        end)
    end)
end)
