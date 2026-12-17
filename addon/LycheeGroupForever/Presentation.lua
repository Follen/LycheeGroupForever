local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local P = {}
A.Presentation = P
A.GroupPresentation = P

local roles = {
    TANK = { labelKey = "tank", icon = A.Media("role-tank.tga") },
    HEALER = { labelKey = "healer", icon = A.Media("role-healer.tga") },
    DAMAGER = { labelKey = "dps", icon = A.Media("role-dps.tga") },
}

function P.Role(role)
    local entry = roles[C.CleanValue(role)]
    return entry and A:T(entry.labelKey) or A:T("unknown"), entry and entry.icon
end

local function IsDeadKString(record, text)
    if type(text) ~= "string" or not text:find("|K", 1, true) then return false end
    if not record.id then return true end
    local lfg = _G.C_LFGList
    if lfg and lfg.GetSearchResultInfo then
        local info = C.CleanValue(lfg.GetSearchResultInfo(record.id))
        if type(info) ~= "table" or C.CleanValue(info.isDelisted) == true then return true end
        if record.partyGUID and C.CleanValue(info.partyGUID) ~= record.partyGUID then return true end
        local liveComment = C.CleanValue(info.comment)
        local liveName = C.CleanValue(info.name)
        return text ~= liveComment and text ~= liveName
    end
    return false
end

function P.LiveComment(record)
    if type(record) ~= "table" or record.commentSecret then return nil end
    local comment = record.comment
    if type(comment) ~= "string" or comment == "" or IsDeadKString(record, comment) then return nil end
    return comment
end

function P.LiveName(record)
    if type(record) ~= "table" then return nil end
    local name = C.CleanValue(record.name)
    if type(name) ~= "string" or name == "" or IsDeadKString(record, name) then return nil end
    return name
end

function P.GroupTitle(record)
    if type(record) ~= "table" then return A:T("unknown"), true end
    local comment = P.LiveComment(record)
    if comment then return comment, false end
    local name = P.LiveName(record)
    if name then return name, true end
    if type(record.fullActivityName) == "string" and record.fullActivityName ~= "" then
        return record.fullActivityName, true
    end
    if type(record.activityName) == "string" and record.activityName ~= "" then return record.activityName, true end
    return A:T("unknown"), true
end

local function Positive(value)
    value = C.CleanValue(value)
    if type(value) == "number" and value > 0 and value < math.huge then return math.floor(value) end
end

function P.FormatLevel(minimum, maximum)
    minimum, maximum = Positive(minimum), Positive(maximum)
    if minimum and maximum and maximum > minimum then return A:T("levelRange", minimum, maximum) end
    local level = minimum or maximum
    return level and A:T("levelValue", level) or A:T("unknown")
end

local ageLocale, ageSecCache, ageMinCache, ageHourCache

local function EnsureAgeCache()
    local loc = A:GetLocale()
    if ageLocale ~= loc then
        ageLocale, ageSecCache, ageMinCache, ageHourCache = loc, {}, {}, {}
    end
end

function P.FormatAge(seconds)
    seconds = C.CleanValue(seconds)
    if type(seconds) ~= "number" or not (seconds >= 0 and seconds < math.huge) then return A:T("unknown") end
    if seconds < 1 then return A:T("ageNow") end
    EnsureAgeCache()
    if seconds < 60 then
        local n = math.floor(seconds)
        local text = ageSecCache[n]
        if not text then text = A:T("ageSeconds", n); ageSecCache[n] = text end
        return text
    end
    if seconds < 3600 then
        local n = math.floor(seconds / 60)
        local text = ageMinCache[n]
        if not text then text = A:T("ageMinutes", n); ageMinCache[n] = text end
        return text
    end
    if seconds < 86400 then
        local n = math.floor(seconds / 3600)
        local text = ageHourCache[n]
        if not text then text = A:T("ageHours", n); ageHourCache[n] = text end
        return text
    end
    return A:T("ageDays", math.floor(seconds / 86400))
end

local function Profile(kind, rosterMode)
    return {
        kind = kind, rosterMode = rosterMode,
        applicant = { source = "applicant", canOpenDetails = true, showPlayerLinks = kind ~= "pvp" },
    }
end

local dungeon, raid = Profile("dungeon", "list"), Profile("raid", "groups")
local pvp, largePvp = Profile("pvp", "list"), Profile("pvp", "groups")
local other, large = Profile("other", "list"), Profile("other", "groups")
local sources = {
    roster = { source = "roster", canOpenDetails = true, showPlayerLinks = true },
    search = { source = "search", canOpenDetails = false, showPlayerLinks = false },
}

local function Resolve(category, capacity)
    if category == 2 then return dungeon end
    if category == 114 then return raid end
    local grouped = type(capacity) == "number" and capacity > 5
    if category == 118 then return grouped and largePvp or pvp end
    return grouped and large or other
end

function P.Activity(activity)
    if activity then return Resolve(activity.categoryID, activity.maxNumPlayers) end
    return other
end

function P.Result(record)
    local activity = record.activity or {}
    return Resolve(record.categoryID or activity.categoryID, record.maxNumPlayers or activity.maxNumPlayers)
end

function P.Member(source, activity)
    return source == "applicant" and P.Activity(activity).applicant or sources[source]
end

function P.GameTextColor(theme, color)
    local tint = theme.gameTextTint
    return color.r * tint[1], color.g * tint[2], color.b * tint[3]
end
