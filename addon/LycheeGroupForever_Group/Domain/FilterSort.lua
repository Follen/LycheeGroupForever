local _, G = ...
local F = {}
G.FilterSort = F

local roles = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }
local roleRemKeys = { TANK = "TANK_REMAINING", HEALER = "HEALER_REMAINING", DAMAGER = "DAMAGER_REMAINING" }
local roleBits = { TANK = 1, HEALER = 2, DAMAGER = 4 }
local emptyTable = {}
local Wipe = wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
local sortValues = {}
local sortOrder, sortDesc = "default", false

local function Contains(value, keyword)
    return type(value) == "string" and value:lower():find(keyword, 1, true) ~= nil
end

local function ContainsLower(value, keyword)
    return type(value) == "string" and value:find(keyword, 1, true) ~= nil
end

local function MatchesText(row, keyword, mode)
    if keyword == "" then return true end
    if mode == "leader" then return Contains(row.leaderName, keyword) end
    local nameMatch = row.nameLower ~= nil and ContainsLower(row.nameLower, keyword)
        or (row.nameLower == nil and Contains(row.name, keyword))
    if Contains(row.activityName, keyword) or Contains(row.fullActivityName, keyword)
        or nameMatch or (not row.commentSecret and Contains(row.comment, keyword)) then
        return true
    end
    for _, activity in ipairs(row.activities or emptyTable) do
        if Contains(activity.name, keyword) or Contains(activity.shortName, keyword) then return true end
    end
    return false
end

function F.ActivitySelected(activity, filters)
    return filters.selectedActivities[activity.id] or filters.selectedGroups[activity.groupKey]
        or filters.selectedGroups[activity.areaKey]
end

local function MatchesActivities(row, filters)
    if tostring(row.categoryID) ~= filters.category then return false end
    local ids, groups = filters.selectedActivities, filters.selectedGroups
    if not next(ids) and not next(groups) then return true end
    local requireAll = filters.category == "2" and filters.onlySelectedDungeons
    if requireAll and row.activitiesComplete == false then return false end
    local matched = false
    for _, activity in ipairs(row.activities or emptyTable) do
        if F.ActivitySelected(activity, filters) then
            if not requireAll then return true end
            matched = true
        elseif requireAll then
            return false
        end
    end
    return matched
end

local function IsAvailable(value)
    return value == true or type(value) == "number" and value > 0
end

