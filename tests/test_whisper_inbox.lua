local function LoadGroup(env, group, name)
    local chunk = assert(loadfile("addon/LycheeGroupForever_Group/" .. name .. ".lua"))
    setfenv(chunk, env)("LycheeGroupForever_Group", group)
end

local function Domain(eq, fixture)
    local env = fixture()
    local group = {}
    LoadGroup(env, group, "Domain/WhisperInbox")
    local W = group.WhisperInbox
    for _, example in ipairs({
        { "Lv.39 prot", 39, "TANK" }, { "lvl 39 Holy", 39, "HEALER" }, { "39防战", 39, "TANK" },
        { "39奶", 39, "HEALER" }, { "1级 神牧", 1, "HEALER" }, { "戒律 60", 60, "HEALER" },
        { "熊", nil, "TANK" }, { "need MT", nil, "TANK" }, { "60級 火法", 60, "DAMAGER" },
        { "lfg 42 DPS", 42, "DAMAGER" }, { "2500 dps", nil, "DAMAGER" }, { "1T" }, { "09 tank", nil, "TANK" },
        { "61级", nil }, { "lvl 390 healer", nil, "HEALER" }, { "words left behind" },
        { "进吗", nil, "DAMAGER", "MAGE" }, { "hi", nil, nil, "DRUID" },
    }) do
        local level, role = W.ParseHints(example[1], example[4])
        eq(level, example[2], example[1])
        eq(role, example[3], example[1])
    end
    local state = W.NewState()
    local function Receive(key, text, now)
        return W.ReceiveIncoming(state, { key = key, name = key, whisperTarget = key, text = text }, now)
    end
    local function Counts(total, unread, uninvited)
        local a, b, c = W.GetCounts(state)
        eq(a, total)
        eq(b, unread)
        eq(c, uninvited)
    end
    eq(Receive("Mae", "1", 1), false)
    W.SetListingState(state, true, false)
    eq(Receive("Mae", "1", 1), false)
    W.SetListingState(state, true, true)
    eq(Receive("Mae", "39奶", 1), true)
    Receive("Ana", "hi", 2)
    Receive("Mae", "1", 3)
    Counts(2, 2, 2)
    eq(W.GetEntries(state)[1].key, "Mae")
    eq(W.GetEntries(state)[1].level, 39)
    eq(W.GetEntries(state)[1].role, "HEALER")
    eq(W.RecordOutgoing(state, "stranger", "hi", 4), false)
    eq(W.RecordOutgoing(state, "Ana", "hi", 5), true)
    local first = W.GetEntries(state)[1]
    eq(first.key, "Ana")
    eq(first.lastAt, 5)
    eq(first.lastDir, "out")
    eq(first.status, "read")
    eq(first.messageCount, 2)
    Counts(2, 1, 2)
    eq(W.MarkAllRead(state), true)
    eq(W.MarkAllRead(state), false)
    eq(W.MarkInvited(state, "Mae"), true)
    Receive("Mae", "ok", 6)
    eq(W.GetEntries(state, "uninvited")[1].key, "Ana")
    Counts(2, 0, 1)
    eq(W.SyncRoster(state, { Mae = true, Ana = true }), true)
    eq(W.MarkInvited(state, "Mae"), false)
    Receive("Ana", "joined", 7)
    eq(W.GetEntries(state)[1].status, "joined")
    Counts(2, 0, 0)
    eq(W.SetListingState(state, false, false), true)
    Counts(0, 0, 0)
    W.SetListingState(state, true, true)
    for i = 1, 40 do Receive(tostring(i), "1", i) end
    Receive("1", "again", 41)
    Receive("41", "new", 42)
    Counts(40, 40, 40)
    eq(W.RemoveSender(state, "2"), false, "oldest inactive thread evicted")
    for i = 1, 12 do W.RecordOutgoing(state, "1", tostring(i), i + 42) end
    local thread = W.GetEntries(state)[1]
    eq(#thread.messages, 10)
    eq(thread.messages[1].text, "3")
    eq(thread.messages[10].dir, "out")
    eq(thread.messageCount, 14)
    eq(thread.lastText, "12")
    local prefix = string.rep("a", 254)
    Receive("1", prefix .. "好", 55)
    eq(thread.lastText, prefix, "255-byte limit preserves UTF-8")
    Receive("1", string.rep("好", 86), 56)
    eq(#thread.lastText, 255)
    eq(W.RemoveSender(state, "41"), true)
    Counts(39, 39, 39)
    eq(W.SetListingState(state, true, false), true)
    Counts(0, 0, 0)
end

local function Runtime(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/Identity",
        "Platform/WorldData", "Configuration", "FindPreferences", "Core")
    local group, secret, members = {}, {}, { { nameKey = "Mate Home" } }
    local frame, listed, leader, locked, sent, invited, queried
    env.GetTime = function() return 36 end
    env.issecretvalue = function(v) return v == secret end
    env.GetNumGroupMembers = function() return 2 end
    env.IsInGroup = function() return true end
    env.UnitIsGroupLeader = function() return leader end
    env.UnitName = function() return "Local", "Leader" end
    env.RegionalUniqueNamesEnabled = function() return true end
    A.Platform.Roster = { Acquire = function() end, Release = function() end, Get = function() return members end }
    env.C_LFGList = { HasActiveEntryInfo = function() return listed == true end, GetActiveEntryInfo = function() return { voiceMode = 2, newPlayerFriendly = true, generalPlaystyle = 4 } end }
    env.Enum = { LFGEntryVoiceMode = {} }
    env.C_ChatInfo = {
        InChatMessagingLockdown = function() return locked == true end,
        SendChatMessage = function(...) sent = { ... } end,
    }
    env.C_PartyInfo = { InviteUnit = function(target) invited = target end }
    env.GetPlayerInfoByGUID = function(guid)
        queried = guid
        return "Mage", guid == "hiddenClass" and secret or "MAGE"
    end
    env.CreateFrame = function()
        frame = { events = {}, scripts = {} }
        function frame:SetScript(event, fn) self.scripts[event] = fn end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        return frame
    end
    local toc = assert(io.open("addon/LycheeGroupForever_Group/LycheeGroupForever_Group.toc", "r"))
    for line in toc:lines() do
        if line:match("%.lua$") and not line:match("^Libs") then LoadGroup(env, group, line:sub(1, -5):gsub("\\", "/")) end
    end
    toc:close()
    local notifications = 0
    group:Subscribe(function(kind) if kind == "whispers" then notifications = notifications + 1 end end, group)
    local function Emit(event, ...)
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
    local function Incoming(text, name, flags, guid)
        Emit("CHAT_MSG_WHISPER", text, name, nil, nil, nil, flags, nil, nil, nil, nil, nil, guid)
    end
    local function Subscribed(expected)
        eq(frame.events.CHAT_MSG_WHISPER, expected)
        eq(frame.events.CHAT_MSG_WHISPER_INFORM, expected)
        eq(frame.scripts.OnUpdate, nil)
    end
    local C = A.Platform.Compat
    eq(C.GetPlayerClassByGUID(secret), nil)
    eq(C.GetPlayerClassByGUID("hiddenClass"), nil)
    eq(C.SendWhisper(secret, "hi"), false)
    eq(C.SendWhisper("Real-Name", secret), false)
    eq(sent, nil)
    Subscribed(nil)
    local owner = {}
    group:Attach(owner, "contacts")
    Subscribed(true)
    Incoming("untracked", "Other-User")
    eq(#group:GetContactsView().keys, 0)
    group:Detach(owner)
    Subscribed(nil)
    local contact = group.WhisperMonitor:Track({ leaderName = "Find User", partyGUID = "GUID" }, "Find-User")
    Incoming("hello", "Find-User")
    eq(group:GetContactsView("unread").keys[1], contact.key)
    eq(group:MarkContactRead(contact.key), true)
    eq(#group:GetContactsView("unread").keys, 0)
    eq(group:ReplyContact(contact.key, "ok"), true)
    eq(contact.messageCount, 1)
    Emit("CHAT_MSG_WHISPER_INFORM", "ok", "Find-User")
    eq(contact.messageCount, 2)
    eq(contact.lastDir, "out")
    sent = nil
    listed, leader = true, false
    Emit("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    Subscribed(true)
    leader = true
    Emit("PARTY_LEADER_CHANGED")
    Subscribed(true)
    locked = true
    Incoming("drop", "New-Person")
    eq(select(2, C.SendWhisper("New-Person", "hi")), A:T("chatLocked"))
    locked = false
    Incoming(secret, "New-Person")
    Incoming("drop", secret)
    Incoming("drop", "Local-Leader")
    Incoming("drop", "Mate-Home")
    Incoming("drop", "New-Person", "GM")
    Incoming("drop", "New-Person", "DEV")
    local payload = group.ApplyProtocol.EncodeApply("party", "MAGE", 0, 4, 40, 0, "")
    Emit("CHAT_MSG_ADDON", "LGF1", payload, "WHISPER", "App-User")
    local overlap = group.WhisperMonitor:Track({ leaderName = "App User", partyGUID = "other" }, "App-User")
    Incoming("follow-up", "App-User")
    eq(overlap.messageCount, 0)
    eq(group:DismissContact(overlap.key), true)
    eq(group:GetWhisperCount(), 1)
    local merged = group:GetIncomingView()
    eq(#merged.keys, 1)
    eq(merged.byKey["App User"].thread.lastText, "follow-up")
    eq(merged.byKey["App User"].applicant.level, 40)
    eq(group.Listing:GetFloatingSummary().count, 1, "same applicant and unread thread count once")
    eq(group:DismissWhisper("App User"), true)
    eq(#group:GetIncomingView().keys, 1)
    eq(group.Listing:GetFloatingSummary().count, 1)
    local before = notifications
    Incoming("1", "New-Person", "", "player-guid")
    eq(notifications, before + 1)
    eq(queried, "player-guid")
    local entry = group:GetWhispers()[1]
    eq(entry.name, "New Person")
    eq(entry.whisperTarget, "New-Person")
    eq(entry.classFile, "MAGE")
    eq(entry.role, "DAMAGER")
    local summary = group.Listing:GetFloatingSummary()
    eq(summary.attention, true)
    eq(summary.count, 2)
    eq(summary.pillText, "1 app · 1 msg")
    eq(summary.detail, summary.pillText)
    local hasNote = true
    A.Registry:RegisterPlayerDecorator({ id = "notes", decorate = function(key)
        if key == "New Person" and hasNote then return { badge = { id = "note", label = "Note" }, summary = "Note" } end
    end })
    eq(group:GetWhispers()[1].noteType, "neutral")
    eq(entry.noteReason, "Note")
    hasNote = false
    eq(group:GetWhispers()[1].noteType, nil)
    eq(group:GetWhispers()[1].noteReason, nil)
    eq(group:InviteApplicant("App User"), true)
    eq(group.Listing:GetFloatingSummary().count, 1)
    eq(group.Listing:GetFloatingSummary().pillText, "1 whisper")
    eq(group:ReplyWhisper(entry.key, "   "), false)
    locked = true
    eq(group:ReplyWhisper(entry.key, "hello"), false)
    Emit("CHAT_MSG_WHISPER_INFORM", "blocked", "New-Person")
    locked = false
    eq(sent, nil)
    eq(group:ReplyWhisper(entry.key, "   hello   "), true)
    eq(sent[1], "hello")
    eq(sent[2], "WHISPER")
    eq(sent[3], nil)
    eq(sent[4], "New-Person")
    eq(entry.status, "read")
    eq(entry.messageCount, 1)
    Emit("CHAT_MSG_WHISPER_INFORM", secret, "New-Person")
    Emit("CHAT_MSG_WHISPER_INFORM", "wrong", secret)
    Emit("CHAT_MSG_WHISPER_INFORM", "hello", "New-Person")
    eq(entry.messageCount, 2)
    eq(entry.lastDir, "out")
    eq(group.Listing:GetFloatingSummary().attention, false)
    eq(group:InviteWhisper(entry.key), true)
    eq(invited, "New-Person")
    eq(entry.status, "invited")
    members[2] = { nameKey = entry.key }
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    eq(entry.status, "joined")
    eq(#group:GetWhispers("uninvited"), 0)
    Incoming("39防战", "Other-Person", "", secret)
    eq(group:GetWhispers()[1].classFile, nil)
    eq(group:DismissWhisper("Other Person"), true)
    leader = false
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    Subscribed(true)
    eq(group:GetContact(contact.key), contact)
    eq(group:DismissContact(contact.key), true)
    Subscribed(nil)
    eq(group:GetWhisperCount(), 0)
    eq(group:InviteWhisper(entry.key), false)
    leader = true
    Emit("GROUP_ROSTER_UPDATE")
    Incoming("1", "Other-Person")
    eq(group:GetWhisperCount(), 1)
    listed = false
    Emit("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    Subscribed(nil)
    eq(group:GetWhisperCount(), 0)
    eq(group.Listing:GetFloatingSummary(), nil)
end

return function(eq, fixture)
    Domain(eq, fixture)
    Runtime(eq, fixture)
end
