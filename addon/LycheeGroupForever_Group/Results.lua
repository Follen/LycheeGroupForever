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

local records, modeIDs = {}, {}
local visible, visibleAlt = {}, {}
local visibleByID, visibleByIDAlt = {}, {}
local prevPos, nextPos = {}, {}
local prevRev, nextRev = {}, {}
local changed, nextChanged = {}, {}
local leaderIDs, partyFacts = {}, {}
local dirtyIDs, dirtyAlt = {}, {}
local total, category, filters = 0, nil, P.Normalize()
local readMode, viewMode, stale
local roles = { "TANK", "HEALER", "DAMAGER" }
local rolePrefsKeys = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local roleRemKeys = { TANK = "TANK_REMAINING", HEALER = "HEALER_REMAINING", DAMAGER = "DAMAGER_REMAINING" }
local soloRoleKeys = { TANK = "LEADER_ROLE_TANK", HEALER = "LEADER_ROLE_HEALER", DAMAGER = "LEADER_ROLE_DAMAGER" }
local bulkInterval = 0.2
local rereading = false
local revisionCounter = 0

local rowPool, memberPool, countsPool, setPool = {}, {}, {}, {}
local MAX_ROW_POOL, MAX_MEMBER_POOL, MAX_SET_POOL = 256, 1024, 768
local scratchSeen, scratchNames, scratchPlayer, scratchLiveIDs = {}, {}, {}, {}
local appendRows, delistedGUIDs, removedVisible = {}, {}, {}
local viewCache = { rows = visible, byID = visibleByID, changedKeys = changed, total = 0, modeTotal = 0 }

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
    if row.raidMembers then RecycleMembers(row.raidMembers) end
    if row.rosterCounts then Push(countsPool, row.rosterCounts, MAX_ROW_POOL) end
    if row.memberCounts and type(row.memberCounts) == "table" and row.memberCounts ~= row.rosterCounts then
        Push(countsPool, row.memberCounts, MAX_ROW_POOL)
    end
    if row.activityIDs then Wipe(row.activityIDs) end
    if row.activities then Wipe(row.activities) end
    local savedIDs, savedActs, savedMembers, savedRaid = row.activityIDs, row.activities, row.rosterMembers, row.raidMembers
    Wipe(row)
    row.activityIDs, row.activities, row.rosterMembers, row.raidMembers = savedIDs, savedActs, savedMembers, savedRaid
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

local function CaptureMemberSlots(id, limit, leaderKey, reuseMembers)
    local members = reuseMembers or {}
    local outCount = 0
    for index = 1, limit do
        local info = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, index))
        if info then
            local name = PublicString(info.name)
            local class = PublicString(info.classFilename)
            local specName = PublicString(info.specName)
            local level = PublicNumber(info.level)
            outCount = outCount + 1
            local slot = members[outCount]
            if not slot then
                slot = Pop(memberPool)
                members[outCount] = slot
            end
            local key = slot.rawName == name and slot.nameKey or I.CanonicalKey(name)
            if slot.rawName ~= name then slot.keywordName = nil end
            slot.name = name
            slot.rawName = name
            slot.nameKey = key
            slot.class = class
            slot.localizedClass = PublicString(info.className)
            slot.specName = specName
            slot.specID = specName and W.FindSpec(class, specName) or nil
            slot.level = level and level > 0 and level or nil
            slot.areaName = PublicString(info.areaName)
            slot.assignedRole = PublicString(info.assignedRole)
            slot.isLeader = C.CleanValue(info.isLeader) == true or (leaderKey ~= nil and key == leaderKey)
            slot.isLeaver = C.CleanValue(info.isLeaver) == true
            slot.factionGroup = PublicNumber(info.factionGroup)
        end
    end
    for index = #members, outCount + 1, -1 do
        Push(memberPool, members[index], MAX_MEMBER_POOL)
        members[index] = nil
    end
    return members
end

