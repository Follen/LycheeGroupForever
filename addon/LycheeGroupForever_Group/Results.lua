local _, G = ...
local A = _G.LycheeGroupForever
local C, I, W = A.Platform.Compat, A.Platform.Identity, A.Platform.WorldData
local P, F, Proto = G.Preferences, G.FilterSort, G.ApplyProtocol
local R = {}
G.Results = R

local Wipe = wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

local records, prevRecords = {}, {}
local visible, visibleAlt = {}, {}
local visibleByID, visibleByIDAlt = {}, {}
local prevPos, nextPos = {}, {}
local prevRev, nextRev = {}, {}
local changed, nextChanged = {}, {}
local leaderIDs, partyFacts = {}, {}
local dirtyIDs, dirtyAlt = {}, {}
local total, category, filters = 0, nil, P.Normalize()
local full, bgRefresh, viewDirty, stale, resumeForce = nil, nil, nil, nil, nil
local roles = { "TANK", "HEALER", "DAMAGER" }
local rolePrefsKeys = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local roleRemKeys = { TANK = "TANK_REMAINING", HEALER = "HEALER_REMAINING", DAMAGER = "DAMAGER_REMAINING" }
local soloRoleKeys = { TANK = "LEADER_ROLE_TANK", HEALER = "LEADER_ROLE_HEALER", DAMAGER = "LEADER_ROLE_DAMAGER" }
local bulkInterval = 0.2
local revisionCounter = 0

local rowPool, memberPool, countsPool, setPool = {}, {}, {}, {}
local MAX_ROW_POOL, MAX_MEMBER_POOL, MAX_SET_POOL = 256, 1024, 768
local scratchSeen, scratchNames, scratchPlayer, scratchLiveIDs = {}, {}, {}, {}
local roleReturns = {}
local viewCache = { rows = visible, byID = visibleByID, changedKeys = changed, total = 0 }

local function Pop(pool)
    local n = #pool
    if n > 0 then
        local t = pool[n]
        pool[n] = nil
        return t
    end
    return {}
end

local function Push(pool, t, limit)
    if not t then return end
    Wipe(t)
    if #pool < limit then pool[#pool + 1] = t end
end

local function ReleasePartyFacts(id)
    local facts = partyFacts[id]
    if not facts then return end
    partyFacts[id] = nil
    Push(setPool, facts.classes, MAX_SET_POOL)
    Push(setPool, facts.specs, MAX_SET_POOL)
    Push(setPool, facts, MAX_SET_POOL)
end

local function RecycleMembers(list)
    if not list then return end
    for index = #list, 1, -1 do
        Push(memberPool, list[index], MAX_MEMBER_POOL)
        list[index] = nil
    end
end

local function RecycleRow(row)
    if not row then return end
    if row.rosterMembers then RecycleMembers(row.rosterMembers) end
    if row.rosterCounts then Push(countsPool, row.rosterCounts, MAX_ROW_POOL) end
    if row.memberCounts and type(row.memberCounts) == "table" and row.memberCounts ~= row.rosterCounts then
        Push(countsPool, row.memberCounts, MAX_ROW_POOL)
    end
    if row.activityIDs then Wipe(row.activityIDs) end
    if row.activities then Wipe(row.activities) end
    local savedIDs, savedActs, savedMembers = row.activityIDs, row.activities, row.rosterMembers
    Wipe(row)
    row.activityIDs, row.activities, row.rosterMembers = savedIDs, savedActs, savedMembers
    if #rowPool < MAX_ROW_POOL then rowPool[#rowPool + 1] = row end
end

local function ReleaseLeaderIDs()
    for key, ids in pairs(leaderIDs) do
        Push(setPool, ids, MAX_SET_POOL)
        leaderIDs[key] = nil
    end
end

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
        isLeaver = C.CleanValue(info.isLeaver) == true, factionGroup = PublicNumber(info.factionGroup),
    }
end

local function ReadCounts(id, reuse, solo)
    local counts = PublicTable(C_LFGList.GetSearchResultMemberCounts(id))
    if not counts then
        if reuse then Push(countsPool, reuse, MAX_ROW_POOL) end
        return nil
    end
    local result = reuse and Wipe(reuse) or Pop(countsPool)
    for _, role in ipairs(roles) do
        local remKey = roleRemKeys[role]
        result[role] = PublicNumber(counts[role])
        result[remKey] = PublicNumber(counts[remKey])
        if solo then
            local key = soloRoleKeys[role]
            local value = C.CleanValue(counts[key])
            result[key] = value == true or (type(value) == "number" and value > 0)
        end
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

