local _, G = ...
local A = _G.LycheeGroupForever
local F = A.FindPreferences
local P = { categoryOrder = A.Platform.WorldData.CategoryOrder }
G.Preferences = P

local categories = {}
for _, id in ipairs(P.categoryOrder) do categories[id] = true end

local notesChoices = { [false] = true, any = true, positive = true, neutral = true, caution = true, noCaution = true }

function P.CategoryID(value)
    local id = tonumber(value)
    if categories[id] then return id end
end

function P.PositiveID(value)
    return type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0
end

local function NormalizeKeyword(value)
    return type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end

local function FilterCategory(source, category)
    return tostring(P.CategoryID(category) or P.CategoryID(source.category) or F.defaultCategory)
end

function P.Normalize(source, category)
    if type(source) ~= "table" then source = {} end
    category = FilterCategory(source, category)
    local filters = F:NormalizeFilters(source, category)
    filters.category = category
    filters.keyword = NormalizeKeyword(source.keyword)
    filters.notes = notesChoices[source.notes] and source.notes or false
    return filters
end

function P.Validate(source, category)
    if type(source) ~= "table" then return false end
    local stored = {}
    for key, value in pairs(source) do
        if key == "category" then
            if not P.CategoryID(value) then return false end
        elseif key == "keyword" then
            if value ~= NormalizeKeyword(value) then return false end
        elseif key == "notes" then
            if not notesChoices[value] then return false end
        else
            stored[key] = value
        end
    end
    return F:ValidateFilters(stored, FilterCategory(source, category))
end

function P.Roles(source)
    if type(source) == "table" then
        return { tank = source.tank == true, healer = source.healer == true, dps = source.dps == true }
    end
end
