-- Unit tests for BasaToolsAgsExtras (AGS Character Knowledge filter & Auto-Fetch)
if not Taneth then
    return
end

local REAL_G = _G

Taneth("BasaTools AgsExtras", function()
    local AE = BasaTools and BasaTools.AgsExtras
    local T = AE and AE._test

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

    describe("Character Knowledge classification & AGS filter", function()
        it("ClassifyItemKnowledge respects LCK categories and tracked character lists", function()
            StubGlobal("LibCharacterKnowledge", {
                ITEM_CATEGORY_NONE = 0,
                ITEM_CATEGORY_RECIPE = 1,
                ITEM_CATEGORY_PLAN = 2,
                ITEM_CATEGORY_MOTIF = 3,
                KNOWLEDGE_KNOWN = 1,
                KNOWLEDGE_UNKNOWN = 2,
                GetItemCategory = function(link)
                    if link == "plan_main_needs" or link == "plan_main_knows" then return 2 end
                    if link == "motif_alt_needs" or link == "motif_all_know" then return 3 end
                    if link == "plan_untracked" then return 2 end
                    return 0
                end,
                GetItemKnowledgeList = function(link)
                    -- Simulates LCK returning ONLY characters tracking that category (e.g. Galduri for plans)
                    if link == "plan_main_needs" then
                        return { { id = "1", name = "Galduri", knowledge = 2 } }
                    elseif link == "plan_main_knows" then
                        return { { id = "1", name = "Galduri", knowledge = 1 } }
                    elseif link == "motif_alt_needs" then
                        return {
                            { id = "1", name = "Galduri", knowledge = 1 },
                            { id = "2", name = "Skagi", knowledge = 2 },
                        }
                    elseif link == "motif_all_know" then
                        return {
                            { id = "1", name = "Galduri", knowledge = 1 },
                            { id = "2", name = "Skagi", knowledge = 1 },
                        }
                    elseif link == "plan_untracked" then
                        return {}
                    end
                    return {}
                end,
            })

            assert.equals(AE.STATE_UNKNOWN_ANY, AE.ClassifyItemKnowledge("plan_main_needs"))
            assert.equals(AE.STATE_KNOWN_ALL, AE.ClassifyItemKnowledge("plan_main_knows"))
            assert.equals(AE.STATE_UNKNOWN_ANY, AE.ClassifyItemKnowledge("motif_alt_needs"))
            assert.equals(AE.STATE_KNOWN_ALL, AE.ClassifyItemKnowledge("motif_all_know"))
            assert.is_nil(AE.ClassifyItemKnowledge("plan_untracked"))
            assert.is_nil(AE.ClassifyItemKnowledge("random_gear"))
            assert.is_nil(AE.ClassifyItemKnowledge(nil))
        end)

        it("CharKnowledgeFilter filters AGS results cleanly for Unknown vs Known selection", function()
            StubGlobal("LibCharacterKnowledge", {
                ITEM_CATEGORY_NONE = 0,
                KNOWLEDGE_KNOWN = 1,
                KNOWLEDGE_UNKNOWN = 2,
                GetItemCategory = function(link)
                    return (link == "gear") and 0 or 3
                end,
                GetItemKnowledgeList = function(link)
                    if link == "needed" then
                        return { { id = "1", knowledge = 2 } }
                    elseif link == "known" then
                        return { { id = "1", knowledge = 1 } }
                    end
                    return {}
                end,
            })

            local MultiChoiceFilterBase = {}
            MultiChoiceFilterBase.__index = MultiChoiceFilterBase
            function MultiChoiceFilterBase:Subclass()
                local sub = {}
                sub.__index = sub
                return setmetatable(sub, { __index = self })
            end
            function MultiChoiceFilterBase:New(...)
                local obj = setmetatable({}, self)
                obj:Initialize(...)
                return obj
            end
            function MultiChoiceFilterBase:Initialize(id, group, label, values)
                self.id = id
                self.group = group
                self.label = label
                self.valueById = {}
                self.localSelection = {}
                for i = 1, #values do
                    self.valueById[values[i].id] = values[i]
                end
            end

            local fakeAgs = {
                class = {
                    FilterBase = { GROUP_LOCAL = 4 },
                    MultiChoiceFilterBase = MultiChoiceFilterBase,
                },
            }

            local sv = { uiTweaks = { agsCharKnowledgeFilter = true, agsAutoFetchFiltered = true } }
            AE.Initialize(sv)

            local filter = T.CreateCharKnowledgeFilterClass(fakeAgs):New()
            assert.is_true(filter:CanFilter())

            -- Select "Unknown by Any Tracked Character"
            filter.localSelection[filter.valueById[AE.STATE_UNKNOWN_ANY]] = true
            assert.is_true(filter:FilterLocalResult({ itemLink = "needed" }))
            assert.is_false(filter:FilterLocalResult({ itemLink = "known" }))
            assert.is_false(filter:FilterLocalResult({ itemLink = "gear" }))

            -- Toggle off in Tweaks disables filter
            sv.uiTweaks.agsCharKnowledgeFilter = false
            assert.is_false(filter:CanFilter())
            assert.is_true(filter:FilterLocalResult({ itemLink = "known" }))
        end)
    end)

    describe("AGS Auto-Fetch Filtered Pages", function()
        it("HasActiveSearchFilters distinguishes unfiltered All Items from filtered searches", function()
            local fakeAgs = {
                data = {
                    FILTER_ID = { SORT_ORDER = 0, CATEGORY_FILTER = 1, TEXT_FILTER = 5 },
                    DEFAULT_CATEGORY_ID = 1,
                    DEFAULT_SUB_CATEGORY_ID = { [1] = 10 },
                },
            }

            local function MakeSearchManager(valuesById, subId)
                return {
                    GetActiveSearch = function()
                        return {
                            GetFilterState = function()
                                return {
                                    valuesById = valuesById,
                                    GetSubcategory = function()
                                        return { id = subId }
                                    end,
                                }
                            end,
                        }
                    end,
                }
            end

            -- Unfiltered: only Sort Order + default All Items subcategory
            assert.is_false(AE.HasActiveSearchFilters(MakeSearchManager({ [0] = {}, [1] = {} }, 10), fakeAgs))
            -- Specific subcategory (e.g., Recipes = 42)
            assert.is_true(AE.HasActiveSearchFilters(MakeSearchManager({ [0] = {}, [1] = {} }, 42), fakeAgs))
            -- Any active sidebar filter (e.g., Text or Character Knowledge) even under All Items
            assert.is_true(AE.HasActiveSearchFilters(MakeSearchManager({ [0] = {}, [1] = {}, [196] = {} }, 10), fakeAgs))
        end)

        it("HookAutoFetch overrides threshold only when enabled and filtered", function()
            local activeFilterState = {
                valuesById = { [0] = {}, [1] = {} },
                GetSubcategory = function()
                    return { id = 10 }
                end,
            }
            local sm = {
                GetActiveSearch = function()
                    return {
                        GetFilterState = function()
                            return activeFilterState
                        end,
                    }
                end,
                IsResultCountBelowAutoSearchThreshold = function(_, count)
                    return count < 20
                end,
            }
            local fakeAgs = {
                data = {
                    FILTER_ID = { SORT_ORDER = 0, CATEGORY_FILTER = 1 },
                    DEFAULT_CATEGORY_ID = 1,
                    DEFAULT_SUB_CATEGORY_ID = { [1] = 10 },
                },
                internal = { tradingHouse = { searchManager = sm } },
            }

            local sv = { uiTweaks = { agsCharKnowledgeFilter = true, agsAutoFetchFiltered = true } }
            AE.Initialize(sv)
            T.HookAutoFetch(fakeAgs)

            -- Below 20 always returns true
            assert.is_true(sm:IsResultCountBelowAutoSearchThreshold(5))
            -- Above 20 while unfiltered returns false
            assert.is_false(sm:IsResultCountBelowAutoSearchThreshold(25))

            -- Above 20 while filtered returns true (auto-fetches until end!)
            activeFilterState.valuesById[196] = {}
            assert.is_true(sm:IsResultCountBelowAutoSearchThreshold(25))
            assert.is_true(sm:IsResultCountBelowAutoSearchThreshold(200))

            -- Turning the tweak off restores AGS's 20-item stop
            sv.uiTweaks.agsAutoFetchFiltered = false
            assert.is_false(sm:IsResultCountBelowAutoSearchThreshold(25))
        end)
    end)
end)