local function CaptureCompactRoster(id, numMembers, maxNumPlayers, leaderKey, reuseMembers, reuseCounts)
    if (maxNumPlayers or 5) > 5 or (numMembers or 0) > 5 then
        if reuseMembers then RecycleMembers(reuseMembers) end
        return nil, ReadCounts(id, reuseCounts, numMembers == 1)
    end
    if reuseCounts then Push(countsPool, reuseCounts, MAX_ROW_POOL) end
    local members = reuseMembers or {}
    local limit = math.min(numMembers or 0, 5)
    local outCount = 0
    for index = 1, limit do
        local info = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, index))
        if info then
            local name = PublicString(info.name)
            local class = PublicString(info.classFilename)
            local specName = PublicString(info.specName)
            outCount = outCount + 1
            local slot = members[outCount]
            if not slot then
                slot = Pop(memberPool)
                members[outCount] = slot
            end
            local key = slot.rawName == name and slot.nameKey or I.CanonicalKey(name)
            slot.rawName = name
            slot.nameKey = key
            slot.class = class
            slot.specName = specName
            slot.specID = specName and W.FindSpec(class, specName) or nil
            slot.assignedRole = PublicString(info.assignedRole)
            slot.isLeader = C.CleanValue(info.isLeader) == true or (leaderKey ~= nil and key == leaderKey)
        end
    end
    for index = #members, outCount + 1, -1 do
        Push(memberPool, members[index], MAX_MEMBER_POOL)
        members[index] = nil
    end
    return members, nil
end

