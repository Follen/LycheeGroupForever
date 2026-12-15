local _, private = ...
local A = _G.LycheeGroupForever
local E, P = A.Events, A.Platform
local C, I, R = P.Compat, P.Identity, P.Roster
local Records, Text = private.Records, private.Text
local Reminder = {}
private.RosterReminder = Reminder

for _, path in ipairs({ "settings.notesRemindOnInvite", "settings.notesRemindOnParty" }) do
    if not A.Configuration.definitions[path] then
        assert(A.Configuration:RegisterDefinitions({ [path] = { default = true } }))
    end
end

local frame, subscription, invitesEnabled
local partyNotified = {}
local inviteNotified, inviteExpires
local inviteDedupSeconds = 3

local function Show(record, label)
    if A:GetSetting("reminders") == "off" then return false end
    local note = record.note:gsub("[%c]+", " "):gsub("|", "||")
    A:Print(Text(label, record.displayName, note ~= "" and note or Text("noNote")))
    return true
end

local function OnRosterChanged(members, authority)
    local current = {}
    if authority.isGrouped then
        for _, member in ipairs(members) do
            if not member.isSelf then
                local record = Records.FindByGUID(member.guid) or Records.Find(member.nameKey or member.identity)
                if record then
                    current[record.key] = current[record.key] or partyNotified[record.key] or Show(record, "rosterHit")
                end
            end
        end
    end
    partyNotified = current
end

local function FindInviter(displayName, guid)
    guid = C.CleanValue(guid)
    local record = Records.FindByGUID(guid)
    if record then return record end
    local name, realm = private.PlayerInfo.GetGUIDName(guid)
    local guidKey = I.CanonicalKey(name)
    if guidKey then return Records.Find(guidKey) end
    local eventKey = I.CanonicalKey(displayName)
    if eventKey then return Records.Find(eventKey) end
    if name and I.IsRegionalUniqueNames() then return Records.Find(name, realm) end
end

function Reminder.OnPartyInviteRequest(displayName, _, _, _, _, _, _, inviterGUID)
    if not invitesEnabled then return end
    local record = FindInviter(displayName, inviterGUID)
    if not record then return end
    local now = time()
    if inviteNotified == record.key and now < inviteExpires then return end
    if Show(record, "inviteReceived") then
        inviteNotified, inviteExpires = record.key, now + inviteDedupSeconds
    end
end

local function OnInviteEvent(_, event, ...)
    if event == "PARTY_INVITE_REQUEST" then return Reminder.OnPartyInviteRequest(...) end
    inviteNotified, inviteExpires = nil, nil
end

function Reminder.Sync()
    local enabled = A:GetSetting("notesEnabled") and A:GetSetting("notesHasRecords")
        and A:GetSetting("reminders") ~= "off"
    local inviteReminder = enabled and A:GetSetting("notesRemindOnInvite") ~= false
    local rosterReminder = enabled and A:GetSetting("notesRemindOnParty") ~= false
    if inviteReminder and not invitesEnabled then
        if not frame then
            frame = CreateFrame("Frame")
            frame:SetScript("OnEvent", OnInviteEvent)
        end
        frame:RegisterEvent("PARTY_INVITE_REQUEST")
        frame:RegisterEvent("PARTY_INVITE_CANCEL")
        frame:RegisterEvent("GROUP_JOINED")
        invitesEnabled = true
    elseif not inviteReminder and invitesEnabled then
        frame:UnregisterEvent("PARTY_INVITE_REQUEST")
        frame:UnregisterEvent("PARTY_INVITE_CANCEL")
        frame:UnregisterEvent("GROUP_JOINED")
        invitesEnabled, inviteNotified, inviteExpires = nil, nil, nil
    end
    if rosterReminder then
        if not subscription then
            subscription = E:On(E.ROSTER_CHANGED, OnRosterChanged, Reminder)
            R:Acquire(Reminder)
        end
        OnRosterChanged(R:Get(), R:GetAuthority())
    elseif subscription then
        E:Off(subscription)
        subscription = nil
        R:Release(Reminder)
        partyNotified = {}
    end
end
