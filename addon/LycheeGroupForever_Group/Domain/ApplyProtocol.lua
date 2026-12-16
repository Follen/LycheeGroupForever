local _, G = ...
local Proto = {}
G.ApplyProtocol = Proto

Proto.PREFIX = "LGF1"
Proto.VERSION = 1
Proto.BEACON_VOICE_MODE = 2
Proto.BEACON_NEW_PLAYER_FRIENDLY = true
Proto.BEACON_GENERAL_PLAYSTYLE = 4
Proto.MAX_APPLICATIONS = 5
Proto.MAX_APPLICANTS = 60
Proto.APPLICATION_TTL = 300
Proto.OFFLINE_WINDOW = 10
Proto.MAX_PAYLOAD_BYTES = 255
Proto.BUCKET_BURST = 5
Proto.BUCKET_RATE = 2

local activeStatuses = { applied = true, invited = true }

function Proto.IsLycheeBeacon(voiceMode, newPlayerFriendly, generalPlaystyle)
    return voiceMode == Proto.BEACON_VOICE_MODE
        and newPlayerFriendly == Proto.BEACON_NEW_PLAYER_FRIENDLY
        and generalPlaystyle == Proto.BEACON_GENERAL_PLAYSTYLE
end

local function Escape(value)
    if type(value) ~= "string" then return "" end
    return (value:gsub("[%%\r\n|]", function(ch)
        return ("%%%02X"):format(ch:byte())
    end))
end

