-- SPDX-FileCopyrightText: 2023 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

local internal = Taneth
local IsExternal = internal.IsExternal

local function Fail(result, messageFunc)
    if not internal.currentRun.currentTest then return end
    internal.currentRun.currentTest.failure = not result
    if internal.currentRun.currentTest.assertAsync then
        return internal.currentRun.currentTest.assertAsync(result, result and "" or messageFunc())
    end
    return internal.originalAssert(result, result and "" or messageFunc())
end
internal.Fail = Fail

local function DeepCompare(t1, t2, visited)
    if type(t1) ~= type(t2) then
        return false
    end
    if type(t1) ~= "table" then
        return t1 == t2
    end

    if t1 == t2 then
        return true
    end

    visited = visited or {}
    local seen = visited[t1]
    if not seen then
        seen = {}
        visited[t1] = seen
    elseif seen[t2] then
        return true
    end
    seen[t2] = true

    for k, v in pairs(t1) do
        if not DeepCompare(v, t2[k], visited) then
            return false
        end
    end
    for k, v in pairs(t2) do
        if not DeepCompare(v, t1[k], visited) then
            return false
        end
    end
    return true
end
internal.DeepCompare = DeepCompare

local function DeepToString(t, visited)
    if type(t) ~= "table" then return tostring(t) end

    if not visited then visited = {} end
    if type(t) == "table" and visited[t] then return "{...}" end
    visited[t] = true

    local parts = {}
    local size = #t
    if size > 0 then
        for i = 1, size do
            parts[i] = DeepToString(t[i], visited)
        end
    end

    for k, v in pairs(t) do
        if type(k) ~= "number" or k > size then
            if type(k) == "string" then
                parts[#parts + 1] = k .. " = " .. DeepToString(v, visited)
            else
                parts[#parts + 1] = "[" .. tostring(k) .. "] = " .. DeepToString(v, visited)
            end
        end
    end
    return "{ " .. table.concat(parts, ", ") .. " }"
end
internal.DeepToString = DeepToString

internal.assert = setmetatable({
    equals = function(a, b)
        return Fail(a == b, function() return "expected: " .. tostring(a) .. ", actual: " .. tostring(b) end)
    end,
    same = function(a, b)
        return Fail(DeepCompare(a, b),
            function() return "expected: " .. DeepToString(a) .. ", actual: " .. DeepToString(b) end)
    end,
    is_true = function(a)
        return Fail(a == true, function() return "expected: true, actual: " .. tostring(a) end)
    end,
    is_false = function(a)
        return Fail(a == false, function() return "expected: false, actual: " .. tostring(a) end)
    end,
    is_nil = function(a)
        return Fail(a == nil, function() return "expected: nil, actual: " .. tostring(a) end)
    end,
    is_not_nil = function(a)
        return Fail(a ~= nil, function() return "not expected: nil, actual: " .. tostring(a) end)
    end,
    are_not = {
        equals = function(a, b)
            return Fail(a ~= b, function() return "not expected: " .. tostring(a) .. ", actual: " .. tostring(b) end)
        end,
    },
    has_error = function(expectedError, callback)
        local success, err = pcall(callback)
        if success or not err then
            return Fail(false, function() return "Expected error: '" .. expectedError .. "' but no error was thrown" end)
        else
            if IsExternal() then
                err = err:gsub("^.-%.lua:%d+: ", "")
            end
            local index = err:find("\nstack traceback")
            if index then
                err = err:sub(1, index - 1)
            end
            return Fail(err:find(expectedError, -expectedError:len(), 1, true) ~= nil,
                function() return "Expected error: '" .. expectedError .. "' but got '" .. err .. "' instead" end)
        end
    end,
    has_no_error = function(callback)
        local returns = { pcall(callback) }
        local success = table.remove(returns, 1)
        if not success then
            local err = returns[1]
            local index = err:find("\nstack traceback")
            if index then
                err = err:sub(1, index - 1)
            end
            return Fail(false, function() return "Expected no error but got '" .. err .. "' instead" end)
        end
        return unpack(returns)
    end,
    fail = function(message)
        Fail(false, function() return message end)
    end,
}, {
    __call = internal.originalAssert
})
