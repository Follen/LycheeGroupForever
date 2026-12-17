local _, G = ...
local A = _G.LycheeGroupForever
local C, I, W, E = A.Platform.Compat, A.Platform.Identity, A.Platform.WorldData, A.Events
local Proto = G.ApplyProtocol
local App = {}
G.Apply = App

local state = Proto.NewState()
local pendingInvite, listingEpoch
local outbound = {}
local flushTimer, pruneTimer, initialized, notFoundPattern

local function SingleApplicantRole(roles)
    if type(roles) ~= "table" then return nil end
    local picked
    if roles.tank then picked = "TANK" end
    if roles.healer then
        if picked then return nil end
        picked = "HEALER"
    end
    if roles.dps then
        if picked then return nil end
        picked = "DAMAGER"
    end
    return picked
end

local function BuildNotFoundPattern()
    if notFoundPattern ~= nil then return notFoundPattern end
    local fmt = type(_G.ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and _G.ERR_CHAT_PLAYER_NOT_FOUND_S or nil
    if not fmt or fmt == "" then
        notFoundPattern = false
        return false
    end
    local escaped = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    notFoundPattern = "^" .. escaped:gsub("%%%%s", "(.+)") .. "$"
    return notFoundPattern
end

local function CancelFlush()
    if flushTimer then
        flushTimer:Cancel()
        flushTimer = nil
    end
end

local function CancelPrune()
    if pruneTimer then
        pruneTimer:Cancel()
        pruneTimer = nil
    end
end

local function Prune(now)
    local changed = Proto.PruneExpired(state, now)
    if pendingInvite and not App:CanAcceptInvite(pendingInvite.partyGUID) then
        local app = state.applications[pendingInvite.partyGUID]
        if app and app.status == "invited" then app.status = "applied" end
        pendingInvite, changed = nil, true
    end
    if changed then
        if Proto.ActiveApplicationCount(state) == 0 then CancelPrune() end
        G.Game:RefreshSubscriptions()
        G:Notify("applications")
    end
end

local function SchedulePrune()
    if pruneTimer or Proto.ActiveApplicationCount(state) == 0 then return end
    pruneTimer = C_Timer.NewTimer(15, function()
        pruneTimer = nil
        Prune(GetTime())
        SchedulePrune()
    end)
end

local function FlushOutbound()
    CancelFlush()
    local now = GetTime()
    while #outbound > 0 do
        local ok, wait = Proto.TakeToken(state.bucket, now)
        if not ok then
            flushTimer = C_Timer.NewTimer(math.max(0.1, wait), FlushOutbound)
            return
        end
        local item = table.remove(outbound, 1)
        if item then
            C.SendAddonWhisper(Proto.PREFIX, item.payload, item.target)
        end
    end
end

local function EnqueueOutbound(target, payload)
    if type(target) ~= "string" or target == "" or type(payload) ~= "string" or payload == "" then return false end
    for index = 1, #outbound do
        if outbound[index].target == target and outbound[index].payload == payload then return true end
    end
    if #outbound >= 32 then table.remove(outbound, 1) end
    outbound[#outbound + 1] = { target = target, payload = payload }
    FlushOutbound()
    return true
end

function App:Initialize()
    if initialized then return end
    initialized = true
    C.RegisterAddonPrefix(Proto.PREFIX)
    self:SyncListing()
end

function App:SyncListing()
    local listing = G.Listing:GetView()
    local active = listing ~= nil and listing.active == true and listing.mode == "recruit"
    if listing and listingEpoch ~= listing.listingEpoch then
        Proto.SetListingState(state, false, false)
        listingEpoch = listing.listingEpoch
    end
    local canManage = active and G.Listing:CanManage() == true
    if Proto.SetListingState(state, active, canManage, listing and listing.partyGUID) then
        G:Notify("applicants")
        if A.Floating and A.Floating.initialized then A.Floating:Update() end
    end
    G.Game:RefreshSubscriptions()
end

function App:NeedsEvents()
    if pendingInvite and not self:HasActiveApplications() then pendingInvite = nil end
    if Proto.ActiveApplicationCount(state) == 0 then
        for key in pairs(state.recentTargets) do state.recentTargets[key] = nil end
    end
    return state.listingActive or Proto.ActiveApplicationCount(state) > 0
end

function App:HasActiveListing()
    return state.listingActive and state.canManage
end

function App:HasActiveApplications()
    return Proto.ActiveApplicationCount(state) > 0
end

function App:GetActiveApplicationCount()
    return Proto.ActiveApplicationCount(state)
end

function App:GetApplicantCount()
    return #state.applicantOrder
end

function App:HasApplicant(key)
    return state.applicants[C.CleanValue(key)] ~= nil
end

function App:GetPendingApplicantCount()
    local count = 0
    for _, entry in pairs(state.applicants) do
        if entry.status == "pending" then count = count + 1 end
    end
    return count
end

function App:ApplyToResult(id, guid, leader, roles, note)
    local ok, err, row, target, info = G.Whisper:ValidateTarget(id, guid, leader)
    if not ok then return false, err end
    if not row.isLychee or not Proto.IsLycheeBeacon(C.CleanValue(info.voiceMode),
        C.CleanValue(info.newPlayerFriendly), C.CleanValue(info.generalPlaystyle)) then
        return false, G:T("applyFailed")
    end
    local _, classFile = UnitClass("player")
    classFile = C.CleanValue(classFile) or ""
    local specID = W.GetPlayerSpec() or 0
    local level = C.CleanValue(UnitLevel("player"), 0)
    local ilvl = W.GetPlayerItemLevel()
    local payload = Proto.EncodeApply(guid, classFile, specID, roles, level, ilvl, note)
    if not payload then return false, G:T("applyFailed") end

    local now = GetTime()
    local leaderKey = I.CanonicalKey(leader)
    Prune(now)
    local previous, recent = state.applications[guid], state.recentTargets[leaderKey]
    local recorded, reason = Proto.RecordApply(state, {
        partyGUID = guid,
        resultID = id,
        categoryID = row.categoryID,
        activityID = row.activityID,
        mapID = row.mapID,
        activityName = row.activityName,
        fullActivityName = row.fullActivityName,
        name = row.name,
        comment = row.comment,
        leaderName = leader,
        leaderKey = leaderKey,
        leaderClass = row.leaderClass,
        maxNumPlayers = row.maxNumPlayers,
        numMembers = row.numMembers,
        roles = roles,
        note = note,
    }, now)
    if not recorded then return false, A:T(reason or "applyFailed") end
    local sent, code
    if Proto.TakeToken(state.bucket, now) then
        sent, code = C.SendAddonWhisper(Proto.PREFIX, payload, target)
    end
    if not sent then
        state.applications[guid] = previous
        if leaderKey then state.recentTargets[leaderKey] = recent end
        if code == 12 then return false, A:T("offline") end
        if code == 11 then return false, A:T("chatLocked") end
        return false, G:T("applyFailed")
    end
    G.WhisperMonitor:Track(row, target)
    SchedulePrune()
    G.Game:RefreshSubscriptions()
    G:Notify("applications")
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    return true
end

function App:CancelApplication(partyGUID)
    local app = Proto.RecordCancel(state, C.CleanValue(partyGUID))
    if not app then return false, A:T("cancelFailed") end
    local target = I.BuildWhisperTarget(app.leaderName)
    local payload = Proto.EncodeCancel(app.partyGUID)
    if target and payload then EnqueueOutbound(target, payload) end
    if Proto.ActiveApplicationCount(state) == 0 then CancelPrune() end
    G.Game:RefreshSubscriptions()
    G:Notify("applications")
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    return true
end

function App:InviteApplicant(applicantKey)
    if not self:HasActiveListing() then return false, G:T("listingPermission") end
    local applicant = state.applicants[C.CleanValue(applicantKey)]
    if not applicant then return false, A:T("inviteFailed") end
    local target = I.BuildWhisperTarget(applicant.name)
    if not target or not C.InviteUnit(target) then return false, A:T("inviteFailed") end
    G.AutoWhisper:Cancel(applicant.key)
    Proto.MarkApplicantInvited(state, applicant.key)
    G:Notify("applicants")
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    return true
end

function App:DeclineApplicant(applicantKey)
    if not self:HasActiveListing() then return false, G:T("listingPermission") end
    local applicant = Proto.RemoveApplicant(state, C.CleanValue(applicantKey))
    if not applicant then return false, A:T("declineApplicantFailed") end
    local target = I.BuildWhisperTarget(applicant.name)
    G.AutoWhisper:Cancel(applicant.key)
    local payload = Proto.EncodeDecline(applicant.partyGUID)
    if target and payload then EnqueueOutbound(target, payload) end
    G:Notify("applicants")
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    return true
end

function App:OnAddonMessage(prefix, payload, channel, sender)
    if C.CleanValue(prefix) ~= Proto.PREFIX or C.CleanValue(channel) ~= "WHISPER" then return end
    payload, sender = C.CleanValue(payload), C.CleanValue(sender)
    local message = Proto.Decode(payload)
    if not message then return end
    local senderKey = I.CanonicalKey(sender)
    if not senderKey then return end
    if message.kind == "APPLY" then
        if Proto.ReceiveApply(state, senderKey, sender, message, GetTime()) then
            G.AutoWhisper:Incoming(senderKey)
            G:Notify("applicants")
            if A.Floating and A.Floating.initialized then A.Floating:Update() end
        end
    elseif message.kind == "CANCEL" then
        if Proto.ReceiveCancel(state, senderKey, message.partyGUID) then
            G.AutoWhisper:Cancel(senderKey)
            G:Notify("applicants")
            if A.Floating and A.Floating.initialized then A.Floating:Update() end
        end
    elseif message.kind == "DECLINED" then
        if Proto.HandleDeclined(state, senderKey, message.partyGUID) then
            if Proto.ActiveApplicationCount(state) == 0 then CancelPrune() end
            G.Game:RefreshSubscriptions()
            G:Notify("applications")
            if A.Floating and A.Floating.initialized then A.Floating:Update() end
        end
    end
end

function App:CanAcceptInvite(guid)
    local app = state.applications[guid]
    return pendingInvite ~= nil and pendingInvite.partyGUID == guid and app ~= nil
        and app.status == "invited" and app.leaderKey == pendingInvite.leaderKey
        and GetTime() < app.expiresAt and GetTime() - pendingInvite.receivedAt < 60
end

function App:DeclineApplicationInvite(guid)
    if not self:CanAcceptInvite(guid) then return false end
    local current = pendingInvite
    pendingInvite = nil
    if not C.DeclineGroupInvite() then pendingInvite = current; return false end
    return self:CancelApplication(guid)
end

function App:AcceptApplicationInvite(guid)
    if not self:CanAcceptInvite(guid) then return false end
    local current = pendingInvite
    pendingInvite = nil
    if not C.AcceptGroupInvite() then pendingInvite = current; return false end
    G:Notify("applications")
    return true
end

function App:ClearInvite(joined)
    local app = pendingInvite and state.applications[pendingInvite.partyGUID]
    pendingInvite = nil
    if app and app.status == "invited" then app.status = "applied" end
    if joined then
        G.AutoWhisper:CancelAll()
        for guid in pairs(state.applications) do Proto.RecordCancel(state, guid) end
        CancelPrune()
        G.Game:RefreshSubscriptions()
    end
    if app or joined then G:Notify("applications") end
end

function App:OnPartyInviteRequest(inviterName, _, _, _, _, _, _, inviterGUID)
    self:ClearInvite()
    local key = I.CanonicalKey(C.CleanValue(inviterName))
    Prune(GetTime())
    local matched = Proto.HandleInviteReceived(state, key)
    if not matched then return end
    pendingInvite = { leaderKey = key, inviterGUID = C.CleanValue(inviterGUID), partyGUID = matched.partyGUID, receivedAt = GetTime() }
    G:Notify("applications")
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    if A:GetSetting("autoAcceptInvite") then self:AcceptApplicationInvite(matched.partyGUID) end
end

function App:OnSystemMessage(text)
    text = C.CleanValue(text)
    if type(text) ~= "string" or not next(state.recentTargets) then return end
    local pattern = BuildNotFoundPattern()
    if not pattern then return end
    local name = text:match(pattern)
    local key = name and I.CanonicalKey(name)
    if key and Proto.HandleTargetOffline(state, key, GetTime()) then
        if Proto.ActiveApplicationCount(state) == 0 then CancelPrune() end
        G.Game:RefreshSubscriptions()
        G:Notify("applications")
        if A.Floating and A.Floating.initialized then A.Floating:Update() end
    end
end

function App:OnListingDelisted(partyGUID)
    partyGUID = C.CleanValue(partyGUID)
    if partyGUID and Proto.HandleListingDelisted(state, partyGUID) then
        if Proto.ActiveApplicationCount(state) == 0 then CancelPrune() end
        G.Game:RefreshSubscriptions()
        G:Notify("applications")
        if A.Floating and A.Floating.initialized then A.Floating:Update() end
    end
end

function App:OnRosterChanged()
    if not state.listingActive then return end
    if state.canManage ~= G.Listing:CanManage() then
        self:SyncListing()
    end
    if not state.canManage then return end
    local members = G.Roster:Get()
    local keys = {}
    for _, member in ipairs(members) do
        if member.nameKey then
            keys[member.nameKey] = true
            local applicant = state.applicants[member.nameKey]
            if applicant and applicant.status == "invited" and not member.isSelf and member.unit
                and (not member.role or member.role == "NONE") then
                local desired = SingleApplicantRole(applicant.roles)
                if desired then C.SetUnitRole(member.unit, desired) end
            end
        end
    end
    if Proto.PruneJoinedRoster(state, keys) then
        G:Notify("applicants")
        if A.Floating and A.Floating.initialized then A.Floating:Update() end
    end
end

function App:GetApplicantIndex()
    return state.applicants, state.applicantOrder
end

function App:GetApplicationIndex()
    return state.applications
end

function App:GetApplicationForGUID(partyGUID)
    return partyGUID and state.applications[partyGUID] or nil
end

function App:GetApplications(categoryID)
    Prune(GetTime())
    local list = {}
    for _, app in pairs(state.applications) do
        if not categoryID or app.categoryID == categoryID then
            list[#list + 1] = app
        end
    end
    table.sort(list, function(a, b) return (a.appliedAt or 0) > (b.appliedAt or 0) end)
    return list
end

function App:GetApplicants()
    local list = {}
    for _, key in ipairs(state.applicantOrder) do
        local entry = state.applicants[key]
        if entry then list[#list + 1] = entry end
    end
    return list
end

local activeView = {}
local function Newer(a, b) return a.appliedAt > b.appliedAt end
function App:ActiveView()
    local count = 0
    for _, app in pairs(state.applications) do
        if app.status == "applied" or app.status == "invited" then
            count = count + 1
            activeView[count] = app
        end
    end
    for i = #activeView, count + 1, -1 do activeView[i] = nil end
    table.sort(activeView, Newer)
    return activeView
end

function App:GetFloatingSummary()
    local apps = self:ActiveView()
    local active = 0
    local invitedApp, firstApp
    for _, app in ipairs(apps) do
        if app.status == "applied" or app.status == "invited" then
            active = active + 1
            if not firstApp then firstApp = app end
            if app.status == "invited" and not invitedApp then invitedApp = app end
        end
    end
    if active <= 0 then return end
    local focus = invitedApp or firstApp
    local actName = (focus.activityName and focus.activityName ~= "") and focus.activityName or A:T("applications")
    local detail = focus.leaderName and (actName .. " · " .. focus.leaderName) or actName
    if active > 1 then detail = detail .. " (+" .. (active - 1) .. ")" end
    local zh = A:GetLocale() ~= "enUS"
    return {
        active = true,
        count = active,
        attention = invitedApp ~= nil,
        waiting = invitedApp == nil,
        page = "find",
        pillText = invitedApp and A:T("invited") or (zh and ("申请%d个"):format(active) or ("Applied: %d"):format(active)),
        title = invitedApp and A:T("invited") or (A:T("applications") .. " " .. active .. " / " .. Proto.MAX_APPLICATIONS),
        detail = detail,
    }
end

function App:ResetForTests()
    CancelFlush()
    CancelPrune()
    outbound = {}
    pendingInvite, listingEpoch = nil, nil
    state = Proto.NewState()
end
