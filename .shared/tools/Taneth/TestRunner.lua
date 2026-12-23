-- SPDX-FileCopyrightText: 2023 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

local internal = Taneth
local IsExternal = internal.IsExternal

local function CreateSuiteEnv()
    local env = {}
    env.describe = internal.describe
    env.it = internal.it
    env.spy = internal.spy
    env.stub = internal.stub
    env.mock = internal.mock
    env.skip = internal.skip
    env.setup = internal.setup
    env.teardown = internal.teardown
    env.before_each = internal.before_each
    env.after_each = internal.after_each
    env.apply_test_env = internal.apply_test_env
    env._G = env
    setmetatable(env, { __index = _G })
    return env
end

local function CreateTestEnv()
    local env = {}
    env.assert = internal.assert
    env.spy = internal.spy
    env.stub = internal.stub
    env.mock = internal.mock
    env.skip = internal.skip
    env._G = env
    setmetatable(env, { __index = _G })
    return env
end

local function apply_test_env(callback)
    return setfenv(callback, CreateTestEnv())
end
internal.apply_test_env = apply_test_env

local function PushSuite(label)
    internal.currentRun.suite[#internal.currentRun.suite + 1] = {
        label = label,
        setups = {},
        teardowns = {},
        before_eachs = {},
        after_eachs = {},
    }
end

