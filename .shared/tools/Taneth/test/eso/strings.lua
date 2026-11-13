-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("eso", function()
    describe("SplitString", function()
        local function split(delims, str)
            return { SplitString(delims, str) }
        end

        local cases = {
            { ":",  "a:b:c",        { "a", "b", "c" } },
            { ":",  "a:b",          { "a", "b" } },
            { ":",  "abc",          { "abc" } },
            { ":",  "",             {} },
            { ":",  ":",            {} },
            { ":",  "::",           {} },
            { ":",  ":a",           { "a" } },
            { ":",  "a:",           { "a" } },
            { ":",  "a::b",         { "a", "b" } },
            { " ",  "a b c",        { "a", "b", "c" } },
            { " ",  "a  b",         { "a", "b" } },
            { " ,", "a, b c",       { "a", "b", "c" } },
            { ":",  "a:b:c:d",      { "a", "b", "c", "d" } },
            { ":",  "item:12345:1", { "item", "12345", "1" } },
        }
        for i = 1, #cases do
            local delims, str, expected = unpack(cases[i])
            it(string.format("'%s' from '%s'", table.concat(expected, ","), str), function()
                local actual = split(delims, str)
                assert.equals(#expected, #actual)
                for j = 1, #expected do
                    assert.equals(expected[j], actual[j])
                end
            end)
        end
    end)

    describe("PlainStringFind", function()
        local cases = {
            { "hello",       "ll",    true, 3, 5 },
            { "hello",       "h",     true, 1, 2 },
            { "hello",       "o",     true, 5, 6 },
            { "hello",       "x",     false },
            { "hello",       "ell",   true, 2, 5 },
            { "hello",       "hello", true, 1, 6 },
            { "hello world", "world", true, 7, 12 },
            { "abcabc",      "abc",   true, 1, 4 },
            { "",            "a",     false },
            { "a",           "",      true, 1, 1 },
        }
        for i = 1, #cases do
            local str, searchFor, found, start, endIdx = unpack(cases[i])
            it(string.format("'%s' in '%s'", searchFor, str), function()
                local isFound, startIndex, endIndex = PlainStringFind(str, searchFor)
                assert.equals(found, isFound)
                if found then
                    assert.equals(start, startIndex)
                    assert.equals(endIdx, endIndex)
                end
            end)
        end
    end)

    describe("LoadString", function()
        it("returns a callable function", function()
            local fn = LoadString("return 42")
            assert.equals("function", type(fn))
            assert.equals(42, fn())
        end)

        it("returns nil for an empty body", function()
            local fn = LoadString("return")
            assert.equals("function", type(fn))
            assert.is_nil(fn())
        end)

        it("returns nil and an error for invalid code", function()
            local fn, err = LoadString("return (")
            assert.is_nil(fn)
            assert.is_not_nil(err)
        end)
    end)
end)
