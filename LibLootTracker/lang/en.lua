-- English (default/fallback) keyword localization for LibLootTracker.
-- Override any table/string in lang/<language>.lua (loaded via $(language).lua in LibLootTracker.txt).

local lib = LibLootTracker
if not lib then return end

local ST = lib.SOURCE_TYPE
local SST = lib.SUB_SOURCE_TYPE

lib.L = lib.L or {}

lib.L.AOE_CORPSE_FORMAT = "%s (AoE)"

lib.L.WORLD_SOURCE_RULES = {
    { match = { "delivery crate" }, type = ST.QUEST_REWARD, subType = SST.DELIVERY_CRATE },
    { match = { "heavy sack" }, type = ST.TREASURE, subType = SST.HEAVY_SACK },
    { match = { "thieves trove" }, type = ST.TREASURE, subType = SST.THIEVES_TROVE },
    { match = { "safebox", "strongbox" }, type = ST.TREASURE, subType = SST.SAFEBOX },
    { match = { "chest" }, type = ST.TREASURE, subType = SST.CHEST },
    -- NOTE: Potentially redundant — ClassifyWorldSource() also checks interactType == INTERACTION_TREASURE_MAP.
    -- Candidate for removal once Test A9 confirms INTERACTION_TREASURE_MAP fires reliably in-game.
    { match = { "buried treasure", "dirt mound" }, type = ST.TREASURE, subType = SST.TREASURE_MAP },
    { match = { "giant clam" }, type = ST.RESOURCE_NODE, subType = SST.GIANT_CLAM },
    { match = { "psijic portal" }, type = ST.RESOURCE_NODE, subType = SST.PSIJIC_PORTAL },
    -- NOTE: Need is being evaluated. Generic world containers in ESO appear to
    -- consistently use "Search" (SI_GAMECAMERAACTIONTYPE1) or "Steal"/"Steal from",
    -- which ClassifyWorldSource() already classifies as Container/WorldContainer or
    -- Container/OwnedContainer without keyword matching.
    -- {
    --     match = {
    --         "backpack",
    --         "barrel",
    --         "basket",
    --         "box",
    --         "cabinet",
    --         "crate",
    --         "cupboard",
    --         "desk",
    --         "drawers",
    --         "keg",
    --         "meal",
    --         "nightstand",
    --         "sack",
    --         "trunk",
    --         "urn",
    --         "wardrobe",
    --     },
    --     type = ST.CONTAINER,
    --     subType = SST.WORLD_CONTAINER,
    --     stealSubType = SST.OWNED_CONTAINER,
    -- },
}

lib.L.INVENTORY_CONTAINER_RULES = {
    { match = { "hidden treasure bag" }, type = ST.TREASURE, subType = SST.HIDDEN_TREASURE_BAG },
    {
        match = { "case", "coffer", "crate", "pack", "reward", "satchel", "shipment", "vessel" },
        type = ST.CONTAINER,
        subType = SST.DAILY_WRIT_REWARD,
    },
}

-- NOTE: Potentially redundant — GetMailItemInfo() exposes `returned` for player-returned mail.
-- Candidate to trim/remove once Test C5 confirms whether expired/canceled guild store mails set `returned == true`.
lib.L.MAIL_RETURNED_KEYWORDS = {
    "canceled", "expired", "returned",
}

lib.L.MAIL_GUILD_STORE_KEYWORDS = {
    "bought", "purchased",
}

lib.L.MAIL_HIRELING_SUBJECT_PATTERNS = {
    "correspondence", "hireling", "raw .*material",
}

lib.L.MAIL_HIRELING_SENDERS = {
    "abnab",
    "aksel rockbiter",
    "eron salt",
    "ezdab",
    "farrokh",
    "gaereleth surefoot",
    "gavin gavonne",
    "granny gravius",
    "karamel little-leaf",
    "low-neck",
    "ludovic laumont",
    "madam firilanya",
    "madame firilanya",
    "margog the hammer",
    "melina cassel",
    "nonette gavonne",
    "orbinor",
    "pacrooti",
    "sixul the thorough",
    "uraviin dres",
    "urbek",
    "valgus the barrow-breaker",
    "valinka stoneheaver",
    "valyne hlan",
    "veesk-olan",
    "velothril sisters",
    "zukki-dar",
}
