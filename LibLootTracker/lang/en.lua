-- English (default/fallback) keyword localization for LibLootTracker.
-- Override any table in lang/<language>.lua (loaded via $(language).lua in LibLootTracker.txt).

local lib = LibLootTracker
if not lib then return end

local SC = lib.SOURCE_CATEGORY

lib.L = lib.L or {}

lib.L.WORLD_SOURCE_RULES = {
    { match = { "delivery crate" }, cat = SC.QUEST_REWARD },
    {
        match = { "heavy sack", "thieves trove", "chest", "safebox", "strongbox", "dirt mound", "buried treasure" },
        cat = SC.TREASURE,
    },
    { match = { "giant clam", "psijic portal" }, cat = SC.RESOURCE_NODE },
    {
        match = {
            "barrel", "crate", "basket", "urn", "cupboard", "backpack",
            "wardrobe", "desk", "nightstand", "cabinet", "trunk", "keg",
            "sack", "box", "drawers", "meal",
        },
        cat = SC.WORLD_CONTAINER,
        stealCat = SC.OWNED_CONTAINER,
    },
}

lib.L.INVENTORY_CONTAINER_TREASURE_KEYWORDS = {
    "hidden treasure bag",
}

lib.L.INVENTORY_CONTAINER_WRIT_KEYWORDS = {
    "crate", "coffer", "satchel", "case", "vessel", "pack", "shipment", "reward",
}

lib.L.MAIL_RETURNED_KEYWORDS = {
    "returned", "expired", "canceled",
}

lib.L.MAIL_GUILD_STORE_KEYWORDS = {
    "purchased", "bought",
}

lib.L.MAIL_HIRELING_SUBJECT_PATTERNS = {
    "raw .*material", "hireling", "correspondence",
}

lib.L.MAIL_HIRELING_SENDERS = {
    "pacrooti", "gavin", "madame firilanya",
}