local function Capture(id, existing, forceRoster)
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    if not info then return nil, nil end
    if C.CleanValue(info.isDelisted) ~= false then
        return nil, PublicString(info.partyGUID)
    end
    local nativeIDs = PublicTable(info.activityIDs)
    if not nativeIDs then return nil, nil end

    local row = existing or Pop(rowPool)
    local sameActivities = false
    if existing and existing.activityIDs and existing.activities and existing.activitiesComplete ~= nil
        and existing.fullActivityName and existing.activityName then
        local oldIDs = existing.activityIDs
        if #oldIDs == #nativeIDs and #oldIDs > 0 then
            sameActivities = true
            for index = 1, #oldIDs do
                if C.CleanValue(nativeIDs[index]) ~= oldIDs[index] then
                    sameActivities = false
                    break
                end
            end
        end
    end

    local activityIDs, activities, complete, fullActivityName, compactActivityName, activity
    if sameActivities then
        activityIDs = existing.activityIDs
        activities = existing.activities
        activity = activities[1]
        complete = existing.activitiesComplete
        fullActivityName = existing.fullActivityName
        compactActivityName = existing.activityName
    else
        activityIDs = row.activityIDs and Wipe(row.activityIDs) or {}
        activities = row.activities and Wipe(row.activities) or {}
        Wipe(scratchSeen)
        Wipe(scratchNames)

        local catalog = G.Catalog
        complete = true
        local nameCount = 0
        for _, activityID in ipairs(nativeIDs) do
            local act = catalog:GetActivity(activityID)
            if act and act.categoryID == category then
                activityIDs[#activityIDs + 1] = act.id
                activities[#activities + 1] = act
                if act.name and not scratchSeen[act.name] then
                    nameCount = nameCount + 1
                    scratchNames[nameCount] = act.name
                    scratchSeen[act.name] = true
                end
            else
                complete = false
            end
        end
        activity = activities[1]
        if not activity then
            row.activityIDs, row.activities = activityIDs, activities
            if not existing then RecycleRow(row) end
            return nil, nil
        end
        fullActivityName = nameCount == 1 and scratchNames[1] or table.concat(scratchNames, " / ", 1, nameCount)
        compactActivityName = fullActivityName
        if nameCount == 2 then
            compactActivityName = scratchNames[1] .. " · " .. scratchNames[2]
        elseif nameCount >= 3 then
            compactActivityName = scratchNames[1] .. " +" .. (nameCount - 1)
        end
    end

    local members = PublicNumber(info.numMembers)
    local pGUID = PublicString(info.partyGUID)
    local infoLeaderName = PublicString(info.leaderName)
    local canReuseRoster = existing ~= nil and not forceRoster and not filters.sameClassRole
        and existing.partyGUID == pGUID and existing.numMembers == members
        and existing.rawLeaderName == infoLeaderName and infoLeaderName ~= nil
        and existing.leaderClass ~= nil
        and not (members == 1 and existing.rosterCounts ~= nil)
        and (existing.rosterMembers ~= nil or existing.rosterCounts ~= nil)

    local facts = partyFacts[id]
    if facts and (not canReuseRoster or not existing.rosterMembers or (members == 1 and facts.hasRoleFacts)) then
        ReleasePartyFacts(id)
    end

    local leaderName, leaderKey, leaderClass, leaderSpecName, leaderSpecID, leaderLevel, leaderRole
    local rosterMembers, rosterCounts
    if canReuseRoster then
        local prevMemberCounts = row.memberCounts
        if prevMemberCounts and type(prevMemberCounts) == "table" and prevMemberCounts ~= existing.rosterCounts then
            Push(countsPool, prevMemberCounts, MAX_ROW_POOL)
        end
        leaderName = existing.leaderName
        leaderKey = existing.leaderKey
        leaderClass = existing.leaderClass
        leaderSpecName = existing.leaderSpecName
        leaderSpecID = existing.leaderSpecID
        leaderLevel = existing.leaderLevel
        leaderRole = existing.leaderRole
        rosterMembers = existing.rosterMembers
        rosterCounts = existing.rosterCounts
    else
        local leader = PublicTable(C_LFGList.GetSearchResultLeaderInfo(id))
        if not leader and members == 1 then leader = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, 1)) end
        leaderName = infoLeaderName or (leader and PublicString(leader.name))
        leaderKey = (existing and row.rawLeaderName == leaderName) and row.leaderKey or I.CanonicalKey(leaderName)
        leaderClass = leader and PublicString(leader.classFilename)
        leaderSpecName = leader and PublicString(leader.specName)
        leaderSpecID = leaderSpecName and W.FindSpec(leaderClass, leaderSpecName) or nil
        leaderLevel = leader and PublicNumber(leader.level)
        leaderRole = leader and PublicString(leader.assignedRole)
        if members == 1 or row.numMembers == 1 then
            local advertised = members == 1 and leader and PublicTable(leader.lfgRoles)
            for _, role in ipairs(roles) do
                local value = advertised and C.CleanValue(advertised[rolePrefsKeys[role]])
                if type(value) ~= "boolean" then value = nil end
                row[soloRoleKeys[role]] = value
            end
        end
        local prevCounts = row.rosterCounts
        local prevMemberCounts = row.memberCounts
        if prevMemberCounts and type(prevMemberCounts) == "table" and prevMemberCounts ~= prevCounts then
            Push(countsPool, prevMemberCounts, MAX_ROW_POOL)
        end
        rosterMembers, rosterCounts = CaptureCompactRoster(id, members, activity.maxNumPlayers, leaderKey,
            row.rosterMembers, prevCounts)
    end
    row.rawLeaderName = leaderName
    local voiceMode = PublicNumber(info.voiceMode)
    local generalPlaystyle = PublicNumber(info.generalPlaystyle)
    local newPlayerFriendly = C.CleanValue(info.newPlayerFriendly) == true
    local name = PublicString(info.name)
    local nameLower = (name and name ~= "")
        and ((existing and row.name == name and row.nameLower) or name:lower())
        or ""
    local commentSecret = C.IsSecret(info.comment)
    local comment = not commentSecret and PublicString(info.comment) or nil

    local isLychee = Proto.IsLycheeBeacon(voiceMode, newPlayerFriendly, generalPlaystyle)
    local cleanLevel = leaderLevel and leaderLevel > 0 and leaderLevel or nil
    local age = PublicNumber(info.age)
    local bnet = PublicNumber(info.numBNetFriends) or 0
    local charF = PublicNumber(info.numCharFriends) or 0
    local guildM = PublicNumber(info.numGuildMates) or 0
    local hasSelf = C.CleanValue(info.hasSelf) == true

    local mutated = not existing
        or forceRoster == true
        or row.activityID ~= activity.id
        or row.activityName ~= compactActivityName
        or row.fullActivityName ~= fullActivityName
        or row.name ~= name
        or row.leaderName ~= leaderName
        or row.leaderClass ~= leaderClass
        or row.leaderLevel ~= cleanLevel
        or row.numMembers ~= members
        or row.age ~= age
        or row.comment ~= comment
        or row.commentSecret ~= commentSecret
        or row.isLychee ~= isLychee
        or row.numBNetFriends ~= bnet
        or row.numCharFriends ~= charF
        or row.numGuildMates ~= guildM
        or row.partyGUID ~= pGUID
        or row.hasSelf ~= hasSelf
        or row.activitiesComplete ~= complete
        or row.leaderSpecID ~= leaderSpecID

    if mutated or not row.rev then
        revisionCounter = revisionCounter + 1
        row.rev = revisionCounter
    end

    row.id = id
    row.activityID = activity.id
    row.activityIDs = activityIDs
    row.activities = activities
    row.activity = activity
    row.activitiesComplete = complete
    row.activityName = compactActivityName
    row.fullActivityName = fullActivityName
    row.categoryID = activity.categoryID
    row.mapID = activity.mapID
    row.maxNumPlayers = activity.maxNumPlayers
    row.leaderName = leaderName
    row.leaderKey = leaderKey
    row.leaderClass = leaderClass
    row.leaderLevel = cleanLevel
    row.leaderSpecName = leaderSpecName
    row.leaderSpecID = leaderSpecID
    row.leaderRole = leaderRole
    row.leaderFactionGroup = PublicNumber(info.leaderFactionGroup)
    row.partyGUID = pGUID
    row.numMembers = members
    row.rosterMembers = rosterMembers
    row.rosterCounts = rosterCounts
    row.memberCounts = nil
    row.name = name
    row.nameLower = nameLower
    row.comment = comment
    row.rawComment = info.comment
    row.commentSecret = commentSecret
    row.age = age
    row.numBNetFriends = bnet
    row.numCharFriends = charF
    row.numGuildMates = guildM
    row.isDelisted = false
    row.hasSelf = hasSelf
    row.newPlayerFriendly = newPlayerFriendly
    row.voiceMode = voiceMode
    row.generalPlaystyle = generalPlaystyle
    row.isLychee = isLychee
    return row, nil
