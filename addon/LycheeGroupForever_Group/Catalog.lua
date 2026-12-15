local _, G = ...
local A = _G.LycheeGroupForever
local C, W = A.Platform.Compat, A.Platform.WorldData
local P = G.Preferences
local Catalog = {}
G.Catalog = Catalog

local categories, byID
local activities, groups, groupIndex = {}, {}, {}
local icons = { [2] = "mountain", [114] = "tower", [116] = "flag", [118] = "pvp-battleground", [120] = "plus" }
local areaKeyBase = 1000000

local function PublicTable(value)
    value = C.CleanValue(value)
    if type(value) == "table" then return value end
end

local function SuggestedLevel(activity)
    if (activity.minLevelSuggestion or 0) > 0 then return activity.minLevelSuggestion end
    if (activity.minLevel or 0) > 0 then return activity.minLevel end
    return math.huge
end

local function DungeonBounds(activity)
    local minL = (activity.minLevelSuggestion or 0) > 0 and activity.minLevelSuggestion
        or ((activity.minLevel or 0) > 0 and activity.minLevel or 0)
    local maxL = (activity.maxLevelSuggestion or 0) > 0 and activity.maxLevelSuggestion or minL
    if minL > maxL then maxL = minL end
    return minL, maxL
end

local function CurrentPlayerLevel()
    local level = UnitLevel and C.CleanValue(UnitLevel("player"))
    if type(level) == "number" and level > 0 then return level end
end

local function ActivityOrder(left, right)
    if left.orderIndex ~= right.orderIndex then return left.orderIndex < right.orderIndex end
    return left.id < right.id
end

local function DungeonMetrics(activity, playerLevel)
    local minL, maxL = DungeonBounds(activity)
    if minL <= 0 then return 2, math.huge, math.huge, 0, 0 end
    local mid = (minL + maxL) * 0.5
    if playerLevel >= minL and playerLevel <= maxL then
        return 0, math.abs(playerLevel - mid), 0, maxL, minL
    end
    local dist = playerLevel < minL and (minL - playerLevel) or (playerLevel - maxL)
    return 1, dist, math.abs(playerLevel - mid), maxL, minL
end

local function MakeDungeonComparator(playerLevel)
    if not playerLevel then
        return function(left, right)
            local a, b = SuggestedLevel(left), SuggestedLevel(right)
            if a ~= b then return a < b end
            return ActivityOrder(left, right)
        end
    end
    return function(left, right)
        local tA, dA, mA, maxA, minA = DungeonMetrics(left, playerLevel)
        local tB, dB, mB, maxB, minB = DungeonMetrics(right, playerLevel)
        if tA ~= tB then return tA < tB end
        if dA ~= dB then return dA < dB end
        if mA ~= mB then return mA < mB end
        if maxA ~= maxB then return maxA > maxB end
        if minA ~= minB then return minA > minB end
        if left.orderIndex ~= right.orderIndex then return left.orderIndex > right.orderIndex end
        return left.id < right.id
    end
end

function Catalog:GetActivity(id)
    id = C.CleanValue(id)
    if not P.PositiveID(id) then return end
    local activity = activities[id]
    if activity then return activity end
    local info = PublicTable(C_LFGList.GetActivityInfoTable(id))
    local categoryID = info and P.CategoryID(C.CleanValue(info.categoryID))
    if not categoryID then return end
    local groupID, mapID = C.CleanValue(info.groupFinderActivityGroupID), C.CleanValue(info.mapID)
    local short, full = C.CleanValue(info.shortName), C.CleanValue(info.fullName)
    local entrance = categoryID == 2 and W.GetDungeonEntrance(id) or nil
    local groupKey = entrance or id
    if categoryID ~= 2 then groupKey = P.PositiveID(groupID) and groupID or areaKeyBase + id end
    activity = {
        id = id, name = full and full ~= "" and full or short, shortName = short,
        categoryID = categoryID, groupID = groupID, groupKey = groupKey, entranceID = entrance,
        mapID = mapID, difficultyID = C.CleanValue(info.difficultyID), maxNumPlayers = C.CleanValue(info.maxNumPlayers),
        minLevel = C.CleanValue(info.minLevel), minLevelSuggestion = C.CleanValue(info.minLevelSuggestion),
        maxLevelSuggestion = C.CleanValue(info.maxLevelSuggestion), orderIndex = C.CleanValue(info.orderIndex, 0),
    }
    activities[id] = activity
    return activity
