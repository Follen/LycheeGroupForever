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
    eq(store:Export(), "LGFN1:")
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
    eq(store:Find("ALICE-MOON").rating, "blocked")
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
    eq(store:List({ rating = "blocked", query = "Alice" })[1].key, "Alice Moon")
    eq(#store:List({ rating = "recommended", query = "MOON" }), 0)
    eq(store:List()[1].key, "Alice Moon")
    eq(store:List({ sort = "updatedAt", descending = false })[1].key, "Alice Storm")
    eq(store:List({ sort = "name" })[1].key, "Alice Moon")
    eq(store:List({ sort = "name", descending = true })[1].key, "Alice Storm")
    eq(store:List({ sort = "rating" })[1].key, "Alice Moon")
    eq(store:List({ sort = "rating", descending = true })[1].key, "Alice Storm")
    local invalid, err = store:Save("Alice Other", { guid = "Player-Moon" }, 20)
    eq(invalid, nil)
    eq(err, "duplicateGUID")
    eq(store:Save("Alice Other", { rating = {} }, 20), nil)
    eq(store:Save("Alice Other", { tags = { [2] = "gap" } }, 20), nil)
    eq(store:Save("Alice Other", { specID = 1.5 }, 20), nil)
    eq(store:Save("Alice Other", {}, math.huge), nil)

    local export = store:Export()
    eq(export:sub(1, 6), "LGFN1:")
    eq(export:find("\n", 1, true), nil)
    eq(export:find("|", 1, true), nil)
    local restored = assert(Store.New(I))
    changed = restored:Import(export, "replace")
    eq(changed["Alice Storm"], true)
    eq(changed["Alice Moon"], true)
    eq(restored:Find("Alice Storm").note, note)
    eq(restored:Find("Alice Storm").specID, 9)
    eq(restored:Find("Alice Storm").tags[2], "队友,之一")
    eq(restored:FindByGUID("Player-Storm").classFile, "PRIEST")
    eq(restored:Export(), export)
    eq(next(restored:Import(export, "merge")), nil)
    eq(next(restored:Import(export, "replace")), nil)

    local examples = {
        "LGFN2:", "LGFN1:missing", export .. ";", export .. "\n",
        "LGFN1:Alice Storm,,,,n,1,1,abc%Q5", "LGFN1:Alice Storm,,,,n,1,1,abc%",
        "LGFN1:Alice Storm,,,,n,1,1,abc|", "LGFN1:Alice Storm,,,,x,1,1,",
        "LGFN1:Alice Storm,,,,n,0,1,", "LGFN1:Alice Storm,,,,n,9007199254740992,0,",
        "LGFN1:Alice Storm,,,oops,n,1,1,", "LGFN1:Alice,,,,n,1,1,",
        "LGFN1:Alice Storm,,,,n,1,1,;alice storm,,,,n,1,1,",
        "LGFN1:Alice Storm,Player-One,,,n,1,1,;Alice Moon,Player-One,,,n,1,1,",
    }
    for _, malformed in ipairs(examples) do
        local result, message = restored:Import(malformed, "replace")
        eq(result, nil, malformed)
        eq(message, "invalidFormat", malformed)
        eq(restored:Export(), export)
    end
    local result, message = restored:Import(export, "invalid")
    eq(result, nil)
    eq(message, "invalidMode")
    result, message = restored:Import("LGFN1:Alice Other,Player-Moon,,,n,1,1,", "merge")
    eq(result, nil)
    eq(message, "duplicateGUID")
    eq(restored:Export(), export)

    local edited, updated = store:Save("ALICE STORM", { note = "Updated", guid = false }, 30)
    eq(edited.key, "Alice Storm")
    eq(edited.createdAt, 12)
    eq(edited.updatedAt, 30)
    eq(updated["Alice Storm"], true)
    eq(store:FindByGUID("Player-Storm"), nil)
    eq(#store:List({ query = "heals" }), 0)
    eq(next(select(2, store:Save("Alice Storm", { note = "Updated" }, 40))), nil)
    eq(store:Find("Alice Storm").updatedAt, 30)
    changed = restored:Import(store:Export(), "merge")
    eq(changed["Alice Storm"], true)
    eq(changed["Alice Moon"], nil)
    eq(restored:Find("Alice Storm").note, "Updated")
    eq(next(restored:Import(export, "merge")), nil)
    changed = restored:Import("LGFN1:Alice Storm,,,,n,1,1,replacement", "replace")
    eq(changed["Alice Storm"], true)
    eq(changed["Alice Moon"], true)
    eq(restored:Find("Alice Moon"), nil)
    eq(restored:Find("Alice Storm").note, "replacement")
    eq(restored:Remove("aLiCe StOrM")["Alice Storm"], true)
    eq(restored:HasRecords(), false)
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
    eq(decoration.badge.id, "recommended")
    eq(decoration.badge.label, "Recommended")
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
    addon:SetSetting("reminders", "positive")
    eq(roster.acquired, 2)
    eq(#state.messages, 4)
    addon:SetSetting("reminders", "caution")
    eq(#state.messages, 5)
    eq(state.messages[5]:find("Alice Moon joined", 1, true) ~= nil, true)
    addon:SetSetting("notesEnabled", false)
    eq(roster.released, 2)
    eq(decor[1].decorate("Alice Moon"), nil)
    eq(notes:Remove("ALICE STORM"), true)
    eq(changed[3]["Alice Storm"], true)
    eq(addon:GetSetting("notesHasRecords"), true)
    local batch = notes:Import("LGFN1:Chen River,,,,r,100,90,好队友", "replace")
    eq(batch["Alice Moon"], true)
    eq(batch["Chen River"], true)
    eq(batch["Alice Storm"], nil)
    eq(changed[4], batch)
    addon:SetSetting("notesEnabled", true)
    eq(roster.acquired, 3)
    eq(notes:Remove("Chen River"), true)
    eq(roster.released, 3)
    eq(frame.events.PARTY_INVITE_REQUEST, nil)
    eq(changed[5]["Chen River"], true)
    eq(notes:Remove("Chen River"), false)
    eq(#changed, 5)
    eq(addon:GetSetting("notesHasRecords"), false)
    eq(next(env.LycheeGroupForeverNotesDB.records), nil)
    eq(notes:Export(), "LGFN1:")
    addon.locale = "zhCN"
    local result, err = notes:Import("bad input")
    eq(result, nil)
    eq(err, "这段文本不是有效的玩家记录导出。")
    eq(notes:T("recommended"), "推荐")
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
    eq(directAddon:GetService("notes"):Find("Alice Storm").rating, "recommended")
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

local function Run(eq)
    TestStore(eq)
    TestAdapters(eq)
    TestLoad(eq)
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