end

local function TrackLeader(id, key, add)
    if not key then return end
    local ids = leaderIDs[key]
    if add then
        if not ids then
            ids = Pop(setPool)
            leaderIDs[key] = ids
        end
        ids[id] = true
    elseif ids then
        ids[id] = nil
        if not next(ids) then
            Push(setPool, ids, MAX_SET_POOL)
            leaderIDs[key] = nil
        end
    end
end

local function Store(id, row)
    local previous = records[id]
    if previous and previous ~= row then
        TrackLeader(id, previous.leaderKey, false)
        RecycleRow(previous)
    elseif previous == row and row then
        TrackLeader(id, row.leaderKey, false)
    end
    ReleasePartyFacts(id)
    records[id] = row
    if row then TrackLeader(id, row.leaderKey, true) end
end

local function CollectParty(row, readSpecs, readClassRoles)
    local facts = partyFacts[row.id]
    if facts and (not readSpecs or facts.specs) and (not readClassRoles or facts.hasRoleFacts) then return facts end
    ReleasePartyFacts(row.id)
    local classes, specs = Pop(setPool), readSpecs and Pop(setPool) or nil
    local readAssigned = readClassRoles and (row.numMembers or 0) > 1
    F.AddClassRole(classes, row.leaderClass, readAssigned and row.leaderRole or nil)
    if specs and row.leaderSpecID then specs[row.leaderSpecID] = true end
    if row.rosterMembers then
        for _, member in ipairs(row.rosterMembers) do
            F.AddClassRole(classes, member.class, readAssigned and member.assignedRole or nil)
            if specs and member.specID then specs[member.specID] = true end
        end
    else
        for index = 1, row.numMembers or 0 do
            local info = PublicTable(C_LFGList.GetSearchResultPlayerInfo(row.id, index))
            if info then
                local class = PublicString(info.classFilename)
                F.AddClassRole(classes, class, readAssigned and PublicString(info.assignedRole) or nil)
                local specName = specs and PublicString(info.specName)
                local specID = specName and W.FindSpec(class, specName)
                if specID then specs[specID] = true end
            end
        end
    end
    if readClassRoles and row.numMembers == 1 then
        local class = row.leaderClass or next(classes)
        for _, role in ipairs(roles) do
            local key = soloRoleKeys[role]
            local advertised = row[key]
            if advertised == true or (advertised == nil and row.memberCounts and row.memberCounts[key]) then
                F.AddClassRole(classes, class, role)
            end
        end
    end
    facts = Pop(setPool)
    facts.classes, facts.specs, facts.hasRoleFacts = classes, specs, readClassRoles
    partyFacts[row.id] = facts
    return facts