end

function Catalog:GetCategories()
    if categories then return categories end
    categories, byID = {}, {}
    local available = {}
    for _, id in ipairs(PublicTable(C_LFGList.GetAvailableCategories()) or {}) do
        id = P.CategoryID(C.CleanValue(id))
        if id then available[id] = true end
    end
    for _, id in ipairs(P.categoryOrder) do
        if available[id] then
            local info = PublicTable(C_LFGList.GetLfgCategoryInfo(id))
            if info then
                local category = {
                    id = id, key = tostring(id), name = C.CleanValue(info.name), icon = icons[id],
                    autoChooseActivity = C.CleanValue(info.autoChooseActivity) == true, hasAreaChoices = id == 116,
                }
                categories[#categories + 1], byID[id] = category, category
            end
        end
    end
    return categories
end

function Catalog:GetCategory(key)
    self:GetCategories()
    return byID[P.CategoryID(key)]
end

function Catalog:GetActivities(key)
    local category = self:GetCategory(key)
    if not category then return {} end
    local playerLevel = category.id == 2 and CurrentPlayerLevel() or nil
    if category.activities then
        if category.id ~= 2 or category.sortedLevel == playerLevel then return category.activities end
        category.activities, category.activitySet, groups[2], groupIndex[2] = nil, nil, nil, nil
    end

    local result, activitySet, queried = {}, {}, {}
    local function Add(ids)
        for _, id in ipairs(PublicTable(ids) or {}) do
            local activity = self:GetActivity(id)
            if activity and activity.categoryID == category.id and not activitySet[activity.id] then
                result[#result + 1], activitySet[activity.id] = activity, true
            end
        end
    end
    local function AddGroup(id)
        id = C.CleanValue(id)
        if P.PositiveID(id) and not queried[id] then
            queried[id] = true
            Add(C_LFGList.GetAvailableActivities(category.id, id))
        end
    end
    Add(C_LFGList.GetAvailableActivities(category.id))
    if category.hasAreaChoices then
        local initial = #result
        for _, id in ipairs(PublicTable(C_LFGList.GetAvailableActivityGroups(category.id)) or {}) do AddGroup(id) end
        for index = 1, initial do AddGroup(result[index].groupID) end
    end
    local dungeonOrder = category.id == 2 and MakeDungeonComparator(playerLevel) or nil
    table.sort(result, dungeonOrder or ActivityOrder)
    if category.id == 2 then
        local first = {}
        for _, activity in ipairs(result) do first[activity.groupKey] = first[activity.groupKey] or activity end
        table.sort(result, function(left, right)
            if left.groupKey == right.groupKey then return dungeonOrder(left, right) end
            return dungeonOrder(first[left.groupKey], first[right.groupKey])
        end)
        category.sortedLevel = playerLevel
    end
    category.activities, category.activitySet = result, activitySet
    return result
end

local function AreaName(activity, group)
    if activity.shortName and activity.shortName ~= "" then return activity.shortName end
    if activity.name and activity.name ~= "" then return activity.name end
    return group.name
end

local function NeedsSubAreas(group)
    for _, activity in ipairs(group.variants) do
        if AreaName(activity, group) ~= group.name or activity.name ~= group.name then return true end
    end
end

local function AddSubAreas(group, index)
    if not NeedsSubAreas(group) then return end
    local areas, children = {}, {}
    for _, activity in ipairs(group.variants) do
        local name = AreaName(activity, group) or ""
        local identity = tostring(activity.mapID or "") .. "\0" .. name .. "\0" .. (activity.name or "")
        local area = areas[identity]
        if not area then
            area = { key = areaKeyBase + activity.id, parentKey = group.key, name = name,
                categoryID = group.categoryID, activity = activity, variants = {} }
            areas[identity] = area
            index[area.key], children[#children + 1] = area, area
        end
        area.variants[#area.variants + 1] = activity
        if SuggestedLevel(activity) < SuggestedLevel(area.activity) then area.activity = activity end
        activity.areaKey = area.key
    end
    group.children = children
end

local function CleanGroupTitle(name)
    if type(name) ~= "string" then return name end
    local stripped = name:gsub("（.-）%s*$", ""):gsub("%s*%(.-%)%s*$", ""):gsub("%s*%-%s*.*$", "")
    return stripped ~= "" and stripped or name
end

function Catalog:GetGroups(key)
    local id = P.CategoryID(key)
    if not id then return {} end
    local activitiesList = self:GetActivities(id)
    if groups[id] then return groups[id] end
    local list, index = {}, {}
    for _, activity in ipairs(activitiesList) do
        local groupKey = activity.groupKey
        local group = index[groupKey]
        if not group then
            local representative = activity.entranceID and self:GetActivity(activity.entranceID) or activity
            local name = id == 2 and W.GetDungeonGroupName and W.GetDungeonGroupName(groupKey)
                or (id ~= 2 and P.PositiveID(activity.groupID)
                    and C.CleanValue(C_LFGList.GetActivityGroupInfo(activity.groupID)))
                or nil
            if name == "" then name = nil end
            group = { key = groupKey, name = name or representative.shortName or representative.name,
                explicitName = name ~= nil, categoryID = id, activity = activity, variants = {} }
            index[groupKey], list[#list + 1] = group, group
        end
        group.variants[#group.variants + 1] = activity
    end
    for _, group in ipairs(list) do
        if id == 2 and #group.variants > 1 then
            if not group.explicitName then group.name = CleanGroupTitle(group.name) end
            AddSubAreas(group, index)
        elseif (id == 114 or id == 116 or id == 118) and group.key < areaKeyBase then
            AddSubAreas(group, index)
        end
    end
    if #list > 0 then groups[id], groupIndex[id] = list, index end
    return list
end

function Catalog:GetGroup(category, key)
    self:GetGroups(category)
    local index = groupIndex[P.CategoryID(category)]
    return index and index[key]
end

function Catalog:ResolveActivityIDs(key, requested)
    local category = self:GetCategory(key)
    if not category then return {} end
    self:GetGroups(key)
    if type(requested) == "number" then requested = { requested } end
    local ids, seen = {}, {}
    if requested == nil then
        for _, activity in ipairs(category.activities) do ids[#ids + 1] = activity.id end
    elseif type(requested) == "table" then
        for _, id in ipairs(requested) do
            id = C.CleanValue(id)
            if category.activitySet[id] and not seen[id] then
                ids[#ids + 1], seen[id] = id, true
            end
        end
    end
    return ids
end

function Catalog:ResolveSearchActivityIDs(key, requested, includeAllLevels)
    if requested ~= nil then return self:ResolveActivityIDs(key, requested) end
    local all = self:ResolveActivityIDs(key)
    local category = self:GetCategory(key)
    if not category or includeAllLevels or (category.id ~= 2 and category.id ~= 116) then return all end
    local level = CurrentPlayerLevel()
    if not level then return all end
    local matched = {}
    for _, activity in ipairs(self:GetActivities(category.id)) do
        if self:IsRecommended(activity, level) then
            matched[#matched + 1] = activity.id
        end
    end
    return #matched > 0 and matched or all
end

function Catalog:GetFilteredActivityIDs(key)
    local category = self:GetCategory(key)
    if not category then return {} end
    if LFGUtil_GetFilteredActivities then
        return self:ResolveActivityIDs(key, PublicTable(LFGUtil_GetFilteredActivities(category.id)) or {})
    end
    return self:ResolveActivityIDs(key)
end

function Catalog:IsRecommended(activity, level)
    if type(level) ~= "number" then return false end
    local minimum, maximum = activity.minLevelSuggestion or 0, activity.maxLevelSuggestion or 0
    return (minimum <= 0 or level >= minimum) and (maximum <= 0 or level <= maximum)
end

function Catalog:Invalidate()
    categories, byID = nil, nil
    activities, groups, groupIndex = {}, {}, {}
end
