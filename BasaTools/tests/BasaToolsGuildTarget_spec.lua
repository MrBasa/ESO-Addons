-- Unit tests for BasaToolsGuildTarget (shared-guild target indicator)
if not Taneth then
    return
end

local REAL_G = _G

Taneth("BasaTools GuildTarget", function()
    local GT = BasaTools and BasaTools.GuildTarget
    local T = GT and GT._test

    local savedGlobals = {}
    local snapshot = nil

    local function StubGlobal(name, val)
        if savedGlobals[name] == nil then
            local cur = rawget(REAL_G, name)
            savedGlobals[name] = (cur == nil) and "__NIL__" or cur
        end
        rawset(REAL_G, name, val)
    end

    local function RestoreGlobals()
        for k, v in pairs(savedGlobals) do
            if v == "__NIL__" then
                rawset(REAL_G, k, nil)
            else
                rawset(REAL_G, k, v)
            end
        end
        savedGlobals = {}
    end

    before_each(function()
        snapshot = T.SnapshotState()
    end)

    after_each(function()
        RestoreGlobals()
        if snapshot then
            T.RestoreState(snapshot)
            snapshot = nil
        end
    end)

    describe("Roster caching & lookup", function()
        it("NormalizeAccount strips @, whitespace, and lowercases", function()
            assert.equals("mrbasa", GT.NormalizeAccount("@MrBasa"))
            assert.equals("mrbasa", GT.NormalizeAccount("  MrBasa "))
            assert.equals("", GT.NormalizeAccount(nil))
            assert.equals("", GT.NormalizeAccount(""))
        end)

        it("RebuildRoster indexes all 5 guilds and returns shared guilds in order", function()
            local guilds = {
                [1] = { id = 101, name = "The Loreseekers", members = { "@Alice", "@Bob" } },
                [2] = { id = 202, name = "Loots Are Yours", members = { "@Bob", "@Charlie" } },
            }
            StubGlobal("GetNumGuilds", function() return #guilds end)
            StubGlobal("GetGuildId", function(i) return guilds[i] and guilds[i].id end)
            StubGlobal("GetGuildName", function(id)
                for i = 1, #guilds do
                    if guilds[i].id == id then return guilds[i].name end
                end
            end)
            StubGlobal("GetNumGuildMembers", function(id)
                for i = 1, #guilds do
                    if guilds[i].id == id then return #guilds[i].members end
                end
                return 0
            end)
            StubGlobal("GetGuildMemberInfo", function(id, idx)
                for i = 1, #guilds do
                    if guilds[i].id == id then return guilds[i].members[idx] end
                end
            end)

            GT.RebuildRoster()

            local aliceGuilds = GT.GetSharedGuilds("@ALICE")
            assert.is_not_nil(aliceGuilds)
            assert.equals(1, #aliceGuilds)
            assert.equals("The Loreseekers", aliceGuilds[1])

            local bobGuilds = GT.GetSharedGuilds("bob")
            assert.is_not_nil(bobGuilds)
            assert.equals(2, #bobGuilds)
            assert.equals("The Loreseekers", bobGuilds[1])
            assert.equals("Loots Are Yours", bobGuilds[2])

            assert.is_nil(GT.GetSharedGuilds("@Stranger"))
            assert.is_not_nil(string.find(GT.FormatGuildTag(bobGuilds), "<The Loreseekers · Loots Are Yours>", 1, true))
        end)
    end)

    describe("Target frame updates & compatibility", function()
        it("updates both default ESO target frame and BUI_TargetFrame and respects toggle", function()
            StubGlobal("GetNumGuilds", function() return 1 end)
            StubGlobal("GetGuildId", function() return 10 end)
            StubGlobal("GetGuildName", function() return "Loots Are Yours" end)
            StubGlobal("GetNumGuildMembers", function() return 2 end)
            StubGlobal("GetGuildMemberInfo", function(_, idx)
                return idx == 1 and "@MrBasa" or "@GuildFriend"
            end)
            StubGlobal("GetDisplayName", function() return "@MrBasa" end)

            local currentTarget = { exists = true, player = true, display = "@GuildFriend", isSelf = false }
            StubGlobal("DoesUnitExist", function(tag) return tag == "reticleover" and currentTarget.exists end)
            StubGlobal("IsUnitPlayer", function(tag) return tag == "reticleover" and currentTarget.player end)
            StubGlobal("GetUnitDisplayName", function() return currentTarget.display end)
            StubGlobal("AreUnitsEqual", function() return currentTarget.isSelf end)

            local labels = {}
            StubGlobal("WINDOW_MANAGER", {
                CreateControl = function(_, name, parent)
                    local lbl = {
                        name = name,
                        text = "",
                        hidden = true,
                        anchorTarget = nil,
                        SetFont = function() end,
                        SetHorizontalAlignment = function() end,
                        SetVerticalAlignment = function() end,
                        SetColor = function() end,
                        SetDrawTier = function() end,
                        ClearAnchors = function() end,
                        SetAnchor = function(self, _, relTo)
                            self.anchorTarget = relTo
                        end,
                        SetText = function(self, t)
                            self.text = t
                        end,
                        SetHidden = function(self, h)
                            self.hidden = h
                        end,
                    }
                    labels[parent] = lbl
                    return lbl
                end,
            })

            local caption = {
                hidden = false,
                text = "Master Crafter",
                IsHidden = function(self) return self.hidden end,
                GetText = function(self) return self.text end,
            }
            local defaultFrame = {
                GetName = function() return "ZO_TargetUnitFramereticleover" end,
                GetNamedChild = function(self, child)
                    if child == "Caption" then return caption end
                    if child == "BasaToolsGuildTag" then return labels[self] end
                    return nil
                end,
            }
            local buiLPlate = { name = "BUI_TargetFrame_LPlate" }
            local buiFrame = {
                lplate = buiLPlate,
                GetName = function() return "BUI_TargetFrame" end,
                GetNamedChild = function(self, child)
                    if child == "BasaToolsGuildTag" then return labels[self] end
                    return nil
                end,
            }

            StubGlobal("ZO_TargetUnitFramereticleover", defaultFrame)
            StubGlobal("BUI_TargetFrame", buiFrame)

            local sv = { uiTweaks = { guildTargetTag = true } }
            GT.Initialize(sv)
            GT.UpdateTarget()

            -- Shows shared guild anchored below Caption on default frame and below LPlate on BUI frame
            assert.is_false(labels[defaultFrame].hidden)
            assert.equals(caption, labels[defaultFrame].anchorTarget)
            assert.is_not_nil(string.find(labels[defaultFrame].text, "<Loots Are Yours>", 1, true))
            assert.is_false(labels[buiFrame].hidden)
            assert.equals(buiLPlate, labels[buiFrame].anchorTarget)

            -- When Caption is hidden, anchors directly below defaultFrame
            caption.hidden = true
            GT.UpdateTarget()
            assert.equals(defaultFrame, labels[defaultFrame].anchorTarget)

            -- Non-guildmate hides tags
            currentTarget.display = "@RandomPlayer"
            GT.UpdateTarget()
            assert.is_true(labels[defaultFrame].hidden)
            assert.is_true(labels[buiFrame].hidden)

            -- Targeting self hides tags even though self is in the guild
            currentTarget.display = "@MrBasa"
            GT.UpdateTarget()
            assert.is_true(labels[defaultFrame].hidden)

            -- Disabling tweak hides tags even on a guildmate
            currentTarget.display = "@GuildFriend"
            sv.uiTweaks.guildTargetTag = false
            GT.UpdateTarget()
            assert.is_true(labels[defaultFrame].hidden)
            assert.is_true(labels[buiFrame].hidden)
        end)
    end)
end)
