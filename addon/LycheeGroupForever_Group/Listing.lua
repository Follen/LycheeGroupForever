local _, G = ...
local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local P, F, Proto = G.Preferences, G.FilterSort, G.ApplyProtocol
local L = {}
G.Listing = L

local pending, result, snapshot
local epoch = 0
local pendingRoles, pendingRolesPrev, pendingRolesAt
local failures = { publish = "publishFailed", update = "updateFailed", remove = "removeFailed" }
local timeout, pendingRolesTTL = 60, 2

local function PublicTable(value)
    value = C.CleanValue(value)
    if type(value) == "table" then return value end
end

local function CopyRoles(roles)
    roles = PublicTable(roles)
    if roles then
        return P.Roles({ tank = C.CleanValue(roles.tank), healer = C.CleanValue(roles.healer), dps = C.CleanValue(roles.dps) })
    end
end

local function RolesEqual(left, right)
    if not left or not right then return false end
    return left.tank == right.tank and left.healer == right.healer and left.dps == right.dps
end

local function ClearPendingRoles()
    pendingRoles, pendingRolesPrev, pendingRolesAt = nil, nil, nil
end

function L:GetRoles()
    local live = CopyRoles(C_LFGListRoles.GetRoles())
    if pendingRoles then
        if RolesEqual(live, pendingRoles) then
            ClearPendingRoles()
            return live
        end
        local now = type(GetTime) == "function" and GetTime() or 0
        if (pendingRolesPrev and live and not RolesEqual(live, pendingRolesPrev))
            or (pendingRolesAt and now - pendingRolesAt >= pendingRolesTTL) then
            ClearPendingRoles()
            return live or self:GetSavedRoles()
        end
        return CopyRoles(pendingRoles)
    end
    return live or self:GetSavedRoles()
end

function L:OnRoleUpdate()
    if not pendingRoles then return end
    local live = CopyRoles(C_LFGListRoles.GetRoles())
    if RolesEqual(live, pendingRoles) or (pendingRolesPrev and live and not RolesEqual(live, pendingRolesPrev)) then
        ClearPendingRoles()
    end
end

function L:GetSavedRoles()
    return CopyRoles(C_LFGListRoles.GetSavedRoles())
end

function L:SetRoles(roles)
    roles = CopyRoles(roles)
    if not roles or C.CleanValue(IsInGroup(LE_PARTY_CATEGORY_HOME)) ~= false then
        return false, G:T("rolesFailed")
    end
    local hadPending = pendingRoles ~= nil
    local before = CopyRoles(C_LFGListRoles.GetRoles())
    local ok, accepted = pcall(C_LFGListRoles.SetRoles, roles)
    if not ok or C.CleanValue(accepted) ~= true then return false, G:T("rolesFailed") end
    local after = CopyRoles(C_LFGListRoles.GetRoles())
    if not hadPending and RolesEqual(after, roles) then
        ClearPendingRoles()
    else
        pendingRoles = CopyRoles(roles)
        pendingRolesPrev = after or before
        pendingRolesAt = type(GetTime) == "function" and GetTime() or 0
    end
    return true
end

local function HasActiveEntry()
    return C.CleanValue(C_LFGList.HasActiveEntryInfo())
end

local function ReadEntry(replaced)
    local active = HasActiveEntry()
    if active == false then return end
    if active ~= true and not snapshot then return end
    local info = active == true and PublicTable(C_LFGList.GetActiveEntryInfo())
    if not info then
        local previous = not replaced and snapshot or {}
        return {
            active = true, partyGUID = previous.partyGUID, activityID = previous.activityID, activityIDs = previous.activityIDs or {},
            activityName = previous.activityName, categoryID = previous.categoryID,
        }
    end
    local ids = {}
    for _, activityID in ipairs(PublicTable(info.activityIDs) or {}) do
        activityID = C.CleanValue(activityID)
        if P.PositiveID(activityID) then ids[#ids + 1] = activityID end
    end
    local activity = G.Catalog:GetActivity(ids[1])
    local partyGUID = C.CleanValue(info.partyGUID)
    if type(partyGUID) ~= "string" or partyGUID == "" then partyGUID = not replaced and snapshot and snapshot.partyGUID or nil end
    return {
        partyGUID = partyGUID,
        active = true, activityID = ids[1], activityIDs = ids, activityName = activity and activity.name,
        categoryID = activity and activity.categoryID, name = C.CleanValue(info.name), comment = C.CleanValue(info.comment),
        duration = C.CleanValue(info.duration), newPlayerFriendly = C.CleanValue(info.newPlayerFriendly) == true,
        generalPlaystyle = C.CleanValue(info.generalPlaystyle), voiceMode = G.Voice:Normalize(info.voiceMode),
        beacon = Proto.IsLycheeBeacon(C.CleanValue(info.voiceMode), C.CleanValue(info.newPlayerFriendly), C.CleanValue(info.generalPlaystyle)),
    }
end

function L:Restore(mode, replaced)
    local previous = snapshot
    snapshot = ReadEntry(replaced)
    if not snapshot then return end
    local fresh = replaced or not previous or (previous.partyGUID and snapshot.partyGUID and previous.partyGUID ~= snapshot.partyGUID)
    if fresh then epoch = epoch + 1 end
    snapshot.listingEpoch = epoch
    snapshot.mode = mode or (not fresh and previous.mode)
        or (snapshot.beacon and "recruit" or "native")
    snapshot.lycheeBeacon = snapshot.mode == "recruit"
end

function L:GetView()
    return snapshot
end

function L:GetListing()
    return F.Copy(snapshot)
end

function L:IsActive()
    return snapshot ~= nil
end

function L:GetFloatingSummary()
    if not snapshot then return end
    local count = C.CleanValue(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME), 0)
    local applicants = G.Apply and G.Apply:GetPendingApplicantCount() or 0
    local unread = G.WhisperMonitor and G.WhisperMonitor:UnreadWithoutApplicant() or 0
    local total = applicants + unread
    local pill = G:T(snapshot.mode == "self" and "seeking" or snapshot.mode == "recruit" and "lycheeRecruit" or "recruiting")
    if applicants > 0 and unread > 0 then pill = A:T("listingApplicantsAndWhispers", applicants, unread)
    elseif unread > 0 then pill = A:T(unread == 1 and "listingOneWhisper" or "listingWhispers", unread)
    elseif applicants > 0 then pill = A:T(applicants == 1 and "listingOneApplicant" or "listingApplicants", applicants) end
    return {
        active = true, recruiting = true, count = total, attention = total > 0, waiting = total == 0,
        page = "create", pillText = pill,
        title = snapshot.activityName or G:T("recruiting"),
        detail = total > 0 and pill or (count > 0 and A:T("rosterCount", count) or A:T("group")),
    }
