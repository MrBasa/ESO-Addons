-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("self", function()
    describe("stubs", function()
        it("replaces a table function without calling the original", function()
            local calls = {}
            local t = { greet = function(msg) calls[#calls + 1] = msg end }
            local s = stub(t, "greet")

            assert.is_nil(t.greet("World!"))
            assert.equals(s, t.greet)
            assert.same({}, calls)
            assert.stub(s).was_called_with("World!")
        end)

        it("is callable as a shortcut for stub.new", function()
            local s = stub()
            assert.stub(s).was_not.called()

            assert.is_nil(s("a"))
            assert.stub(s).was.called_with("a")
        end)

        it("labels a standalone stub", function()
            local s = stub("myStub")

            s()
            assert.stub(s).was.called(1)
            assert.equals("myStub", s.label)
        end)

        it("returns the values from returns", function()
            local s = stub("myStub")

            assert.is_nil(s())
            s:returns(1, 2)
            assert.equals(1, s())
            assert.stub(s).was.called(2)
        end)

        it("accepts returns in dot-call style", function()
            local s = stub("myStub").returns("chained")

            assert.equals("chained", s())
        end)

        it("invokes a replacement function", function()
            local s = stub("myStub")

            s:invokes(function(n) return n * 2 end)
            assert.equals(10, s(5))
            assert.stub(s).was_called_with(5)
        end)

        it("accepts invokes in dot-call style", function()
            local s = stub("myStub").invokes(function() return "chained" end)

            assert.equals("chained", s())
        end)

        it("is an alias for spy.on without the original call", function()
            local t = { greet = function(msg) return "original " .. msg end }
            local s = stub.on(t, "greet")

            assert.is_nil(t.greet("Hey!"))
            assert.spy(t.greet).was_called_with("Hey!")

            s:returns("stubbed")
            assert.equals("stubbed", t.greet("Hey!"))
        end)

        it("restores the original function on revert", function()
            local t = { greet = function(msg) return "Hello " .. msg end }
            stub(t, "greet")

            assert.is_nil(t.greet("World!"))

            t.greet:revert()
            assert.equals("Hello World!", t.greet("World!"))
        end)

        it("clears the call history", function()
            local t = { greet = function() end }
            local s = stub(t, "greet")

            t.greet("World!")
            assert.stub(s).was.called(1)

            t.greet:clear()
            assert.stub(s).was_not.called()
        end)
    end)
end)
