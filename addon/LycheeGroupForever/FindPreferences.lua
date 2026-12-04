local A = _G.LycheeGroupForever
local C = A.Configuration
local F = { defaultCategory = "2", categories = {} }
A.FindPreferences = F

local categorySet, base = {}, "settings.find."
for index, categoryID in ipairs(A.Platform.WorldData.CategoryOrder) do
    local key = tostring(categoryID)
    F.categories[index], categorySet[key] = key, true
end

local booleans = {
    "onlySelectedDungeons", "tank", "healer", "dps", "friendsOnly", "guildOnly",
    "hideBlocked", "recommendedOnly", "bloodlust", "sameClass", "sameSpec",
}
local choices = {
    listingKind = { all = true, group = true, solo = true },
    rolesMode = { any = true, all = true },
    sort = { default = true, oldest = true, newest = true, level = true, activity = true, leader = true },
    searchMode = { activity = true, leader = true },
}
local defaults = {
    minLevel = false, maxLevel = false, listingKind = "all", rolesMode = "any", sort = "default",
    searchMode = "activity", selectedActivities = {}, selectedGroups = {},
}
for _, key in ipairs(booleans) do defaults[key] = false end

function F:NormalizeCategory(category)
    if type(category) == "number" then category = tostring(category) end
    if categorySet[category] then return category end
    return self.defaultCategory
end

local function Level(value)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then return false end
    return math.max(1, math.min(999, math.floor(number)))
end

local function Selection(source)
    local result = {}
    if type(source) ~= "table" then return result end
    for key, selected in pairs(source) do
        local id = tonumber(key)
        if id and id > 0 and id % 1 == 0 and selected == true then result[id] = true end
    end
    return result
end

function F:NormalizeFilters(source)
    if type(source) ~= "table" then source = {} end
    local filters = {
        minLevel = Level(source.minLevel), maxLevel = Level(source.maxLevel),
        selectedActivities = Selection(source.selectedActivities), selectedGroups = Selection(source.selectedGroups),
    }
    if filters.minLevel and filters.maxLevel and filters.minLevel > filters.maxLevel then
        filters.minLevel, filters.maxLevel = filters.maxLevel, filters.minLevel
    end
    for _, key in ipairs(booleans) do filters[key] = source[key] == true end
    for key, options in pairs(choices) do
        local value = source[key]
        filters[key] = options[value] and value or defaults[key]
    end
    return filters
end

function F:ValidateFilters(filters)
    if type(filters) ~= "table" then return false end
    for key, value in pairs(filters) do
        if defaults[key] == nil or type(value) ~= type(defaults[key]) and key ~= "minLevel" and key ~= "maxLevel" then
            return false
        end
        if choices[key] and not choices[key][value] then return false end
        if key == "minLevel" or key == "maxLevel" then
            if value ~= false and (type(value) ~= "number" or Level(value) ~= value) then return false end
        elseif key == "selectedActivities" or key == "selectedGroups" then
            for id, selected in pairs(value) do
                if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or selected ~= true then return false end
            end
        end
    end
    return not filters.minLevel or not filters.maxLevel or filters.minLevel <= filters.maxLevel
end

local function CategoryPath(category)
    return base .. "categories." .. category
end

local session = { storage = "session" }
local function Storage(remember)
    if remember == nil then remember = C:GetSetting("rememberFilters") end
    if not remember then return session end
end

function F:InitialCategory(remember)
    return self:NormalizeCategory(C:Get(base .. "category", Storage(remember)))
end

function F:SetCategory(category, remember)
    return C:Set({ [base .. "category"] = self:NormalizeCategory(category) }, Storage(remember))
end

function F:Category(category, remember)
    return self:NormalizeFilters(C:Get(CategoryPath(self:NormalizeCategory(category)), Storage(remember)))
end

function F:SetFilters(category, changes, remember)
    if type(changes) ~= "table" then return false, A:T("invalidSetting", base) end
    local filters = self:Category(category, remember)
    for key, value in pairs(changes) do
        if defaults[key] == nil then return false, A:T("unknownSetting", tostring(key)) end
        filters[key] = value
    end
    return C:Set({ [CategoryPath(self:NormalizeCategory(category))] = self:NormalizeFilters(filters) }, Storage(remember))
end

function F:SetSort(value, remember)
    if not choices.sort[value] then return false, A:T("invalidSetting", base .. "sort") end
    local updates = {}
    for _, category in ipairs(self.categories) do
        local filters = self:Category(category, remember)
        filters.sort = value
        updates[CategoryPath(category)] = self:NormalizeFilters(filters)
    end
    return C:Set(updates, Storage(remember))
end

function F:ResetCategory(category, remember)
    return C:Reset(CategoryPath(self:NormalizeCategory(category)), Storage(remember))
end

local definitions = {
    [base .. "category"] = { default = F.defaultCategory, storage = "character", enum = F.categories },
}
for _, category in ipairs(F.categories) do
    definitions[CategoryPath(category)] = {
        default = defaults, storage = "character",
        validate = function(value) return F:ValidateFilters(value) end,
    }
end
assert(C:RegisterDefinitions(definitions))
