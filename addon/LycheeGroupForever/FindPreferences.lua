local A = _G.LycheeGroupForever
local C = A.Configuration
local W = A.Platform.WorldData
local F = { defaultCategory = "2", categories = {} }
A.FindPreferences = F

local categorySet, base = {}, "settings.find."
for index, categoryID in ipairs(W.CategoryOrder) do
    local key = tostring(categoryID)
    F.categories[index], categorySet[key] = key, true
end

local booleans = {
    "onlySelectedDungeons", "lycheeOnly", "tank", "healer", "dps", "friendsOnly", "guildOnly",
    "bloodlust", "sameClass", "sameSpec", "sameClassRole", "sortDescending",
}
local roleTokens = { TANK = true, HEALER = true, DAMAGER = true }
local choices = {
    intent = { team = true, solo = true, lychee = true },
    rolesMode = { any = true, all = true },
    sort = { default = true, oldest = true, newest = true, level = true, activity = true, leader = true, members = true },
    searchMode = { activity = true, leader = true },
    sameClassRoleTarget = { [false] = true, TANK = true, HEALER = true, DAMAGER = true },
}
local defaults = {
    intent = "team", soloRole = {},
    minLevel = false, maxLevel = false, rolesMode = "any", sort = "default",
    searchMode = "activity", selectedActivities = {}, selectedGroups = {},
    minMembers = false, maxMembers = false, includedClasses = {}, sameClassRoleTarget = false,
}
for _, key in ipairs(booleans) do defaults[key] = false end

function F:NormalizeCategory(category)
    if type(category) == "number" then category = tostring(category) end
    if categorySet[category] then return category end
    return self.defaultCategory
end

function F:MemberLimit(category)
    return tonumber(category or self.defaultCategory) == 2 and 10 or 40
end

local function Bound(value, maximum)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then return false end
    return math.max(1, math.min(maximum, math.floor(number)))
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

local MAX_FAVORITES = 20

