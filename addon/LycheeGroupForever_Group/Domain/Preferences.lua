local _, G = ...
local P = { categoryOrder = { 2, 114, 116, 118, 120 } }
G.Preferences = P

local categories = {}
for _, id in ipairs(P.categoryOrder) do categories[id] = true end

local flags = {
    "onlySelectedDungeons", "tank", "healer", "dps", "friendsOnly", "guildOnly",
    "hideBlocked", "recommendedOnly", "bloodlust", "sameClass", "sameSpec",
}
local defaults = {
    listingKind = "all", rolesMode = "any", sort = "default", searchMode = "activity", notes = false,
}
local choices = {
    listingKind = { all = true, solo = true, group = true },
    rolesMode = { any = true, all = true },
    sort = { default = true, oldest = true, newest = true, level = true, activity = true, leader = true },
    searchMode = { activity = true, leader = true },
    notes = { [false] = true, any = true, positive = true, neutral = true, caution = true, noCaution = true },
}
local known = { category = true, minLevel = true, maxLevel = true, selectedActivities = true,
    selectedGroups = true, keyword = true }
for _, key in ipairs(flags) do known[key] = true end
for key in pairs(choices) do known[key] = true end

function P.CategoryID(value)
    local id = tonumber(value)
    if categories[id] then return id end
end

function P.PositiveID(value)
    return type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0
end

local function Level(value)
    local number = tonumber(value)
    if not number or number ~= number or math.abs(number) == math.huge then return false end
    return math.max(1, math.min(999, math.floor(number)))
end

local function Selection(source)
    local result = {}
    if type(source) == "table" then
        for key, selected in pairs(source) do
            local id = tonumber(key)
            if P.PositiveID(id) and selected == true then result[id] = true end
        end
    end
    return result
end

function P.Normalize(source, category)
    if type(source) ~= "table" then source = {} end
    local filters = {
        category = tostring(P.CategoryID(category) or P.CategoryID(source.category) or 2),
        minLevel = Level(source.minLevel), maxLevel = Level(source.maxLevel),
        selectedActivities = Selection(source.selectedActivities), selectedGroups = Selection(source.selectedGroups),
        keyword = type(source.keyword) == "string" and source.keyword:match("^%s*(.-)%s*$") or "",
    }
    if filters.minLevel and filters.maxLevel and filters.minLevel > filters.maxLevel then
        filters.minLevel, filters.maxLevel = filters.maxLevel, filters.minLevel
    end
    for _, key in ipairs(flags) do filters[key] = source[key] == true end
    for key, options in pairs(choices) do
        local value = source[key]
        if options[value] then filters[key] = value else filters[key] = defaults[key] end
    end
    return filters
end

function P.Validate(source)
    if type(source) ~= "table" then return false end
    local normalized = P.Normalize(source)
    for key, value in pairs(source) do
        if not known[key] then return false end
        if key == "selectedActivities" or key == "selectedGroups" then
            if type(value) ~= "table" then return false end
            for id, selected in pairs(value) do
                if not P.PositiveID(id) or selected ~= true then return false end
            end
        elseif key == "category" then
            if not P.CategoryID(value) then return false end
        elseif value ~= normalized[key] then
            return false
        end
    end
    return true
end

function P.Roles(source)
    if type(source) == "table" then
        return { tank = source.tank == true, healer = source.healer == true, dps = source.dps == true }
    end
end
