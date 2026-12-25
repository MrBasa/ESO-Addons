-- MaterialWorld item classification and display colors.
local C = MaterialWorld.C

function MaterialWorld.LooksLikeSurveyName(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    return string.find(string.lower(name), "survey", 1, true) ~= nil
end

function MaterialWorld.LooksLikeMasterWritName(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = string.lower(name)
    if string.find(lower, "master writ", 1, true) then
        return true
    end
    if string.find(lower, "writ", 1, true) == nil then
        return false
    end
    return string.find(lower, "sealed", 1, true) ~= nil
        or string.find(lower, "unknown", 1, true) ~= nil
        or string.find(lower, "unidentified", 1, true) ~= nil
end

function MaterialWorld.ClassifyFromTypes(itemType, specializedType, name)
    if itemType == ITEMTYPE_MASTER_WRIT or specializedType == SPECIALIZED_ITEMTYPE_MASTER_WRIT then
        return "writ"
    end
    if specializedType == SPECIALIZED_ITEMTYPE_TROPHY_SURVEY_REPORT then
        return "survey"
    end
    if MaterialWorld.LooksLikeSurveyName(name) then
        return "survey"
    end
    if MaterialWorld.LooksLikeMasterWritName(name) then
        return "writ"
    end
    if C.MATERIAL_TYPES[itemType] then
        return "material"
    end
    return nil
end

function MaterialWorld.ClassifyLink(link, name)
    if (not name or name == "") and type(link) == "string" and link ~= "" and type(GetItemLinkName) == "function" then
        name = GetItemLinkName(link)
    end
    if type(link) ~= "string" or link == "" then
        if MaterialWorld.LooksLikeSurveyName(name) then
            return "survey"
        end
        if MaterialWorld.LooksLikeMasterWritName(name) then
            return "writ"
        end
        return nil
    end
    local itemType, specializedType = GetItemLinkItemType(link)
    if type(GetItemLinkSpecializedItemType) == "function" then
        local extra = GetItemLinkSpecializedItemType(link)
        if type(extra) == "number" and extra ~= 0 then
            specializedType = extra
        end
    end
    return MaterialWorld.ClassifyFromTypes(itemType, specializedType, name)
end

function MaterialWorld.KindColor(kind)
    local name = MaterialWorld.KindName(kind)
    if name == "survey" then
        return C.COL_SURVEY
    end
    if name == "writ" then
        return C.COL_WRIT
    end
    return C.COL_MAT
end

function MaterialWorld.SourceColor(source)
    if source == C.SOURCE_WRIT then
        return C.COL_WRIT
    end
    if source == C.SOURCE_WORLD then
        return C.COL_SURVEY
    end
    return C.COL_MAT
end
