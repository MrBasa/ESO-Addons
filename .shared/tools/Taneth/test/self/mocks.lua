-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("self", function()
    local function CreateService()
        return {
            name = "service",
            timeout = 30,
            active = true,
            greet = function(msg) return "Hello " .. msg end,
            sub = {
                counter = 0,
                shout = function(msg) return "HEY " .. msg end,
                deeper = {
                    whisper = function(msg) return "psst " .. msg end,
                },
            },
        }
    end

    describe("mocks", function()
        it("wraps all functions in spies recursively", function()
            local service = CreateService()
            local m = mock(service)

            assert.equals("Hello World!", m.greet("World!"))
            assert.spy(m.greet).was_called_with("World!")

            assert.equals("HEY YOU!", m.sub.shout("YOU!"))
            assert.spy(m.sub.shout).was_called_with("YOU!")

            assert.equals("psst there", m.sub.deeper.whisper("there"))
            assert.spy(m.sub.deeper.whisper).was_called_with("there")
        end)

        it("copies non-function values unchanged", function()
            local m = mock(CreateService())

            assert.equals("service", m.name)
            assert.equals(30, m.timeout)
            assert.is_true(m.active)
        end)

        it("leaves the original table untouched", function()
            local service = CreateService()
            local m = mock(service)

            m.greet("World!")

            assert.equals("Hello World!", service.greet("World!"))
        end)

        it("labels spies with their path", function()
            local m = mock(CreateService())

            assert.equals("greet", m.greet.label)
            assert.equals("sub.shout", m.sub.shout.label)
            assert.equals("sub.deeper.whisper", m.sub.deeper.whisper.label)
        end)

        it("clears the history of all spies", function()
            local m = mock(CreateService())

            m.greet("a")
            m.sub.shout("b")
            m.sub.deeper.whisper("c")

            m.clear()

            assert.spy(m.greet).was_not.called()
            assert.spy(m.sub.shout).was_not.called()
            assert.spy(m.sub.deeper.whisper).was_not.called()
        end)

        it("is callable as a shortcut for mock.new", function()
            local m = mock(CreateService())

            m.greet("World!")
            assert.spy(m.greet).was.called(1)
        end)

        it("wraps in stubs when created with mock.stub", function()
            local m = mock.stub(CreateService())

            assert.is_nil(m.greet("World!"))
            assert.stub(m.greet).was_called_with("World!")

            assert.is_nil(m.sub.shout("YOU!"))
            assert.stub(m.sub.shout).was_called_with("YOU!")

            assert.is_nil(m.sub.deeper.whisper("there"))
            assert.stub(m.sub.deeper.whisper).was_called_with("there")
        end)

        it("supports per-function overrides on stub mocks", function()
            local m = mock.stub(CreateService())

            m.greet:returns("stubbed")
            m.sub.shout:invokes(function(msg) return "invoked " .. msg end)

            assert.equals("stubbed", m.greet("World!"))
            assert.equals("invoked YOU!", m.sub.shout("YOU!"))
            assert.is_nil(m.sub.deeper.whisper("there"))
        end)
    end)
end)
