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
    if not row or row.partyGUID ~= guid or row.leaderName ~= leader then return false, G:T("whisperStale") end

    local info = C.CleanValue(C_LFGList.GetSearchResultInfo(id))
    if type(info) ~= "table" or C.CleanValue(info.isDelisted) ~= false or C.CleanValue(info.hasSelf) ~= false
        or C.CleanValue(info.partyGUID) ~= guid or C.CleanValue(info.leaderName) ~= leader then
        return false, G:T("whisperStale")
    end
    local target = I.BuildWhisperTarget(leader)
    if not target then return false, G:T("whisperTarget") end
    return true, nil, row, target
end

function W:Send(id, guid, leader)
    local ok, err, _, target = self:ValidateTarget(id, guid, leader)
    if not ok then return false, err end
    local callOk, sent, reason = pcall(C.SendTell, target)
    if not callOk then return false, G:T("whisperUnavailable") end
    return sent, reason
end
