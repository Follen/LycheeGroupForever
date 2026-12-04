local _, G = ...
local A = _G.LycheeGroupForever
local C, I, W = A.Platform.Compat, A.Platform.Identity, A.Platform.WorldData
local P, F = G.Preferences, G.FilterSort
local R = {}
G.Results = R

local records, visible, visibleByID, changed, leaderIDs, partyFacts = {}, {}, {}, {}, {}, {}
local total, category, filters = 0, nil, P.Normalize()
local full, viewDirty, dirtyIDs = nil, nil, {}
local roles = { "TANK", "HEALER", "DAMAGER" }
local bulkInterval = 0.2

local function PublicTable(value)
    value = C.CleanValue(value)
    if type(value) == "table" then return value end
end

local function PublicString(value)
    value = C.CleanValue(value)
    if type(value) == "string" then return value end
end

local function PublicNumber(value)
    value = C.CleanValue(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function CaptureMember(info)
    info = PublicTable(info)
    if not info then return end
    local name = PublicString(info.name)
    local class = PublicString(info.classFilename)
    local specName = PublicString(info.specName)
    local level = PublicNumber(info.level)
    return {
        name = name, nameKey = I.CanonicalKey(name), class = class, localizedClass = PublicString(info.className),
        specName = specName, specID = specName and W.FindSpec(class, specName) or nil,
        level = level and level > 0 and level or nil, areaName = PublicString(info.areaName),
        assignedRole = PublicString(info.assignedRole), isLeader = C.CleanValue(info.isLeader) == true,
        isLeaver = C.CleanValue(info.isLeaver) == true,
    }
end

local function ReadCounts(id)
    local counts = PublicTable(C_LFGList.GetSearchResultMemberCounts(id))
    if not counts then return end
    local result = {}
    for _, role in ipairs(roles) do
        result[role] = PublicNumber(counts[role])
        result[role .. "_REMAINING"] = PublicNumber(counts[role .. "_REMAINING"])
        local key = "LEADER_ROLE_" .. role
        result[key] = C.CleanValue(counts[key])
    end
    return result
end

local function ReadEncounters(id)
    local encountered = PublicTable(C_LFGList.GetSearchResultEncounterInfo(id))
    if not encountered then return end
    local names = {}
    for _, name in ipairs(encountered) do
        name = PublicString(name)
        if name then names[#names + 1] = name end
    end
    return names
end

local function ClassifyListing(members)
    if members == 1 then return "solo" end
    if members and members > 1 then return "group" end
end

local function Capture(id)
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    if not info or C.CleanValue(info.isDelisted) ~= false then return end
    local nativeIDs = PublicTable(info.activityIDs)
    if not nativeIDs then return end
    local activityIDs, activities, names, seen = {}, {}, {}, {}
    local catalog = G.Catalog
    local complete = true
    for _, activityID in ipairs(nativeIDs) do
        local activity = catalog:GetActivity(activityID)
        if activity and activity.categoryID == category then
            activityIDs[#activityIDs + 1], activities[#activities + 1] = activity.id, activity
            if activity.name and not seen[activity.name] then
                names[#names + 1], seen[activity.name] = activity.name, true
            end
        else
            complete = false
        end
    end
    local activity = activities[1]
    if not activity then return end

    local members = PublicNumber(info.numMembers)
    local leader = PublicTable(C_LFGList.GetSearchResultLeaderInfo(id))
    if not leader and members == 1 then leader = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, 1)) end
    local leaderName = PublicString(info.leaderName) or (leader and PublicString(leader.name))
    local leaderLevel = leader and PublicNumber(leader.level)
    local encounters = category == 114 and ReadEncounters(id) or nil
    return {
        id = id, activityID = activity.id, activityIDs = activityIDs, activities = activities, activity = activity,
        activitiesComplete = complete, activityName = table.concat(names, " / "), categoryID = activity.categoryID,
        maxNumPlayers = activity.maxNumPlayers, leaderName = leaderName, leaderKey = I.CanonicalKey(leaderName),
        leaderClass = leader and PublicString(leader.classFilename),
        leaderLevel = leaderLevel and leaderLevel > 0 and leaderLevel or nil,
        leaderSpecName = leader and PublicString(leader.specName), leaderFactionGroup = PublicNumber(info.leaderFactionGroup),
        partyGUID = PublicString(info.partyGUID), numMembers = members, listingKind = ClassifyListing(members),
        name = PublicString(info.name), comment = PublicString(info.comment), age = PublicNumber(info.age),
        numBNetFriends = PublicNumber(info.numBNetFriends) or 0, numCharFriends = PublicNumber(info.numCharFriends) or 0,
        numGuildMates = PublicNumber(info.numGuildMates) or 0,
        isDelisted = false, hasSelf = C.CleanValue(info.hasSelf) == true,
        newPlayerFriendly = C.CleanValue(info.newPlayerFriendly) == true,
        voiceMode = PublicNumber(info.voiceMode), generalPlaystyle = PublicNumber(info.generalPlaystyle),
        encounters = encounters, progressCount = encounters and #encounters,
    }
end

local function TrackLeader(id, key, add)
    if not key then return end
    local ids = leaderIDs[key]
    if add then
        if not ids then ids = {}; leaderIDs[key] = ids end
        ids[id] = true
    elseif ids then
        ids[id] = nil
        if not next(ids) then leaderIDs[key] = nil end
    end
end

local function Store(id, row)
    local previous = records[id]
    if previous then TrackLeader(id, previous.leaderKey, false) end
    records[id], partyFacts[id] = row, nil
    if row then TrackLeader(id, row.leaderKey, true) end
end

local function CollectParty(row, readSpecs)
    local facts = partyFacts[row.id]
    if facts and (not readSpecs or facts.specs) then return facts end
    local classes, specs = {}, readSpecs and {} or nil
    if row.leaderClass then classes[row.leaderClass] = true end
    local leaderSpecID = specs and row.leaderSpecName and W.FindSpec(row.leaderClass, row.leaderSpecName)
    if leaderSpecID then specs[leaderSpecID] = true end
    if row.listingKind ~= "solo" or not row.leaderClass or (readSpecs and not leaderSpecID) then
        for index = 1, row.numMembers or 0 do
            local info = PublicTable(C_LFGList.GetSearchResultPlayerInfo(row.id, index))
            if info then
                local class = PublicString(info.classFilename)
                if class then classes[class] = true end
                local specName = specs and PublicString(info.specName)
                local specID = specName and W.FindSpec(class, specName)
                if specID then specs[specID] = true end
            end
        end
    end
    facts = { classes = classes, specs = specs }
    partyFacts[row.id] = facts
    return facts
end

local ratings = { recommended = "positive", none = "neutral", blocked = "caution" }

local function DecorateNote(row, key, notes)
    local note = key and notes and notes.Find and PublicTable(notes:Find(key))
    if note then
        local rating, summary = PublicString(note.rating), PublicString(note.note)
        row.noteType = ratings[rating]
        row.noteReason = summary and summary:match("[^\r\n]+")
        row.blocked = rating == "blocked"
    end
    local decorators = G.playerDecorators
    if not key or not decorators then return end
    for _, descriptor in ipairs(decorators) do
        if descriptor.id ~= "notes" and type(descriptor.decorate) == "function" then
            local ok, data = pcall(descriptor.decorate, key)
            if ok and PublicTable(data) then
                row.noteType = PublicString(data.noteType) or row.noteType
                row.noteReason = PublicString(data.noteReason) or row.noteReason
                if C.CleanValue(data.blocked) == true then row.blocked = true end
            end
        end
    end
end

local function NotesService()
    if not A:GetSetting("notesEnabled") then return end
    return A.Registry:GetService("notes")
end

local function Rebuild(forcedChanged)
    local decorated = {}
    local needParty = filters.bloodlust or filters.sameClass or filters.sameSpec
    local needRoles = filters.tank or filters.healer or filters.dps
    local level = filters.recommendedOnly and C.CleanValue(UnitLevel("player")) or nil
    local notes = NotesService()
    local player = {}
    if filters.sameClass then player.class = C.CleanValue(select(2, UnitClass("player"))) end
    if filters.sameSpec then player.specID = W.GetPlayerSpec() end

    for id, raw in pairs(records) do
        local row = {}
        for key, value in pairs(raw) do row[key] = value end
        G.Relations:Decorate(row, row.leaderKey)
        DecorateNote(row, row.leaderKey, notes)
        if needRoles then
            if raw.memberCounts == nil then raw.memberCounts = ReadCounts(id) or false end
            row.memberCounts = raw.memberCounts or nil
        end
        if needParty then
            local facts = CollectParty(raw, filters.sameSpec)
            row.classes, row.specs = facts.classes, facts.specs
        end
        if filters.recommendedOnly then
            for _, activity in ipairs(row.activities) do
                if G.Catalog:IsRecommended(activity, level) then row.recommended = true; break end
            end
        end
        decorated[id] = row
    end
    local before = visible
    visible = F.Select(decorated, filters, player)
    visibleByID = {}
    for _, row in ipairs(visible) do visibleByID[row.id] = row end
    changed = F.ChangedKeys(before, visible)
    if forcedChanged then
        for id in pairs(forcedChanged) do
            if visibleByID[id] then changed[id] = true end
        end
    end
    G:Notify("results", F.Copy(changed))
end

function R:Reset(nextCategory)
    total, category = 0, nextCategory
    if nextCategory then filters = P.Normalize(filters, nextCategory) end
    records, partyFacts, leaderIDs, dirtyIDs = {}, {}, {}, {}
    full, viewDirty = nil, nil
    G.Game:Cancel("groupResults")
    local before = visible
    visible, visibleByID = {}, {}
    changed = F.ChangedKeys(before, visible)
    if next(changed) then G:Notify("results", F.Copy(changed)) end
end

function R:SetFilters(source)
    filters = P.Normalize(source, category)
    if category then self:InvalidateView() end
end

function R:QueueFull()
    if not category or full then return end
    full, dirtyIDs = true, {}
    G.Game:Schedule("groupResults", bulkInterval)
end

function R:QueueUpdate(id)
    id = C.CleanValue(id)
    if not category or full or not P.PositiveID(id) or not records[id] then return end
    dirtyIDs[id] = true
    G.Game:Schedule("groupResults", 0)
end

function R:InvalidateView()
    if not category then return end
    viewDirty = true
    if not full then G.Game:Schedule("groupResults", 0) end
end

function R:NoteChanged(key)
    if key == nil or leaderIDs[key] then self:InvalidateView() end
end

function R:GetIDsForNote(key)
    return F.Copy(leaderIDs[key] or {})
end

function R:Flush()
    local refresh, pending, redraw = full, dirtyIDs, viewDirty
    full, dirtyIDs, viewDirty = nil, {}, nil
    if not category then return end
    if C.InChatLockdown() then
        self:Reset(category)
        return
    end
    if refresh then
        local count, ids = C_LFGList.GetSearchResults()
        total = PublicNumber(count) or 0
        records, partyFacts, leaderIDs = {}, {}, {}
        G.Catalog:GetGroups(category)
        for _, id in ipairs(PublicTable(ids) or {}) do
            id = C.CleanValue(id)
            if P.PositiveID(id) and not records[id] then Store(id, Capture(id)) end
        end
    else
        for id in pairs(pending) do Store(id, Capture(id)) end
    end
    if refresh or redraw or next(pending) then Rebuild(pending) end
end

function R:GetResults() return F.Copy(visible) end
function R:GetCount() return #visible end
function R:GetChangedResults() return F.Copy(changed) end

function R:GetSnapshot()
    return { rows = self:GetResults(), changedKeys = self:GetChangedResults(), total = total }
end

function R:GetResult(id)
    id = C.CleanValue(id)
    if P.PositiveID(id) then return F.Copy(visibleByID[id]) end
end

function R:GetDetails(id)
    if not P.PositiveID(C.CleanValue(id)) or C.InChatLockdown() then return end
    local row = records[id]
    if not row then return end
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    if not info or C.CleanValue(info.isDelisted) ~= false or not row.partyGUID
        or PublicString(info.partyGUID) ~= row.partyGUID then return end
    local details, notes = { members = {}, counts = ReadCounts(id), encounters = F.Copy(row.encounters) }, NotesService()
    for index = 1, PublicNumber(info.numMembers) or 0 do
        local member = CaptureMember(C_LFGList.GetSearchResultPlayerInfo(id, index))
        if member then
            G.Relations:Decorate(member, member.nameKey)
            DecorateNote(member, member.nameKey, notes)
            details.members[#details.members + 1] = member
        end
    end
    return details
end
