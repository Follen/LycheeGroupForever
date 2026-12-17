local _, G = ...
local A = _G.LycheeGroupForever
local C, I, roster = A.Platform.Compat, A.Platform.Identity, A.Platform.Roster
local Inbox = G.WhisperInbox
local state, contacts = Inbox.NewState(), Inbox.NewState()
Inbox.SetListingState(contacts, true, true)
local incoming, rosterKeys = {}, {}
local revision = 0
local Monitor = {}
G.WhisperMonitor = Monitor

local function Notify(changed)
    if changed then revision = revision + 1; G:Notify("whispers") end
    return changed
end

function Monitor:Invalidate()
    revision = revision + 1
end

function Monitor:IsActive()
    return state.listingActive and state.canManage
end

function Monitor:SyncListing()
    local listing = G.Listing:GetView()
    local active = listing ~= nil
    local replaced = listing and state.epoch ~= listing.listingEpoch
    if replaced then Inbox.Clear(state); state.epoch = listing.listingEpoch end
    if Inbox.SetListingState(state, active, active and G.Listing:CanManage()) or replaced then
        G.AutoWhisper:CancelAll()
        G.Game:RefreshSubscriptions()
        Notify(true)
    end
end

function Monitor:Initialize()
    self:SyncListing()
end

local function UpdateContactClass(entry, classFile)
    classFile = classFile or entry.classFile
    if not classFile and A:GetSetting("notesEnabled") then
        local notes = A.Registry:GetService("notes")
        local record = notes and notes:Find(entry.key)
        classFile = record and record.classFile
    end
    if not classFile then return end
    entry.classFile = classFile
    for _, app in pairs(G.Apply:GetApplicationIndex()) do
        if app.leaderKey == entry.key then app.leaderClass = classFile end
    end
end

function Monitor:OnWhisperIncoming(text, sender, _, _, _, specialFlags, _, _, _, _, _, guid)
    if C.InChatLockdown() then return end
    specialFlags = C.CleanValue(specialFlags, "")
    if specialFlags == "GM" or specialFlags == "DEV" then return end
    text, sender, guid = C.CleanValue(text), C.CleanValue(sender), C.CleanValue(guid)
    if type(text) ~= "string" or text == "" then return end
    local key = I.CanonicalKey(sender)
    if not key or I.IsPlayerMe(sender) or (A.BlockedLeaders and A.BlockedLeaders:IsBlocked(key)) then return end
    local contact = contacts.byKey[key]
    local box = contact and not G.Apply:HasApplicant(key) and contacts or state
    if box == state and not self:IsActive() then return end
    for _, member in ipairs(roster:Get()) do
        if member.nameKey == key then return end
    end
    local target = I.BuildWhisperTarget(sender)
    if not target then return end
    incoming.key, incoming.name, incoming.whisperTarget = key, key, target
    incoming.text, incoming.guid = text, guid
    incoming.classFile = C.GetPlayerClassByGUID(guid) or G.Results:ClassForLeader(key)
    if contact and incoming.classFile and contact.classFile ~= incoming.classFile then
        UpdateContactClass(contact, incoming.classFile)
    end
    Notify(Inbox.ReceiveIncoming(box, incoming, GetTime()))
    incoming.text = nil
    if box == state then G.AutoWhisper:Incoming(key) end
end

function Monitor:OnWhisperOutgoing(text, target)
    if C.InChatLockdown() then return end
    text, target = C.CleanValue(text), C.CleanValue(target)
    if type(text) ~= "string" or text == "" then return end
    local key = I.CanonicalKey(target)
    local contact, sender = contacts.byKey[key], state.byKey[key]
    local box = contact and contacts or state
    if sender and (sender.sending == text or G.Apply:HasApplicant(key) and not (contact and contact.sending == text)) then box = state end
    local entry = box.byKey[key]
    if not entry and G.Apply:HasApplicant(key) then
        G.AutoWhisper:Cancel(key)
        local applicant = G.Apply:GetApplicantIndex()[key]
        applicant.manual = true
        entry = Inbox.Track(state, key, applicant.name, I.BuildWhisperTarget(applicant.name))
        box = state
    end
    if not entry then return end
    if box == state then
        if entry.sending ~= text then entry.manual = true end
        G.AutoWhisper:Cancel(key)
    end
    entry.sending = nil
    Notify(Inbox.RecordOutgoing(box, key, text, GetTime()))
