-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

local internal = Taneth
local Fail = internal.Fail

local function record(self, ...)
    self.called = self.called + 1
    self.args[self.called] = { ... }
end

local function call(self, ...)
    record(self, ...)
    if self.invoke then
        return self.invoke(...)
    elseif self.hasReturns then
        return unpack(self.returnValues)
    elseif self.callsOriginal and self.original then
        return self.original(...)
    end
end

local spyPrototype = {
    __call = call,
    __index = {
        clear = function(self)
            self.called = 0
            self.args = {}
        end,
        revert = function(self)
            if self.parent then
                self.parent[self.key] = self.original
                self.parent = nil
                self.key = nil
            end
        end,
    },
}

local function createSpy(callsOriginal, original, label)
    local spy
    local function shift(self, ...)
        if self == spy then return ... end
        return self, ...
    end
    spy = setmetatable({
        called = 0,
        args = {},
        original = original,
        label = label,
        callsOriginal = callsOriginal,
        returns = function(self, ...)
            spy.hasReturns = true
            spy.returnValues = { shift(self, ...) }
            return spy
        end,
        invokes = function(self, func)
            spy.invoke = shift(self, func)
            return spy
        end,
    }, spyPrototype)
    return spy
end

local function replaceSpy(callsOriginal, table, key, label)
    local spy = createSpy(callsOriginal, table[key], label)
    spy.parent = table
    spy.key = key
    table[key] = spy
    return spy
end

internal.spy = setmetatable({
    new = function(func, label)
        return createSpy(true, func, label)
    end,
    on = function(table, key, label)
        return replaceSpy(true, table, key, label)
    end,
}, {
    __call = function(self, func, label) return self.new(func, label) end,
})

internal.stub = setmetatable({
    new = function(tableOrLabel, key, label)
        if type(tableOrLabel) == "table" then
            return replaceSpy(false, tableOrLabel, key, label)
        end
        return createSpy(false, nil, tableOrLabel)
    end,
    on = function(table, key, label)
        return replaceSpy(false, table, key, label)
    end,
}, {
    __call = function(self, tableOrLabel, key, label)
        return self.new(tableOrLabel, key, label)
    end,
})

