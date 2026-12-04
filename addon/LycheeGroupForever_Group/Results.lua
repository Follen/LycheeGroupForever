local _, G = ...
local A = _G.LycheeGroupForever
local C, I, W = A.Platform.Compat, A.Platform.Identity, A.Platform.WorldData
local P, F, Proto = G.Preferences, G.FilterSort, G.ApplyProtocol
local R = {}
G.Results = R

local records, visible, visibleByID, prevPos, prevRev, changed, leaderIDs, partyFacts = {}, {}, {}, {}, {}, {}, {}, {}
local total, category, filters = 0, nil, P.Normalize()
local full, viewDirty, dirtyIDs = nil, nil, {}
local roles = { "TANK", "HEALER", "DAMAGER" }
local bulkInterval = 0.2
local revisionCounter = 0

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

local function CaptureCompactRoster(id, numMembers, maxNumPlayers, leaderKey)
    if (maxNumPlayers or 5) > 5 or (numMembers or 0) > 5 then
        return nil, ReadCounts(id)
    end
    local members = {}
    local limit = math.min(numMembers or 0, 5)
    for index = 1, limit do
        local info = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, index))
        if info then
            local name = PublicString(info.name)
            local class = PublicString(info.classFilename)
            local specName = PublicString(info.specName)
            local key = I.CanonicalKey(name)
            members[#members + 1] = {
                nameKey = key,
                class = class,
                specName = specName,
                specID = specName and W.FindSpec(class, specName) or nil,
                assignedRole = PublicString(info.assignedRole),
                isLeader = C.CleanValue(info.isLeader) == true or (leaderKey ~= nil and key == leaderKey),
            }
        end
    end
    return members, nil
end

