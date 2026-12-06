local _, G = ...
local A = _G.LycheeGroupForever
local C, I, roster = A.Platform.Compat, A.Platform.Identity, A.Platform.Roster
local Inbox = G.WhisperInbox
local state = Inbox.NewState()
local Monitor = {}
G.WhisperMonitor = Monitor

local function Notify(changed)
    if changed then G:Notify("whispers") end
    return changed
end

function Monitor:IsActive()
    return state.listingActive and state.canManage
end

function Monitor:SyncListing()
    local active = G.Listing:IsActive()
    if Inbox.SetListingState(state, active, active and G.Listing:CanManage()) then
        G.Game:RefreshSubscriptions()
        Notify(true)
    end
end

function Monitor:Initialize()
    self:SyncListing()
end

function Monitor:OnWhisperIncoming(text, sender, _, _, _, specialFlags, _, _, _, _, _, guid)
    if not self:IsActive() or C.InChatLockdown() then return end
    specialFlags = C.CleanValue(specialFlags, "")
    if specialFlags == "GM" or specialFlags == "DEV" then return end
    text, sender, guid = C.CleanValue(text), C.CleanValue(sender), C.CleanValue(guid)
    if type(text) ~= "string" or text == "" then return end
    local key = I.CanonicalKey(sender)
    if not key or I.IsPlayerMe(sender) or G.Apply:HasApplicant(key) then return end
    for _, member in ipairs(roster:Get()) do
        if member.nameKey == key then return end
    end
    local target = I.BuildWhisperTarget(sender)
    if not target then return end
    local class = C.GetPlayerClassByGUID(guid)
    if not class and not (state.byKey[key] and state.byKey[key].classFile) then
        for id in pairs(G.Results:GetIDsForNote(key)) do
            local row = G.Results:GetRawResult(id)
            if row and row.leaderClass then class = row.leaderClass; break end
        end
    end
    Notify(Inbox.ReceiveIncoming(state, {
        key = key, name = key, whisperTarget = target, text = text, guid = guid, classFile = class,
    }, GetTime()))
end

function Monitor:OnWhisperOutgoing(text, target)
    if not self:IsActive() or C.InChatLockdown() then return end
    text, target = C.CleanValue(text), C.CleanValue(target)
    if type(text) == "string" and text ~= "" then
        Notify(Inbox.RecordOutgoing(state, I.CanonicalKey(target), text, GetTime()))
    end
end

function Monitor:OnRosterChanged()
    self:SyncListing()
    if not self:IsActive() or #state.order == 0 then return end
    local keys = {}
    for _, member in ipairs(roster:Get()) do
        if member.nameKey then keys[member.nameKey] = true end
    end
    Notify(Inbox.SyncRoster(state, keys))
end

function Monitor:InviteSender(key)
    if not self:IsActive() or not G.Listing:CanManage() then return false, G:T("listingPermission") end
    local entry = state.byKey[key]
    if not entry or entry.status == "joined" or entry.status == "invited"
        or not C.InviteUnit(entry.whisperTarget) then return false, A:T("inviteFailed") end
    Notify(Inbox.MarkInvited(state, key))
    return true
end

function Monitor:ReplySender(key, text)
    if not self:IsActive() or not G.Listing:CanManage() then return false, G:T("listingPermission") end
    local entry = state.byKey[key]
    text = C.CleanValue(text)
    if not entry or type(text) ~= "string" then return false, A:T("whisperUnavailable") end
    local ok, err = C.SendWhisper(entry.whisperTarget, text:match("^%s*(.-)%s*$"))
    if ok then Notify(Inbox.MarkRead(state, key)) end
    return ok, err
end

function Monitor:MarkRead(key)
    if key == nil then return Notify(Inbox.MarkAllRead(state)) end
    return Notify(Inbox.MarkRead(state, key))
end

function Monitor:DismissSender(key) return Notify(Inbox.RemoveSender(state, key)) end
function Monitor:Clear() return Notify(Inbox.Clear(state)) end
function Monitor:GetCounts() return Inbox.GetCounts(state) end

local badgeTypes = { recommended = "positive", blocked = "caution" }
local noDecorators = {}

function Monitor:GetEntries(filterMode)
    local entries = Inbox.GetEntries(state, filterMode)
    for _, entry in ipairs(entries) do
        entry.noteType, entry.noteReason = nil, nil
        for _, descriptor in ipairs(G.playerDecorators or noDecorators) do
            local ok, data = pcall(descriptor.decorate, entry.key)
            if ok and type(C.CleanValue(data)) == "table" then
                local badge = C.CleanValue(data.badge)
                entry.noteType = C.CleanValue(data.noteType) or (type(badge) == "table" and badgeTypes[C.CleanValue(badge.id)]) or entry.noteType
                entry.noteReason = C.CleanValue(data.noteReason) or C.CleanValue(data.summary) or entry.noteReason
            end
        end
    end
    return entries
end