end

function L:CanManage()
    local grouped = C.CleanValue(IsInGroup(LE_PARTY_CATEGORY_HOME))
    if grouped == false or grouped == true and C.CleanValue(UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME)) == true then
        return true
    end
    return false, G:T("listingPermission")
end

local function CanAct()
    if pending then return false, G:T("listingPending") end
    if C.CleanValue(InCombatLockdown()) or not C.CanUsePremadeGroup() or not C.IsVanillaStyle() then
        return false, G:T("listingUnavailable")
    end
    return L:CanManage()
end

local function BuildPayload(data, current)
    data = PublicTable(data)
    if not data then return nil, G:T("invalidActivity") end
    local ids = C.CleanValue(data.activityIDs)
    local single = C.CleanValue(data.activityID)
    if ids == nil and single then
        ids = current and current.activityID == single and current.activityIDs or { single }
    elseif ids == nil and current then
        ids = current.activityIDs
    end
    ids = PublicTable(ids)
    local activity = ids and G.Catalog:GetActivity(ids[1])
    local category = activity and G.Catalog:GetCategory(activity.categoryID)
    local requestedCategory = C.CleanValue(data.categoryID)
    if not category or (requestedCategory and P.CategoryID(requestedCategory) ~= category.id) then
        return nil, G:T("invalidActivity")
    end
    local selected = G.Catalog:ResolveActivityIDs(category.id, ids)
    if #selected == 0 or #selected ~= #ids then return nil, G:T("invalidActivity") end
    if category.autoChooseActivity then selected = G.Catalog:GetFilteredActivityIDs(category.id) end
    if #selected == 0 then return nil, G:T("invalidActivity") end
    if #selected > Constants.LFGConstsExposed.GROUP_FINDER_MAX_ACTIVITY_CAPACITY then
        return nil, G:T("listingCapacity")
    end
    local party = C.CleanValue(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME), 0)
    for _, id in ipairs(selected) do
        local maximum = G.Catalog:GetActivity(id).maxNumPlayers
        if maximum and maximum > 0 and party >= maximum then return nil, G:T("listingPartyFull", maximum) end
    end

    local mode = C.CleanValue(data.mode) or (current and current.mode)
        or (C.CleanValue(data.lycheeBeacon) == false and "native" or "recruit")
    if current and current.mode ~= mode or mode == "self" and C.CleanValue(IsInGroup(LE_PARTY_CATEGORY_HOME)) ~= false
        or mode ~= "self" and mode ~= "recruit" and mode ~= "native" then return nil, G:T("listingPermission") end
    local useBeacon = mode == "recruit"
    local friendly = C.CleanValue(data.newPlayerFriendly)
    if useBeacon then
        friendly = Proto.BEACON_NEW_PLAYER_FRIENDLY
    elseif friendly == nil and current then
        friendly = current.newPlayerFriendly
    end
    local voice = C.CleanValue(data.voiceMode)
    if useBeacon then
        voice = Proto.BEACON_VOICE_MODE
    elseif voice == nil and current then
        voice = current.voiceMode
    elseif voice ~= nil and G.Voice:Normalize(voice) == nil then
        return nil, G:T("voiceUnavailable")
    end
    local playstyle = C.CleanValue(data.generalPlaystyle)
    if useBeacon then
        playstyle = Proto.BEACON_GENERAL_PLAYSTYLE
    elseif playstyle ~= nil and (type(playstyle) ~= "number" or playstyle < 0 or playstyle > 4 or playstyle % 1 ~= 0) then
        return nil, G:T("invalidActivity")
    end
    if mode == "self" then friendly, playstyle = false, nil end
    return {
        activityIDs = selected, newPlayerFriendly = friendly == true,
        generalPlaystyle = not current and playstyle or nil, voiceMode = voice,
    }, nil, useBeacon, mode
