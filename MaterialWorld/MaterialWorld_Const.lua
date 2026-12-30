-- MaterialWorld constants + shared mutable state (MaterialWorld._).
MaterialWorld = MaterialWorld or {}

local C = {
    ADDON_NAME = "MaterialWorld",
    RETENTION_DAYS = 3,
    MIN_RETENTION_DAYS = 1,
    MAX_RETENTION_DAYS = 7,
    DAY_LENGTH = 86400,
    EVENT_PREFIX = "MaterialWorld",
    -- Keep at 1: bumping ZO_SavedVars version wipes account-wide data.
    SV_VERSION = 1,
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
    -- Self-contained suite-matching default palette (zero circular dependency on BasaTools).
    THEME = {
        surface = { 0.051, 0.059, 0.094, 0.94 },
        card = { 0.078, 0.090, 0.141, 0.92 },
        border = { 0.204, 0.227, 0.322, 0.92 },
        accent = { 1.000, 0.412, 0.706, 1.00 },
        header = { 0.933, 0.859, 0.549, 1.00 },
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
    boundPanel = nil,
    hostShow = nil,
    standaloneBuilt = false,
    windowGeomBound = false,
    topLevelRegistered = false,
    inventoryButtons = {},
    lamPanel = nil,
    boundChecks = {},
}
