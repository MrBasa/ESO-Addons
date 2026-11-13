-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("self", function()
    describe("spies", function()
        it("records calls without an original function", function()
            local s = spy.new()
            assert.spy(s).was_not.called()

            local result = s(1, 2, 3)
            assert.is_nil(result)
            assert.spy(s).was.called(1)
            assert.spy(s).was_called_with(1, 2, 3)
            assert.spy(s).was_not.called_with(4, 5, 6)

            s(4, 5, 6)
            assert.spy(s).was.called(2)
            assert.spy(s).was_called_with(1, 2, 3)
            assert.spy(s).was_called_with(4, 5, 6)
            assert.spy(s).was_not_called_with(7, 8, 9)
        end)

        it("is callable as a shortcut for spy.new", function()
            local s = spy(function() end)
            assert.spy(s).was_not.called()
            s()
            assert.spy(s).was.called(1)
        end)

        it("calls the original function and returns its result", function()
            local calls = {}
            local s = spy.new(function(a, b)
                calls[#calls + 1] = { a, b }
                return a + b
            end)

            assert.equals(5, s(2, 3))
            assert.same({ { 2, 3 } }, calls)
            assert.spy(s).was_called_with(2, 3)
        end)

        it("replaces a table function and passes calls through", function()
            local t = { greet = function(msg) return "Hello " .. msg end }
            local s = spy.on(t, "greet")

            assert.equals("Hello World!", t.greet("World!"))
            assert.equals(s, t.greet)
            assert.spy(t.greet).was.called(1)
        end)

        it("clears the call history", function()
            local t = { greet = function(msg) return "Hello " .. msg end }
            local s = spy.on(t, "greet")

            t.greet("World!")
            assert.spy(s).was.called(1)

            t.greet:clear()
            assert.spy(s).was_not.called()
        end)

        it("restores the original function on revert", function()
            local t = { greet = function(msg) return "Hello " .. msg end }
            local s = spy.on(t, "greet")

            t.greet("World!")
            t.greet:revert()

            assert.equals("Hello World!", t.greet("World!"))
            assert.spy(s).was.called(1)
        end)

        it("calls through a spy that wraps another spy", function()
            local t = { greet = function(msg) return "Hello " .. msg end }
            local inner = spy.on(t, "greet")
            local outer = spy.on(t, "greet")

            assert.equals("Hello World!", t.greet("World!"))
            assert.spy(outer).was.called_with("World!")
            assert.spy(inner).was.called_with("World!")

            outer:revert()
            assert.equals("Hello World!", t.greet("World!"))
            assert.spy(outer).was.called(1)
            assert.spy(inner).was.called(2)

            inner:revert()
            assert.equals("Hello World!", t.greet("World!"))
            assert.spy(inner).was.called(2)
        end)

        it("can replace the implementation", function()
            local t = { greet = function(msg) return "original " .. msg end }
            local s = spy.on(t, "greet")

            s:invokes(function(msg) return "invoked " .. msg end)
            assert.equals("invoked Hey!", t.greet("Hey!"))
            assert.spy(s).was_called_with("Hey!")

            s:invokes(nil)
            s:returns("returned")
            assert.equals("returned", t.greet("Yo!"))

            s.returns("dot call")
            assert.equals("dot call", t.greet("Yo!"))
        end)

        it("supports the call count assertions", function()
            local s = spy.new()
            s()
            s()
            s()

            assert.spy(s).was.called(3)
            assert.spy(s).was_called()
            assert.spy(s).was.called_at_least(2)
            assert.spy(s).was.called_at_most(3)
            assert.spy(s).was_not.called_with(1)
        end)
    end)
end)