end

local function DecorateNote(row, key, notes)
    row.noteType, row.noteReason = nil, nil
    if key and notes then
        if notes.FindSummary then
            local hasNote, summary = notes:FindSummary(key)
            if hasNote then
                row.noteType = "neutral"
                row.noteReason = summary
            end
        elseif notes.Find then
            local note = PublicTable(notes:Find(key))
            if note then
                local summary = PublicString(note.note)
                row.noteType = "neutral"
                row.noteReason = summary and summary:match("[^\r\n]+")
            end
        end
    end
    local decorators = G.playerDecorators
    if not key or not decorators then return end
    for _, descriptor in ipairs(decorators) do
        if descriptor.id ~= "notes" and type(descriptor.decorate) == "function" then
            local ok, data = pcall(descriptor.decorate, key)
            if ok and PublicTable(data) then
                if data.noteType or data.noteReason or data.summary then
                    row.noteType = "neutral"
                end
                row.noteReason = PublicString(data.noteReason) or PublicString(data.summary) or row.noteReason
            end
        end
    end
end

local function NotesService()
    if not A:GetSetting("notesEnabled") then return end
    return A.Registry:GetService("notes")
end

local function DecorateRow(row, needRoles, needParty, needClassRoles, notes)
    local bBNet, bChar, bFriend, bGuild, bNote, bReason = row.isBNetFriend, row.isCharFriend, row.isFriend, row.isGuildMate, row.noteType, row.noteReason
    G.Relations:Decorate(row, row.leaderKey)
    DecorateNote(row, row.leaderKey, notes)
    if row.isBNetFriend ~= bBNet or row.isCharFriend ~= bChar or row.isFriend ~= bFriend
        or row.isGuildMate ~= bGuild or row.noteType ~= bNote or row.noteReason ~= bReason then
        revisionCounter = revisionCounter + 1
        row.rev = revisionCounter
    end
    if needRoles or needClassRoles and row.numMembers == 1 then
        if row.memberCounts == nil then
            row.memberCounts = row.rosterCounts or ReadCounts(row.id, nil, row.numMembers == 1) or false
        end
    end
    if needParty then
        local facts = CollectParty(row, filters.sameSpec, needClassRoles)
        row.classes, row.specs = facts.classes, facts.specs
    else
        ReleasePartyFacts(row.id)
        row.classes, row.specs = nil, nil
    end
end

local function SingleRole(tank, healer, dps)
    if tank and not healer and not dps then return "TANK" end
    if healer and not tank and not dps then return "HEALER" end
    if dps and not tank and not healer then return "DAMAGER" end
end

local function PlayerRole()
    local assigned = PublicString(UnitGroupRolesAssigned("player"))
    if soloRoleKeys[assigned] then return assigned end
    local selected = G:GetRoles()
    local tank, healer, dps
    if selected then tank, healer, dps = selected.tank, selected.healer, selected.dps end
    local chosen = SingleRole(tank, healer, dps)
    if chosen then return chosen end
    local _, _, _, specRole = W.GetPlayerSpec()
    specRole = PublicString(specRole)
    if soloRoleKeys[specRole] then return specRole end
    if not (tank or healer or dps) then
        tank, healer, dps = UnitGetAvailableRoles("player")
        if C.IsSecret(tank) or C.IsSecret(healer) or C.IsSecret(dps) then return end
        return SingleRole(tank, healer, dps)
    end
end

local function PrepareDecorateContext()
    scratchPlayer.class = (filters.sameClass or filters.sameClassRole) and PublicString(select(2, UnitClass("player"))) or nil
    scratchPlayer.role = filters.sameClassRole and scratchPlayer.class and (filters.sameClassRoleTarget or PlayerRole()) or nil
    local needClassRoles = scratchPlayer.role ~= nil
    local needParty = filters.bloodlust or filters.sameClass or filters.sameSpec or needClassRoles
        or (filters.includedClasses and next(filters.includedClasses) ~= nil)
    local needRoles = filters.tank or filters.healer or filters.dps
    local notes = NotesService()
    scratchPlayer.specID = filters.sameSpec and W.GetPlayerSpec() or nil
    return needRoles, needParty, needClassRoles, notes