local function CurrentSuite()
    return internal.currentRun.suite[#internal.currentRun.suite]
end

local function GenerateLabel(label)
    local labels = {}
    for i = 1, #internal.currentRun.suite do
        labels[#labels + 1] = internal.currentRun.suite[i].label
    end
    labels[#labels + 1] = label
    return table.concat(labels, " / ")
end

local function RegisterTest(label, callback)
    local chain = {}
    for i = 1, #internal.currentRun.suite do
        chain[i] = internal.currentRun.suite[i]
    end
    local test = {
        label = GenerateLabel(label),
        callback = callback,
        chain = chain,
    }
    internal.currentRun.tests[#internal.currentRun.tests + 1] = test
    return test
end

local function PopSuite()
    internal.currentRun.suite[#internal.currentRun.suite] = nil
end

local function CreateTableFunction(func)
    return setmetatable({}, {
        __call = function(self, ...) return func(...) end
    })
end

local function PendingTestCallback()
    internal.currentRun.currentTest.skipped = true
    return internal.originalAssert(false, "Test pending")
end

internal.skip = PendingTestCallback

internal.setup = CreateTableFunction(function(callback)
    CurrentSuite().setups[#CurrentSuite().setups + 1] = setfenv(callback, CreateTestEnv())
end)

internal.teardown = CreateTableFunction(function(callback)
    CurrentSuite().teardowns[#CurrentSuite().teardowns + 1] = setfenv(callback, CreateTestEnv())
end)

internal.before_each = CreateTableFunction(function(callback)
    CurrentSuite().before_eachs[#CurrentSuite().before_eachs + 1] = setfenv(callback, CreateTestEnv())
end)

internal.after_each = CreateTableFunction(function(callback)
    CurrentSuite().after_eachs[#CurrentSuite().after_eachs + 1] = setfenv(callback, CreateTestEnv())
end)

internal.describe = CreateTableFunction(function(label, callback)
    PushSuite(label)
    setfenv(callback, internal.currentRun.suiteEnv)()
    PopSuite()
end)
internal.describe.skip = function(label, callback)
    PushSuite(label)
    local wasAutoSkip = internal.currentRun.autoSkip
    internal.currentRun.autoSkip = true
    setfenv(callback, internal.currentRun.suiteEnv)()
    internal.currentRun.autoSkip = wasAutoSkip
    PopSuite()
end

internal.it = CreateTableFunction(function(label, callback)
    if internal.currentRun.autoSkip then
        callback = PendingTestCallback
    else
        callback = callback or PendingTestCallback
    end
    RegisterTest(label, setfenv(callback, CreateTestEnv()))
end)
internal.it.skip = function(label, _callback)
    RegisterTest(label, setfenv(PendingTestCallback, CreateTestEnv()))
end

internal.it.async = CreateTableFunction(function(label, callback, timeout)
    local test = RegisterTest(label, setfenv(callback, CreateTestEnv()))
    test.async = true
    test.timeout = timeout
end)
internal.it.async.skip = internal.it.skip

local function PrintError(label, err)
    if IsExternal() then
        d(label)
        d(err)
        d(" ")
    else
        d(label, err)
    end
end

local TANETH_RESULT_DIALOG = "Taneth_Result"
local function GetResultDialog()
    if not ESO_Dialogs[TANETH_RESULT_DIALOG] then
        ESO_Dialogs[TANETH_RESULT_DIALOG] = {
            gamepadInfo =
            {
                dialogType = GAMEPAD_DIALOGS.BASIC,
            },
            canQueue = true,
            title = {
                text = "Test Results",
            },
            mainText = {
                text = "",
            },
            buttons = {
                [1] = {
                    text = "Reload UI",
                    callback = function(dialog) ReloadUI() end,
                },
                [2] = {
                    text = "Dismiss",
                }
            }
        }
    end
    return ESO_Dialogs[TANETH_RESULT_DIALOG]
end

local COLOR = {
    ["+"] = "|c00FF00",
    ["-"] = "|cFF6A00",
    ["*"] = "|cFF0000",
}
local function ShowResult(runs)
    local strings = {}
    for i = 1, #runs do
        local stats = runs[i]
        if stats.error then
            strings[#strings + 1] = "Failed to run suite '" .. stats.id .. "':"
            strings[#strings + 1] = stats.error
            strings[#strings + 1] = ""
        else
            strings[#strings + 1] = "Results for suite '" .. stats.id .. "':"
            if not IsExternal() then
                local previous = ""
                for j = 1, #stats.results do
                    if previous ~= stats.results[j] then
                        previous = stats.results[j]
                        stats.results[j] = COLOR[previous] .. previous
                    end
                end
                stats.results[#stats.results + 1] = "|r"
            end
            strings[#strings + 1] = table.concat(stats.results, "")
            local durationText
            if stats.realDuration then
                durationText = string.format("%.2f seconds (%.2f seconds game time)", stats.realDuration, stats.duration)
            else
                durationText = string.format("%.2f seconds", stats.duration)
            end
            strings[#strings + 1] = string.format("%d successes / %d pending / %d failures / %d errors : %s",
                stats.successCount, stats.pendingCount, stats.failureCount, stats.errorCount, durationText)
            strings[#strings + 1] = " "
        end
    end

    if IsExternal() then
        for i = 1, #strings do
            d(strings[i])
        end
    else
        local dialog = GetResultDialog()
        dialog.mainText.text = table.concat(strings, "\n")
        ZO_Dialogs_ShowPlatformDialog(TANETH_RESULT_DIALOG)
    end
end

local function RunLifecycleCallbacks(callbacks, test, stats)
    for i = 1, #callbacks do
        local success, err = pcall(callbacks[i])
        if not success then
            if not test.result then
                test.result = "*"
                stats.errorCount = stats.errorCount + 1
            end
            PrintError(test.label, err)
            return false
        end
    end
    return true
end

local function CollectFromOuterToInner(test, key)
    local callbacks = {}
    for i = 1, #test.chain do
        local level = test.chain[i][key]
        for j = 1, #level do
            callbacks[#callbacks + 1] = level[j]
        end
    end
    return callbacks
end

local function EnterLevels(test, stats, entered)
    for i = 1, #test.chain do
        if not entered[i] then
            entered[i] = true
            if not RunLifecycleCallbacks(test.chain[i].setups, test, stats) then
                return false
            end
        end
    end
    return true
end

local function LeaveLevels(test, nextTest, stats, entered)
    local common = 0
    if nextTest then
        for i = 1, math.min(#test.chain, #nextTest.chain) do
            if test.chain[i] == nextTest.chain[i] then
                common = i
            else
                break
            end
        end
    end
    for i = #test.chain, common + 1, -1 do
        if entered[i] then
            entered[i] = nil
            RunLifecycleCallbacks(test.chain[i].teardowns, test, stats)
        end
    end
end

local function RunTest(test, stats)
    if not RunLifecycleCallbacks(CollectFromOuterToInner(test, "before_eachs"), test, stats) then
        return test.result
    end

    local success, err = pcall(test.callback)

    if success then
        test.result = "+"
        stats.successCount = stats.successCount + 1
    else
        if test.skipped then
            test.result = "-"
            stats.pendingCount = stats.pendingCount + 1
        elseif test.failure then
            test.result = "-"
            stats.failureCount = stats.failureCount + 1
        else
            test.result = "*"
            stats.errorCount = stats.errorCount + 1
        end
        PrintError(test.label, err)
    end

    RunLifecycleCallbacks(CollectFromOuterToInner(test, "after_eachs"), test, stats)
    return test.result
end

local DEFAULT_TEST_TIMEOUT = 5000
local function RunAsyncTest(test, stats, callback)
    local finished = false
    local advanceFrames = IsExternal() and eso.HandleNextFrame ~= nil

    local function FinishTest()
        if finished then
            print("Test already finished")
            return
        end
        finished = true
        test.onAsyncError = nil
        EVENT_MANAGER:UnregisterForUpdate("TanethTestTimeout")
        EVENT_MANAGER:UnregisterForUpdate("TanethTestRun")
        RunLifecycleCallbacks(CollectFromOuterToInner(test, "after_eachs"), test, stats)
        if not advanceFrames then
            callback(test.result)
        end
    end

    local function SetSuccess()
        test.result = "+"
        stats.successCount = stats.successCount + 1
    end

    local function SetError(err)
        if test.skipped then
            test.result = "-"
            stats.pendingCount = stats.pendingCount + 1
        elseif test.failure then
            test.result = "-"
            stats.failureCount = stats.failureCount + 1
        else
            test.result = "*"
            stats.errorCount = stats.errorCount + 1
        end
        PrintError(test.label, err)
    end

    test.assertAsync = function(condition, message)
        if not condition then
            SetError(message)
            FinishTest()
        end
    end

    EVENT_MANAGER:RegisterForUpdate("TanethTestTimeout", test.timeout or DEFAULT_TEST_TIMEOUT, function()
        if finished then return end
        SetError("Test timed out")
        FinishTest()
    end, true)

    EVENT_MANAGER:RegisterForUpdate("TanethTestRun", 0, function()
        if not RunLifecycleCallbacks(CollectFromOuterToInner(test, "before_eachs"), test, stats) then
            FinishTest()
            return
        end

        local success, err = pcall(test.callback, function(err)
            if finished then return end
            if type(err) == "string" then
                SetError(err)
            else
                SetSuccess()
            end
            FinishTest()
        end)

        if not success then
            SetError(err)
            FinishTest()
        end
    end, true)

    if advanceFrames then
        eso.HandleNextFrame(function() return finished end)
        callback(test.result)
    end
end

local function RunNextTest(stats, index, callback)
    local tests = internal.currentRun.tests
    local currentTest = tests[index]
    local nextTest = tests[index + 1]
    internal.currentRun.currentTest = currentTest

    if not currentTest then
        callback()
        return false
    end

    local entered = internal.currentRun.entered

    if not EnterLevels(currentTest, stats, entered) then
        stats.results[index] = currentTest.result
        LeaveLevels(currentTest, nextTest, stats, entered)
        return RunNextTest(stats, index + 1, callback)
    end

    if currentTest.async then
        RunAsyncTest(currentTest, stats, function(result)
            stats.results[index] = result
            LeaveLevels(currentTest, nextTest, stats, entered)
            RunNextTest(stats, index + 1, callback)
        end)
        return true
    else
        stats.results[index] = RunTest(currentTest, stats)
        LeaveLevels(currentTest, nextTest, stats, entered)
        return RunNextTest(stats, index + 1, callback)
    end
end

local function RegisterTestSuite(self, id, callback)
    local suite = internal.suites[id] or {}
    suite[#suite + 1] = callback
    internal.suites[id] = suite
end
internal.RegisterTestSuite = RegisterTestSuite

local function DoRunTestSuite(id, suite, callback)
    local env = CreateSuiteEnv()
    internal.currentRun = {
        suiteEnv = env,
        suite = {},
        tests = {},
        entered = {},
    }
    internal.describe(id, function()
        for i = 1, #suite do
            setfenv(suite[i], env)()
        end
    end)

    local stats = {
        successCount = 0,
        pendingCount = 0,
        failureCount = 0,
        errorCount = 0,
        results = {},
    }
    local startTime = GetGameTimeMilliseconds()
    local startRealTime = eso and eso.GetRealTimeMilliseconds and eso.GetRealTimeMilliseconds()
    local async = RunNextTest(stats, 1, function()
        stats.id = id
        stats.duration = (GetGameTimeMilliseconds() - startTime) / 1000
        if startRealTime then
            stats.realDuration = (eso.GetRealTimeMilliseconds() - startRealTime) / 1000
        end
        callback(stats)
    end)
    return async
end

local function RunNextSuite(suites, index, callback)
    local id = suites[index]
    if not id then
        callback()
        return
    end

    local suite = internal.suites[id]
    if not suite then
        suites[index] = { id = id, error = "Test suite '" .. id .. "' not found" }
        return RunNextSuite(suites, index + 1, callback)
    end

    if #suite == 0 then
        suites[index] = { id = id, error = "Test suite '" .. id .. "' is empty" }
        return RunNextSuite(suites, index + 1, callback)
    end

    local async = DoRunTestSuite(id, suite, function(stats)
        suites[index] = stats
        RunNextSuite(suites, index + 1, callback)
    end)
    return async
end

local function RunTestSuite(self, id, callback)
    local runs = { id }
    local async = RunNextSuite(runs, 1, function()
        ShowResult(runs)
        if callback then callback() end
    end)
    return async
end
internal.RunTestSuite = RunTestSuite

local function RunTestSuites(self, ids, callback)
    local async = RunNextSuite(ids, 1, function()
        ShowResult(ids)
        if callback then callback() end
    end)
    return async
end
internal.RunTestSuites = RunTestSuites

local function RunAll(self, callback)
    local runs = {}
    for id in pairs(internal.suites) do
        runs[#runs + 1] = id
    end

    local async = RunNextSuite(runs, 1, function()
        ShowResult(runs)
        if callback then callback() end
    end)
    return async
end
internal.RunAll = RunAll
