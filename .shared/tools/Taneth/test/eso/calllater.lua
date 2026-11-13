-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("eso", function()
    local function isRotationOf(seq)
        local seen = {}
        for i = 1, #seq do
            local v = seq[i]
            if type(v) ~= "number" or seen[v] then return false end
            seen[v] = true
        end
        local descents = 0
        for i = 1, #seq - 1 do
            if seq[i] > seq[i + 1] then descents = descents + 1 end
        end
        return descents <= 1
    end

    describe("zo_callLater", function()
        it.async("passes its numeric id to the callback", function(done)
            zo_callLater(function(id)
                assert.equals("number", type(id))
                done()
            end, 0)
        end)

        it.async("runs all registered callbacks deferred and in the same frame", function(done)
            local total = 6
            local results = {}
            local currentFrameTime = GetFrameTimeMilliseconds()

            local function record()
                results[#results + 1] = GetFrameTimeMilliseconds()
                if #results == total then
                    local firstFrameTime = results[1]
                    assert.is_true(firstFrameTime >= currentFrameTime)
                    for i = 2, #results do
                        assert.equals(firstFrameTime, results[i])
                    end
                    done()
                end
            end

            for i = 1, total do
                zo_callLater(function() record() end, 0)
            end
        end)

        it.async("runs callbacks in order of their delay", function(done)
            local order = {}
            zo_callLater(function() order[#order + 1] = "third" end, 100)
            zo_callLater(function() order[#order + 1] = "second" end, 50)
            zo_callLater(function() order[#order + 1] = "first" end, 0)
            zo_callLater(function()
                assert.same({ "first", "second", "third" }, order)
                done()
            end, 150)
        end)

        describe("rotates a mid-frame batch by the number of registering callbacks", function()
            local function expectedOrder(groups, calls)
                local total = groups * calls
                local order = {}
                if calls == 1 then
                    for value = 1, total do order[#order + 1] = value end
                else
                    for value = total - groups + 1, total do order[#order + 1] = value end
                    for value = 1, total - groups do order[#order + 1] = value end
                end
                return order
            end

            for groups = 1, 5 do
                for calls = 1, 5 do
                    it.async(string.format("groups=%d calls=%d", groups, calls), function(done)
                        local total = groups * calls
                        local order = {}

                        for group = 1, groups do
                            zo_callLater(function()
                                for call = 1, calls do
                                    local value = (group - 1) * calls + call
                                    zo_callLater(function() order[#order + 1] = value end, 0)
                                end
                            end, 0)
                        end

                        zo_callLater(function()
                            assert.equals(total, #order)
                            assert.same(expectedOrder(groups, calls), order)
                            done()
                        end, 100)
                    end)
                end
            end
        end)

        it.async("runs every nesting level on a later frame as a rotation", function(done)
            local levels = { {}, {}, {}, {} }
            local frames = {}
            local function record(level, value)
                levels[level][#levels[level] + 1] = value
                frames[level] = GetFrameTimeMilliseconds()
            end
            local function registerChildren(parent, level)
                for i = 1, 4 do
                    local child = parent * 10 + i
                    zo_callLater(function()
                        record(level, child)
                        if level < 4 then registerChildren(child, level + 1) end
                    end, 0)
                end
            end
            for i = 1, 4 do
                zo_callLater(function()
                    record(1, i)
                    registerChildren(i, 2)
                end, 0)
            end

            local function check()
                zo_callLater(function()
                    if #levels[4] < 256 then
                        check()
                        return
                    end
                    assert.equals(4, #levels[1])
                    assert.equals(16, #levels[2])
                    assert.equals(64, #levels[3])
                    assert.equals(256, #levels[4])
                    for level = 1, 4 do
                        assert.is_true(isRotationOf(levels[level]))
                    end
                    assert.is_true(frames[1] < frames[2])
                    assert.is_true(frames[2] < frames[3])
                    assert.is_true(frames[3] < frames[4])
                    done()
                end, 100)
            end
            check()
        end)
    end)
end)
