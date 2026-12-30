-- Unit tests for BasaToolsTtcDeals (TTC Deal Rating & AGS filter/sort)
if not Taneth then
    return
end

local REAL_G = _G

Taneth("BasaTools TtcDeals", function()
    local TD = BasaTools and BasaTools.TtcDeals
    local T = TD and TD._test

    local savedGlobals = {}
    local snapshot = nil

    local function StubGlobal(name, val)
        if savedGlobals[name] == nil then
            local cur = rawget(REAL_G, name)
            savedGlobals[name] = (cur == nil) and "__NIL__" or cur
        end
        rawset(REAL_G, name, val)
    end

    local function RestoreGlobals()
        for k, v in pairs(savedGlobals) do
            if v == "__NIL__" then
                rawset(REAL_G, k, nil)
            else
                rawset(REAL_G, k, v)
            end
        end
        savedGlobals = {}
    end

    before_each(function()
        snapshot = T.SnapshotState()
    end)

    after_each(function()
        RestoreGlobals()
        if snapshot then
            T.RestoreState(snapshot)
            snapshot = nil
        end
    end)

    describe("Baseline price & margin classification", function()
        it("ResolveBaselinePrice respects source preference and fallbacks", function()
            local info = { SuggestedPrice = 1000, SaleAvg = 1100, Avg = 1250 }
            assert.equals(1000, TD.ResolveBaselinePrice(info, "suggested"))
            assert.equals(1100, TD.ResolveBaselinePrice(info, "saleAvg"))
            assert.equals(1250, TD.ResolveBaselinePrice(info, "avg"))

            -- Fallback when SuggestedPrice missing
            local noSugg = { SaleAvg = 900, Avg = 1200 }
            assert.equals(900, TD.ResolveBaselinePrice(noSugg, "suggested"))
            assert.equals(1200, TD.ResolveBaselinePrice({ Avg = 1200 }, "suggested"))
            assert.equals(1200, TD.ResolveBaselinePrice({ Avg = 1200 }, "saleAvg"))
            assert.is_nil(TD.ResolveBaselinePrice({ Avg = 0 }, "avg"))
            assert.is_nil(TD.ResolveBaselinePrice(nil, "suggested"))
        end)

        it("ClassifyMargin maps margins to the 6 deal tiers", function()
            assert.equals(TD.TIER_OVERPRICED, TD.ClassifyMargin(-5.01))
            assert.equals(TD.TIER_OVERPRICED, TD.ClassifyMargin(-40))
            assert.equals(TD.TIER_OK, TD.ClassifyMargin(-5))
            assert.equals(TD.TIER_OK, TD.ClassifyMargin(0))
            assert.equals(TD.TIER_OK, TD.ClassifyMargin(9.99))
            assert.equals(TD.TIER_REASONABLE, TD.ClassifyMargin(10))
            assert.equals(TD.TIER_REASONABLE, TD.ClassifyMargin(24.9))
            assert.equals(TD.TIER_GOOD, TD.ClassifyMargin(25))
            assert.equals(TD.TIER_GOOD, TD.ClassifyMargin(39.9))
            assert.equals(TD.TIER_GREAT, TD.ClassifyMargin(40))
            assert.equals(TD.TIER_GREAT, TD.ClassifyMargin(59.9))
            assert.equals(TD.TIER_BUY_IT_NOW, TD.ClassifyMargin(60))
            assert.equals(TD.TIER_BUY_IT_NOW, TD.ClassifyMargin(95))
            assert.is_nil(TD.ClassifyMargin(nil))
        end)

        it("FormatMargin formats signed percentages without -0%", function()
            assert.equals("+35%", TD.FormatMargin(35.2))
            assert.equals("+36%", TD.FormatMargin(35.6))
            assert.equals("-18%", TD.FormatMargin(-18.1))
            assert.equals("0%", TD.FormatMargin(0))
            assert.equals("0%", TD.FormatMargin(-0.2))
            assert.equals("0%", TD.FormatMargin(0.3))
        end)
    end)

    describe("EvaluateListing & Row decoration", function()
        it("evaluates single items and stacks against TTC price info", function()
            StubGlobal("TamrielTradeCentrePrice", {
                GetPriceInfo = function(_, link)
                    if link == "|H0:item:1|h|h" then
                        return { SuggestedPrice = 1000, SaleAvg = 1100, Avg = 1200 }
                    end
                    return nil
                end,
            })
            TD.Initialize({ uiTweaks = { ttcDealRating = true, ttcDealSource = "suggested" } })

            -- 10 items listed for 6500g => 650g/unit vs 1000g baseline => +35% (Good)
            local tier, margin, profit, baseline = TD.EvaluateListing("|H0:item:1|h|h", 6500, 10)
            assert.equals(TD.TIER_GOOD, tier)
            assert.equals(35, math.floor(margin + 0.5))
            assert.equals(3500, profit)
            assert.equals(1000, baseline)

            -- Listing at 1500g for 1 => -50% (Overpriced)
            local overTier, overMargin = TD.EvaluateListing("|H0:item:1|h|h", 1500, 1)
            assert.equals(TD.TIER_OVERPRICED, overTier)
            assert.equals(-50, math.ceil(overMargin - 0.5))

            -- Unknown item returns nil
            local nilTier = TD.EvaluateListing("|H0:item:999|h|h", 500, 1)
            assert.is_nil(nilTier)
        end)

        it("DecorateRow renders colored margin and hides on purchased/disabled/unpriced", function()
            StubGlobal("TamrielTradeCentrePrice", {
                GetPriceInfo = function(_, link)
                    if link == "|H0:item:1|h|h" then
                        return { SuggestedPrice = 1000, Avg = 1000 }
                    end
                    return nil
                end,
            })

            local sv = { uiTweaks = { ttcDealRating = true, ttcDealSource = "suggested" } }
            TD.Initialize(sv)

            local createdLabel = nil
            local timeRemaining = {
                anchors = { { true, 1, nil, 1, 410, 0 } },
                GetAnchor = function(self)
                    local a = self.anchors[1]
                    return a[1], a[2], a[3], a[4], a[5], a[6]
                end,
                ClearAnchors = function(self)
                    self.anchors = {}
                end,
                SetAnchor = function(self, point, relTo, relPoint, x, y)
                    self.anchors[1] = { true, point, relTo, relPoint, x, y }
                end,
            }
            local row = {
                GetName = function()
                    return "TestRow1"
                end,
                GetNamedChild = function(_, name)
                    if name == "TimeRemaining" then
                        return timeRemaining
                    elseif name == "BasaToolsTtcDeal" then
                        return createdLabel
                    end
                    return nil
                end,
                CreateControl = function()
                    createdLabel = {
                        text = "",
                        hidden = true,
                        r = 0,
                        g = 0,
                        b = 0,
                        SetFont = function() end,
                        SetAnchor = function() end,
                        SetText = function(self, txt)
                            self.text = txt
                        end,
                        SetColor = function(self, r, g, b)
                            self.r, self.g, self.b = r, g, b
                        end,
                        SetHidden = function(self, h)
                            self.hidden = h
                        end,
                    }
                    return createdLabel
                end,
            }

            -- Great deal (+50%) shifts TimeRemaining up by -9px
            TD.DecorateRow(row, { itemLink = "|H0:item:1|h|h", purchasePrice = 500, stackCount = 1 })
            assert.is_not_nil(createdLabel)
            assert.equals("+50%", createdLabel.text)
            assert.is_false(createdLabel.hidden)
            assert.equals(-9, timeRemaining.anchors[1][6])

            -- Purchased hides badge and restores original TimeRemaining anchor
            TD.DecorateRow(row, { itemLink = "|H0:item:1|h|h", purchasePrice = 500, stackCount = 1, purchased = true })
            assert.is_true(createdLabel.hidden)
            assert.equals(0, timeRemaining.anchors[1][6])

            -- Unpriced row keeps badge hidden and anchor restored
            TD.DecorateRow(row, { itemLink = "|H0:item:999|h|h", purchasePrice = 500, stackCount = 1 })
            assert.is_true(createdLabel.hidden)
            assert.equals(0, timeRemaining.anchors[1][6])

            -- Disabled hides badge and restores original anchor even for priced rows
            TD.DecorateRow(row, { itemLink = "|H0:item:1|h|h", purchasePrice = 500, stackCount = 1 })
            assert.equals(-9, timeRemaining.anchors[1][6])
            sv.uiTweaks.ttcDealRating = false
            TD.DecorateRow(row, { itemLink = "|H0:item:1|h|h", purchasePrice = 500, stackCount = 1 })
            assert.is_true(createdLabel.hidden)
            assert.equals(0, timeRemaining.anchors[1][6])
        end)
    end)

    describe("AGS Filter & Sort Order integration", function()
        it("registers filter, fragment, and sort order and filters/sorts listings accurately", function()
            StubGlobal("TamrielTradeCentrePrice", {
                GetPriceInfo = function(_, link)
                    if link == "item_buy" then return { SuggestedPrice = 1000 } end
                    if link == "item_ok" then return { SuggestedPrice = 1000 } end
                    if link == "item_over" then return { SuggestedPrice = 1000 } end
                    return nil
                end,
            })

            -- Minimal ZO_Object-compatible base classes matching AGS
            local function MakeBaseClass()
                local cls = {}
                cls.__index = cls
                function cls:Subclass()
                    local sub = {}
                    sub.__index = sub
                    return setmetatable(sub, { __index = self })
                end
                function cls:New(...)
                    local obj = setmetatable({}, self)
                    if obj.Initialize then
                        obj:Initialize(...)
                    end
                    return obj
                end
                return cls
            end

            local ValueRangeFilterBase = MakeBaseClass()
            function ValueRangeFilterBase:Initialize(id, group, config)
                self.id = id
                self.group = group
                self.config = config
                self.localMin = config.min
                self.localMax = config.max
            end

            local SortOrderBase = MakeBaseClass()
            function SortOrderBase:Initialize(id, label, sortFn)
                self.id = id
                self.label = label
                self.sortFn = sortFn
            end

            local fakeAgs = {
                class = {
                    FilterBase = { GROUP_SERVER = 3 },
                    ValueRangeFilterBase = ValueRangeFilterBase,
                    SortOrderBase = SortOrderBase,
                },
            }

            local sv = { uiTweaks = { ttcDealRating = true, ttcDealSource = "suggested" } }
            TD.Initialize(sv)

            local DealFilter = T.CreateDealFilterClass(fakeAgs):New()
            assert.is_true(DealFilter:CanFilter())

            -- Restrict to Good (4) .. Buy It Now (6)
            DealFilter.localMin = TD.TIER_GOOD
            DealFilter.localMax = TD.TIER_BUY_IT_NOW

            assert.is_true(DealFilter:FilterLocalResult({ itemLink = "item_buy", purchasePrice = 300, stackCount = 1 }))
            assert.is_false(DealFilter:FilterLocalResult({ itemLink = "item_ok", purchasePrice = 1000, stackCount = 1 }))
            assert.is_false(DealFilter:FilterLocalResult({ itemLink = "item_over", purchasePrice = 1400, stackCount = 1 }))
            assert.is_false(DealFilter:FilterLocalResult({ itemLink = "item_none", purchasePrice = 100, stackCount = 1 }))

            -- Sort puts highest savings first and unpriced items last
            local SortOrder = T.CreateDealSortOrderClass(fakeAgs):New()
            local buyItem = { itemLink = "item_buy", purchasePrice = 300, stackCount = 1 }
            local okItem = { itemLink = "item_ok", purchasePrice = 1000, stackCount = 1 }
            local noneItem = { itemLink = "item_none", purchasePrice = 100, stackCount = 1 }
            assert.equals(-1, SortOrder.sortFn(buyItem, okItem))
            assert.equals(1, SortOrder.sortFn(okItem, buyItem))
            assert.equals(-1, SortOrder.sortFn(okItem, noneItem))
        end)
    end)
end)