local function Capture(id)
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    if not info then return nil, nil end
    if C.CleanValue(info.isDelisted) ~= false then
        return nil, PublicString(info.partyGUID)
    end
    local nativeIDs = PublicTable(info.activityIDs)
    if not nativeIDs then return nil, nil end
    local activityIDs, activities, names, seen = {}, {}, {}, {}
    local activityArts, seenArt = {}, {}
    local Labels = A.ActivityLabels
    local catalog = G.Catalog
    local complete = true
    for _, activityID in ipairs(nativeIDs) do
        local activity = catalog:GetActivity(activityID)
        if activity and activity.categoryID == category then
            activityIDs[#activityIDs + 1], activities[#activities + 1] = activity.id, activity
            if activity.name and not seen[activity.name] then
                names[#names + 1], seen[activity.name] = activity.name, true
            end
            local art, isWide
            if Labels and Labels.ActivityArt then art, isWide = Labels.ActivityArt(activity) end
            local artKey = art or ("map:" .. tostring(activity.mapID or activity.categoryID))
            if not seenArt[artKey] then
                seenArt[artKey] = true
                activityArts[#activityArts + 1] = {
                    art = art, wide = isWide == true, mapID = activity.mapID, categoryID = activity.categoryID,
                }
            end
        else
            complete = false
        end
    end
    local activity = activities[1]
    if not activity then return nil, nil end

    local members = PublicNumber(info.numMembers)
    local leader = PublicTable(C_LFGList.GetSearchResultLeaderInfo(id))
    if not leader and members == 1 then leader = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, 1)) end
    local leaderName = PublicString(info.leaderName) or (leader and PublicString(leader.name))
    local leaderKey = I.CanonicalKey(leaderName)
    local leaderClass = leader and PublicString(leader.classFilename)
    local leaderSpecName = leader and PublicString(leader.specName)
    local leaderSpecID = leaderSpecName and W.FindSpec(leaderClass, leaderSpecName) or nil
    local leaderLevel = leader and PublicNumber(leader.level)
    local voiceMode = PublicNumber(info.voiceMode)
    local generalPlaystyle = PublicNumber(info.generalPlaystyle)
    local newPlayerFriendly = C.CleanValue(info.newPlayerFriendly) == true
    local commentSecret = C.IsSecret(info.comment)
    local comment = not commentSecret and PublicString(info.comment) or nil
    local rosterMembers, rosterCounts = CaptureCompactRoster(id, members, activity.maxNumPlayers, leaderKey)

    local fullActivityName = table.concat(names, " / ")
    local compactActivityName = fullActivityName
    if #names == 2 then
        compactActivityName = names[1] .. " · " .. names[2]
    elseif #names >= 3 then
        compactActivityName = names[1] .. " +" .. (#names - 1)
    end
    revisionCounter = revisionCounter + 1
    return {
        id = id, rev = revisionCounter,
        activityID = activity.id, activityIDs = activityIDs, activities = activities, activity = activity,
        activityArts = activityArts,
        activitiesComplete = complete, activityName = compactActivityName, fullActivityName = fullActivityName,
        categoryID = activity.categoryID,
        mapID = activity.mapID, maxNumPlayers = activity.maxNumPlayers,
        leaderName = leaderName, leaderKey = leaderKey, leaderClass = leaderClass,
        leaderLevel = leaderLevel and leaderLevel > 0 and leaderLevel or nil,
        leaderSpecName = leaderSpecName, leaderSpecID = leaderSpecID,
        leaderFactionGroup = PublicNumber(info.leaderFactionGroup),
        partyGUID = PublicString(info.partyGUID), numMembers = members,
        rosterMembers = rosterMembers, rosterCounts = rosterCounts,
        name = PublicString(info.name), comment = comment, rawComment = info.comment, commentSecret = commentSecret,
        age = PublicNumber(info.age),
        numBNetFriends = PublicNumber(info.numBNetFriends) or 0, numCharFriends = PublicNumber(info.numCharFriends) or 0,
        numGuildMates = PublicNumber(info.numGuildMates) or 0,
        isDelisted = false, hasSelf = C.CleanValue(info.hasSelf) == true,
        newPlayerFriendly = newPlayerFriendly, voiceMode = voiceMode, generalPlaystyle = generalPlaystyle,
        isLychee = Proto.IsLycheeBeacon(voiceMode, newPlayerFriendly, generalPlaystyle),
    }, nil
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
    if specs and row.leaderSpecID then specs[row.leaderSpecID] = true end
    if row.rosterMembers then
        for _, member in ipairs(row.rosterMembers) do
            if member.class then classes[member.class] = true end
            if specs and member.specID then specs[member.specID] = true end
        end
    else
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
    row.noteType, row.noteReason, row.blocked = nil, nil, false
    if key and notes then
        if notes.FindSummary then
            local rating, summary = notes:FindSummary(key)
            if rating then
                row.noteType = ratings[rating]
                row.noteReason = summary
                row.blocked = rating == "blocked"
            end
        elseif notes.Find then
            local note = PublicTable(notes:Find(key))
            if note then
                local rating, summary = PublicString(note.rating), PublicString(note.note)
                row.noteType = ratings[rating]
                row.noteReason = summary and summary:match("[^\r\n]+")
                row.blocked = rating == "blocked"
            end
        end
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

local function DecorateRow(row, needRoles, needParty, level, notes)
    local bFriend, bGuild, bNote, bReason, bBlocked = row.isFriend, row.isGuildMate, row.noteType, row.noteReason, row.blocked
    G.Relations:Decorate(row, row.leaderKey)
    DecorateNote(row, row.leaderKey, notes)
    if row.isFriend ~= bFriend or row.isGuildMate ~= bGuild or row.noteType ~= bNote
        or row.noteReason ~= bReason or row.blocked ~= bBlocked then
        revisionCounter = revisionCounter + 1
        row.rev = revisionCounter
    end
    if needRoles then
        if row.memberCounts == nil then row.memberCounts = row.rosterCounts or ReadCounts(row.id) or false end
    end
    if needParty then
        local facts = CollectParty(row, filters.sameSpec)
        row.classes, row.specs = facts.classes, facts.specs
    else
        row.classes, row.specs = nil, nil
    end
    row.recommended = false
    if filters.recommendedOnly then
        for _, activity in ipairs(row.activities) do
            if G.Catalog:IsRecommended(activity, level) then row.recommended = true; break end
        end
    end
end

local function Rebuild(forcedChanged, onlyIDs)
    local needParty = filters.bloodlust or filters.sameClass or filters.sameSpec
    local needRoles = filters.tank or filters.healer or filters.dps
    local level = filters.recommendedOnly and C.CleanValue(UnitLevel("player")) or nil
    local notes = NotesService()
    local player = {}
    if filters.sameClass then player.class = C.CleanValue(select(2, UnitClass("player"))) end
    if filters.sameSpec then player.specID = W.GetPlayerSpec() end

    if onlyIDs then
        for id in pairs(onlyIDs) do
            local row = records[id]
            if row then DecorateRow(row, needRoles, needParty, level, notes) end
        end
    else
        for _, row in pairs(records) do
            DecorateRow(row, needRoles, needParty, level, notes)
        end
    end

    visible = F.Select(records, filters, player)
    visibleByID = {}
    local nextPos, nextRev, nextChanged = {}, {}, {}
    for index, row in ipairs(visible) do
        local id = row.id
        visibleByID[id] = row
        nextPos[id] = index
        nextRev[id] = row.rev
        if prevPos[id] ~= index or prevRev[id] ~= row.rev then nextChanged[id] = true end
    end
    for id in pairs(prevPos) do
        if not nextPos[id] then nextChanged[id] = true end
    end
    if forcedChanged then
        for id in pairs(forcedChanged) do
            if visibleByID[id] then nextChanged[id] = true end
        end
    end
    prevPos, prevRev, changed = nextPos, nextRev, nextChanged
    G:Notify("results", changed)
end

function R:Reset(nextCategory)
    total, category = 0, nextCategory
    if nextCategory then filters = P.Normalize(filters, nextCategory) end
    records, partyFacts, leaderIDs, dirtyIDs = {}, {}, {}, {}
    full, viewDirty = nil, nil
    G.Game:Cancel("groupResults")
    local nextChanged = {}
    for id in pairs(prevPos) do nextChanged[id] = true end
    visible, visibleByID, prevPos, prevRev, changed = {}, {}, {}, {}, nextChanged
    if next(changed) then G:Notify("results", changed) end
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
    local out = {}
    for id in pairs(leaderIDs[key] or {}) do out[id] = true end
    return out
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
            if P.PositiveID(id) and not records[id] then
                local row, delistedGUID = Capture(id)
                Store(id, row)
                if delistedGUID and G.Apply then G.Apply:OnListingDelisted(delistedGUID) end
            end
        end
        Rebuild(nil, nil)
    elseif next(pending) or redraw then
        for id in pairs(pending) do
            local prev = records[id]
            local row, delistedGUID = Capture(id)
            Store(id, row)
            local guid = delistedGUID or (not row and prev and prev.partyGUID)
            if guid and G.Apply then G.Apply:OnListingDelisted(guid) end
        end
        Rebuild(pending, not redraw and pending or nil)
    end
end

local function ShallowRow(row)
    if not row then return end
    local copy = {}
    for key, value in pairs(row) do copy[key] = value end
    return copy
end

function R:GetView()
    return { rows = visible, byID = visibleByID, changedKeys = changed, total = total }
end

function R:GetResults()
    local out = {}
    for index, row in ipairs(visible) do out[index] = ShallowRow(row) end
    return out
end

function R:GetCount() return #visible end

function R:GetChangedResults()
    local out = {}
    for key, value in pairs(changed) do out[key] = value end
    return out
end

function R:GetSnapshot()
    return { rows = self:GetResults(), changedKeys = self:GetChangedResults(), total = total }
end

function R:GetResult(id)
    id = C.CleanValue(id)
    if P.PositiveID(id) then return ShallowRow(visibleByID[id]) end
end

function R:GetRawResult(id)
    id = C.CleanValue(id)
    if P.PositiveID(id) then return visibleByID[id] end
end

function R:GetDetails(id)
    if not P.PositiveID(C.CleanValue(id)) or C.InChatLockdown() then return end
    local row = records[id]
    if not row then return end
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    if not info or C.CleanValue(info.isDelisted) ~= false or not row.partyGUID
        or PublicString(info.partyGUID) ~= row.partyGUID then return end
    local encounters = row.categoryID == 114 and ReadEncounters(id) or nil
    local details, notes = { members = {}, counts = ReadCounts(id), encounters = encounters }, NotesService()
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