end

function Monitor:OnRosterChanged()
    self:SyncListing()
    if not self:IsActive() then return end
    local keys = rosterKeys
    for key in pairs(keys) do keys[key] = nil end
    for _, member in ipairs(roster:Get()) do
        if member.nameKey then keys[member.nameKey] = true end
    end
    for key in pairs(keys) do G.AutoWhisper:Cancel(key) end
    Notify(Inbox.SyncRoster(state, keys))
end

function Monitor:InviteSender(key)
    if not self:IsActive() or not G.Listing:CanManage() then return false, G:T("listingPermission") end
    local entry = state.byKey[key]
    if not entry or entry.status == "joined" or entry.status == "invited"
        or not C.InviteUnit(entry.whisperTarget) then return false, A:T("inviteFailed") end
    G.AutoWhisper:Cancel(key)
    Notify(Inbox.MarkInvited(state, key))
    return true
end

function Monitor:Sender(key) return state.byKey[key] end

function Monitor:ReplySender(key, text, automatic)
    if not self:IsActive() or not G.Listing:CanManage() then return false, G:T("listingPermission") end
    local entry = state.byKey[key]
    local applicant = G.Apply:GetApplicantIndex()[key]
    if not entry and applicant then
        entry = Inbox.Track(state, key, applicant.name, I.BuildWhisperTarget(applicant.name))
    end
    text = C.CleanValue(text)
    if not entry or type(text) ~= "string" then return false, A:T("whisperUnavailable") end
    entry.sending = text:match("^%s*(.-)%s*$")
    local ok, err = C.SendWhisper(entry.whisperTarget, entry.sending)
    if not ok then entry.sending = nil end
    if ok then
        if not automatic then entry.manual = true; G.AutoWhisper:Cancel(key) end
        Notify(Inbox.MarkRead(state, key))
    end
    return ok, err
end

function Monitor:MarkRead(key)
    if key == nil then return Notify(Inbox.MarkAllRead(state)) end
    return Notify(Inbox.MarkRead(state, key))
end

function Monitor:DismissSender(key) G.AutoWhisper:Cancel(key); return Notify(Inbox.RemoveSender(state, key)) end
function Monitor:Clear() G.AutoWhisper:CancelAll(); return Notify(Inbox.Clear(state)) end
function Monitor:GetCounts() return Inbox.GetCounts(state) end

local noDecorators = {}

function Monitor:GetEntries(filterMode)
    local entries = Inbox.GetEntries(state, filterMode)
    for _, entry in ipairs(entries) do
        entry.noteType, entry.noteReason = nil, nil
        for _, descriptor in ipairs(G.playerDecorators or noDecorators) do
            local ok, data = pcall(descriptor.decorate, entry.key)
            if ok and type(C.CleanValue(data)) == "table" then
                local badge = C.CleanValue(data.badge)
                if C.CleanValue(data.noteType) or type(badge) == "table" or C.CleanValue(data.noteReason) or C.CleanValue(data.summary) then
                    entry.noteType = "neutral"
                end
                entry.noteReason = C.CleanValue(data.noteReason) or C.CleanValue(data.summary) or entry.noteReason
            end
        end
    end
    return entries
end

local function ActiveFor(key)
    local selected
    for _, app in pairs(G.Apply:GetApplicationIndex()) do
        if app.leaderKey == key and (app.status == "applied" or app.status == "invited")
            and (not selected or app.appliedAt > selected.appliedAt) then selected = app end
    end
    return selected
