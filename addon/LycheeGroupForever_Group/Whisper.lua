local _, G = ...
local A = _G.LycheeGroupForever
local C, I = A.Platform.Compat, A.Platform.Identity
local W = {}
G.Whisper = W

function W:ValidateTarget(id, guid, leader)
    if C.InChatLockdown() then return false, G:T("whisperRestricted") end
    id, guid, leader = C.CleanValue(id), C.CleanValue(guid), C.CleanValue(leader)
    if not G.Preferences.PositiveID(id) or type(guid) ~= "string" or guid == ""
        or type(leader) ~= "string" or leader == "" then return false, G:T("whisperStale") end
    local row = G.Results:GetRawResult(id)
    if not row or row.isDelisted or row.partyGUID ~= guid or row.leaderName ~= leader then return false, G:T("whisperStale") end

    local info = C.CleanValue(C_LFGList.GetSearchResultInfo(id))
    if type(info) ~= "table" or C.CleanValue(info.isDelisted) ~= false or C.CleanValue(info.hasSelf) ~= false
        or C.CleanValue(info.partyGUID) ~= guid or C.CleanValue(info.leaderName) ~= leader then
        return false, G:T("whisperStale")
    end
    local target = I.BuildWhisperTarget(leader)
    if not target then return false, G:T("whisperTarget") end
    return true, nil, row, target, info
end

function W:CanInviteResult(result)
    if type(result) ~= "table" or result.isLychee then return false end
    if (tonumber(C.CleanValue(result.numMembers)) or 0) ~= 1 then return false end
    if C.CleanValue(result.isDelisted) == true or C.CleanValue(result.hasSelf) == true then return false end
    local leader = C.CleanValue(result.leaderName)
    if type(leader) ~= "string" or leader == "" then return false end
    return C.CanInviteToGroup()
end

function W:Invite(id, guid, leader)
    if not C.CanInviteToGroup() then return false, G:T("invitePermission") end
    local ok, err, row, target, info = self:ValidateTarget(id, guid, leader)
    if not ok then return false, err end
    if row.isLychee or G.ApplyProtocol.IsLycheeBeacon(C.CleanValue(info.voiceMode), C.CleanValue(info.newPlayerFriendly), C.CleanValue(info.generalPlaystyle))
        or (tonumber(C.CleanValue(info.numMembers)) or 0) ~= 1 then return false, G:T("inviteSoloOnly") end
    if not C.InviteUnit(target) then return false, A:T("inviteFailed") end
    G.AutoWhisper:Solo(G.WhisperMonitor:Track(row, target))
    return true
end

function W:Send(id, guid, leader, message)
    local ok, err, row, target = self:ValidateTarget(id, guid, leader)
    if not ok then return false, err end
    local thread = G.WhisperMonitor:Track(row, target)
    message = C.CleanValue(message)
    if type(message) == "string" then
        message = message:match("^%s*(.-)%s*$")
        if message ~= "" then
            thread.sending = message
            local callOk, sent, reason = pcall(C.SendWhisper, target, message)
            if not callOk then return false, G:T("whisperUnavailable") end
            return sent, reason
        end
    end
    local callOk, sent, reason = pcall(C.SendTell, target)
    if not callOk then return false, G:T("whisperUnavailable") end
    return sent, reason
end

function W:ReportResult(id, guid, leader, kind)
    local ok, err = self:ValidateTarget(id, guid, leader)
    if not ok then return false, err end
    if not C.ReportResult(id, leader, kind) then return false, G:T("invalidAction") end
    return true
end
