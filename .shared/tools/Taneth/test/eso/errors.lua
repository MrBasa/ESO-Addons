-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("eso", function()
    describe("error and pcall", function()
        it("pcall with a string error returns a prefixed message", function()
            local ok, err = pcall(function() error("test") end)
            assert.is_false(ok)
            assert.equals("string", type(err))
            assert.is_true(err:find("test", 1, true) ~= nil)
            assert.is_true(err:find("%.lua:%d+: ", 1) ~= nil)
        end)

        it("pcall with a string error appends a stack traceback", function()
            local _, err = pcall(function() error("test") end)
            assert.is_true(err:find("stack traceback", 1, true) ~= nil)
        end)

        it("pcall with a number error returns a prefixed string", function()
            local ok, err = pcall(function() error(0) end)
            assert.is_false(ok)
            assert.equals("string", type(err))
            assert.is_true(err:find(": 0", 1, true) ~= nil)
        end)

        it("pcall with a table error returns the table unchanged", function()
            local t = { sentinel = true }
            local ok, err = pcall(function() error(t) end)
            assert.is_false(ok)
            assert.same(t, err)
        end)

        it("pcall with a string error and level 2 keeps the message", function()
            local ok, err = pcall(function() error("test", 2) end)
            assert.is_false(ok)
            assert.equals("string", type(err))
            assert.is_true(err:find("test", 1, true) ~= nil)
        end)
    end)
end)