local function SortedKeys(set)
    local out = {}
    for key, value in pairs(set or {}) do
        if value == true then
            local id = tonumber(key)
            if id and id > 0 and id % 1 == 0 then out[#out + 1] = id end
        end
    end
    table.sort(out)
    for index = 1, #out do out[index] = tostring(out[index]) end
    return table.concat(out, ",")
end

function F:FavoriteKey(category, selectedActivities, selectedGroups)
    local cat = tonumber(self:NormalizeCategory(category)) or 2
    return cat .. ":a=" .. SortedKeys(selectedActivities) .. ":g=" .. SortedKeys(selectedGroups)
end

local function NormalizeFavorite(entry)
    if type(entry) ~= "table" then return nil end
    local cat = tonumber(F:NormalizeCategory(entry.category))
    if not cat or type(entry.label) ~= "string" then return nil end
    local label = entry.label:match("^%s*(.-)%s*$")
    if not label or label == "" then return nil end
    local activities = Selection(entry.selectedActivities)
    local groups = Selection(entry.selectedGroups)
    local actID = tonumber(entry.activityID)
    if not (actID and actID > 0 and actID % 1 == 0) then actID = nil end
    return {
        key = F:FavoriteKey(cat, activities, groups),
        category = cat,
        label = label:sub(1, 80),
        activityID = actID,
        selectedActivities = activities,
        selectedGroups = groups,
    }
end

local function NormalizeFavorites(source)
    local out, seen = {}, {}
    if type(source) ~= "table" then return out end
    for _, entry in ipairs(source) do
        local clean = NormalizeFavorite(entry)
        if clean and not seen[clean.key] then
            seen[clean.key] = true
            out[#out + 1] = clean
            if #out >= MAX_FAVORITES then break end
        end
    end
    return out
end

function F:ValidateFavorites(list)
    if type(list) ~= "table" or #list > MAX_FAVORITES then return false end
    for index, entry in ipairs(list) do
        if type(index) ~= "number" or type(entry) ~= "table" then return false end
        local cat = tonumber(entry.category)
        if not cat or not categorySet[tostring(cat)] then return false end
        if type(entry.label) ~= "string" or entry.label == "" then return false end
        if entry.activityID ~= nil and (type(entry.activityID) ~= "number" or entry.activityID <= 0 or entry.activityID % 1 ~= 0) then
            return false
        end
        for _, field in ipairs({ "selectedActivities", "selectedGroups" }) do
            local set = entry[field]
            if set ~= nil then
                if type(set) ~= "table" then return false end
                for id, selected in pairs(set) do
                    if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or selected ~= true then return false end
                end
            end
        end
    end
    return true
end

function F:GetFavorites()
    return NormalizeFavorites(C:Get(base .. "favorites"))
end

function F:IsFavorite(category, selectedActivities, selectedGroups)
    local key = self:FavoriteKey(category, selectedActivities, selectedGroups)
    local list = self:GetFavorites()
    for index, item in ipairs(list) do
        if item.key == key then return true, index, key end
    end
    return false, nil, key
end

function F:ToggleFavorite(entry)
    local clean = NormalizeFavorite(entry)
    if not clean then return nil end
    local list = self:GetFavorites()
    for index, item in ipairs(list) do
        if item.key == clean.key then
            table.remove(list, index)
            C:Set({ [base .. "favorites"] = list })
            return false
        end
    end
    if #list >= MAX_FAVORITES then table.remove(list, 1) end
    list[#list + 1] = clean
    C:Set({ [base .. "favorites"] = list })
    return true
end

function F:RemoveFavorite(key)
    if type(key) ~= "string" then return false end
    local list = self:GetFavorites()
    for index, item in ipairs(list) do
        if item.key == key then
            table.remove(list, index)
            C:Set({ [base .. "favorites"] = list })
            return true
        end
    end
    return false
end

local function ClassSelection(source)
    local result = {}
    if type(source) ~= "table" then return result end
    for classFile, selected in pairs(source) do
        if W.ClassIDs[classFile] and selected == true then result[classFile] = true end
    end
    return result
end

local function RoleSelection(source)
    local result = {}
    if type(source) == "string" then
        if roleTokens[source] then result[source] = true end
        return result
    end
    if type(source) ~= "table" then return result end
    for token, selected in pairs(source) do
        if roleTokens[token] and selected == true then result[token] = true end
    end
    return result
end

function F:NormalizeFilters(source, category)
    if type(source) ~= "table" then source = {} end
    local memberLimit = self:MemberLimit(category)
    local filters = {
        minLevel = Bound(source.minLevel, 999), maxLevel = Bound(source.maxLevel, 999),
        minMembers = Bound(source.minMembers, memberLimit), maxMembers = Bound(source.maxMembers, memberLimit),
        soloRole = RoleSelection(source.soloRole),
        includedClasses = ClassSelection(source.includedClasses),
        selectedActivities = Selection(source.selectedActivities), selectedGroups = Selection(source.selectedGroups),
    }
    if filters.minLevel and filters.maxLevel and filters.minLevel > filters.maxLevel then
        filters.minLevel, filters.maxLevel = filters.maxLevel, filters.minLevel
    end
    if filters.minMembers and filters.maxMembers and filters.minMembers > filters.maxMembers then
        filters.minMembers, filters.maxMembers = filters.maxMembers, filters.minMembers
    end
    for _, key in ipairs(booleans) do filters[key] = source[key] == true end
    for key, options in pairs(choices) do
        local value = source[key]
        if options[value] then filters[key] = value else filters[key] = defaults[key] end
    end
    if source.intent == nil then
        if filters.lycheeOnly then filters.intent = "lychee"
        elseif filters.maxMembers == 1 then
            filters.intent, filters.minMembers, filters.maxMembers = "solo", false, false
        end
    end
    filters.lycheeOnly = filters.intent == "lychee"
    return filters
end

function F:ValidateFilters(filters, category)
    if type(filters) ~= "table" then return false end
    for key, value in pairs(filters) do
        local limit = (key == "minLevel" or key == "maxLevel") and 999
            or (key == "minMembers" or key == "maxMembers") and self:MemberLimit(category)
        if limit then
            if value ~= false and (type(value) ~= "number" or Bound(value, limit) ~= value) then return false end
        elseif choices[key] then
            if not choices[key][value] then return false end
        elseif defaults[key] == nil or type(value) ~= type(defaults[key]) then
            return false
        elseif key == "selectedActivities" or key == "selectedGroups" then
            for id, selected in pairs(value) do
                if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or selected ~= true then return false end
            end
        elseif key == "includedClasses" then
            for classFile, selected in pairs(value) do
                if not W.ClassIDs[classFile] or selected ~= true then return false end
            end
        elseif key == "soloRole" then
            for token, selected in pairs(value) do
                if not roleTokens[token] or selected ~= true then return false end
            end
        end
    end
    return (not filters.minLevel or not filters.maxLevel or filters.minLevel <= filters.maxLevel)
        and (not filters.minMembers or not filters.maxMembers or filters.minMembers <= filters.maxMembers)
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
    category = self:NormalizeCategory(category)
    local storage = Storage(remember)
    local source = C:Get(CategoryPath(category), storage)
    if storage == session and not source.sort then source.sort = C:GetSetting("defaultSort") end
    return self:NormalizeFilters(source, category)
end

function F:SetFilters(category, changes, remember)
    if type(changes) ~= "table" then return false, A:T("invalidSetting", base) end
    category = self:NormalizeCategory(category)
    local filters = self:Category(category, remember)
    for key, value in pairs(changes) do
        if defaults[key] == nil then return false, A:T("unknownSetting", tostring(key)) end
        filters[key] = value
    end
    if changes.intent == nil and changes.lycheeOnly ~= nil then filters.intent = changes.lycheeOnly and "lychee" or "team" end
    return C:Set({ [CategoryPath(category)] = self:NormalizeFilters(filters, category) }, Storage(remember))
end

function F:SetSort(value, remember)
    if not choices.sort[value] then return false, A:T("invalidSetting", base .. "sort") end
    local updates = {}
    for _, category in ipairs(self.categories) do
        local filters = self:Category(category, remember)
        filters.sort = value
        updates[CategoryPath(category)] = self:NormalizeFilters(filters, category)
    end
    return C:Set(updates, Storage(remember))
end

function F:ResetCategory(category, remember)
    return C:Reset(CategoryPath(self:NormalizeCategory(category)), Storage(remember))
end

local definitions = {
    [base .. "category"] = { default = F.defaultCategory, storage = "character", enum = F.categories },
    [base .. "favorites"] = {
        default = {}, storage = "account",
        validate = function(value) return F:ValidateFavorites(value) end,
    },
}
for _, category in ipairs(F.categories) do
    definitions[CategoryPath(category)] = {
        default = defaults, sessionDefault = {}, storage = "character",
        validate = function(value) return F:ValidateFilters(value, category) end,
    }
end
assert(C:RegisterDefinitions(definitions))