local function DungeonOccupancy(row, counts)
    if type(counts) == "table" and (type(counts.TANK) == "number"
        or type(counts.HEALER) == "number" or type(counts.DAMAGER) == "number") then
        local tanks, healers, damagers = counts.TANK or 0, counts.HEALER or 0, counts.DAMAGER or 0
        return tanks, healers, damagers, math.max(row.numMembers or 0, tanks + healers + damagers)
    end
    local members = row.rosterMembers
    if type(members) ~= "table" or #members == 0 then return end
    local tanks, healers, damagers = 0, 0, 0
    for _, member in ipairs(members) do
        local role = member.assignedRole
        if role == "TANK" then tanks = tanks + 1
        elseif role == "HEALER" then healers = healers + 1
        elseif role == "DAMAGER" then damagers = damagers + 1 end
    end
    return tanks, healers, damagers, math.max(row.numMembers or 0, #members)
end

local function MatchesRoles(row, filters)
    if not filters.tank and not filters.healer and not filters.dps then return true end
    local maximum, members, counts = row.maxNumPlayers, row.numMembers, row.memberCounts
    local openSlots
    if type(maximum) == "number" and maximum > 0 and type(members) == "number" then
        if members >= maximum then return false end
        openSlots = maximum - members
    end
    local requested, matched = 0, 0
    local tanks, healers, damagers, used
    if row.categoryID == 2 and maximum == 5 then
        tanks, healers, damagers, used = DungeonOccupancy(row, counts)
    end
    if used then
        openSlots = 5 - used
        if openSlots <= 0 then return false end
        if filters.tank then
            requested = requested + 1
            if tanks < 1 then matched = matched + 1 end
        end
        if filters.healer then
            requested = requested + 1
            if healers < 1 then matched = matched + 1 end
        end
        if filters.dps then
            requested = requested + 1
            if damagers < 3 then matched = matched + 1 end
        end
    else
        if type(counts) ~= "table" then return false end
        for key, role in pairs(roles) do
            if filters[key] then
                requested = requested + 1
                if IsAvailable(counts[roleRemKeys[role]]) then matched = matched + 1 end
            end
        end
    end
    return (filters.rolesMode == "all" and matched == requested and (not openSlots or openSlots >= requested))
        or (filters.rolesMode == "any" and matched > 0)
end

local function HasRole(mask, bit)
    return type(mask) == "number" and bit and mask % (bit * 2) >= bit
end

function F.AddClassRole(classes, class, role)
    if not class then return end
    local bit, known = roleBits[role], classes[class]
    if not bit then
        classes[class] = known or true
    elseif not HasRole(known, bit) then
        classes[class] = (type(known) == "number" and known or 0) + bit
    end
end

local function HasIncludedClass(row, classes, included)
    if included[row.leaderClass] then return true end
    if classes then
        for class in pairs(included) do
            if classes[class] then return true end
        end
    end
    return false
end

function F.HasClassRole(classes, player)
    return classes and player.class and HasRole(classes[player.class], roleBits[player.role])
end

local function MatchesParty(row, filters, player, included)
    local classes, specs = row.classes, row.specs
    if included and not HasIncludedClass(row, classes, included) then return false end
    if filters.bloodlust and not (row.leaderClass == "SHAMAN" or (classes and classes.SHAMAN)) then return false end
    if filters.sameClass and player.class
        and (row.leaderClass == player.class or (classes and classes[player.class])) then return false end
    if filters.sameClassRole and F.HasClassRole(classes, player) then return false end
    if filters.sameSpec and player.specID
        and (row.leaderSpecID == player.specID or (specs and specs[player.specID])) then return false end
    return true
end

local function HasFriend(row)
    return row.isFriend == true or (row.numBNetFriends or 0) > 0 or (row.numCharFriends or 0) > 0
end

local function HasGuild(row)
    return row.isGuildMate == true or (row.numGuildMates or 0) > 0
end

local advertisedRoles = { TANK = "LEADER_ROLE_TANK", HEALER = "LEADER_ROLE_HEALER", DAMAGER = "LEADER_ROLE_DAMAGER" }

local function AdvertisesRole(row, role)
    local key = advertisedRoles[role]
    if not key then return false end
    if row[key] ~= nil then return row[key] end
    return (row.rosterCounts and row.rosterCounts[key]) or (row.memberCounts and row.memberCounts[key])
end

local function InMode(row, filters, blockedLeaders)
    if row.isDelisted or row.hasSelf or row.keywordBlocked then return false end
    if blockedLeaders and row.leaderKey
        and (blockedLeaders[row.leaderKey] or blockedLeaders[row.leaderKeyLower or row.leaderKey:lower()]) then return false end
    local solo = row.numMembers == 1 and not row.isLychee
    return solo == (filters.intent == "solo") and (filters.intent ~= "lychee" or row.isLychee)
end

local function Matches(row, filters, player, keyword, included)
    local solo = filters.intent == "solo"
    if not MatchesActivities(row, filters) then return false end
    if solo then
        local soloRole = filters.soloRole
        if type(soloRole) == "string" then
            if not AdvertisesRole(row, soloRole) then return false end
        elseif type(soloRole) == "table" and next(soloRole) ~= nil then
            local matched = false
            for token, enabled in pairs(soloRole) do
                if enabled and AdvertisesRole(row, token) then matched = true; break end
            end
            if not matched then return false end
        end
    end
    local level = row.leaderLevel
    if filters.minLevel and (not level or level < filters.minLevel) then return false end
    if filters.maxLevel and (not level or level > filters.maxLevel) then return false end
    local members = row.numMembers
    if not solo and filters.minMembers and (not members or members < filters.minMembers) then return false end
    if not solo and filters.maxMembers and (not members or members > filters.maxMembers) then return false end
    if filters.friendsOnly and not HasFriend(row) or filters.guildOnly and not HasGuild(row) then return false end
    return (MatchesText(row, keyword, filters.searchMode) or solo and Contains(row.leaderName, keyword))
        and (solo or MatchesRoles(row, filters)) and MatchesParty(row, filters, player, included)
end

function F.Matches(row, filters, player, blockedLeaders)
    local included = filters.includedClasses and next(filters.includedClasses) and filters.includedClasses or nil
    local eligible = InMode(row, filters, blockedLeaders)
    return eligible and Matches(row, filters, player, filters.keyword:lower(), included), eligible
end

local function SortValue(row, order)
    if order == "activity" then return row.activityName and row.activityName:lower() end
    if order == "leader" then return row.leaderKeyLower or (row.leaderName and row.leaderName:lower()) end
    if order == "members" then return row.numMembers end
    if order == "level" then return row.leaderLevel end
    return row.age
end

local function SortCompare(left, right)
    if sortOrder == "default" then
        if left.isLychee ~= right.isLychee then return left.isLychee == true end
        local socialLeft, socialRight = HasFriend(left) or HasGuild(left), HasFriend(right) or HasGuild(right)
        if socialLeft ~= socialRight then return socialLeft end
    end
    local a, b = sortValues[left.id], sortValues[right.id]
    if a ~= b then
        if a == nil then return false end
        if b == nil then return true end
        if sortOrder == "oldest" then return a > b end
        if sortOrder == "newest" or sortOrder == "default" then return a < b end
        if sortOrder == "level" then
            if sortDesc then return a < b end
            return a > b
        end
        if sortDesc then return a > b end
        return a < b
    end
    return left.id < right.id
end

function F.Select(rows, filters, player, out, blockedLeaders, modeIDs)
    local selected = out and Wipe(out) or {}
    Wipe(sortValues)
    local keyword = filters.keyword:lower()
    local included = filters.includedClasses and next(filters.includedClasses) and filters.includedClasses or nil
    sortOrder, sortDesc = filters.sort, filters.sortDescending == true
    local n, total = 0, 0
    for _, row in pairs(rows) do
        local eligible = InMode(row, filters, blockedLeaders)
        if eligible then
            total = total + 1
            if modeIDs then modeIDs[row.id] = true end
        end
        if eligible and Matches(row, filters, player, keyword, included) then
            n = n + 1
            selected[n] = row
            sortValues[row.id] = SortValue(row, sortOrder)
        end
    end
    if n > 1 then table.sort(selected, SortCompare) end
    return selected, total
end

local compareFields = {
    "rev", "activityID", "activityName", "fullActivityName", "name", "leaderName", "leaderClass", "leaderLevel",
    "numMembers", "age", "comment", "commentSecret", "isDelisted", "isLychee", "isFriend", "isGuildMate",
    "numBNetFriends", "numCharFriends", "numGuildMates", "noteType", "noteReason",
}

function F.RowEqual(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for _, field in ipairs(compareFields) do
        if left[field] ~= right[field] then return false end
    end
    return true
end

function F.Equal(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for key, value in pairs(left) do
        if not F.Equal(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

function F.ChangedKeys(previous, current)
    local changed, positions = {}, {}
    for index, row in ipairs(previous) do positions[row.id] = index end
    for index, row in ipairs(current) do
        local before = positions[row.id]
        if before ~= index or not F.RowEqual(previous[before], row) then changed[row.id] = true end
        positions[row.id] = nil
    end
    for id in pairs(positions) do changed[id] = true end
    return changed
end

function F.Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = F.Copy(item) end
    return copy
end