end

function Monitor:Track(row, target)
    local key = I.CanonicalKey(row.leaderName)
    local entry = Inbox.Track(contacts, key, row.leaderName, target, ActiveFor)
    entry.resultID, entry.partyGUID, entry.activityID = row.id, row.partyGUID, row.activityID
    local counts = row.rosterCounts
    local tank, healer, dps = row.LEADER_ROLE_TANK, row.LEADER_ROLE_HEALER, row.LEADER_ROLE_DAMAGER
    if counts then
        if tank == nil then tank = counts.LEADER_ROLE_TANK end
        if healer == nil then healer = counts.LEADER_ROLE_HEALER end
        if dps == nil then dps = counts.LEADER_ROLE_DAMAGER end
    end
    entry.role = tank and "TANK" or healer and "HEALER" or dps and "DAMAGER" or nil
    entry.activityName, entry.isSolo = row.activityName, row.isSolo
    UpdateContactClass(entry, row.leaderClass or G.Results:ClassForLeader(key))
    G.Game:RefreshSubscriptions()
    Notify(true)
    return entry
end

function Monitor:ContactCounts()
    return #contacts.order, contacts.unreadCount, G.Apply:GetActiveApplicationCount()
end

function Monitor:Contact(key)
    return contacts.byKey[key]
end

function Monitor:ReadAllContacts()
    return Notify(Inbox.MarkAllRead(contacts))
end

function Monitor:ReadContact(key)
    return Notify(Inbox.MarkRead(contacts, key))
end

function Monitor:DismissContact(key, blocked)
    if not blocked and ActiveFor(key) then return false end
    if not Inbox.RemoveSender(contacts, key) then return false end
    G.Game:RefreshSubscriptions()
    return Notify(true)
end

function Monitor:RemoveBlocked()
    for i = #contacts.order, 1, -1 do
        local key = contacts.order[i]
        if A.BlockedLeaders:IsBlocked(key) then self:DismissContact(key, true) end
    end
end

function Monitor:ReplyContact(key, text, automatic)
    local entry = contacts.byKey[key]
    if not entry or type(text) ~= "string" then return false end
    entry.sending = text:match("^%s*(.-)%s*$")
    local ok, reason = C.SendWhisper(entry.whisperTarget, entry.sending)
    if not ok then entry.sending = nil; return ok, reason end
    if not automatic then
        local applicant = G.Apply:GetApplicantIndex()[key]
        local sender = state.byKey[key]
        if applicant then applicant.manual = true end
        if sender then sender.manual = true end
        G.AutoWhisper:Cancel(key)
    end
    self:ReadContact(key)
    return ok, reason
end

local function NewView()
    return { keys = {}, byKey = {}, changedKeys = {}, pool = {}, revision = 0 }
end

local findView, createView, floatingView = NewView(), NewView(), NewView()
local function Reset(view)
    for i = #view.keys, 1, -1 do
        local key = view.keys[i]
        view.byKey[key], view.changedKeys[key], view.keys[i] = nil, nil, nil
    end
    view.revision = revision
end