local function createMock(callsOriginal, table, path, spies)
    local mock = {}
    for key, value in pairs(table) do
        local label = path .. tostring(key)
        if type(value) == "function" then
            mock[key] = createSpy(callsOriginal, value, label)
            spies[#spies + 1] = mock[key]
        elseif type(value) == "table" then
            mock[key] = createMock(callsOriginal, value, label .. ".", spies)
        else
            mock[key] = value
        end
    end
    return mock
end

local function mockTable(callsOriginal, table)
    local spies = {}
    local mock = createMock(callsOriginal, table, "", spies)
    mock.clear = function()
        for i = 1, #spies do spies[i]:clear() end
    end
    mock.revert = mock.clear
    return mock
end

internal.mock = setmetatable({
    new = function(table) return mockTable(true, table) end,
    stub = function(table) return mockTable(false, table) end,
}, {
    __call = function(self, table) return self.new(table) end,
})

local function generateLabel(kind, name)
    if name then
        return kind .. " '" .. name .. "'"
    else
        return kind
    end
end

local function generateWasCalledMessageParts(obj, kind, count)
    local message = "Expected " .. generateLabel(kind, obj.label)
    local expectedLabel = tostring(count) .. " " .. (count == 1 and "time" or "times")
    local calledLabel = tostring(obj.called) .. " " .. (obj.called == 1 and "time" or "times")
    return message, calledLabel, expectedLabel
end

local function assertWasCalledAtLeast(obj, kind, count)
    return Fail(obj.called >= count, function()
        local message, called, expected = generateWasCalledMessageParts(obj, kind, count)
        if obj.called == 0 then
            message = message .. " to have been called at least " .. expected .. " but was not called"
        else
            message = message .. " to have been called at least " .. expected .. " but was called " .. called
        end
        return message
    end)
end

local function assertWasCalledAtMost(obj, kind, count)
    return Fail(obj.called <= count, function()
        local message, called, expected = generateWasCalledMessageParts(obj, kind, count)
        if obj.called == 0 then
            message = message .. " to have been called at most " .. expected .. " but was not called"
        else
            message = message .. " to have been called at most " .. expected .. " but was called " .. called
        end
        return message
    end)
end

local function assertWasCalled(obj, kind, count)
    if count == nil then return assertWasCalledAtLeast(obj, kind, 1) end
    return Fail(obj.called == count, function()
        local message, called, expected = generateWasCalledMessageParts(obj, kind, count)
        if count == 0 then
            message = message .. " not to have been called but was called " .. called
        elseif obj.called == 0 then
            message = message .. " to have been called exactly" .. expected .. " but was not called"
        else
            message = message .. " to have been called " .. expected .. " but was called " .. called
        end
        return message
    end)
end

local function getNumCalls(obj, expected)
    local count = 0
    for i = 1, obj.called do
        if internal.DeepCompare(obj.args[i], expected) then
            count = count + 1
        end
    end
    return count
end

local function assertWasCalledWith(obj, kind, ...)
    local expected = { ... }
    local numCalls = getNumCalls(obj, expected)
    return Fail(numCalls > 0, function()
        if obj.called == 0 then
            return "Expected " ..
                generateLabel(kind, obj.label) ..
                " to have been called with the expected arguments " ..
                internal.DeepToString(expected) .. " but was never called"
        else
            return "Expected " ..
                generateLabel(kind, obj.label) ..
                " to have been called with the expected arguments " ..
                internal.DeepToString(expected) .. " but was called with " .. (obj.called == 1 and "once" or numCalls .. " times") .. " with different arguments: " .. internal.DeepToString(obj.args)
        end
    end)
end

local function assertWasNotCalledWith(obj, kind, ...)
    local expected = { ... }
    local numCalls = getNumCalls(obj, expected)
    return Fail(numCalls == 0, function()
        return "Expected " ..
            generateLabel(kind, obj.label) ..
            " to not have been called with the expected arguments " ..
            internal.DeepToString(expected) .. " but was called " .. (numCalls == 1 and "once" or numCalls .. " times")
    end)
end

local function callCountAsserts(obj, kind)
    return {
        called = function(count) return assertWasCalled(obj, kind, count) end,
        not_called = function() return assertWasCalled(obj, kind, 0) end,
        called_at_most = function(count) return assertWasCalledAtMost(obj, kind, count) end,
        called_at_least = function(count) return assertWasCalledAtLeast(obj, kind, count) end,
        called_with = function(...) return assertWasCalledWith(obj, kind, ...) end,
        was_called = function(count) return assertWasCalled(obj, kind, count) end,
        was_not_called = function() return assertWasCalled(obj, kind, 0) end,
        was_called_at_most = function(count) return assertWasCalledAtMost(obj, kind, count) end,
        was_called_at_least = function(count) return assertWasCalledAtLeast(obj, kind, count) end,
        was_called_with = function(...) return assertWasCalledWith(obj, kind, ...) end,
        was_not_called_with = function(...) return assertWasNotCalledWith(obj, kind, ...) end,
        was = {
            called = function(count) return assertWasCalled(obj, kind, count) end,
            called_at_most = function(count) return assertWasCalledAtMost(obj, kind, count) end,
            called_at_least = function(count) return assertWasCalledAtLeast(obj, kind, count) end,
            called_with = function(...) return assertWasCalledWith(obj, kind, ...) end,
        },
        was_not = {
            called = function() return assertWasCalled(obj, kind, 0) end,
            called_with = function(...) return assertWasNotCalledWith(obj, kind, ...) end,
        },
    }
end

internal.assert.spy = function(spy)
    return callCountAsserts(spy, "spy")
end

internal.assert.stub = function(stub)
    return callCountAsserts(stub, "stub")
end