local function Unescape(value)
    if type(value) ~= "string" then return "" end
    return (value:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function TruncateUTF8(text, maxBytes)
    if #text <= maxBytes then return text end
    local index = maxBytes
    while index > 0 do
        local byte = text:byte(index)
        if byte < 128 or byte >= 192 then break end
        index = index - 1
    end
    if index > 0 and text:byte(index) >= 192 then index = index - 1 end
    return text:sub(1, index)
end

function Proto.EncodeRoles(roles)
    if type(roles) == "number" then return math.max(0, math.min(7, math.floor(roles))) end
    if type(roles) ~= "table" then return 4 end
    local mask = 0
    if roles.tank then mask = mask + 1 end
    if roles.healer then mask = mask + 2 end
    if roles.dps then mask = mask + 4 end
    return mask > 0 and mask or 4
end

function Proto.DecodeRoles(mask)
    mask = tonumber(mask) or 0
    return {
        tank = mask % 2 >= 1,
        healer = math.floor(mask / 2) % 2 >= 1,
        dps = math.floor(mask / 4) % 2 >= 1,
    }
end

function Proto.EncodeApply(partyGUID, classFile, specID, roles, level, ilvl, note)
    if type(partyGUID) ~= "string" or partyGUID == "" then return nil end
    local header = table.concat({
        "A",
        tostring(Proto.VERSION),
        Escape(partyGUID),
        Escape(type(classFile) == "string" and classFile or ""),
        tostring(math.max(0, math.floor(tonumber(specID) or 0))),
        tostring(Proto.EncodeRoles(roles)),
        tostring(math.max(0, math.floor(tonumber(level) or 0))),
        tostring(math.max(0, math.floor(tonumber(ilvl) or 0))),
    }, "|") .. "|"
    local budget = Proto.MAX_PAYLOAD_BYTES - #header
    if budget < 0 then return nil end
    local safeNote = Escape(type(note) == "string" and note or "")
    if #safeNote > budget then
        safeNote = TruncateUTF8(safeNote, budget)
        safeNote = safeNote:gsub("%%%x?$", "")
    end
    return header .. safeNote
end

function Proto.EncodeCancel(partyGUID)
    if type(partyGUID) ~= "string" or partyGUID == "" then return nil end
    local payload = "C|" .. tostring(Proto.VERSION) .. "|" .. Escape(partyGUID)
    if #payload > Proto.MAX_PAYLOAD_BYTES then return nil end
    return payload
end

function Proto.EncodeDecline(partyGUID)
    if type(partyGUID) ~= "string" or partyGUID == "" then return nil end
    local payload = "D|" .. tostring(Proto.VERSION) .. "|" .. Escape(partyGUID)
    if #payload > Proto.MAX_PAYLOAD_BYTES then return nil end
    return payload
end

local decodeFields = {}

function Proto.Decode(payload)
    if type(payload) ~= "string" or payload == "" or #payload > Proto.MAX_PAYLOAD_BYTES then return nil end
    local n = 0
    for part in (payload .. "|"):gmatch("(.-)|") do
        n = n + 1
        decodeFields[n] = part
    end
    if n < 3 then return nil end
    local kind, version = decodeFields[1], tonumber(decodeFields[2])
    if version ~= Proto.VERSION then return nil end
    local guid = Unescape(decodeFields[3] or "")
    if guid == "" then return nil end
    if kind == "A" then
        if n < 9 then return nil end
        return {
            kind = "APPLY",
            partyGUID = guid,
            classFile = Unescape(decodeFields[4]),
            specID = tonumber(decodeFields[5]) or 0,
            roleMask = tonumber(decodeFields[6]) or 4,
            roles = Proto.DecodeRoles(decodeFields[6]),
            level = tonumber(decodeFields[7]) or 0,
            ilvl = tonumber(decodeFields[8]) or 0,
            note = Unescape(decodeFields[9]),
        }
    elseif kind == "C" then
        return { kind = "CANCEL", partyGUID = guid }
    elseif kind == "D" then
        return { kind = "DECLINED", partyGUID = guid }
    end
end

function Proto.NewBucket(burst, rate)
    return {
        burst = burst or Proto.BUCKET_BURST,
        rate = rate or Proto.BUCKET_RATE,
        tokens = burst or Proto.BUCKET_BURST,
        lastAt = 0,
    }
end

function Proto.TakeToken(bucket, now)
    now = tonumber(now) or 0
    if bucket.lastAt > 0 and now > bucket.lastAt then
        bucket.tokens = math.min(bucket.burst, bucket.tokens + (now - bucket.lastAt) * bucket.rate)
    end
    bucket.lastAt = now
    if bucket.tokens >= 1 then
        bucket.tokens = bucket.tokens - 1
        return true, 0
    end
    return false, (1 - bucket.tokens) / bucket.rate
end

function Proto.NewState()
    return {
        applications = {},
        applicants = {},
        applicantOrder = {},
        recentTargets = {},
        listingActive = false,
        listingGUID = nil,
        canManage = false,
        bucket = Proto.NewBucket(),
    }
end

function Proto.ActiveApplicationCount(state)
    local count = 0
    for _, app in pairs(state.applications) do
        if activeStatuses[app.status] then count = count + 1 end
    end
    return count
end

function Proto.RecordApply(state, entry, now)
    now = tonumber(now) or 0
    local guid = entry and entry.partyGUID
    if type(guid) ~= "string" or guid == "" then return false, "invalidAction" end
    local existing = state.applications[guid]
    if not (existing and activeStatuses[existing.status]) then
        if Proto.ActiveApplicationCount(state) >= Proto.MAX_APPLICATIONS then
            return false, "applicationLimit"
        end
    end
    local count, oldest = 0
    for _, app in pairs(state.applications) do
        count = count + 1
        if not activeStatuses[app.status] and (not oldest or app.appliedAt < oldest.appliedAt) then oldest = app end
    end
    if not existing and count >= 40 and oldest then state.applications[oldest.partyGUID] = nil end
    state.applications[guid] = {
        partyGUID = guid,
        resultID = entry.resultID,
        categoryID = entry.categoryID,
        activityID = entry.activityID,
        mapID = entry.mapID,
        activityName = entry.activityName or "",
        fullActivityName = entry.fullActivityName or "",
        name = entry.name or "",
        comment = entry.comment or "",
        leaderName = entry.leaderName,
        leaderKey = entry.leaderKey,
        leaderClass = entry.leaderClass,
        maxNumPlayers = entry.maxNumPlayers,
        numMembers = entry.numMembers,
        roleMask = Proto.EncodeRoles(entry.roles or entry.roleMask),
        note = entry.note or "",
        status = "applied",
        appliedAt = now,
        expiresAt = now + Proto.APPLICATION_TTL,
    }
    if entry.leaderKey then
        state.recentTargets[entry.leaderKey] = { partyGUID = guid, sentAt = now }
    end
    return true
end

function Proto.RecordCancel(state, partyGUID)
    local app = state.applications[partyGUID]
    if not app or not activeStatuses[app.status] then return nil end
    app.status = "cancelled"
    if app.leaderKey then state.recentTargets[app.leaderKey] = nil end
    return app
end

function Proto.HandleDeclined(state, senderKey, partyGUID)
    local app = state.applications[partyGUID]
    if not app or not activeStatuses[app.status] then return false end
    if senderKey and app.leaderKey and senderKey ~= app.leaderKey then return false end
    app.status = "declined"
    return true
end

function Proto.HandleInviteReceived(state, inviterKey)
    if not inviterKey then return nil end
    local matched
    for _, app in pairs(state.applications) do
        if app.status == "applied" and app.leaderKey == inviterKey and (not matched or app.appliedAt > matched.appliedAt) then
            matched = app
        end
    end
    if matched then matched.status = "invited" end
    return matched
end

function Proto.HandleTargetOffline(state, targetKey, now)
    local recent = targetKey and state.recentTargets[targetKey]
    if not recent then return false end
    now = tonumber(now) or 0
    state.recentTargets[targetKey] = nil
    if now - recent.sentAt > Proto.OFFLINE_WINDOW then return false end
    local app = state.applications[recent.partyGUID]
    if app and activeStatuses[app.status] then
        app.status = "offline"
        return true
    end
    return false
end

function Proto.HandleListingDelisted(state, partyGUID)
    local app = state.applications[partyGUID]
    if app and activeStatuses[app.status] then
        app.status = "declined_delisted"
        return true
    end
    return false
end

function Proto.PruneExpired(state, now)
    now = tonumber(now) or 0
    local changed = false
    for _, app in pairs(state.applications) do
        if activeStatuses[app.status] and app.expiresAt and now >= app.expiresAt then
            app.status = "timedout"
            changed = true
        end
    end
    for key, recent in pairs(state.recentTargets) do
        local app = state.applications[recent.partyGUID]
        if not app or not activeStatuses[app.status] or now - recent.sentAt > Proto.OFFLINE_WINDOW then state.recentTargets[key] = nil end
    end
    return changed
end

function Proto.SetListingState(state, active, canManage, listingGUID)
    local wasActive = state.listingActive
    local changedListing = active and listingGUID ~= state.listingGUID
    state.listingActive = active == true
    state.canManage = canManage == true
    state.listingGUID = active and listingGUID or nil
    if changedListing or not state.listingActive or not state.canManage then
        local had = #state.applicantOrder > 0
        state.applicants = {}
        state.applicantOrder = {}
        return had or wasActive ~= state.listingActive
    end
    return wasActive ~= state.listingActive
end

local function RemoveOrderKey(order, key)
    for index = 1, #order do
        if order[index] == key then
            table.remove(order, index)
            return true
        end
    end
    return false
end

function Proto.ReceiveApply(state, senderKey, senderName, message, now)
    if not state.listingActive or not state.canManage then return false end
    if type(senderKey) ~= "string" or senderKey == "" or type(message) ~= "table" then return false end
    if state.listingGUID and message.partyGUID ~= state.listingGUID then return false end
    local existing = state.applicants[senderKey]
    if existing then
        existing.name = senderName or existing.name
        existing.partyGUID = message.partyGUID
        existing.classFile = message.classFile
        existing.specID = message.specID
        existing.roleMask = message.roleMask
        existing.roles = message.roles
        existing.level = message.level
        existing.ilvl = message.ilvl
        existing.note = message.note
        existing.receivedAt = now or existing.receivedAt
        existing.status = "pending"
        return true
    end
    while #state.applicantOrder >= Proto.MAX_APPLICANTS do
        local oldest = table.remove(state.applicantOrder, 1)
        if oldest then state.applicants[oldest] = nil end
    end
    state.applicants[senderKey] = {
        key = senderKey,
        name = senderName or senderKey,
        partyGUID = message.partyGUID,
        classFile = message.classFile,
        specID = message.specID,
        roleMask = message.roleMask,
        roles = message.roles,
        level = message.level,
        ilvl = message.ilvl,
        note = message.note,
        receivedAt = now or 0,
        status = "pending",
    }
    state.applicantOrder[#state.applicantOrder + 1] = senderKey
    return true
end

function Proto.ReceiveCancel(state, senderKey, partyGUID)
    local applicant = state.applicants[senderKey]
    if not applicant or applicant.partyGUID ~= partyGUID then return false end
    return Proto.RemoveApplicant(state, senderKey) ~= nil
end

function Proto.MarkApplicantInvited(state, applicantKey)
    local applicant = state.applicants[applicantKey]
    if not applicant then return nil end
    applicant.status = "invited"
    return applicant
end

function Proto.RemoveApplicant(state, applicantKey)
    local applicant = state.applicants[applicantKey]
    if not applicant then return nil end
    state.applicants[applicantKey] = nil
    RemoveOrderKey(state.applicantOrder, applicantKey)
    return applicant
end

function Proto.PruneJoinedRoster(state, rosterKeys)
    if type(rosterKeys) ~= "table" then return false end
    local changed = false
    for key in pairs(rosterKeys) do
        if state.applicants[key] then
            state.applicants[key] = nil
            RemoveOrderKey(state.applicantOrder, key)
            changed = true
        end
    end
    return changed
end
