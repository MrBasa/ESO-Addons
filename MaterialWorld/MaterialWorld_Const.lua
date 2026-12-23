-- MaterialWorld constants + shared mutable state (MaterialWorld._).
MaterialWorld = MaterialWorld or {}

local C = {
    ADDON_NAME = "MaterialWorld",
    RETENTION_DAYS = 3,
    DAY_LENGTH = 86400,
    EVENT_PREFIX = "MaterialWorld",
    -- Keep at 1: bumping ZO_SavedVars version wipes account-wide data.
    SV_VERSION = 1,
    MAIL_DIFF_MAX_RETRIES = 6,
    WRIT_LOOT_WINDOW_S = 90,
    WRIT_BOX_DRAIN_S = 5,
    WRIT_CREDIT_DEDUPE_MS = 3000,
    BOX_SCAN_CACHE_MS = 500,
    REFRESH_DEBOUNCE_MS = 150,
    ENCODE_DEBOUNCE_MS = 2000,
    -- Source codes persisted in compact keys (w/h/o).
    SOURCE_HIRELING = "hireling",
    SOURCE_WRIT = "writ",
    SOURCE_WORLD = "world",
    SOURCE_CODE = {
        hireling = "h",
        writ = "w",
        world = "o",
    },
    SOURCE_FROM_CODE = {
        h = "hireling",
        w = "writ",
        o = "world",
    },
    SOURCE_LABEL = {
        hireling = "Hireling",
        writ = "Writ",
        world = "World",
    },
    KIND_MATERIAL = 1,
    KIND_SURVEY = 2,
    KIND_WRIT = 3,
    KIND_FROM_NAME = {
        material = 1,
        survey = 2,
        writ = 3,
    },
    KIND_TO_NAME = {
        [1] = "material",
        [2] = "survey",
        [3] = "writ",
    },
    KIND_LABEL = {
        material = "Material",
        survey = "Survey",
        writ = "Writ",
    },
    SORT_KEYS = {
        item = true,
        qty = true,
        category = true,
        character = true,
        unit = true,
        value = true,
    },
    COL_HEADER = { 0.93, 0.86, 0.55 },
    COL_MUTED = { 0.7, 0.7, 0.65 },
    COL_MAT = { 0.55, 0.82, 0.98 },
    COL_SURVEY = { 0.35, 0.85, 0.35 },
    COL_WRIT = { 0.93, 0.86, 0.55 },
    COL_GOLD_TOTAL = { 0.91, 0.80, 0.22 },
    COL_GOLD_UNIT = { 0.29, 0.61, 1.0 },
    -- Flavor-text samples from Lazy Writ Crafter (same flavour on all ranks / locales).
    WRIT_BOX_FLAVOR_LINKS = {
        "|H1:item:121302:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:138816:3:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:147603:3:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:142175:3:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:58519:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:59714:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:58528:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:57851:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
        "|H1:item:58510:175:1:0:0:0:0:0:0:0:0:0:0:0:1:0:0:1:0:0:0|h|h",
    },
    MATERIAL_TYPE_NAMES = {
        "ITEMTYPE_BLACKSMITHING_RAW_MATERIAL",
        "ITEMTYPE_BLACKSMITHING_MATERIAL",
        "ITEMTYPE_BLACKSMITHING_BOOSTER",
        "ITEMTYPE_CLOTHIER_RAW_MATERIAL",
        "ITEMTYPE_CLOTHIER_MATERIAL",
        "ITEMTYPE_CLOTHIER_BOOSTER",
        "ITEMTYPE_WOODWORKING_RAW_MATERIAL",
        "ITEMTYPE_WOODWORKING_MATERIAL",
        "ITEMTYPE_WOODWORKING_BOOSTER",
        "ITEMTYPE_JEWELRYCRAFTING_RAW_MATERIAL",
        "ITEMTYPE_JEWELRYCRAFTING_MATERIAL",
        "ITEMTYPE_JEWELRYCRAFTING_BOOSTER",
        "ITEMTYPE_JEWELRY_RAW_TRAIT",
        "ITEMTYPE_JEWELRY_TRAIT",
        "ITEMTYPE_ARMOR_TRAIT",
        "ITEMTYPE_WEAPON_TRAIT",
        "ITEMTYPE_STYLE_MATERIAL",
        "ITEMTYPE_RAW_MATERIAL",
        "ITEMTYPE_ENCHANTING_RUNE_ASPECT",
        "ITEMTYPE_ENCHANTING_RUNE_ESSENCE",
        "ITEMTYPE_ENCHANTING_RUNE_POTENCY",
        "ITEMTYPE_ENCHANTMENT_BOOSTER",
        "ITEMTYPE_INGREDIENT",
        "ITEMTYPE_FLAVORING",
        "ITEMTYPE_SPICE",
        "ITEMTYPE_REAGENT",
        "ITEMTYPE_POTION_BASE",
        "ITEMTYPE_POISON_BASE",
        "ITEMTYPE_FURNISHING_MATERIAL",
    },
    MATERIAL_TYPES = {},
    HIRELING_SUBJECTS = {
        ["Raw Enchanter Materials"] = true,
        ["Raw Clothier Materials"] = true,
        ["Raw Blacksmith Materials"] = true,
        ["Raw Woodworker Materials"] = true,
        ["Raw Provisioner Materials"] = true,
        ["Raw Jewelry Crafter Materials"] = true,
        ["Raw Jewelry Materials"] = true,
        ["Schreinermaterial"] = true,
        ["Versorgerzutaten"] = true,
        ["Schneidermaterial"] = true,
        ["Verzauberermaterial"] = true,
        ["Schmiedematerial"] = true,
        ["Schmuckhandwerkmaterial"] = true,
        ["Schmuckmaterial"] = true,
        ["Matériaux bruts d'enchantement"] = true,
        ["Matériaux bruts de forge"] = true,
        ["Matériaux bruts de travail du bois"] = true,
        ["Matériaux bruts de couture"] = true,
        ["Matériaux bruts de cuisine"] = true,
        ["Matériaux bruts de joaillerie"] = true,
        ["Matériaux bruts de bijoutier"] = true,
        ["Materiales de encantamiento no refinados"] = true,
        ["Materiales de sastrería no refinados"] = true,
        ["Materiales de herrería no refinados"] = true,
        ["Materiales de carpintería no refinados"] = true,
        ["Materiales de cocina crudos"] = true,
        ["Materiales de joyería no refinados"] = true,
    },
    -- Append-only LibDataEncode global dictionary (never reorder / remove).
    LDE_GLOBAL_DICT = {
        "material",
        "survey",
        "writ",
        "hireling",
        "world",
        "c",
        "k",
        "w",
        "h",
        "o",
    },
}

