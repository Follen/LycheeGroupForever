local coreName, addonName = "LycheeGroupForever", "LycheeGroupForever_Notes"
local modules = { "Locale", "Domain/Store", "Records", "RosterReminder", "PlayerInfo", "Notes" }

local function Load(env, name, private, files)
    for _, file in ipairs(files) do
        local chunk = assert(loadfile("addon/" .. name .. "/" .. file .. ".lua"))
        setfenv(chunk, env)(name, private)
    end
end

local function Fixture()
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.RegionalUniqueNamesEnabled = function() return true end
    local secret = {}
    env.issecretvalue = function(value) return value == secret end
    Load(env, coreName, {}, {
        "Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat",
        "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences", "Core",
    })
    local addon, private = env.LycheeGroupForever, {}
    local frames, messages, lookups, errors = {}, {}, {}, {}
    local state = { now = 100, frames = frames, messages = messages, lookups = lookups, errors = errors, secret = secret }
    local roster = { members = {}, authority = { isGrouped = false }, acquired = 0, released = 0 }
    addon.Platform.Roster = roster
    function roster:Acquire(owner)
        assert(self.owner == nil)
        self.owner, self.acquired = owner, self.acquired + 1
        addon.Events:Emit(addon.Events.ROSTER_CHANGED, self.members, self.authority)
    end
    function roster:Release(owner)
        assert(self.owner == owner)
        self.owner, self.released = nil, self.released + 1
    end
    function roster:Get() return self.members end
    function roster:GetAuthority() return self.authority end
    function roster:Update(members, grouped)
        self.members, self.authority = members, { isGrouped = grouped }
        addon.Events:Emit(addon.Events.ROSTER_CHANGED, self.members, self.authority)
    end
    env.time = function() return state.now end
    env.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) messages[#messages + 1] = message end }
    env.CreateFrame = function()
        local frame = { events = {}, scripts = {} }
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:SetScript(script, fn) self.scripts[script] = fn end
        function frame:Fire(event, ...)
            if self.events[event] then self.scripts.OnEvent(self, event, ...) end
        end
        frames[#frames + 1] = frame
        return frame
    end
    env.GetPlayerInfoByGUID = function(guid)
        lookups[#lookups + 1] = guid
        if guid == "Player-Moon" then return "Mage", "MAGE", "Human", "HUMAN", 3, "Alice", "Moon" end
        if guid == "Player-Storm" then return "Priest", "PRIEST", "Human", "HUMAN", 3, "Alice Storm", "SomeRealm" end
        if guid == "Player-Secret" then return nil, secret, nil, nil, nil, secret, secret end
    end
    local unitNames = { player = { "My", "Character" }, party1 = { "Alice", "Storm" }, target = { secret, secret } }
    env.UnitExists = function(unit) return unitNames[unit] ~= nil end
    env.UnitIsPlayer = function() return true end
    env.UnitNameUnmodified = function(unit) return unpack(unitNames[unit]) end
    env.UnitGUID = function(unit) return unit == "party1" and "Player-Storm" or secret end
    env.UnitClass = function(unit) return "Priest", unit == "party1" and "PRIEST" or secret end
    env.C_SpecializationInfo = {
        GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 5 end,
        GetInspectSpecialization = function() return secret end,
    }
    state.Load = function() Load(env, addonName, private, modules) end
    env.C_AddOns = {
        IsAddOnLoaded = function() return false, false end,
        LoadAddOn = function(name)
            assert(name == addonName)
            state.Load()
            env.LycheeGroupForeverNotesDB = state.saved
            return true
        end,
    }
    return env, addon, private, state
end

local function TestStore(eq)
    local env, addon, private = Fixture()
    Load(env, addonName, private, { "Domain/Store" })
    local I, Store = addon.Platform.Identity, private.Store
    local store = assert(Store.New(I))
    eq(store:HasRecords(), false)
    eq(store.Export, nil)
    eq(store.Import, nil)
    local note = "Heals, swaps; 95%\n按机制 |Htest|h"
    local storm, changed = store:Save("Alice Storm", {
        guid = "Player-Storm", classFile = "PRIEST", specID = 9,
        rating = "recommended", note = note, tags = { "Raids", "队友,之一" },
    }, 12)
    eq(storm.key, "Alice Storm")
    eq(storm.firstName, "Alice")
    eq(storm.surname, "Storm")
    eq(storm.displayName, "Alice Storm")
    eq(storm.createdAt, 12)
    eq(storm.updatedAt, 12)
    eq(changed["Alice Storm"], true)
    eq(store:Save({ firstName = "Alice", surname = "Moon" }, {
        guid = "Player-Moon", rating = "blocked", note = "Avoid",
    }, 20).key, "Alice Moon")
    eq(store:HasRecords(), true)
    eq(store:Find("Alice"), nil)
    eq(store:Find("alice storm").note, note)
    eq(store:Find("ALICE-MOON").rating, "none")
    eq(store:Find("aLiCe", "sToRm").key, "Alice Storm")
    eq(store:FindByGUID("Player-Storm").surname, "Storm")
    eq(store:FindByGUID("Player-Moon").surname, "Moon")
    eq(store:FindByGUID("Player-Unknown"), nil)
    storm.tags[1], storm.note = "Changed externally", ""
    eq(store:Find("Alice Storm").tags[1], "Raids")
    eq(store:Find("Alice Storm").note, note)
    eq(#store:List({ query = " alICE " }), 2)
    eq(#store:List({ query = "RAIDS" }), 1)
    eq(store:List({ query = "HEALS, SWAPS" })[1].key, "Alice Storm")
    eq(store:List({ query = "队友,之一" })[1].key, "Alice Storm")
    eq(store:List()[1].key, "Alice Moon")
    eq(store:List({ sort = "updatedAt", descending = false })[1].key, "Alice Storm")
    eq(store:List({ sort = "name" })[1].key, "Alice Moon")
    eq(store:List({ sort = "name", descending = true })[1].key, "Alice Storm")
    local invalid, err = store:Save("Alice Other", { guid = "Player-Moon" }, 20)
    eq(invalid, nil)
    eq(err, "duplicateGUID")
    eq(store:Save("Alice Other", { tags = { [2] = "gap" } }, 20), nil)
    eq(store:Save("Alice Other", { specID = 1.5 }, 20), nil)
    eq(store:Save("Alice Other", {}, math.huge), nil)

    local edited, updated = store:Save("ALICE STORM", { note = "Updated", guid = false }, 30)
    eq(edited.key, "Alice Storm")
    eq(edited.createdAt, 12)
    eq(edited.updatedAt, 30)
    eq(updated["Alice Storm"], true)
    eq(store:FindByGUID("Player-Storm"), nil)
    eq(#store:List({ query = "heals" }), 0)
    eq(next(select(2, store:Save("Alice Storm", { note = "Updated" }, 40))), nil)
    eq(store:Find("Alice Storm").updatedAt, 30)
    eq(edited.classFile, "PRIEST", "partial edits retain class")
    eq(store:Save("Alice Storm", { classFile = "" }, 41).classFile, nil, "empty class clears previous value")
    eq(store:Remove("aLiCe StOrM")["Alice Storm"], true)
    eq(store:Remove("Alice Moon")["Alice Moon"], true)
    eq(store:HasRecords(), false)
end

local function TestAdapters(eq)
    local env, addon, _, state = Fixture()
    local changed = {}
    addon.Events:On("notes:changed", function(keys) changed[#changed + 1] = keys end)
    eq(addon.Loader:GetState("notes"), "unloaded")
    eq(addon:GetService("notes"), nil)
    eq(env.LycheeGroupForeverNotesDB, nil)
    local notes = assert(addon:EnsureModule("notes"))
    local roster = addon.Platform.Roster
    eq(addon.Loader:GetState("notes"), "ready")
    eq(addon:GetService("notes"), notes)
    eq(env.LycheeGroupForeverNotesDB.schemaVersion, 1)
    eq(addon:GetSetting("notesHasRecords"), false)
    eq(#state.frames, 0)
    eq(roster.acquired, 0)
    local decor = addon.Registry:GetPlayerDecorators()
    eq(#decor, 1)
    eq(decor[1].id, "notes")
    eq(decor[1].order, 10)
    eq(decor[1].decorate({ identity = { firstName = "Alice", surname = "Moon" } }).action.label, "Add note")
    eq(decor[1].decorate({ name = "Alice" }), nil)
    eq(decor[1].decorate(state.secret), nil)

    eq(notes:Save({ nameKey = "Alice Storm", unit = "party1" }, {
        rating = "recommended", note = "Reliable\nSecond line",
    }).key, "Alice Storm")
    eq(notes:FindByGUID("Player-Storm").classFile, "PRIEST")
    eq(notes:FindByGUID("Player-Storm").specID, nil)
    eq(notes:GetPlayerInfo("player").specID, 5)
    eq(notes:GetPlayerInfo("player").guid, nil)
    eq(notes:GetPlayerInfo("target"), nil)
    eq(notes:GetPlayerInfo(state.secret), nil)
    eq(env.LycheeGroupForeverNotesDB.records["Alice Storm"].note, "Reliable\nSecond line")
    eq(addon:GetSetting("notesHasRecords"), true)
    eq(roster.acquired, 1)
    eq(#state.frames, 1)
    local frame = state.frames[1]
    eq(frame.events.PARTY_INVITE_REQUEST, true)
    eq(changed[1]["Alice Storm"], true)
    eq(next(changed[1], "Alice Storm"), nil)
    state.now = 110
    eq(notes:Save("Alice Moon", { rating = "blocked", note = "|Aunsafe|a" }).key, "Alice Moon")
    eq(changed[2]["Alice Moon"], true)
    eq(changed[2]["Alice Storm"], nil)
    eq(notes:Save("ALICE STORM", { note = "Reliable\nSecond line" }).updatedAt, 100)
    eq(#changed, 2)
    local decoration = decor[1].decorate({ nameKey = "alice storm", guid = "Player-Storm" })
    eq(decoration.badge.id, "note")
    eq(decoration.badge.label, "Note")
    eq(decoration.summary, "Reliable")
    addon.Open = function(_, page, context)
        eq(page, "notes")
        eq(context.playerKey, "Alice Storm")
        eq(context.mode, "edit")
        return true
    end
    eq(decoration.action.run(), true)
    addon:SetSetting("noteMarks", false)
    eq(decor[1].decorate("Alice Storm").badge, nil)
    eq(decor[1].decorate("Alice Storm").summary, nil)
    addon:SetSetting("noteMarks", true)

    frame:Fire("PARTY_INVITE_REQUEST", "Alice", false, false, false, true, false, "Wrong-Argument", "Player-Moon", false)
    eq(state.lookups[1], "Player-Moon")
    eq(#state.messages, 1)
    eq(state.messages[1]:find("Alice Moon invited you", 1, true) ~= nil, true)
    eq(state.messages[1]:find("[Lychee Note]", 1, true) ~= nil, true)
    eq(state.messages[1]:find("||Aunsafe||a", 1, true) ~= nil, true)
    frame:Fire("PARTY_INVITE_REQUEST", "Alice", false, false, false, true, false, false, "Player-Moon", false)
    eq(#state.messages, 1)
    frame:Fire("PARTY_INVITE_REQUEST", state.secret, false, false, false, true, false, false, state.secret, false)
    eq(#state.lookups, 2)
    eq(#state.messages, 1)
    notes:OnPartyInviteRequest("Unknown", false, false, false, true, false, false, "Player-Storm", false)
    eq(#state.lookups, 2)
    eq(#state.messages, 2)
    eq(state.messages[2]:find("Alice Storm invited you", 1, true) ~= nil, true)

    local members = {
        { nameKey = "Alice Moon", isSelf = true },
        { nameKey = "alice storm" }, { guid = "Player-Storm" },
    }
    roster:Update(members, true)
    roster:Update(members, true)
    eq(#state.messages, 3)
    roster:Update({}, false)
    roster:Update(members, true)
    eq(#state.messages, 4)
    addon:SetSetting("reminders", "off")
    eq(frame.events.PARTY_INVITE_REQUEST, nil)
    eq(roster.released, 1)
    roster:Update({ { nameKey = "Alice Moon" } }, true)
    notes:OnPartyInviteRequest("Alice Moon")
    eq(#state.messages, 4)
    addon:SetSetting("reminders", "all")
    eq(roster.acquired, 2)
    eq(#state.messages, 5)
    eq(state.messages[5]:find("Alice Moon joined", 1, true) ~= nil, true)
    eq(state.messages[5]:find("[Lychee Note]", 1, true) ~= nil, true)
    addon:SetSetting("notesEnabled", false)
    eq(roster.released, 2)
    eq(decor[1].decorate("Alice Moon"), nil)
    eq(notes:Remove("ALICE STORM"), true)
    eq(changed[3]["Alice Storm"], true)
    eq(addon:GetSetting("notesHasRecords"), true)
    eq(notes.Export, nil)
    eq(notes.Import, nil)
    addon:SetSetting("notesEnabled", true)
    eq(roster.acquired, 3)
    eq(notes:Remove("Alice Moon"), true)
    eq(roster.released, 3)
    eq(frame.events.PARTY_INVITE_REQUEST, nil)
    eq(changed[4]["Alice Moon"], true)
    eq(notes:Remove("Alice Moon"), false)
    eq(#changed, 4)
    eq(addon:GetSetting("notesHasRecords"), false)
    eq(next(env.LycheeGroupForeverNotesDB.records), nil)
    addon.locale = "zhCN"
    eq(notes:T("noteTag"), "笔记")
    eq(#state.errors, 0)
end

local function TestLoad(eq)
    local env, addon, _, state = Fixture()
    state.saved = {
        schemaVersion = 1,
        records = { ["Alice Storm"] = { createdAt = 1, updatedAt = 1, rating = "recommended", note = "", tags = {} } },
    }
    addon:SetSetting("reminders", "off")
    local notes = assert(addon:EnsureModule("notes"))
    eq(addon:GetSetting("notesHasRecords"), true)
    eq(env.LycheeGroupForeverNotesDB.records["Alice Storm"].key, "Alice Storm")
    eq(notes:Find("alice storm").key, "Alice Storm")
    eq(#state.frames, 0)

    local directEnv, directAddon, _, direct = Fixture()
    direct.Load()
    eq(directAddon.Loader:GetState("notes"), "unloaded")
    eq(directAddon:GetService("notes"), nil)
    local frame = direct.frames[1]
    frame:Fire("ADDON_LOADED", coreName)
    eq(directEnv.LycheeGroupForeverNotesDB, nil)
    directEnv.LycheeGroupForeverNotesDB = state.saved
    frame:Fire("ADDON_LOADED", addonName)
    eq(directAddon.Loader:GetState("notes"), "ready")
    eq(frame.events.ADDON_LOADED, nil)
    eq(frame.scripts.OnEvent, nil)
    eq(directAddon:GetService("notes"):Find("Alice Storm").rating, "none")
    eq(#direct.frames, 2)
    direct.frames[2]:Fire("PARTY_INVITE_REQUEST", "Alice", false, false, false, false, false, false, "Player-Storm")
    eq(direct.lookups[1], "Player-Storm")
    eq(#direct.messages, 1)

    local invalidEnv, invalidAddon, _, invalid = Fixture()
    invalid.saved = { schemaVersion = 2, records = {} }
    local failed, errorText = invalidAddon:EnsureModule("notes")
    eq(failed, nil)
    eq(type(errorText), "string")
    eq(invalidAddon.Loader:GetState("notes"), "failed")
    eq(invalidAddon:GetService("notes"), nil)
    eq(invalidEnv.LycheeGroupForeverNotesDB, invalid.saved)
end

local function TestReminderCycles(eq)
    local _, addon, _, state = Fixture()
    local notes = assert(addon:EnsureModule("notes"))
    local roster = addon.Platform.Roster
    assert(notes:Save("Alice Storm", { note = "Heals" }))
    local frame = state.frames[1]
    local function Invite()
        frame:Fire("PARTY_INVITE_REQUEST", "Alice Storm")
        notes:OnPartyInviteRequest("Alice Storm")
    end
    Invite()
    eq(#state.messages, 1, "wake and frame dispatch share an invite")
    frame:Fire("PARTY_INVITE_CANCEL")
    Invite()
    eq(#state.messages, 2, "new invite after cancellation")
    frame:Fire("GROUP_JOINED")
    Invite()
    eq(#state.messages, 3, "new invite after joining")
    state.now = state.now + 10
    Invite()
    eq(#state.messages, 4, "later invite without a cancellation event")
    addon:SetSetting("reminders", "off")
    Invite()
    eq(#state.messages, 4)
    addon:SetSetting("reminders", "all")
    Invite()
    eq(#state.messages, 5, "disabling reminders clears invite history")
    assert(addon:SetSetting("notesRemindOnParty", false))
    eq(roster.owner, nil, "invite-only releases the roster")
    frame:Fire("PARTY_INVITE_CANCEL")
    Invite()
    eq(#state.messages, 6, "invite-only still delivers once")
    assert(addon:SetSetting("notesRemindOnParty", true))
    assert(addon:SetSetting("notesRemindOnInvite", false))
    eq(frame.events.PARTY_INVITE_REQUEST, nil)
    eq(frame.events.PARTY_INVITE_CANCEL, nil)
    eq(frame.events.GROUP_JOINED, nil)
    Invite()
    eq(#state.messages, 6)
    roster:Update({ { nameKey = "Alice Storm" } }, true)
    eq(#state.messages, 7, "party-only still delivers")
    assert(addon:SetSetting("notesRemindOnInvite", true))
    Invite()
    eq(#state.messages, 8)
    eq(#state.errors, 0)
end

local function TestInviteOnlyLogin(eq)
    local env, addon, _, state = Fixture()
    env.LycheeGroupForeverDB = { settings = { ["settings.notesRemindOnParty"] = false } }
    state.saved = { schemaVersion = 1, records = {
        ["Alice Storm"] = { createdAt = 1, updatedAt = 1, note = "Heals", tags = {} },
    } }
    local notes = assert(addon:EnsureModule("notes"))
    eq(addon.Platform.Roster.acquired, 0, "invite-only login needs no roster")
    notes:OnPartyInviteRequest("Alice Storm")
    eq(#state.messages, 1)
end

local function TestBlockedLeaders(eq)
    local env, addon = Fixture()
    Load(env, coreName, {}, { "BlockedLeaders" })
    local group = {}
    Load(env, "LycheeGroupForever_Group", group, { "Domain/FilterSort" })
    local blocked = addon.BlockedLeaders
    local filters = { category = "2", keyword = "", selectedActivities = {}, selectedGroups = {} }
    local row = { categoryID = 2, leaderKey = "Alice Storm" }
    local function Visible()
        return group.FilterSort.Matches(row, filters, {}, blocked:GetSet())
    end
    eq(Visible(), true)
    assert(blocked:Add("alice storm"))
    eq(blocked:IsBlocked("Alice Storm"), true)
    eq(Visible(), false, "manual lowercase block filters mixed-case leader")
    eq(blocked:Remove("ALICE STORM"), true)
    eq(Visible(), true)
    assert(blocked:Add("Alice Storm"))
    eq(blocked:GetSet()["alice storm"], true)
    eq(blocked:GetSet()["Alice Storm"], true)
    eq(blocked:Count(), 1)
    assert(blocked.Keywords:Add(" Boost "))
    Load(env, coreName, {}, { "BlockedLeaders" })
    blocked = addon.BlockedLeaders
    eq(blocked.Keywords:Count(), 1)
    eq(blocked.Keywords:List("BOO")[1].name, "Boost")
    eq(blocked.Keywords:Clear(), 1)
    eq(blocked.Keywords:GetSet(), nil)
    eq(blocked:GetSet()["alice storm"], true, "load rebuilds lowercase aliases")
    eq(blocked:Remove("alice storm"), true)
    eq(next(blocked:GetSet()), nil)
end

local function TestNoteEditor(eq)
    local env, addon = Fixture()
    local notes = assert(addon:EnsureModule("notes"))
    addon:SetSetting("reminders", "off")
    local function Noop() end
    local methods = {
        SetPoint = Noop, SetAllPoints = Noop, SetWidth = Noop, SetHeight = Noop, SetSize = Noop,
        SetGutter = Noop, SetStyle = Noop, SetPlaceholder = Noop, SetWordWrap = Noop,
        SetAlpha = Noop, SetJustifyH = Noop, SetTextColors = Noop, SetMotionScriptsWhileDisabled = Noop,
        SetShown = function(self, v) self.shown = v end, SetEnabled = Noop, SetAvailable = function(self, v) self.available = v end,
        SetTexture = Noop, SetVertexColor = Noop, SetTexCoord = Noop, SetCursorPosition = Noop,
        ClearAllPoints = Noop, ClearFocus = Noop, Select = Noop, Clear = Noop,
        RegisterEvent = function(self, event) self.events[event] = true end,
        UnregisterEvent = function(self, event) self.events[event] = nil end,
        SetScript = function(self, name, fn) self[name] = fn end,
        IsEnabled = function(self) return self.available end,
        SetPrimary = function(self, v) self.primary = v end,
        GetHeight = function() return 500 end, IsShown = function() return true end,
        GetText = function(self) return self.text or "" end,
        SetText = function(self, text) self.text = text end,
        SetItems = function(self, ids) self.ids = ids end,
        SetValue = function(self, value) self.value = value end,
        HookScript = function(self, name, fn) self[name] = fn end,
    }
    local function Widget() return setmetatable({ events = {} }, { __index = methods }) end
    env.CreateFrame, env.date = Widget, os.date
    local C = {
        Text = Widget, Panel = Noop, Glyph = Widget, GameIcon = Widget, List = Widget,
        MeasureTextWidth = function() return 40 end,
        Button = function(_, _, _, click, style)
            local b = Widget()
            b.label, b.click, b.primary = Widget(), click, style.variant == "primary"
            return b
        end,
        Edit = function() local e = Widget(); e.box = Widget(); return e end,
        Choice = function(_, _, entries, pick)
            local choice = Widget()
            choice.entries, choice.pick = entries(), pick
            return choice
        end,
    }
    local ctx = { C = C, Theme = { dim = { 1, 1, 1, 1 } }, Color = Noop, SetText = Noop }
    local ui = { T = function(_, key) return addon:T(key) end, SetMemberIcon = Noop, GetContext = function() return ctx end }
    addon.UI = ui
    Load(env, "LycheeGroupForever_UI", {}, { "Notes/Page", "Host" })
    ui.RefreshWindowSize, ui.LayoutPage = Noop, Noop
    local editor = ui.Pages.notes(ui, Widget(), ctx)
    ui.frame, ui.pageID, ui.current = Widget(), "notes", { controller = editor }
    ui.controllers = { notes = ui.current }
    local profile = { playerKey = "Alice Storm", classFile = "PRIEST", guid = "Player-Storm", unit = "party1" }
    assert(ui:Open("notes", profile))
    local hint
    ui.ShowHintTooltip = function(_, _, _, text) hint = text end
    ui.HideTooltip = function() hint = nil end
    local target = editor.readTarget
    eq(target.shown, true)
    eq(target.available, false, "an unreadable player cannot be imported")
    target:OnEnter()
    eq(hint, "Target a player first.")
    target:OnLeave()
    eq(hint, nil)
    local unitName = env.UnitNameUnmodified
    env.UnitNameUnmodified = function(unit)
        if unit == "target" then return "Robin", "Lake" end
        return unitName(unit)
    end
    eq(target.events.PLAYER_TARGET_CHANGED, true)
    target:OnEvent("PLAYER_TARGET_CHANGED")
    eq(target.available, true)
    target.click()
    eq(editor.name.box:GetText(), "Robin Lake")
    env.UnitIsPlayer = function(unit) return unit ~= "target" end
    target:OnEvent("PLAYER_TARGET_CHANGED")
    eq(target.available, false, "an NPC cannot be imported")
    eq(editor.name.box:GetText(), "Robin Lake", "losing a target preserves the draft")
    assert(ui:Open("notes", profile))
    editor.note.box:SetText("Unsaved")
    assert(ui:Open("notes"))
    eq(editor.note.box:GetText(), "Unsaved", "active tab preserves the draft")
    assert(ui:Open("notes", profile))
    local function Rename(name)
        local box = editor.name.box
        box:SetText(name)
        if box.OnTextChanged then box:OnTextChanged(true) end
    end
    Rename(" ")
    eq(editor.actions[1].available, false)
    eq(editor.delete.shown, false)
    Rename("alice storm")
    eq(editor.actions[1].available, true)
    eq(editor.classChoice.value, "PRIEST", "case-only edit keeps profile class")
    Rename("Alice Moon")
    eq(editor.classChoice.value, false, "changing identity resets prefilled class")
    editor:Save()
    eq(notes:Find("Alice Moon").classFile, nil)
    eq(notes:Find("Alice Moon").guid, nil)
    assert(ui:Open("notes", profile))
    eq(editor.name.box:GetText(), "Alice Storm", "explicit navigation replaces the draft")
    editor.classChoice.pick("MAGE")
    Rename("Alice Sun")
    editor:Save()
    eq(notes:Find("Alice Sun").classFile, "MAGE", "explicit selection survives rename")
    assert(ui:Open("notes", profile))
    editor:Save()
    eq(editor.delete.shown, true)
    eq(target.shown, false)
    eq(target.events.PLAYER_TARGET_CHANGED, nil)
    eq(editor.actions[1].primary, true)
    eq(editor.actions[3].primary, false, "Save is the only primary action when editing")
    eq(notes:Find("Alice Storm").classFile, "PRIEST")
    assert(ui:Open("notes", profile))
    editor.classChoice.pick(editor.classChoice.entries[1].value)
    editor:Save()
    eq(notes:Find("Alice Storm").classFile, nil, "unknown clears even with unit information")
    eq(notes:Find("Alice Storm").guid, "Player-Storm")
    editor:Edit(nil)
    editor:Leave()
    eq(target.events.PLAYER_TARGET_CHANGED, nil, "a closed editor stops following the target")
end

local function TestHostNavMeasurement(eq)
    local env, addon = Fixture()
    local function Noop() end
    local timers = {}
    env.C_Timer = {
        NewTimer = function(delay, fn)
            local handle = { delay = delay, fn = fn, cancelled = false }
            function handle:Cancel() self.cancelled = true end
            timers[#timers + 1] = handle
            return handle
        end,
        After = Noop,
    }
    env.UISpecialFrames = {}
    env.InCombatLockdown = function() return false end
    local fontReady = false
    local function MakeWidget()
        local w = { width = 0, height = 20, shown = true, text = "", scripts = {}, points = {} }
        function w:Show() self.shown = true end
        function w:Hide() self.shown = false end
        function w:SetShown(v) self.shown = v == true end
        function w:IsShown() return self.shown end
        function w:IsMouseOver() return false end
        function w:SetSize(width, height) self.width, self.height = width, height end
        function w:SetWidth(width) self.width = width end
        function w:SetHeight(height) self.height = height end
        function w:GetWidth() return self.width end
        function w:GetHeight() return self.height end
        function w:GetLeft() return nil end
        function w:GetTop() return nil end
        function w:SetPoint(a, b, c, d, e) self.points[#self.points + 1] = { a, b, c, d, e } end
        function w:ClearAllPoints() self.points = {} end
        function w:SetAllPoints() end
        function w:SetFrameStrata() end
        function w:SetFrameLevel() end
        function w:GetFrameLevel() return 1 end
        function w:SetToplevel() end
        function w:SetScale() end
        function w:EnableMouse() end
        function w:EnableMouseWheel() end
        function w:RegisterEvent() end
        function w:UnregisterEvent() end
        function w:SetScript(name, fn) self.scripts[name] = fn end
        function w:HookScript() end
        function w:SetColorTexture() end
        function w:SetTexture() end
        function w:SetTextColors() end
        function w:SetSelected() end
        function w:SetActive(v) self.active = v == true end
        function w:SetText(t) self.text = t or "" end
        function w:GetText() return self.text end
        function w:CreateTexture() return MakeWidget() end
        function w:GetUnboundedStringWidth()
            if not fontReady then return 0 end
            return 64
        end
        function w:GetStringWidth()
            if not fontReady then return 0 end
            return 64
        end
        return w
    end
    env.CreateFrame = function() return MakeWidget() end
    local rectArgs = {}
    local motion = {
        SetPresence = Noop,
        Presence = Noop,
        FinishRect = Noop,
        FinishPlacement = Noop,
        CapturePosition = Noop,
        StopAll = Noop,
        Rect = function(_, target, x, y, width, height)
            rectArgs = { target = target, x = x, y = y, width = width, height = height }
        end,
    }
    local theme = {
        headerHeight = 56, pageInset = 12, sidebarWidth = 208, contentGap = 16, mainInset = 16,
        navGap = 32, logoSize = 28, hostNavTextReserve = 38, hostSettingsTextReserve = 52,
        hostIconLeftX = 4, hostIconWidth = 22, hostLabelLeftX = 34, hostUnderlineHeight = 3,
        windowNavMotionDuration = 0, brand = { 1, 0.3, 0.3, 1 }, accent = { 1, 0.3, 0.3, 1 },
    }
    local C = {
        Text = function() return MakeWidget() end,
        SetLineHeight = Noop,
        Glyph = function() return MakeWidget() end,
        Style = function() return { Bind = Noop, SetState = Noop } end,
        Button = function() local b = MakeWidget(); b.label = MakeWidget(); return b end,
        IconButton = function() return MakeWidget() end,
        Icon = function() return MakeWidget() end,
        Shadow = function() return MakeWidget() end,
        Panel = function() return MakeWidget() end,
        Draggable = function() return { AddHandle = Noop, Stop = Noop } end,
    }
    local ctx = {
        C = C, Theme = theme, Motion = motion,
        SetWindow = Noop, Resume = Noop, Hide = Noop, ClearFocus = Noop,
        CloseMenu = Noop, IsMenuOpen = function() return false end,
        GetFontSize = function(_, key) return key == "font20" and 20 or 14 end,
        Hex = function() return "|cffff4444" end,
        SetText = function(_, label, text) label:SetText(text) end,
    }
    local labels = {
        find = "寻求组队", create = "创建组队", notes = "荔枝笔记",
        settings = "设置", brandName = "荔枝", brandSuffix = "组队",
    }
    addon.Appearance = {
        GetWindowSize = function() return 980, 620 end,
        GetUIScale = function() return 1 end,
    }
    addon.CreateBrandMotion = function() return { Play = Noop, Stop = Noop } end
    addon.UIMedia = function(f) return f end
    addon.Loader:MarkReady("group", {})
    addon.Registry:RegisterPage("find", { kind = "primary", order = 10, labelKey = "find" })
    addon.Registry:RegisterPage("create", { kind = "primary", order = 20, labelKey = "create" })
    addon.Registry:RegisterPage("notes", { kind = "primary", order = 30, labelKey = "notes" })
    addon.Registry:RegisterPage("settings", { kind = "utility", order = 40, labelKey = "settings" })
    local ui = {
        C = C, Theme = theme, Pages = {},
        T = function(_, key) return labels[key] or key end,
        GetContext = function() return ctx end,
        GetMotion = function() return motion end,
        Element = Noop,
        IsPresenceMoving = function() return false end,
        RevealPage = Noop,
        HideTooltip = Noop,
        productMedia = function(f) return f end,
        Resize = {
            Fit = function(_, _, w, h) return w or 980, h or 620 end,
            Create = Noop, Stop = Noop,
        },
        OverlayHost = {
            New = function()
                return { CloseAll = Noop, Reflow = Noop, HasModal = function() return false end, CloseTop = function() return false end }
            end,
        },
        Native = { ReleaseComment = Noop, ClearFocus = Noop, SyncFont = Noop },
    }
    ui.Pages.find = function()
        return {
            Enter = function(self) self.active = true end,
            Leave = function(self) self.active = nil end,
            Reflow = Noop,
        }
    end
    addon.UI = ui
    Load(env, "LycheeGroupForever_UI", {}, { "Host", "Contacts" })

    ui:Build()
    eq(ui.navDirty, true, "hidden build marks navigation dirty for post-show remeasurement")
    eq(#timers, 0, "hidden build does not arm any timer")
    local findBtn = ui.navItems.find
    local createBtn = ui.navItems.create
    eq(findBtn.labelWidth, 56, "cold font falls back to non-zero UTF-8 estimate so nav icons never collide")
    eq(createBtn.navX, findBtn:GetWidth() + theme.navGap, "create tab starts past estimated find tab width")

    assert(ui:Open("find"))
    eq(#timers, 1, "cold font still zero after show schedules bounded remeasure timer")
    eq(rectArgs.width, 56, "underline uses non-zero width on first frame")

    fontReady = true
    timers[1].fn()
    eq(findBtn.labelWidth, 64, "remeasure timer snaps labelWidth to exact native width once font is ready")
    eq(createBtn.navX, 64 + theme.hostNavTextReserve + theme.navGap, "create tab repositions to exact measured spacing")
    eq(rectArgs.width, 64, "underline width updates to exact measured label width")
    eq(ui.navDirty, nil, "navDirty clears once all labels measure positive")

    fontReady = false
    ui:RefreshNavigation()
    eq(#timers, 2, "unmeasured visible refresh schedules retry timer")
    local liveNotes, previewNotes = {}, {}
    addon.Registry:RegisterService("notes", liveNotes)
    ui:SetSandboxProviders(nil, previewNotes)
    eq(ui:GetNotes(), previewNotes)
    eq(ui.current.controller.active, true)
    function ui:onSandboxHide()
        self:ClearSandboxProviders()
    end
    eq(ui:Hide(), true)
    eq(ui.current.controller.active, nil, "closing a preview does not start a live page during fade")
    eq(ui:GetNotes(), liveNotes, "closing the preview restores notes before the fade ends")
    ui:FinishHide()
    eq(timers[2].cancelled, true, "closing host cancels pending nav remeasure timer")
end

local function Run(eq)
    TestStore(eq)
    TestAdapters(eq)
    TestLoad(eq)
    TestReminderCycles(eq)
    TestInviteOnlyLogin(eq)
    TestBlockedLeaders(eq)
    TestNoteEditor(eq)
    TestHostNavMeasurement(eq)
end

if arg and arg[0] and arg[0]:match("test_notes_domain%.lua$") then
    local count = 0
    Run(function(actual, expected, label)
        count = count + 1
        if actual ~= expected then
            error((label or "value") .. " expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
        end
    end)
    print(("notes_domain: %d assertions passed (%s)"):format(count, _VERSION))
end

return Run