local function CaptureCompactRoster(id, numMembers, maxNumPlayers, leaderKey, reuseMembers, reuseCounts, reuseRaidMembers)
    if (maxNumPlayers or 5) > 5 or (numMembers or 0) > 5 then
        if reuseMembers then RecycleMembers(reuseMembers) end
        local limit = math.min(numMembers or 0, 40)
        local raidMembers = limit > 0 and CaptureMemberSlots(id, limit, leaderKey, reuseRaidMembers) or nil
        if not raidMembers and reuseRaidMembers then RecycleMembers(reuseRaidMembers) end
        return nil, ReadCounts(id, reuseCounts, numMembers == 1), raidMembers
    end
    if reuseCounts then Push(countsPool, reuseCounts, MAX_ROW_POOL) end
    if reuseRaidMembers then RecycleMembers(reuseRaidMembers) end
    return CaptureMemberSlots(id, math.min(numMembers or 0, 5), leaderKey, reuseMembers), nil, nil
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
    if not existing then row.filterMismatch = nil end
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
    local maxPlayers = 0
    if sameActivities then
        maxPlayers = existing.maxNumPlayers
        activityIDs = existing.activityIDs
        activities = existing.activities
        activity = activities[1]
        complete = existing.activitiesComplete
        fullActivityName = existing.fullActivityName
        compactActivityName = existing.activityName
    else
        Wipe(scratchSeen)
        Wipe(scratchNames)

        local catalog = G.Catalog
        complete = true
        local nameCount = 0
        local sawForeign = false
        for _, activityID in ipairs(nativeIDs) do
            local act = catalog:GetActivity(activityID)
            if act and act.categoryID == category then
                if not activity then
                    activity = act
                    activityIDs = row.activityIDs and Wipe(row.activityIDs) or {}
                    activities = row.activities and Wipe(row.activities) or {}
                end
                if act.maxNumPlayers and act.maxNumPlayers > maxPlayers then maxPlayers = act.maxNumPlayers end
                activityIDs[#activityIDs + 1] = act.id
                activities[#activities + 1] = act
                if act.name and not scratchSeen[act.name] then
                    nameCount = nameCount + 1
                    scratchNames[nameCount] = act.name
                    scratchSeen[act.name] = true
                end
            else
                if act then sawForeign = true end
                complete = false
            end
        end
        if not activity then
            if not existing then RecycleRow(row) end
            return nil, nil, sawForeign
        end
        maxPlayers = maxPlayers > 0 and maxPlayers or activity.maxNumPlayers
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
        and not filters.sameSpec and not filters.minLevel and not filters.maxLevel
        and members ~= 1
        and not (existing.rosterCounts ~= nil and (filters.tank or filters.healer or filters.dps))
        and ((existing.maxNumPlayers or 5) > 5 or (existing.numMembers or 0) > 5)
            == ((maxPlayers or 5) > 5 or (members or 0) > 5)
        and existing.partyGUID == pGUID and existing.numMembers == members
        and existing.rawLeaderName == infoLeaderName and infoLeaderName ~= nil
        and existing.leaderClass ~= nil
        and (existing.rosterMembers ~= nil or existing.rosterCounts ~= nil)

    local facts = partyFacts[id]
    if facts and (not canReuseRoster or not existing.rosterMembers or (members == 1 and facts.hasRoleFacts)) then
        ReleasePartyFacts(id)
    end

    local prevSoloT = existing and existing.LEADER_ROLE_TANK
    local prevSoloH = existing and existing.LEADER_ROLE_HEALER
    local prevSoloD = existing and existing.LEADER_ROLE_DAMAGER
    local prevCountT = existing and existing.rosterCounts and existing.rosterCounts.LEADER_ROLE_TANK
    local prevCountH = existing and existing.rosterCounts and existing.rosterCounts.LEADER_ROLE_HEALER
    local prevCountD = existing and existing.rosterCounts and existing.rosterCounts.LEADER_ROLE_DAMAGER
    local leaderName, leaderKey, leaderClass, leaderSpecName, leaderSpecID, leaderLevel, leaderRole
    local rosterMembers, rosterCounts, raidMembers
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
        raidMembers = existing.raidMembers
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
            if members == 1 and not advertised then
                local first = PublicTable(C_LFGList.GetSearchResultPlayerInfo(id, 1))
                advertised = first and PublicTable(first.lfgRoles) or nil
            end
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
        rosterMembers, rosterCounts, raidMembers = CaptureCompactRoster(id, members, maxPlayers, leaderKey,
            row.rosterMembers, prevCounts, row.raidMembers)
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
        or row.maxNumPlayers ~= maxPlayers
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
        or prevSoloT ~= row.LEADER_ROLE_TANK
        or prevSoloH ~= row.LEADER_ROLE_HEALER
        or prevSoloD ~= row.LEADER_ROLE_DAMAGER
        or prevCountT ~= (rosterCounts and rosterCounts.LEADER_ROLE_TANK)
        or prevCountH ~= (rosterCounts and rosterCounts.LEADER_ROLE_HEALER)
        or prevCountD ~= (rosterCounts and rosterCounts.LEADER_ROLE_DAMAGER)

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
    row.maxNumPlayers = maxPlayers
    row.leaderName = leaderName
    if row.leaderKey ~= leaderKey then
        row.leaderKey = leaderKey
        row.leaderKeyLower = leaderKey and leaderKey:lower() or nil
    end
    row.leaderClass = leaderClass
    row.leaderLevel = cleanLevel
    row.leaderSpecName = leaderSpecName
    row.leaderSpecID = leaderSpecID
    row.leaderRole = leaderRole
    row.leaderFactionGroup = PublicNumber(info.leaderFactionGroup)
    row.partyGUID = pGUID
    row.numMembers = members
    row.rosterMembers = rosterMembers
    row.raidMembers = raidMembers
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
    row.isSolo = members == 1 and not isLychee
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

local function RemoveRecord(id, row)
    if modeIDs[id] then
        modeIDs[id] = nil
        viewCache.modeTotal = viewCache.modeTotal - 1
    end
    TrackLeader(id, row.leaderKey, false)
    ReleasePartyFacts(id)
    RecycleRow(row)
    records[id] = nil
end

local function CollectParty(row, readSpecs, readClassRoles)
    local facts = partyFacts[row.id]
    if facts and (not readSpecs or facts.specs) and (not readClassRoles or facts.hasRoleFacts) then return facts end
    ReleasePartyFacts(row.id)
    local classes, specs = Pop(setPool), readSpecs and Pop(setPool) or nil
    local readAssigned = readClassRoles and (row.numMembers or 0) > 1
    F.AddClassRole(classes, row.leaderClass, readAssigned and row.leaderRole or nil)
    if specs and row.leaderSpecID then specs[row.leaderSpecID] = true end
    local cachedMembers = row.rosterMembers or row.raidMembers
    if cachedMembers then
        for _, member in ipairs(cachedMembers) do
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

local function DecorateRow(row, needRoles, needSoloRoles, needParty, needClassRoles, notes)
    local bBNet, bChar, bFriend, bGuild, bNote, bReason = row.isBNetFriend, row.isCharFriend, row.isFriend, row.isGuildMate, row.noteType, row.noteReason
    G.Relations:Decorate(row, row.leaderKey)
    DecorateNote(row, row.leaderKey, notes)
    if row.isBNetFriend ~= bBNet or row.isCharFriend ~= bChar or row.isFriend ~= bFriend
        or row.isGuildMate ~= bGuild or row.noteType ~= bNote or row.noteReason ~= bReason then
        revisionCounter = revisionCounter + 1
        row.rev = revisionCounter
    end
    local solo = row.numMembers == 1
    if row.memberCounts == nil and (needRoles or solo and (needClassRoles or needSoloRoles
        and row.LEADER_ROLE_TANK == nil and row.LEADER_ROLE_HEALER == nil and row.LEADER_ROLE_DAMAGER == nil)) then
        row.memberCounts = row.rosterCounts or ReadCounts(row.id, nil, solo)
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
    local needSoloRoles = filters.intent == "solo" and next(filters.soloRole) ~= nil
    local notes = NotesService()
    scratchPlayer.specID = filters.sameSpec and W.GetPlayerSpec() or nil
    return needRoles, needSoloRoles, needParty, needClassRoles, notes
end

local function SetMismatch(row, mismatch)
    if row.filterMismatch == mismatch then return end
    row.filterMismatch = mismatch
    revisionCounter = revisionCounter + 1
    row.rev = revisionCounter
end

local function ContainsBlockedName(row, words)
    local leader = row.leaderKeyLower or row.leaderName
    if leader then
        for word in pairs(words) do
            if leader:find(word, 1, true) then return true end
        end
    end
    local members = row.raidMembers or row.rosterMembers
    if members then
        for i = 1, #members do
            local member = members[i]
            if member.name then
                local name = member.keywordName or member.name:lower()
                member.keywordName = name
                for word in pairs(words) do
                    if name:find(word, 1, true) then return true end
                end
            end
        end
    end
end

local function Rebuild()
    local needRoles, needSoloRoles, needParty, needClassRoles, notes = PrepareDecorateContext()
    local words = A.BlockedLeaders and A.BlockedLeaders.Keywords:GetSet()
    for _, row in pairs(records) do
        row.keywordBlocked = words and ContainsBlockedName(row, words)
        SetMismatch(row, nil)
        DecorateRow(row, needRoles, needSoloRoles, needParty, needClassRoles, notes)
    end

    local blockedSet = A.BlockedLeaders and A.BlockedLeaders:GetSet() or nil
    visibleAlt, viewCache.modeTotal = F.Select(records, filters, scratchPlayer, visibleAlt, blockedSet, Wipe(modeIDs))
    visible, visibleAlt = visibleAlt, visible
    visibleByID, visibleByIDAlt = Wipe(visibleByIDAlt), visibleByID
    Wipe(nextPos)
    Wipe(nextRev)
    Wipe(nextChanged)
    Wipe(removedVisible)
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
    prevPos, nextPos = nextPos, prevPos
    prevRev, nextRev = nextRev, prevRev
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    G:Notify("results", changed)
end

function R:Suspend()
    rereading = false
    readMode, viewMode = nil, nil
    Wipe(dirtyIDs)
    stale = category ~= nil
    G.Game:Cancel("groupResults")
end

function R:Resume()
    if not stale or not category then return end
    stale = nil
    readMode, viewMode = "resume", "rebuild"
    G.Game:Schedule("groupResults", 0)
end

function R:Reset(nextCategory)
    local previousTotal = viewCache.modeTotal
    Wipe(modeIDs)
    total, category, viewCache.modeTotal = 0, nextCategory, 0
    if nextCategory then filters = P.Normalize(filters, nextCategory) end
    for id, row in pairs(records) do
        ReleasePartyFacts(id)
        RecycleRow(row)
        records[id] = nil
    end
    ReleaseLeaderIDs()
    self:Suspend()
    stale = nil
    Wipe(nextChanged)
    for id in pairs(prevPos) do nextChanged[id] = true end
    Wipe(visible)
    Wipe(visibleByID)
    Wipe(prevPos)
    Wipe(prevRev)
    Wipe(removedVisible)
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    if next(changed) or viewCache.modeTotal ~= previousTotal then G:Notify("results", changed) end
end

function R:SetFilters(source)
    local wasMatchingRoles = filters.sameClassRole
    filters = P.Normalize(source, category)
    if filters.sameClassRole and not wasMatchingRoles then
        for id, row in pairs(records) do
            if not row.isDelisted then dirtyIDs[id] = true end
        end
    end
    self:QueueRebuild()
end

function R:QueueFull()
    if not category or readMode == "full" or readMode == "resume" then return end
    rereading = false
    readMode, viewMode = "full", "rebuild"
    G.Game:Schedule("groupResults", bulkInterval)
end

function R:QueueBackgroundRefresh()
    if not category or readMode then return end
    readMode = "background"
    if #visible == 0 then viewMode = "rebuild" end
    G.Game:Schedule("groupResults", bulkInterval)
end

function R:QueueUpdate(id)
    id = C.CleanValue(id)
    if not category or not P.PositiveID(id) or not records[id] then return end
    dirtyIDs[id] = true
    if not readMode then G.Game:Schedule("groupResults", 0) end
end

function R:QueueRebuild()
    if not category then return end
    viewMode = "rebuild"
    if not readMode then G.Game:Schedule("groupResults", 0) end
end

function R:QueueDecorations()
    if not category or viewMode then return end
    viewMode = "decorate"
    if not readMode then G.Game:Schedule("groupResults", 0) end
end

function R:InvalidatePlayerRole()
    if filters.sameClassRole and G:HasViews("search") and G.Search.state == "done" then
        self:QueueDecorations()
    end
end

function R:NoteChanged(key)
    if key == nil or leaderIDs[key] then self:QueueDecorations() end
end

function R:ClassForLeader(key)
    local ids = leaderIDs[key]
    if ids then
        for id in pairs(ids) do
            local row = self:GetRawResult(id)
            if row and row.leaderClass then return row.leaderClass end
        end
    end
end

function R:GetIDsForNote(key)
    local out = {}
    for id in pairs(leaderIDs[key] or {}) do out[id] = true end
    return out
end

local function Delist(id, row, guid)
    if row then
        guid = guid or row.partyGUID
        if visibleByID[id] then removedVisible[id] = true end
        RemoveRecord(id, row)
    end
    if guid and G.Apply then delistedGUIDs[#delistedGUIDs + 1] = guid end
end

local function SyncRow(id, forceRoster, refresh)
    local prev = records[id]
    if prev and prev.isDelisted then
        if not refresh then return false, false end
        RemoveRecord(id, prev)
        prev = nil
    end
    local prevLeaderKey = prev and prev.leaderKey
    local row, guid, foreign = Capture(id, prev, forceRoster)
    if not row then
        if not foreign then Delist(id, prev, guid) end
        return false, foreign == true
    end
    if prevLeaderKey ~= row.leaderKey then
        TrackLeader(id, prevLeaderKey, false)
        TrackLeader(id, row.leaderKey, true)
    end
    records[id] = row
    return true, false
end

local function SyncResults(mode, pending)
    if not mode then
        for id in pairs(pending) do SyncRow(id, true, false) end
        return true
    end
    stale = nil
    local count, ids = C_LFGList.GetSearchResults()
    local idList = PublicTable(ids)
    if mode == "full" and not rereading and (not idList or #idList == 0) then
        rereading = true
        readMode, viewMode = "full", "rebuild"
        G.Game:Schedule("groupResults", 0.5)
        return false
    end
    if mode == "background" and (not idList or #idList == 0) and next(records) ~= nil then
        return false
    end
    G.Catalog:GetGroups(category)
    Wipe(scratchLiveIDs)
    local refreshRoster = mode ~= "background" or (A.BlockedLeaders and A.BlockedLeaders.Keywords:GetSet() ~= nil)
    local matchedAny, sawForeign = false, false
    if idList then
        for index = 1, #idList do
            local id = C.CleanValue(idList[index])
            if P.PositiveID(id) and not scratchLiveIDs[id] then
                scratchLiveIDs[id] = true
                local ok, foreign = SyncRow(id, refreshRoster or pending[id], mode ~= "background")
                if ok then matchedAny = true
                elseif foreign then sawForeign = true end
            end
        end
    end
    if not matchedAny then
        if sawForeign then
            if mode == "full" and G.Search and G.Search.RetryIfHijacked and G.Search:RetryIfHijacked() then
                return false
            end
            if mode == "background" and next(records) ~= nil then
                return false
            end
        elseif mode == "full" and G.Search and G.Search.RetryIfEmpty and G.Search:RetryIfEmpty() then
            return false
        end
    end
    total = PublicNumber(count) or (mode == "background" and total or 0)
    for id, row in pairs(records) do
        if not scratchLiveIDs[id] then
            Delist(id, row)
        end
    end
    return true
end

local function PurgeDelistedRecords()
    for id, row in pairs(records) do
        if row.isDelisted then RemoveRecord(id, row) end
    end
end

local function ByID(left, right)
    return left.id < right.id
end

local function PublishStableUpdates(onlyIDs, previousTotal)
    local needRoles, needSoloRoles, needParty, needClassRoles, notes = PrepareDecorateContext()
    local blockedSet = A.BlockedLeaders and A.BlockedLeaders:GetSet() or nil
    Wipe(nextChanged)
    local words = A.BlockedLeaders and A.BlockedLeaders.Keywords:GetSet()
    if words then
        for id in pairs(onlyIDs or records) do
            local row = records[id]
            if row then
                row.keywordBlocked = ContainsBlockedName(row, words)
                if row.keywordBlocked and visibleByID[id] then removedVisible[id] = true end
            end
        end
    end
    if next(removedVisible) then
        Wipe(visibleAlt)
        Wipe(visibleByIDAlt)
        Wipe(nextPos)
        Wipe(nextRev)
        local count = 0
        for index = 1, #visible do
            local row = visible[index]
            local id = row.id
            if id and records[id] == row and not row.keywordBlocked then
                count = count + 1
                visibleAlt[count], visibleByIDAlt[id], nextPos[id], nextRev[id] = row, row, count, prevRev[id]
                if prevPos[id] ~= count then nextChanged[id] = true end
            end
        end
        for id in pairs(removedVisible) do nextChanged[id] = true end
        Wipe(removedVisible)
        visible, visibleAlt = visibleAlt, visible
        visibleByID, visibleByIDAlt = visibleByIDAlt, visibleByID
        prevPos, nextPos = nextPos, prevPos
        prevRev, nextRev = nextRev, prevRev
    end
    for id in pairs(onlyIDs or records) do
        local row = records[id]
        if row then
            DecorateRow(row, needRoles, needSoloRoles, needParty, needClassRoles, notes)
            local matches, eligible = F.Matches(row, filters, scratchPlayer, blockedSet)
            if modeIDs[id] ~= (eligible or nil) then
                modeIDs[id] = eligible or nil
                viewCache.modeTotal = viewCache.modeTotal + (eligible and 1 or -1)
            end
            if visibleByID[id] then
                SetMismatch(row, not matches or nil)
            elseif matches then
                appendRows[#appendRows + 1] = row
            end
            if visibleByID[id] and prevRev[id] ~= row.rev then
                prevRev[id], nextChanged[id] = row.rev, true
            end
        end
    end
    if #appendRows > 1 then table.sort(appendRows, ByID) end
    for index = 1, #appendRows do
        local row = appendRows[index]
        local id, pos = row.id, #visible + 1
        visible[pos], visibleByID[id], prevPos[id], prevRev[id] = row, row, pos, row.rev
        nextChanged[id], appendRows[index] = true, nil
    end
    changed, nextChanged = nextChanged, changed
    viewCache.rows, viewCache.byID, viewCache.changedKeys, viewCache.total = visible, visibleByID, changed, total
    if next(changed) or viewCache.modeTotal ~= previousTotal then G:Notify("results", changed) end
end

function R:IsSyncing()
    return readMode == "full" or readMode == "resume"
end

function R:Flush()
    local mode, publish, pending = readMode, viewMode, dirtyIDs
    if not category or not (mode or publish or next(pending)) then return end
    dirtyIDs, dirtyAlt = Wipe(dirtyAlt), dirtyIDs
    readMode, viewMode = nil, nil
    if C.InChatLockdown() then
        self:Reset(category)
        if mode == "full" or mode == "resume" then G:Notify("search") end
        return
    end
    local previousTotal = viewCache.modeTotal
    if not SyncResults(mode, pending) and not (publish == "rebuild" and mode == "background") then return end
    if publish == "rebuild" then
        PurgeDelistedRecords()
        Rebuild()
    else
        PublishStableUpdates(not mode and not publish and pending or nil, previousTotal)
    end
    while #delistedGUIDs > 0 do
        local index = #delistedGUIDs
        local guid = delistedGUIDs[index]
        delistedGUIDs[index] = nil
        G.Apply:OnListingDelisted(guid)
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

local function CloneMember(slot)
    return {
        name = slot.name, nameKey = slot.nameKey, class = slot.class, localizedClass = slot.localizedClass,
        specName = slot.specName, specID = slot.specID, level = slot.level, areaName = slot.areaName,
        assignedRole = slot.assignedRole, isLeader = slot.isLeader, isLeaver = slot.isLeaver,
        factionGroup = slot.factionGroup,
    }
end

function R:GetDetails(id)
    if not P.PositiveID(C.CleanValue(id)) or C.InChatLockdown() then return end
    local row = records[id]
    if not row or row.isDelisted then return end
    local info = PublicTable(C_LFGList.GetSearchResultInfo(id))
    local notes = NotesService()
    if info then
        if C.CleanValue(info.isDelisted) ~= false or not row.partyGUID
            or PublicString(info.partyGUID) ~= row.partyGUID then return end
        local encounters = row.categoryID == 114 and ReadEncounters(id) or nil
        local details = { members = {}, counts = ReadCounts(id), encounters = encounters }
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
    local cached = row.raidMembers or row.rosterMembers
    if not (cached and #cached > 0) and not row.rosterCounts then return end
    local details = { members = {}, counts = row.rosterCounts }
    if cached then
        for index = 1, #cached do
            local member = CloneMember(cached[index])
            G.Relations:Decorate(member, member.nameKey)
            DecorateNote(member, member.nameKey, notes)
            details.members[#details.members + 1] = member
        end
    end
    return details
end
