---@meta

---@class Taneth
---@field IsExternal fun(): boolean
---@field RegisterTestSuite fun(self: Taneth, id: string, callback: fun()): nil
---@field RunTestSuite fun(self: Taneth, id: string, callback?: fun()): boolean?
---@field RunTestSuites fun(self: Taneth, ids: string[], callback?: fun()): boolean?
---@field RunAll fun(self: Taneth, callback?: fun()): boolean?

---@class TanethAssert
---@field equals fun(a: any, b: any): nil
---@field same fun(a: any, b: any): nil
---@field is_true fun(a: any): nil
---@field is_false fun(a: any): nil
---@field is_nil fun(a: any): nil
---@field is_not_nil fun(a: any): nil
---@field are_not { equals: fun(a: any, b: any): nil }
---@field has_error fun(expectedError: string, callback: fun()): nil
---@field has_no_error fun(callback: fun()): ...
---@field fail fun(message: string): nil
---@field spy fun(spy: TanethSpy): TanethCallCountAssert
---@field stub fun(stub: TanethSpy): TanethCallCountAssert

---@class TanethSpy
---@field called number Number of times the spy has been called
---@field args table<integer, any[]> Arguments of each call, indexed by call number
---@field label string? Label used in failure messages
---@field clear fun(self: TanethSpy): nil Reset call count and recorded arguments
---@field revert fun(self: TanethSpy): nil Restore the original function on the parent table
---@field returns fun(self: TanethSpy, ...: any): TanethSpy Make the spy return the given values
---@field invokes fun(self: TanethSpy, func: fun(...: any): any): TanethSpy Make the spy call the given function

---@class TanethCallCountAssert
---@field called fun(count?: number): nil Assert the spy was called exactly count times (default: at least once)
---@field not_called fun(): nil Assert the spy was never called
---@field called_at_most fun(count: number): nil Assert the spy was called at most count times
---@field called_at_least fun(count: number): nil Assert the spy was called at least count times
---@field called_with fun(...: any): nil Assert the spy was called with the given arguments
---@field was_called fun(count?: number): nil Alias of called
---@field was_not_called fun(): nil Alias of not_called
---@field was_called_at_most fun(count: number): nil Alias of called_at_most
---@field was_called_at_least fun(count: number): nil Alias of called_at_least
---@field was_called_with fun(...: any): nil Alias of called_with
---@field was_not_called_with fun(...: any): nil Assert the spy was never called with the given arguments
---@field was TanethWasCalledAssert
---@field was_not TanethWasNotCalledAssert

---@class TanethWasCalledAssert
---@field called fun(count?: number): nil
---@field called_at_most fun(count: number): nil
---@field called_at_least fun(count: number): nil
---@field called_with fun(...: any): nil

---@class TanethWasNotCalledAssert
---@field called fun(): nil Assert the spy was never called
---@field called_with fun(...: any): nil Assert the spy was never called with the given arguments

---@class TanethSpyFactory
---@field new fun(func?: fun(...: any): any, label?: string): TanethSpy Create a spy that records calls and calls through to func (nil = record only)
---@field on fun(table: table, key: any, label?: string): TanethSpy Replace table[key] with a spy that calls through to the original

---@class TanethStubFactory
---@field new fun(tableOrLabel?: table | string, key?: any, label?: string): TanethSpy stub(table, key) replaces table[key] without calling the original; stub(label) creates a standalone stub
---@field on fun(table: table, key: any, label?: string): TanethSpy Replace table[key] with a stub that does not call the original

---@class TanethMockFactory
---@field new fun(table: table): TanethMock Deep copy of table where every function becomes a spy calling through to the original
---@field stub fun(table: table): TanethMock Deep copy of table where every function becomes a stub that does not call the original

---@class TanethMock
---@field clear fun(): nil Clear call counts of all spies in the mock
---@field revert fun(): nil Alias of clear

---@class TanethDescribe
---@field skip fun(label: string, callback: fun()): nil

---@class TanethIt
---@field skip fun(label: string, callback?: fun()): nil
---@field async TanethItAsync

---@class TanethItAsync
---@field skip fun(label: string, callback?: fun()): nil

---Global Taneth testing framework instance.
---@type Taneth
Taneth = {}

---Check if running in external (non-ESO) environment.
---@return boolean
function Taneth.IsExternal() end

---Register a test suite with the given ID.
---@param id string The unique identifier for the test suite
---@param callback fun() Function that defines the test suite using describe/it blocks
function Taneth:RegisterTestSuite(id, callback) end

---Run a single test suite by ID.
---@param id string The ID of the test suite to run
---@param callback? fun() Optional callback to execute after tests complete
---@return boolean? Returns true if async tests were started, nil otherwise
function Taneth:RunTestSuite(id, callback) end

