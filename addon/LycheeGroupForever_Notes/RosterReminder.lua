local _, private = ...
local A = _G.LycheeGroupForever
local E, P = A.Events, A.Platform
local C, I, R = P.Compat, P.Identity, P.Roster
local Records, Text = private.Records, private.Text
local Reminder = {}
private.RosterReminder = Reminder

local frame, subscription
local partyNotified, inviteNotified = {}, {}
local ratings = { positive = "recommended", caution = "blocked" }

local function Show(record, label)
    local mode = A:GetSetting("reminders")
    if mode ~= "all" and ratings[mode] ~= record.rating then return false end
    local note = record.note:gsub("[%c]+", " "):gsub("|", "||")
    A:Print(Text(label, record.displayName, Text(record.rating), note ~= "" and note or Text("noNote")))
    return true
end

local function OnRosterChanged(members, authority)
    local current = {}
    if authority.isGrouped and A:GetSetting("notesRemindOnParty") ~= false then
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
    if not subscription or A:GetSetting("notesRemindOnInvite") == false then return end
    local record = FindInviter(displayName, inviterGUID)
    if record and not inviteNotified[record.key] and Show(record, "inviteReceived") then
        inviteNotified[record.key] = true
    end
end

function Reminder.Sync()
    local enabled = A:GetSetting("notesEnabled") and A:GetSetting("notesHasRecords")
        and A:GetSetting("reminders") ~= "off"
        and (A:GetSetting("notesRemindOnInvite") ~= false or A:GetSetting("notesRemindOnParty") ~= false)
    if enabled then
        if not subscription then
            if not frame then
                frame = CreateFrame("Frame")
                frame:SetScript("OnEvent", function(_, _, ...) Reminder.OnPartyInviteRequest(...) end)
            end
            frame:RegisterEvent("PARTY_INVITE_REQUEST")
            subscription = E:On(E.ROSTER_CHANGED, OnRosterChanged, Reminder)
            R:Acquire(Reminder)
        end
        OnRosterChanged(R:Get(), R:GetAuthority())
    elseif subscription then
        frame:UnregisterEvent("PARTY_INVITE_REQUEST")
        E:Off(subscription)
        subscription = nil
        R:Release(Reminder)
        partyNotified = {}
    end
end
