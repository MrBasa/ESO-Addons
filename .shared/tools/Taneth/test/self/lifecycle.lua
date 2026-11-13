-- SPDX-FileCopyrightText: 2026 sirinsidiator
--
-- SPDX-License-Identifier: Artistic-2.0

if not Taneth then return end
Taneth("self", function()
    describe("lifecycle", function()
        it("tests are isolated from the suite environment", function()
            assert.is_nil(describe)
            assert.is_nil(it)
            assert.is_nil(setup)
            assert.is_nil(teardown)
            assert.is_nil(before_each)
            assert.is_nil(after_each)
        end)

        describe("setup and teardown", function()
            describe("run once per describe block", function()
                local events = {}
                describe("inner", function()
                    setup(function() events[#events + 1] = "setup" end)
                    teardown(function() events[#events + 1] = "teardown" end)

                    it("runs setup once when the block is entered", function()
                        events[#events + 1] = "test1"
                        assert.same({ "setup", "test1" }, events)
                    end)

                    it("does not run setup again for the next test", function()
                        events[#events + 1] = "test2"
                        assert.same({ "setup", "test1", "test2" }, events)
                    end)
                end)

                it("runs teardown once when the block is left", function()
                    assert.same({ "setup", "test1", "test2", "teardown" }, events)
                end)
            end)

            describe("multiple setups", function()
                local events = {}
                describe("inner", function()
                    setup(function() events[#events + 1] = "a" end)
                    setup(function() events[#events + 1] = "b" end)
                    setup(function() events[#events + 1] = "c" end)

                    it("runs them in order of registration", function()
                        assert.same({ "a", "b", "c" }, events)
                    end)
                end)
            end)

            describe("multiple teardowns", function()
                local events = {}
                describe("inner", function()
                    teardown(function() events[#events + 1] = "a" end)
                    teardown(function() events[#events + 1] = "b" end)

                    it("does not run teardowns during the test", function()
                        assert.same({}, events)
                    end)
                end)

                it("runs them in order of registration", function()
                    assert.same({ "a", "b" }, events)
                end)
            end)

            describe("nested describes", function()
                local events = {}
                describe("outer", function()
                    setup(function() events[#events + 1] = "outer-setup" end)
                    teardown(function() events[#events + 1] = "outer-teardown" end)

                    describe("inner", function()
                        setup(function() events[#events + 1] = "inner-setup" end)
                        teardown(function() events[#events + 1] = "inner-teardown" end)

                        it("runs setups outermost first", function()
                            assert.same({ "outer-setup", "inner-setup" }, events)
                        end)
                    end)

                    it("runs the teardown of the inner block when it is left", function()
                        assert.same({ "outer-setup", "inner-setup", "inner-teardown" }, events)
                    end)
                end)

                it("runs teardowns innermost first", function()
                    assert.same({ "outer-setup", "inner-setup", "inner-teardown", "outer-teardown" }, events)
                end)
            end)

            describe("sibling describes", function()
                local events = {}
                describe("first", function()
                    setup(function() events[#events + 1] = "first-setup" end)
                    it("first test", function()
                        assert.same({ "first-setup" }, events)
                    end)
                end)
                describe("second", function()
                    setup(function() events[#events + 1] = "second-setup" end)
                    it("second test", function()
                        assert.same({ "first-setup", "second-setup" }, events)
                    end)
                end)
            end)
        end)

        describe("before_each and after_each", function()
            describe("per test hooks", function()
                local events = {}
                describe("inner", function()
                    before_each(function() events[#events + 1] = "before" end)
                    after_each(function() events[#events + 1] = "after" end)

                    it("first test", function()
                        events[#events + 1] = "test1"
                        assert.same({ "before", "test1" }, events)
                    end)

                    it("second test", function()
                        events[#events + 1] = "test2"
                        assert.same({ "before", "test1", "after", "before", "test2" }, events)
                    end)
                end)

                it("runs after_each after each test", function()
                    assert.same({ "before", "test1", "after", "before", "test2", "after" }, events)
                end)
            end)

            describe("multiple before_each", function()
                local events = {}
                describe("inner", function()
                    before_each(function() events[#events + 1] = "a" end)
                    before_each(function() events[#events + 1] = "b" end)
                    before_each(function() events[#events + 1] = "c" end)

                    it("runs them in order of registration", function()
                        assert.same({ "a", "b", "c" }, events)
                    end)
                end)
            end)

            describe("multiple after_each", function()
                local events = {}
                describe("inner", function()
                    after_each(function() events[#events + 1] = "a" end)
                    after_each(function() events[#events + 1] = "b" end)

                    it("does not run after_each during the test", function()
                        assert.same({}, events)
                    end)
                end)

                it("runs them in order of registration", function()
                    assert.same({ "a", "b" }, events)
                end)
            end)

            describe("nested describes", function()
                local events = {}
                describe("outer", function()
                    before_each(function() events[#events + 1] = "outer-before" end)
                    after_each(function() events[#events + 1] = "outer-after" end)

                    describe("inner", function()
                        before_each(function() events[#events + 1] = "inner-before" end)
                        after_each(function() events[#events + 1] = "inner-after" end)

                        it("runs outer before_each first", function()
                            assert.same({ "outer-before", "inner-before" }, events)
                        end)
                    end)

                    it("runs outer after_each first as well", function()
                        assert.same({ "outer-before", "inner-before", "outer-after", "inner-after", "outer-before" },
                            events)
                    end)
                end)
            end)

            describe("combined with setup and teardown", function()
                local events = {}
                describe("inner", function()
                    setup(function() events[#events + 1] = "setup" end)
                    before_each(function() events[#events + 1] = "before" end)
                    after_each(function() events[#events + 1] = "after" end)
                    teardown(function() events[#events + 1] = "teardown" end)

                    it("first test", function()
                        events[#events + 1] = "test1"
                        assert.same({ "setup", "before", "test1" }, events)
                    end)

                    it("second test", function()
                        events[#events + 1] = "test2"
                        assert.same({
                            "setup", "before", "test1", "after",
                            "before", "test2",
                        }, events)
                    end)
                end)

                it("runs setup once and teardown once around the per-test hooks", function()
                    assert.same({
                        "setup", "before", "test1", "after",
                        "before", "test2", "after", "teardown",
                    }, events)
                end)
            end)

            describe("sibling describes", function()
                local events = {}
                describe("first", function()
                    before_each(function() events[#events + 1] = "first-before" end)
                    it("first test", function()
                        assert.same({ "first-before" }, events)
                    end)
                end)
                describe("second", function()
                    before_each(function() events[#events + 1] = "second-before" end)
                    it("second test", function()
                        assert.same({ "first-before", "second-before" }, events)
                    end)
                end)
            end)
        end)
    end)

    describe("async lifecycle", function()
        describe("setup and teardown", function()
            local events = {}
            describe("inner", function()
                setup(function() events[#events + 1] = "setup" end)
                teardown(function() events[#events + 1] = "teardown" end)

                it.async("runs setup before the async test", function(done)
                    events[#events + 1] = "test1"
                    zo_callLater(function()
                        assert.same({ "setup", "test1" }, events)
                        done()
                    end, 0)
                end)

                it.async("does not run setup again for the next async test", function(done)
                    events[#events + 1] = "test2"
                    zo_callLater(function()
                        assert.same({ "setup", "test1", "test2" }, events)
                        done()
                    end, 0)
                end)
            end)

            it("runs teardown once when the block is left", function()
                assert.same({ "setup", "test1", "test2", "teardown" }, events)
            end)
        end)

        describe("before_each and after_each", function()
            local events = {}
            describe("inner", function()
                before_each(function() events[#events + 1] = "before" end)
                after_each(function() events[#events + 1] = "after" end)

                it.async("runs before_each before the async test", function(done)
                    events[#events + 1] = "test1"
                    zo_callLater(function()
                        assert.same({ "before", "test1" }, events)
                        done()
                    end, 0)
                end)

                it.async("runs after_each of the previous test before the next before_each", function(done)
                    events[#events + 1] = "test2"
                    zo_callLater(function()
                        assert.same({ "before", "test1", "after", "before", "test2" }, events)
                        done()
                    end, 0)
                end)
            end)

            it("runs after_each after the async test finished", function()
                assert.same({ "before", "test1", "after", "before", "test2", "after" }, events)
            end)
        end)

        describe("combined with setup and teardown", function()
            local events = {}
            describe("inner", function()
                setup(function() events[#events + 1] = "setup" end)
                before_each(function() events[#events + 1] = "before" end)
                after_each(function() events[#events + 1] = "after" end)
                teardown(function() events[#events + 1] = "teardown" end)

                it.async("first test", function(done)
                    events[#events + 1] = "test1"
                    zo_callLater(function()
                        assert.same({ "setup", "before", "test1" }, events)
                        done()
                    end, 0)
                end)

                it.async("second test", function(done)
                    events[#events + 1] = "test2"
                    zo_callLater(function()
                        assert.same({
                            "setup", "before", "test1", "after",
                            "before", "test2",
                        }, events)
                        done()
                    end, 0)
                end)
            end)

            it("runs setup once and teardown once around the async tests", function()
                assert.same({
                    "setup", "before", "test1", "after",
                    "before", "test2", "after", "teardown",
                }, events)
            end)
        end)

        describe("nested describes", function()
            local events = {}
            describe("outer", function()
                setup(function() events[#events + 1] = "outer-setup" end)
                teardown(function() events[#events + 1] = "outer-teardown" end)

                describe("inner", function()
                    setup(function() events[#events + 1] = "inner-setup" end)
                    teardown(function() events[#events + 1] = "inner-teardown" end)

                    it.async("runs setups outermost first", function(done)
                        zo_callLater(function()
                            assert.same({ "outer-setup", "inner-setup" }, events)
                            done()
                        end, 0)
                    end)
                end)

                it("runs the teardown of the inner block when it is left", function()
                    assert.same({ "outer-setup", "inner-setup", "inner-teardown" }, events)
                end)
            end)

            it("runs teardowns innermost first", function()
                assert.same({ "outer-setup", "inner-setup", "inner-teardown", "outer-teardown" }, events)
            end)
        end)

        describe("mixed sync and async tests", function()
            local events = {}
            describe("inner", function()
                setup(function() events[#events + 1] = "setup" end)
                before_each(function() events[#events + 1] = "before" end)
                after_each(function() events[#events + 1] = "after" end)
                teardown(function() events[#events + 1] = "teardown" end)

                it("sync test", function()
                    events[#events + 1] = "sync"
                    assert.same({ "setup", "before", "sync" }, events)
                end)

                it.async("async test after a sync test", function(done)
                    events[#events + 1] = "async"
                    zo_callLater(function()
                        assert.same({
                            "setup", "before", "sync", "after",
                            "before", "async",
                        }, events)
                        done()
                    end, 0)
                end)

                it("sync test after an async test", function()
                    events[#events + 1] = "sync2"
                    assert.same({
                        "setup", "before", "sync", "after",
                        "before", "async", "after", "before", "sync2",
                    }, events)
                end)
            end)

            it("runs teardown once after the mixed block", function()
                assert.same({
                    "setup", "before", "sync", "after",
                    "before", "async", "after", "before", "sync2", "after", "teardown",
                }, events)
            end)
        end)
    end)
end)