---Run multiple test suites by their IDs.
---@param ids string[] Array of test suite IDs to run
---@param callback? fun() Optional callback to execute after all tests complete
---@return boolean? Returns true if async tests were started, nil otherwise
function Taneth:RunTestSuites(ids, callback) end

---Run all registered test suites.
---@param callback? fun() Optional callback to execute after all tests complete
---@return boolean? Returns true if async tests were started, nil otherwise
function Taneth:RunAll(callback) end

---Register a test suite. This is a callable table, so you can use `Taneth(id, callback)`.
---@param id string The unique identifier for the test suite
---@param callback fun() Function that defines the test suite using describe/it blocks
function Taneth(id, callback) end

---Define a test suite or nested test group.
---Available inside suite definition callbacks.
---Can be nested to create hierarchical test organization.
---
---## Example
---```
---describe("My Test Suite", function()
---    it("runs a test", function()
---        assert.equals(1, 1)
---    end)
---    describe("Nested Suite", function()
---        it("runs a nested test", function()
---            assert.is_true(true)
---        end)
---    end)
---end)
---```
---@param label string The name/label for this test suite
---@param callback fun() Function containing test definitions
---@class TanethDescribe
describe = {}

---Callable function to define a test suite.
---@param label string The name/label for this test suite
---@param callback fun() Function containing test definitions
function describe(label, callback) end

---Skip a test suite. All tests within will be marked as pending.
---@param label string The name/label for this test suite
---@param callback fun() Function containing test definitions
function describe.skip(label, callback) end

---Define a test case.
---Available inside suite definition callbacks.
---Tests will pass if they complete without errors or failed assertions.
---
---## Example
---```
---it("should pass", function()
---    assert.equals(1, 1)
---end)
---
---it("can be pending", function()
---    -- No callback means pending
---end)
---```
---@param label string The name/label for this test
---@param callback? fun() Optional function containing test code. If omitted, test is marked as pending.
---@class TanethIt
it = {}

---Callable function to define a test case.
---@param label string The name/label for this test
---@param callback? fun() Optional function containing test code. If omitted, test is marked as pending.
function it(label, callback) end

---Skip a test case. The test will be marked as pending.
---@param label string The name/label for this test
---@param callback? fun() Optional function (ignored)
function it.skip(label, callback) end

---Define an asynchronous test case.
---The test callback receives a `done` function that must be called to complete the test.
---Only a string argument to `done` counts as an error, matching busted conventions.
---
---## Example
---```
---it.async("async test", function(done)
---    SomeAsyncOperation(function()
---        assert.equals(1, 1)
---        done()
---    end)
---end)
---```
---@param label string The name/label for this test
---@param callback fun(done: fun(err?: string)) Function that receives a done callback
---@param timeout? number Optional timeout in milliseconds (default: 5000)
function it.async(label, callback, timeout) end

---Skip an asynchronous test case.
---@param label string The name/label for this test
---@param callback? fun() Optional function (ignored)
function it.async.skip(label, callback) end

---Register a callback that runs before the tests of the current suite.
---Available inside suite definition callbacks.
---@class setup
setup = {}

---Callable function to register a setup callback.
---@param callback fun() Setup callback
function setup(callback) end

---Register a callback that runs after the tests of the current suite.
---Available inside suite definition callbacks.
---@class teardown
teardown = {}

---Callable function to register a teardown callback.
---@param callback fun() Teardown callback
function teardown(callback) end

---Register a callback that runs before each test of the current suite.
---Available inside suite definition callbacks.
---@class before_each
before_each = {}

---Callable function to register a before_each callback.
---@param callback fun() Before_each callback
function before_each(callback) end

---Register a callback that runs after each test of the current suite.
---Available inside suite definition callbacks.
---@class after_each
after_each = {}

---Callable function to register an after_each callback.
---@param callback fun() After_each callback
function after_each(callback) end

---Apply the test environment to a callback.
---Closures created in a `describe` body have the suite environment, which has no `assert`.
---Wrap such callbacks (including factories that return asserting callbacks) at registration time
---so `assert`, `spy`, `stub`, `mock` and `skip` are available when they run.
---Available inside suite definition callbacks.
---
---## Example
---```
---local makeCallback = apply_test_env(function()
---    assert.is_true(true)
---end)
---it("uses the helper", makeCallback)
---```
---@param callback fun(...: any) Callback to apply the test environment to
---@return fun(...: any) The same callback with the test environment applied
function apply_test_env(callback) end

---Mark the current test as pending.
---Calling this function will mark the test as skipped/pending.
function skip() end