local emptyMessages = {}
local function Insert(view, key, thread, applicant, application)
    local i = #view.keys + 1
    local item = view.pool[i]
    if not item then item = {}; view.pool[i] = item end
    item.key, item.thread, item.applicant, item.application = key, thread, applicant, application
    item.name = applicant and applicant.name or thread.name
    item.status = applicant and applicant.status or thread.status
    item.role = thread and thread.role
    item.level = applicant and applicant.level or thread and thread.level
    item.classFile = applicant and applicant.classFile or thread and thread.classFile
    item.ilvl = applicant and (applicant.ilvl or 0) > 0 and applicant.ilvl or thread and thread.ilvl
    item.roles = applicant and applicant.roles
    item.messages = thread and thread.messages or emptyMessages
    item.messageCount = thread and thread.messageCount or 0
    item.lastDir = thread and thread.lastDir
    item.lastText = thread and thread.lastText or applicant and applicant.note or ""
    item.note = applicant and applicant.note or item.lastText
    item.specID = applicant and applicant.specID
    if item.roles then
        item.role = item.roles.tank and "TANK" or item.roles.healer and "HEALER" or item.roles.dps and "DAMAGER" or item.role
    end
    if item.prevLevel ~= item.level or item.prevIlvl ~= item.ilvl then
        item.prevLevel, item.prevIlvl = item.level, item.ilvl
        item.levelText = item.level and A:T("levelValue", item.level) or nil
        if item.levelText and item.ilvl and item.ilvl > 0 then item.levelText = item.levelText .. " · " .. item.ilvl end
    end
    item.lastAt = thread and thread.lastAt or applicant and applicant.receivedAt or 0
    view.keys[i], view.byKey[key], view.changedKeys[key] = key, item, true
end

function Monitor:ContactsView(tab)
    local view = findView
    Reset(view)
    for _, key in ipairs(contacts.order) do
        local entry = contacts.byKey[key]
        if tab == "applications" then
            for guid, app in pairs(G.Apply:GetApplicationIndex()) do
                if app.leaderKey == key and (app.status == "applied" or app.status == "invited") then
                    Insert(view, guid, entry, nil, app)
                end
            end
        elseif tab ~= "unread" or entry.status == "unread" then
            Insert(view, key, entry, nil, ActiveFor(key))
        end
    end
    return view
end

local roleFlags = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local function MatchesRole(thread, applicant, role)
    if type(role) == "table" then
        if next(role) == nil then return true end
        for token, enabled in pairs(role) do
            if enabled and roleFlags[token] then
                if applicant and applicant.roles then
                    if applicant.roles[roleFlags[token]] then return true end
                elseif thread and thread.role == token then
                    return true
                end
            end
        end
        return false
    end
    if not roleFlags[role] then return true end
    if applicant and applicant.roles then return applicant.roles[roleFlags[role]] end
    return thread and thread.role == role
end

local function CanInvite(status)
    return status == "pending" or status == "read" or status == "unread"
end

function Monitor:IncomingView(role, uninvited, floating)
    local view = floating and floatingView or createView
    Reset(view)
    local applicants, order = G.Apply:GetApplicantIndex()
    view.total, view.uninvited = #order, 0
    for _, key in ipairs(order) do
        local entry, applicant = state.byKey[key], applicants[key]
        local pending = CanInvite(applicant.status)
        if pending then view.uninvited = view.uninvited + 1 end
        if (not uninvited or pending) and MatchesRole(entry, applicant, role) then
            Insert(view, key, entry, applicant)
            view.byKey[key].canInvite = pending
        end
    end
    for _, key in ipairs(state.order) do
        local entry = state.byKey[key]
        if not applicants[key] then
            view.total = view.total + 1
            local pending = CanInvite(entry.status)
            if pending then view.uninvited = view.uninvited + 1 end
            if (not uninvited or pending) and MatchesRole(entry, nil, role) then
                Insert(view, key, entry)
                view.byKey[key].canInvite = pending
            end
        end
    end
    local notes = A.Registry:GetService("notes")
    for _, key in ipairs(view.keys) do
        local item = view.byKey[key]
        item.noteType, item.noteReason = nil, nil
        if notes and notes.FindSummary then item.noteType, item.noteReason = notes:FindSummary(key) end
    end
    return view
end

function Monitor:UnreadWithoutApplicant()
    local applicants = G.Apply:GetApplicantIndex()
    local count = 0
    for key, entry in pairs(state.byKey) do
        if entry.status == "unread" and not (applicants[key] and applicants[key].status == "pending") then count = count + 1 end
    end
    return count
end