do
    local suppress = {}
    local keys = {
        INTERACTION_STORE,
        INTERACTION_VENDOR,
        INTERACTION_BANK,
        INTERACTION_GUILDBANK,
        INTERACTION_TRADINGHOUSE,
        INTERACTION_CRAFT,
        INTERACTION_STABLE,
        INTERACTION_ARMORY,
        INTERACTION_RETRAIT,
    }
    for i = 1, #keys do
        if type(keys[i]) == "number" then
            suppress[keys[i]] = true
        end
    end
    C.SUPPRESS_INTERACTION = suppress
end

MaterialWorld.C = C

function MaterialWorld.InitMaterialTypes()
    for i = 1, #C.MATERIAL_TYPE_NAMES do
        local val = rawget(_G, C.MATERIAL_TYPE_NAMES[i])
        if type(val) == "number" then
            C.MATERIAL_TYPES[val] = true
        end
    end
end

MaterialWorld.InitMaterialTypes()

MaterialWorld._ = {
    saved = nil,
    log = {}, -- in-memory day → char → row map (decoded)
    logDirty = false,
    encodeToken = 0,
    refreshToken = 0,
    listenersOn = false,
    listTypesReady = false,
    panelBound = false,
    showingHelp = false,
    selectedDayKey = nil,
    selectedChar = "all",
    selectedCategory = "all",
    sortKey = "item",
    sortAsc = true,
    sortHeaderGroup = nil,
    mailSnapshots = {},
    backpackMailCounts = {},
    mailBagBaselineReady = false,
    mailDiffToken = 0,
    mailDiffAfterClose = false,
    mailApiHooked = false,
    inboxHasHireling = false,
    sawHirelingThisMailbox = false,
    mailCreditPending = false,
    takeAllInProgress = false,
    mailDiffRetries = 0,
    lastMailHireling = false,
    backpackWritCounts = {},
    writBagBaselineReady = false,
    boundPanel = nil,
    hostShow = nil,
    standaloneBuilt = false,
    windowGeomBound = false,
    lamPanel = nil,
    mailboxOpen = false,
    lastInvAddMs = 0,
    boundChecks = {},
    pendingWrit = nil,
    trackedWritNames = {},
    writBoxFlavor = nil,
    writBoxNames = nil,
    recentWritCredit = {},
    lastBoxScanMs = 0,
    lastBoxScanHit = false,
    lootingWritBox = false,
    lootingWorld = false,
    -- Unique ids of sealed master writs already in backpack (or credited).
    -- New ids are credited even when loot/writ-capture heuristics miss the gain.
    seenMasterWritUnique = {},
}