---Create a spy that wraps a function.
---The spy records all calls and their arguments, and calls through to the original.
---Available inside suite definition callbacks and test callbacks.
---
---## Example
---```
---local mySpy = spy.new(OriginalFunction)
---mySpy(1, 2)
---assert.spy(mySpy).was_called_with(1, 2)
---```
---@class TanethSpyFactory
spy = {}

---Callable function to create a spy. Same as spy.new.
---@param func? fun(...: any): any Function to wrap. If omitted, the spy only records calls.
---@param label? string Label used in failure messages
---@return TanethSpy
function spy(func, label) end

---Create a spy that replaces a function on a table.
---The spy calls through to the original. Use spy:revert() to restore it.
---@param table table Table containing the function
---@param key any Key of the function in the table
---@param label? string Label used in failure messages
---@return TanethSpy
function spy.on(table, key, label) end

---Create a stub that replaces a function without calling the original.
---Stubs share the spy API (call recording, `returns`, `invokes`, `clear`, `revert`).
---Available inside suite definition callbacks and test callbacks.
---
---## Example
---```
---local myStub = stub(SomeTable, "SomeFunction")
---myStub.returns(42)
---assert.stub(myStub).was_called()
---myStub:revert()
---```
---@class TanethStubFactory
stub = {}

---Callable function to create a stub.
---`stub(label)` creates a standalone stub; `stub(table, key)` replaces table[key].
---@param tableOrLabel? table | string Table whose key should be stubbed, or label for a standalone stub
---@param key? any Key of the function in the table
---@param label? string Label used in failure messages
---@return TanethSpy
function stub(tableOrLabel, key, label) end

---Replace a function on a table with a stub that does not call the original.
---@param table table Table containing the function
---@param key any Key of the function in the table
---@param label? string Label used in failure messages
---@return TanethSpy
function stub.on(table, key, label) end

---Create a deep mock of a table.
---Every function in the table (recursively) becomes a spy that calls through to the original.
---The mock is a copy; the original table is not modified.
---
---## Example
---```
---local mock = mock.new(SomeTable)
---mock.SomeFunction(1)
---assert.spy(mock.SomeFunction).was_called_with(1)
---mock.clear()
---```
---@class TanethMockFactory
mock = {}

---Callable function to create a mock. Same as mock.new.
---@param table table Table to create the mock of
---@return TanethMock
function mock(table) end

---Create a deep mock of a table where functions do not call through to the originals.
---@param table table Table to create the mock of
---@return TanethMock
function mock.stub(table) end

---Assertion object providing various assertion methods.
---Available inside test callbacks.
---@class TanethAssert
assert = {}

---Assert that two values are equal using `==`.
---@param a any Expected value
---@param b any Actual value
function assert.equals(a, b) end

---Assert that two values are deeply equal (recursive table comparison).
---@param a any Expected value
---@param b any Actual value
function assert.same(a, b) end

---Assert that a value is exactly `true`.
---@param a any Value to check
function assert.is_true(a) end

---Assert that a value is exactly `false`.
---@param a any Value to check
function assert.is_false(a) end

---Assert that a value is `nil`.
---@param a any Value to check
function assert.is_nil(a) end

---Assert that a value is not `nil`.
---@param a any Value to check
function assert.is_not_nil(a) end

---Assert that two values are not equal using `~=`.
---@param a any Not expected value
---@param b any Actual value
function assert.are_not.equals(a, b) end

---Assert that a callback throws an error matching the expected error string.
---The error message is normalized (file path and stack trace removed) before comparison.
---@param expectedError string The expected error message (matched at the end)
---@param callback fun() Function that should throw an error
function assert.has_error(expectedError, callback) end

---Assert that a callback executes without errors and returns its return values.
---@param callback fun() Function that should not throw an error
---@return ... Return values from the callback
function assert.has_no_error(callback) end

---Force a test to fail with the given message.
---@param message string Failure message
function assert.fail(message) end

---Get call count assertions for a spy.
---
---## Example
---```
---assert.spy(mySpy).was_called()
---assert.spy(mySpy).was_called_with(1, 2)
---assert.spy(mySpy).was_not_called()
---assert.spy(mySpy).called_at_least(2)
---```
---@param spy TanethSpy Spy to assert on
---@return TanethCallCountAssert
function assert.spy(spy) end

---Get call count assertions for a stub. Same methods as assert.spy.
---@param stub TanethSpy Stub to assert on
---@return TanethCallCountAssert
function assert.stub(stub) end

---Basic assertion function. Fails the test if condition is false.
---@param condition any Condition that should be truthy
---@param message? string Optional failure message
function assert(condition, message) end