end

local function Rebuild(forcedChanged, onlyIDs)
    local needRoles, needParty, needClassRoles, notes = PrepareDecorateContext()
    if onlyIDs then
        for id in pairs(onlyIDs) do
            local row = records[id]
            if row then DecorateRow(row, needRoles, needParty, needClassRoles, notes) end
        end
    else
        for _, row in pairs(records) do
            DecorateRow(row, needRoles, needParty, needClassRoles, notes)
        end
    end

    local blockedSet = A.BlockedLeaders and A.BlockedLeaders:GetSet() or nil
    visible, visibleAlt = F.Select(records, filters, scratchPlayer, visibleAlt, blockedSet), visible
    visibleByID, visibleByIDAlt = Wipe(visibleByIDAlt), visibleByID
    Wipe(nextPos)
    Wipe(nextRev)
    Wipe(nextChanged)
    for index = 1, #visible do
        local row = visible[index]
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
    prevPos, nextPos = nextPos, prevPos
    prevRev, nextRev = nextRev, prevRev
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    G:Notify("results", changed)
end

function R:Suspend()
    full, bgRefresh, viewDirty = nil, nil, nil
    stale = category ~= nil
    G.Game:Cancel("groupResults")
end

function R:Resume()
    if not stale or not category then return end
    stale = nil
    full = true
    bgRefresh = nil
    resumeForce = true
    G.Game:Schedule("groupResults", 0)
end

function R:Reset(nextCategory)
    total, category = 0, nextCategory
    if nextCategory then filters = P.Normalize(filters, nextCategory) end
    for id, row in pairs(records) do
        ReleasePartyFacts(id)
        RecycleRow(row)
        records[id] = nil
    end
    ReleaseLeaderIDs()
    Wipe(dirtyIDs)
    self:Suspend()
    stale, resumeForce = nil, nil
    Wipe(nextChanged)
    for id in pairs(prevPos) do nextChanged[id] = true end
    Wipe(visible)
    Wipe(visibleByID)
    Wipe(prevPos)
    Wipe(prevRev)
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    if next(changed) then G:Notify("results", changed) end
end

function R:SetFilters(source)
    local wasMatchingRoles = filters.sameClassRole
    filters = P.Normalize(source, category)
    if filters.sameClassRole and not wasMatchingRoles then
        for id, row in pairs(records) do
            if not row.isDelisted then dirtyIDs[id] = true end
        end
    end
    if category then self:InvalidateView() end
end

function R:QueueFull()
    if not category or full then return end
    full = true
    bgRefresh = nil
    G.Game:Schedule("groupResults", bulkInterval)
end

function R:QueueBackgroundRefresh()
    if not category or full then return end
    if #visible == 0 then
        self:QueueFull()
        return
    end
    if bgRefresh then return end
    bgRefresh = true
    G.Game:Schedule("groupResults", bulkInterval)
end

function R:QueueUpdate(id)
    id = C.CleanValue(id)
    if not category or not P.PositiveID(id) or not records[id] then return end
    dirtyIDs[id] = true
    if not full and not bgRefresh then G.Game:Schedule("groupResults", 0) end
end

function R:InvalidateView()
    if not category then return end
    viewDirty = true
    if not full and not bgRefresh then G.Game:Schedule("groupResults", 0) end
end

function R:InvalidatePlayerRole()
    if filters.sameClassRole then self:InvalidateView() end
end

function R:NoteChanged(key)
    if key == nil or leaderIDs[key] then self:InvalidateView() end
end

function R:GetIDsForNote(key)
    local out = {}
    for id in pairs(leaderIDs[key] or {}) do out[id] = true end
    return out
end

local function MarkDelistedInPlace(id, prev, delistedGUID)
    local guid = delistedGUID or (prev and prev.partyGUID)
    if prev and not prev.isDelisted then
        ReleasePartyFacts(id)
        prev.classes, prev.specs = nil, nil
        prev.isDelisted = true
        revisionCounter = revisionCounter + 1
        prev.rev = revisionCounter
        prevRev[id] = prev.rev
        nextChanged[id] = true
        if guid and G.Apply then G.Apply:OnListingDelisted(guid) end
    end
end