end

local function Finish(request, status)
    if pending ~= request then return end
    pending = nil
    if request.timer then request.timer:Cancel() end
    L:Restore(status == "confirmed" and request.mode or nil, request.kind == "publish")
    if G.Apply then G.Apply:SyncListing() end
    if G.WhisperMonitor then G.WhisperMonitor:SyncListing() end
    local errorKey = request.roleError and "rolesFailed" or nil
    if status == "failed" or (request.kind == "remove" and snapshot) or (request.kind ~= "remove" and not snapshot) then
        errorKey = failures[request.kind]
    elseif status == "timeout" and request.kind == "update" then
        errorKey = "listingUpdateTimeout"
    end
    result = { kind = request.kind, errorKey = errorKey }
    G.Game:RefreshSubscriptions()
    G:Notify("listing")
end

local function Submit(kind, operation, data, current)
    local payload, message, useBeacon, mode
    if kind ~= "remove" then
        payload, message, useBeacon, mode = BuildPayload(data, current)
        if not payload then return false, message end
    end
    local ready, previous = true, nil
    if not useBeacon then
        ready, previous = G.Voice:Prepare(payload and payload.voiceMode)
        if not ready then return false, previous end
    end

    local request = { kind = kind, mode = mode }
    result, pending = nil, request
    G.Game:RefreshSubscriptions()
    local ok, accepted
    if payload then ok, accepted = pcall(operation, payload) else ok, accepted = pcall(operation) end
    accepted = C.CleanValue(accepted)
    if not ok or (payload and accepted ~= true) or accepted == false or request.status == "failed" then
        G.Voice:Restore(previous)
        Finish(request, "failed")
        return false, G:T(failures[kind])
    end

    local roles = payload and PublicTable(data.roles)
    if roles and C.CleanValue(IsInGroup(LE_PARTY_CATEGORY_HOME)) == false then
        request.roleError = not L:SetRoles(roles)
    end
    request.accepted = true
    if request.status then
        Finish(request, request.status)
    else
        request.timer = C_Timer.NewTimer(timeout, function() Finish(request, "timeout") end)
        G:Notify("listing")
    end
    return true
end

function L:Publish(data)
    local allowed, reason = CanAct()
    if not allowed then return false, reason end
    if HasActiveEntry() ~= false then return false, G:T("publishFailed") end
    return Submit("publish", C_LFGList.CreateListing, data)
end

function L:Update(data)
    local allowed, reason = CanAct()
    if not allowed then return false, reason end
    local current = ReadEntry()
    if current then current.mode = snapshot and snapshot.mode or "native" end
    if not current then return false, G:T("noActiveListing") end
    return Submit("update", C_LFGList.UpdateListing, data, current)
end

function L:RemoveListing()
    local allowed, reason = CanAct()
    if not allowed then return false, reason end
    if HasActiveEntry() ~= true then return false, G:T("noActiveListing") end
    return Submit("remove", C_LFGList.RemoveListing)
end

function L:IsPending()
    return pending ~= nil, pending and pending.kind
end

function L:ConsumeResult()
    local last = result
    result = nil
    if last then return { kind = last.kind, error = last.errorKey and G:T(last.errorKey) } end
end

function L:OnEntryUpdate(created)
    if not pending then
        self:Restore(nil, C.CleanValue(created) == true)
        if G.Apply then G.Apply:SyncListing() end
        if G.WhisperMonitor then G.WhisperMonitor:SyncListing() end
        G.Game:RefreshSubscriptions()
        G:Notify("listing")
        return
    end
    local active = HasActiveEntry()
    if (pending.kind == "publish" and active == true)
        or (pending.kind == "update" and active == true and C.CleanValue(created) ~= true)
        or (pending.kind == "remove" and active == false) then
        pending.status = "confirmed"
        if pending.accepted then Finish(pending, "confirmed") end
    end
end

function L:OnCreationFailed()
    if not pending then return end
    pending.status = "failed"
    if pending.accepted then Finish(pending, "failed") end
end

function L:OnEntryExpired(reasonKey)
    if pending then
        pending.status = "failed"
        if pending.accepted then Finish(pending, "failed") end
        return
    end
    self:Restore()
    if not snapshot then
        result = { kind = "expired", errorKey = reasonKey or "listingExpired" }
    end
    if G.Apply then G.Apply:SyncListing() end
    if G.WhisperMonitor then G.WhisperMonitor:SyncListing() end
    G.Game:RefreshSubscriptions()
    G:Notify("listing")
end