local function CheckRoleReturn(row, needRoles, needParty, needClassRoles, notes)
    DecorateRow(row, needRoles, needParty, needClassRoles, notes)
    local blockedSet = A.BlockedLeaders and A.BlockedLeaders:GetSet() or nil
    if F.Matches(row, filters, scratchPlayer, blockedSet) then roleReturns[#roleReturns + 1] = row end
end

local function PublishStableUpdates(needClassRoles)
    if needClassRoles then
        local count, kept = #visible, 0
        for index = 1, count do
            local row = visible[index]
            local id = row.id
            if not row.isDelisted and F.HasClassRole(row.classes, scratchPlayer) then
                visibleByID[id], prevPos[id], prevRev[id] = nil, nil, nil
                nextChanged[id] = true
            else
                kept = kept + 1
                if kept ~= index then
                    visible[kept], prevPos[id], nextChanged[id] = row, kept, true
                end
            end
        end
        for _, row in ipairs(roleReturns) do
            kept = kept + 1
            local id = row.id
            visible[kept], visibleByID[id], prevPos[id], prevRev[id] = row, row, kept, row.rev
            nextChanged[id] = true
        end
        for index = kept + 1, count do visible[index] = nil end
        Wipe(roleReturns)
    end
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    if next(changed) then G:Notify("results", changed) end
end

local function UpdateStableVisibleRow(id, prev, forceRoster, needRoles, needParty, needClassRoles, notes)
    if prev and prev.isDelisted then return end
    local prevLeaderKey = prev and prev.leaderKey
    local row, delistedGUID = Capture(id, prev, forceRoster)
    if not row then
        MarkDelistedInPlace(id, prev, delistedGUID)
        return
    end
    if prev and prevLeaderKey ~= row.leaderKey then
        TrackLeader(id, prevLeaderKey, false)
        TrackLeader(id, row.leaderKey, true)
    elseif not prev then
        TrackLeader(id, row.leaderKey, true)
    end
    records[id] = row
    visibleByID[id] = row
    local pos = prevPos[id]
    if pos and visible[pos] ~= row then visible[pos] = row end
    DecorateRow(row, needRoles, needParty, needClassRoles, notes)
    if prevRev[id] ~= row.rev then
        prevRev[id] = row.rev
        nextChanged[id] = true
    end
    local blockedSet = A.BlockedLeaders and A.BlockedLeaders:GetSet() or nil
    if blockedSet and row.leaderKey and blockedSet[row.leaderKey] then
        R:InvalidateView()
    end
end

local function PurgeDelistedRecords()
    for id, row in pairs(records) do
        if row.isDelisted then Store(id, nil) end
    end
end

function R:Flush()
    local refresh, background, redraw, forceAll = full, bgRefresh, viewDirty, resumeForce
    local pending = dirtyIDs
    dirtyIDs, dirtyAlt = Wipe(dirtyAlt), dirtyIDs
    full, bgRefresh, viewDirty, resumeForce = nil, nil, nil, nil
    if not category then return end
    if C.InChatLockdown() then
        self:Reset(category)
        return
    end
    if refresh then
        stale = nil
        local count, ids = C_LFGList.GetSearchResults()
        total = PublicNumber(count) or 0
        records, prevRecords = Wipe(prevRecords), records
        ReleaseLeaderIDs()
        G.Catalog:GetGroups(category)
        local idList = PublicTable(ids)
        if idList then
            for index = 1, #idList do
                local id = C.CleanValue(idList[index])
                if P.PositiveID(id) and not records[id] then
                    local existing = prevRecords[id]
                    prevRecords[id] = nil
                    local reuse = existing and not existing.isDelisted and existing or nil
                    if existing and not reuse then
                        ReleasePartyFacts(id)
                        RecycleRow(existing)
                    end
                    local row, delistedGUID = Capture(id, reuse, forceAll or pending[id])
                    if not row and reuse then
                        ReleasePartyFacts(id)
                        RecycleRow(reuse)
                    end
                    if row then
                        records[id] = row
                        TrackLeader(id, row.leaderKey, true)
                    end
                    if delistedGUID and G.Apply then G.Apply:OnListingDelisted(delistedGUID) end
                end
            end
        end
        for id, old in pairs(prevRecords) do
            ReleasePartyFacts(id)
            RecycleRow(old)
            prevRecords[id] = nil
        end
        Rebuild(pending, nil)
    elseif background and not redraw and #visible > 0 then
        Wipe(nextChanged)
        Wipe(scratchLiveIDs)
        local needRoles, needParty, needClassRoles, notes = PrepareDecorateContext()
        local count, ids = C_LFGList.GetSearchResults()
        total = PublicNumber(count) or total
        G.Catalog:GetGroups(category)
        local idList = PublicTable(ids)
        if idList then
            for index = 1, #idList do
                local id = C.CleanValue(idList[index])
                if P.PositiveID(id) and not scratchLiveIDs[id] then
                    scratchLiveIDs[id] = true
                    local prev = records[id]
                    if visibleByID[id] then
                        UpdateStableVisibleRow(id, prev, pending[id] == true, needRoles, needParty, needClassRoles, notes)
                    else
                        local reuse = prev and not prev.isDelisted and prev or nil
                        local prevLeaderKey = reuse and reuse.leaderKey
                        local facts = needClassRoles and reuse and partyFacts[id]
                        local wasExcluded = facts and F.HasClassRole(facts.classes, scratchPlayer)
                        local row, delistedGUID = Capture(id, reuse, pending[id] == true)
                        if not row then
                            local guid = delistedGUID or (prev and prev.partyGUID)
                            if prev then Store(id, nil) end
                            if guid and G.Apply then G.Apply:OnListingDelisted(guid) end
                        else
                            if prev and prev ~= row then
                                Store(id, row)
                            elseif reuse and prevLeaderKey ~= row.leaderKey then
                                TrackLeader(id, prevLeaderKey, false)
                                TrackLeader(id, row.leaderKey, true)
                                records[id] = row
                            elseif not reuse then
                                records[id] = row
                                TrackLeader(id, row.leaderKey, true)
                            else
                                records[id] = row
                            end
                            if wasExcluded then CheckRoleReturn(row, needRoles, needParty, needClassRoles, notes) end
                        end
                    end
                end
            end
        end
        for index = 1, #visible do
            local row = visible[index]
            if row and not scratchLiveIDs[row.id] then
                MarkDelistedInPlace(row.id, records[row.id], row.partyGUID)
            end
        end
        for id in pairs(records) do
            if not scratchLiveIDs[id] and not visibleByID[id] then Store(id, nil) end
        end
        PublishStableUpdates(needClassRoles)
    elseif next(pending) and not redraw and #visible > 0 then
        Wipe(nextChanged)
        local needRoles, needParty, needClassRoles, notes = PrepareDecorateContext()
        for id in pairs(pending) do
            local prev = records[id]
            if visibleByID[id] then
                UpdateStableVisibleRow(id, prev, true, needRoles, needParty, needClassRoles, notes)
            else
                local prevLeaderKey = prev and prev.leaderKey
                local facts = needClassRoles and prev and not prev.isDelisted and partyFacts[id]
                local wasExcluded = facts and F.HasClassRole(facts.classes, scratchPlayer)
                local row, delistedGUID = Capture(id, prev, true)
                if not row then
                    local guid = delistedGUID or (prev and prev.partyGUID)
                    Store(id, nil)
                    if guid and G.Apply then G.Apply:OnListingDelisted(guid) end
                else
                    if prev and prevLeaderKey ~= row.leaderKey then
                        TrackLeader(id, prevLeaderKey, false)
                        TrackLeader(id, row.leaderKey, true)
                    elseif not prev then
                        TrackLeader(id, row.leaderKey, true)
                    end
                    records[id] = row
                    if wasExcluded then CheckRoleReturn(row, needRoles, needParty, needClassRoles, notes) end
                end
            end
        end
        PublishStableUpdates(needClassRoles)
    elseif next(pending) or redraw then
        PurgeDelistedRecords()
        for id in pairs(pending) do
            local prev = records[id]
            local prevLeaderKey = prev and prev.leaderKey
            local row, delistedGUID = Capture(id, prev, true)
            if not row then
                local guid = delistedGUID or (prev and prev.partyGUID)
                Store(id, nil)
                if guid and G.Apply then G.Apply:OnListingDelisted(guid) end
            else
                if prev and prevLeaderKey ~= row.leaderKey then
                    TrackLeader(id, prevLeaderKey, false)
                    TrackLeader(id, row.leaderKey, true)
                elseif not prev then
                    TrackLeader(id, row.leaderKey, true)
                end
                records[id] = row
            end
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
    return viewCache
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
