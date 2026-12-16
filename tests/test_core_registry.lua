return function(eq, fixture)
    local env, load, private = fixture()
    local frames, nativeLoads = {}, {}
    env.CreateFrame = function(kind)
        eq(kind, "Frame")
        local frame = { events = {} }
        function frame:SetScript(script, callback) self[script] = callback end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:UnregisterAllEvents() self.events = {} end
        function frame:Fire(event, ...)
            if self.events[event] then self:OnEvent(event, ...) end
        end
        frames[#frames + 1] = frame
        return frame
    end
    env.GetLocale = function() return "enUS" end
    local activeListing = false
    env.C_LFGList = { HasActiveEntryInfo = function() return activeListing end }
    local reported
    env.geterrorhandler = function() return function(err) reported = err end end
    local addon = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat",
        "Platform/Identity", "Platform/WorldData", "Platform/Roster", "Configuration", "FindPreferences",
        "BlockedLeaders", "Core", "ActivityLabels", "Presentation")
    local R, E, L = addon.Registry, addon.Events, addon.Loader
    local config = addon.Configuration

    eq(#frames, 1, "core owns the only frame before login")
    eq(frames[1].events.ADDON_LOADED, true)
    eq(frames[1].events.PLAYER_LOGIN, true)
    local starts = {}
    for _, name in ipairs({ "Appearance", "Fonts", "Floating", "Minimap", "Entrypoints" }) do
        addon[name] = { Initialize = function() starts[#starts + 1] = name end }
    end
    private.LycheeUI = {}
    eq(addon:GetUI(), private.LycheeUI)
    eq(addon:GetService("configuration"), config)
    eq(addon:GetService("findPreferences"), addon.FindPreferences)
    eq(addon:GetSetting("notesEnabled"), true)
    frames[1]:Fire("ADDON_LOADED", "DifferentAddon")
    eq(#starts, 0)
    frames[1]:Fire("ADDON_LOADED", "LycheeGroupForever")
    eq(starts[1], "Appearance")
    eq(frames[1].events.ADDON_LOADED, nil)
    frames[1]:Fire("PLAYER_LOGIN")
    frames[1]:Fire("PLAYER_LOGIN")
    eq(table.concat(starts, ","), "Appearance,Fonts,Floating,Minimap,Entrypoints")
    eq(next(frames[1].events), nil)
    eq(#frames, 1, "roster remains inactive")
    eq(next(nativeLoads), nil, "cold login loads no module")
    eq(env.LycheeGroupForeverDB, nil)
    eq(env.LycheeGroupForeverPrefsDB, nil)
    eq(addon:GetDefaultPage(), "find")
    activeListing = true
    eq(addon:GetDefaultPage(), "create")
    activeListing = false
    eq(addon:Hide(), false)
    eq(addon:IsOpen(), false)

    local owner, order, second = {}, {}
    E:On("example", function(one, missing, three)
        order[#order + 1] = one .. tostring(missing) .. three
        E:Off(second)
        E:On("example", function() order[#order + 1] = "late" end)
    end, owner)
    second = E:On("example", function() order[#order + 1] = "removed" end)
    E:On("example", function() error("test listener") end, owner)
    E:On("example", function() order[#order + 1] = "last" end)
    E:Emit("example", "one", nil, "three")
    eq(table.concat(order, ","), "onenilthree,last")
    eq(reported:match("test listener"), "test listener")
    reported = nil
    eq(E:Off(second), false)
    eq(E:OffOwner(owner), 2)
    E:Emit("example")
    eq(table.concat(order, ","), "onenilthree,last,last,late")
    eq(E:OffOwner(owner), 0)

    local depth, nested
    E:On("nested", function(value)
        depth = value
        if value == 1 then E:Emit("nested", 2) end
    end)
    E:On("nested", function(value) nested = (nested or "") .. value end)
    E:Emit("nested", 1)
    eq(depth, 2)
    eq(nested, "21")
    eq(pcall(function() E:On(false, function() end) end), false)
    eq(pcall(function() E:On("event", true) end), false)

    local pages = R:GetPages()
    eq(#pages, 4)
    eq(pages[1].id, "find")
    eq(pages[2].module, "group")
    eq(pages[3].module, "notes")
    eq(pages[4].id, "settings")
    eq(pages[4].kind, "utility")
    pages[1].id = "changed"
    eq(R:GetPages()[1].id, "find")
    eq(R:GetPage("find").labelKey, "find")
    eq(R:RegisterPage("find", {}), nil)

    local registered = {}
    E:On(E.CONTRIBUTION_REGISTERED, function(kind, entry)
        registered[#registered + 1] = kind .. ":" .. entry.id
        entry.order = 101
    end)
    local points = {
        { "RegisterSettingsSection", "GetSettingsSections", "settingsSection" },
        { "RegisterFloatingProvider", "GetFloatingProviders", "floatingProvider" },
        { "RegisterPlayerDecorator", "GetPlayerDecorators", "playerDecorator" },
        { "RegisterThemeTokens", "GetThemeTokenProviders", "themeTokens" },
        { "RegisterWakeEvent", "GetWakeEvents", "wakeEvent" },
        { "RegisterSlashCommand", "GetSlashCommands", "slashCommand" },
    }
    for _, point in ipairs(points) do
        eq(R[point[2]](R)[1], nil)
        R[point[1]](R, "zeta", { order = 1 })
        R[point[1]](R, { id = "alpha", order = 1 })
        R[point[1]](R, { id = "last", order = 2 })
        local entries = R[point[2]](R)
        eq(entries[1].id, "alpha")
        eq(entries[2].id, "zeta")
        eq(entries[3].order, 2)
        eq(registered[#registered], point[3] .. ":last")
    end

    local service, custom = {}, {}
    eq(R:RegisterService("custom", service), service)
    eq(R:RegisterService("custom", {}), nil)
    eq(R:GetService("custom"), service)
    eq(R:RegisterModule("custom", custom), custom)
    eq(R:GetModule("custom"), custom)
    eq(R:RegisterModule("custom", custom), custom)
    eq(R:RegisterModule("custom", {}), nil)
    eq(R:ListModules()[1].id, "custom")
    eq(R:ListModules()[1].module, custom)

    local loading, readyCalls, initCalls = {}, 0, 0
    local group = { Initialize = function()
        initCalls = initCalls + 1
        eq(L:GetState("group"), "loading")
        eq(L:EnsureModule("group"), nil)
    end }
    local host = {
        Open = function(self, id, context) self.shown, self.pageID, self.context = true, id, context end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
    }

    env.C_AddOns = {
        IsAddOnLoaded = function(name)
            if loading[name] then return true, false end
            return false, false
        end,
        LoadAddOn = function(name)
            nativeLoads[name] = (nativeLoads[name] or 0) + 1
            if name == "LycheeGroupForever_Group" then
                eq(L:GetState("group"), "loading")
                eq(L:MarkReady("group", group), group)
                eq(readyCalls, 0)
            elseif name == "LycheeGroupForever_UI" then
                R:RegisterModule("ui", host)
            elseif name == "LycheeGroupForever_Notes" then
                return false, "MISSING"
            elseif name == "BrokenAddon" then
                R:RegisterModule("broken", { Initialize = function() error("bad bootstrap") end })
            end
            return true
        end,
    }
    env.ADDON_MISSING = "Missing package"
    eq(L:GetState("group"), "unloaded")
    eq(type(L:OnModuleReady("group", function(module, id)
        readyCalls = readyCalls + 1
        eq(id, "group")
        eq(module, group)
        eq(L:GetState(id), "ready")
    end)), "table")
    local context = { activityID = 827 }
    eq(addon:Open("find", context), true)
    eq(host.pageID, "find")
    eq(host.context, context)
    eq(addon:IsOpen(), true)
    eq(readyCalls, 1)
    eq(initCalls, 1)
    eq(L:EnsureModule("group"), group)
    eq(L:EnsureModules({ "group", "ui" }).ui, host)
    eq(L:OnModuleReady("group", function() readyCalls = readyCalls + 1 end), nil)
    eq(readyCalls, 2)
    eq(reported, nil)
    eq(nativeLoads.LycheeGroupForever_Group, 1)
    eq(nativeLoads.LycheeGroupForever_UI, 1)
    eq(addon:Toggle(), true)
    eq(addon:IsOpen(), false)
    eq(addon:Open("settings"), true)
    eq(host.pageID, "settings")
    eq(addon:Open("unknown"), false)
    eq(addon:Open("notes"), false)
    local state, reason = L:GetState("notes")
    eq(state, "failed")
    eq(reason:match("Missing package"), "Missing package")
    eq(L:EnsureModule("notes"), nil)
    eq(L:OnModuleReady("notes", function() error("should not run") end), nil)
    eq(nativeLoads.LycheeGroupForever_Notes, 1)
    eq(L:RegisterManifest("pending", "PendingAddon"), true)
    loading.PendingAddon = true
    eq(L:EnsureModule("pending"), nil)
    eq(L:GetState("pending"), "unloaded")
    eq(nativeLoads.PendingAddon, nil)
    loading.PendingAddon = nil
    eq(L:EnsureModule("pending"), nil)
    eq(L:GetState("pending"), "failed")
    eq(nativeLoads.PendingAddon, 1)
    eq(L:RegisterManifest("broken", "BrokenAddon"), true)
    eq(L:EnsureModule("broken"), nil)
    local broken, details = L:GetState("broken")
    eq(broken, "failed")
    eq(details:match("bad bootstrap"), "bad bootstrap")
    eq(L:EnsureModule("unknown"), nil)
    eq(L:RegisterManifest("external", "ExternalAddon"), true)
    eq(L:MarkReady("external", custom), custom)
    eq(L:GetState("external"), "ready")
    eq(L:EnsureModule("external"), custom)
    eq(nativeLoads.ExternalAddon, nil)

    local notifications, payload = 0
    E:On(E.CONFIGURATION_CHANGED, function(changes)
        notifications, payload = notifications + 1, changes
    end)
    eq(config:Set({ ["settings.minimap"] = false, ["settings.fontScale"] = "large" }), false)
    eq(config:GetSetting("minimap"), true)
    eq(notifications, 0)
    eq(env.LycheeGroupForeverDB, nil)
    eq(config:Set({ ["settings.minimap"] = false, ["settings.rememberFilters"] = false }), true)
    eq(notifications, 1)
    eq(payload["settings.minimap"].old, true)
    eq(payload["settings.minimap"].new, false)
    eq(payload["settings.rememberFilters"].storage, "character")
    eq(env.LycheeGroupForeverDB.schema, 1)
    eq(env.LycheeGroupForeverPrefsDB.schema, 1)
    eq(addon:SetSetting("minimap", false), true)
    eq(notifications, 1)
    eq(config:Reset({ "settings.minimap", "settings.rememberFilters" }), true)
    eq(notifications, 2)
    eq(addon:GetSetting("minimap"), true)
    eq(env.LycheeGroupForeverDB.settings["settings.minimap"], nil)
    eq(addon:SetSetting("language", "zhCN"), true)
    eq(addon:T("notes"), "玩家记录")

    local W, P = addon.Platform.WorldData, addon.Presentation
    eq(W.ClassIDs.DRUID, 11)
    eq(W.ClassIDs.DEATHKNIGHT, nil)
    eq(W.HasBloodlust("SHAMAN"), true)
    eq(W.HasBloodlust("MAGE"), false)
    eq(#W.RaidBuffs, 9)
    eq(W.GetDungeonEntrance(829), 805)
    eq(W.GetDungeonEntrance(837), 812)
    eq(W.GetDungeonEntrance(811), nil)
    eq(W.GetDungeonEntrance(815), 813)
    eq(W.GetDungeonEntrance(1603), 816)
    eq(addon.ActivityLabels.CategoryIcon(116), addon.Media("flag.tga"))
    eq(addon.ActivityLabels.CategoryIcon("118"), addon.UIMedia("pvp-battleground.tga"))
    eq(P.FormatAge(3600), "1 小时前")
    eq(P.FormatLevel(20, 30), "20–30 级")
    eq(P.Activity({ categoryID = 114 }).rosterMode, "groups")

    local roster = addon.Platform.Roster
    local raidUnits = { raid1 = "remote", raid2 = "self", raid3 = "other" }
    env.IsInRaid = function() return true end
    env.IsInGroup = function() return true end
    env.UnitGUID = function(unit) return raidUnits[unit] end
    env.UnitIsUnit = function(unit, player) return player == "player" and raidUnits[unit] == "self" end
    env.UnitIsGroupLeader = function(unit) return unit == "player" or raidUnits[unit] == "self" end
    env.UnitIsPlayer = function() return true end
    env.UnitName = function(unit) return "First", raidUnits[unit] end
    env.GetRaidRosterInfo = function(index) return nil, nil, index end
    env.GetNumGroupMembers = function() return 3 end
    env.UnitClass = function() return "Warrior", "WARRIOR" end
    env.UnitLevel = function() return 60 end
    local roleMap = { raid1 = "TANK", raid2 = "DAMAGER", raid3 = "HEALER" }
    env.UnitGroupRolesAssigned = function(unit) return roleMap[unit] or "DAMAGER" end
    env.UnitIsConnected = function() return true end
    env.Enum = { LootMethod = { Masterlooter = 2 } }
    env.C_PartyInfo = { GetLootMethod = function() return 2, nil, 2 end }
    local now, timers, requests = 100, {}, {}
    env.GetTime = function() return now end
    env.InCombatLockdown = function() return false end
    env.CanInspect = function() return true end
    env.NotifyInspect = function(unit) requests[#requests + 1] = unit end
    env.C_SpecializationInfo = { GetInspectSpecialization = function() return 77 end }
    env.C_Timer = { NewTimer = function(delay, callback)
        local timer = { delay = delay, callback = callback, Cancel = function(self) self.cancelled = true end }
        timers[#timers + 1] = timer
        return timer
    end }
    local consumer1, consumer2 = {}, {}
    eq(roster:Acquire(consumer1), roster)
    eq(roster:Acquire(consumer1), roster)
    eq(roster:Acquire(consumer2), roster)
    eq(#frames, 2)
    eq(#roster:Get(), 3)
    eq(roster:Get()[2].isSelf, true)
    eq(roster:GetAuthority().isLeader, true)
    eq(roster:GetAuthority().isMasterLooter, true)
    eq(roster:CanManageListing(), true)
    eq(requests[1], "raid1")
    eq(#requests, 1)
    eq(timers[1].delay, 5)
    frames[2]:Fire("INSPECT_READY", "other")
    eq(#requests, 1)
    now = now + 1
    frames[2]:Fire("INSPECT_READY", "remote")
    eq(timers[1].cancelled, true)
    eq(roster:Get()[1].specID, 77)
    eq(timers[2].delay, 1)
    now = now + timers[2].delay
    timers[2].callback()
    eq(requests[2], "raid3")
    eq(roster:Release(consumer1), true)
    eq(frames[2].events.INSPECT_READY, true)
    eq(roster:Release(consumer1), false)
    eq(roster:Release(consumer2), true)
    eq(timers[3].cancelled, true)
    eq(next(frames[2].events), nil)
    eq(#roster:Get(), 0)
    eq(roster:GetAuthority().isMasterLooter, true)

    local callback
    local library = {
        RegisterGroup = function(owner, listener) eq(owner, roster); callback = listener end,
        UnregisterGroup = function(owner) eq(owner, roster); callback = nil end,
    }
    env.LibStub = { GetLibrary = function(_, name, silent)
        eq(name, "LibSpecialization")
        eq(silent, true)
        return library
    end }
    eq(roster:Acquire(consumer1), roster)
    eq(type(callback), "function")
    eq(#frames, 2)
    eq(#requests, 2)
    callback(43, nil, nil, "First other")
    eq(roster:Get()[3].specID, 43)
    eq(roster:Get()[1].specID, nil)
    env.C_PartyInfo.GetLootMethod = function() return 2, nil, 1 end
    frames[2]:Fire("PARTY_LOOT_METHOD_CHANGED")
    eq(roster:GetAuthority().isMasterLooter, false)
    eq(frames[2].events.PLAYER_ROLES_ASSIGNED, true)
    eq(frames[2].events.ROLE_CHANGED_INFORM, true)
    eq(roster:GetAuthority().canManageRoles, true)
    eq(roster:Get()[2].role, "DAMAGER")
    roleMap.raid2 = "HEALER"
    frames[2]:Fire("PLAYER_ROLES_ASSIGNED")
    eq(roster:Get()[2].role, "HEALER")
    roleMap.raid2 = "TANK"
    frames[2]:Fire("ROLE_CHANGED_INFORM")
    eq(roster:Get()[2].role, "TANK")
    eq(roster:Release(consumer1), true)
    eq(callback, nil)
    eq(next(frames[2].events), nil)

    do
        env.LibStub = nil
        env.IsInRaid = function() return false end
        raidUnits = { player = "self", party1 = "other", party2 = "remote" }
        env.GetNumSubgroupMembers = function() return raidUnits.party2 and 2 or 1 end
        env.CanInspect = function(unit) return raidUnits[unit] == "remote" end
        local readUnit, spec = nil, 88
        env.C_SpecializationInfo.GetInspectSpecialization = function(unit)
            readUnit = unit
            return spec
        end
        now = now + 5
        roster:Acquire(consumer1)
        eq(requests[#requests], "party2")
        raidUnits.party1, raidUnits.party2 = "remote", nil
        frames[2]:Fire("GROUP_ROSTER_UPDATE")
        frames[2]:Fire("INSPECT_READY", "other")
        eq(readUnit, nil)
        frames[2]:Fire("INSPECT_READY", "remote")
        eq(readUnit, "party1", "inspect follows moved GUID")
        eq(roster:Get()[2].specID, 88)
        now, spec = now + 5, 0
        frames[2]:Fire("PLAYER_SPECIALIZATION_CHANGED", "party1")
        local sent = #requests
        frames[2]:Fire("INSPECT_READY", "remote")
        eq(roster:Get()[2].specID, nil)
        now = now + 5
        if not timers[#timers].cancelled then timers[#timers].callback() end
        eq(#requests, sent + 1, "unreadable spec can be retried")
        eq(requests[#requests], "party1")
        now = now + 5
        timers[#timers].callback()
        eq(#requests, sent + 2, "timeout releases retry for a present member")
        spec = 99
        frames[2]:Fire("INSPECT_READY", "remote")
        eq(roster:Get()[2].specID, 99)
        now = now + 5
        frames[2]:Fire("PLAYER_SPECIALIZATION_CHANGED", "party1")
        raidUnits.party1, raidUnits.party2 = "other", "remote"
        frames[2]:Fire("INSPECT_READY", "remote")
        eq(readUnit, "party2", "inspect can precede roster notification")
        eq(roster:Get()[2].specID, nil)
        eq(roster:Get()[3].specID, 99)
        roster:Release(consumer1)

        now, spec = now + 5, 0
        env.CanInspect = function() return true end
        roster:Acquire(consumer1)
        eq(requests[#requests], "party1")
        frames[2]:Fire("INSPECT_READY", "other")
        eq(timers[#timers].delay, 2)
        now = now + 2
        timers[#timers].callback()
        eq(requests[#requests], "party2", "failed first read does not starve the next player")
        frames[2]:Fire("INSPECT_READY", "remote")
        eq(timers[#timers].delay, 3)
        roster:Release(consumer1)
        eq(timers[#timers].cancelled, true, "last release cancels delayed retries")
    end

    local roleSetCalls, rolePollCount = {}, 0
    env.UnitSetRole = function(unit, role)
        roleSetCalls[#roleSetCalls + 1] = unit .. ":" .. role
        return true
    end
    env.InitiateRolePoll = function()
        rolePollCount = rolePollCount + 1
    end
    eq(addon.Platform.Compat.SetPlayerRole("NONE"), false)
    eq(addon.Platform.Compat.SetUnitRole("", "TANK"), false)
    eq(#roleSetCalls, 0)
    env.InCombatLockdown = function() return true end
    eq(addon.Platform.Compat.SetPlayerRole("TANK"), false)
    eq(addon.Platform.Compat.InitiateRolePoll(), false)
    eq(#roleSetCalls, 0)
    eq(rolePollCount, 0)
    env.InCombatLockdown = function() return false end
    eq(addon.Platform.Compat.SetPlayerRole("TANK"), true)
    eq(addon.Platform.Compat.SetUnitRole("party1", "HEALER"), true)
    eq(addon.Platform.Compat.InitiateRolePoll(), true)
    eq(roleSetCalls[1], "player:TANK")
    eq(roleSetCalls[2], "party1:HEALER")
    eq(rolePollCount, 1)

    local savedScopes = {}
    local currentBindingSet = 0
    env.GetCurrentBindingSet = function() return currentBindingSet end
    env.SaveBindings = function(scope)
        if scope ~= 1 and scope ~= 2 then error("Usage: SaveBindings(1||2)") end
        savedScopes[#savedScopes + 1] = scope
        return true
    end
    local compat = addon.Platform.Compat
    eq(compat.GetWritableBindingSet(), nil)
    eq(compat.SaveBindings(), false)
    eq(compat.SaveBindings(0), false)
    eq(#savedScopes, 0)
    currentBindingSet = 1
    eq(compat.GetWritableBindingSet(), 1)
    eq(compat.SaveBindings(), true)
    eq(savedScopes[1], 1)
    currentBindingSet = 2
    eq(compat.GetWritableBindingSet(), 2)
    eq(compat.SaveBindings(), true)
    eq(savedScopes[2], 2)

    local B = addon.BlockedLeaders
    local blockEvents = 0
    addon.Events:On(addon.Events.BLOCKED_LEADERS_CHANGED, function() blockEvents = blockEvents + 1 end)
    env.RegionalUniqueNamesEnabled = function() return true end
    env.UnitNameUnmodified = function(unit)
        if unit == "player" then return "Self", "Hero" end
    end
    local selfEntry, selfErr = B:Add("Self Hero")
    eq(selfEntry, nil)
    eq(type(selfErr), "string")
    eq(B:Count(), 0)
    local badEntry, badErr = B:Add("SingleWord")
    eq(badEntry, nil)
    eq(type(badErr), "string")
    local e1, added1 = B:Add("Alice Storm", { classFile = "MAGE" })
    eq(e1.key, "Alice Storm")
    eq(e1.classFile, "MAGE")
    eq(added1, true)
    eq(B:Count(), 1)
    eq(B:IsBlocked("alice storm"), true)
    eq(B:GetSet()["Alice Storm"], true)
    eq(blockEvents, 1)
    local e1Dup, addedDup = B:Add("ALICE-STORM")
    eq(e1Dup.key, "Alice Storm")
    eq(addedDup, false)
    eq(B:Count(), 1)
    local e2, added2 = B:Add("Bob Moon", { classFile = "WARRIOR" })
    eq(e2.key, "Bob Moon")
    eq(added2, true)
    eq(B:Count(), 2)
    eq(#B:List(), 2)
    eq(#B:List("bob"), 1)
    eq(B:List("bob")[1].key, "Bob Moon")
    eq(B:Remove("alice storm"), true)
    eq(B:Remove("alice storm"), false)
    eq(B:IsBlocked("Alice Storm"), false)
    eq(B:Count(), 1)
    eq(B:Clear(), 1)
    eq(B:Clear(), 0)
    eq(B:Count(), 0)
    eq(next(B:GetSet()), nil)

    load("Theme/Defaults", "Theme/Import", "Appearance")
    local function Valid() return true end
    private.LycheeUI = {
        ValidateTheme = function(_, tokens)
            if tokens.broken then return false, "invalid main token" end
            return true, nil, tokens
        end,
        ValidateRecipes = Valid, ValidateUtilities = Valid, ValidateElements = Valid,
    }
    local theme = { schema = 1, name = "Custom", id = "custom", revision = 7,
        appearance = { main = { tokens = { broken = true } }, floating = { tokens = { size = 12 } } } }
    addon:GetDB().themes = { selected = theme.id, packages = { custom = theme } }
    local api = addon.API.Theme
    eq(api:GetStatus().active, theme.id)
    eq(addon.Appearance:GetTheme("floating").size, 12)
    eq(addon.Appearance:GetTheme("main").broken, nil)
    local auto = config:GetSetting("autoWhisper")
    for _, k in ipairs({"find", "solo", "recAsk", "recFull", "selfReply"}) do eq(auto[k .. "On"], false) end
    auto.findOn, auto.findTpl = true, " "
    eq(config:SetSetting("autoWhisper", auto), false)
    eq(config:GetSetting("autoWhisper").findOn, false)
    auto.findTpl = "你好"
    eq(config:SetSetting("autoWhisper", auto), true)
    auto.invalid = true
    eq(config:SetSetting("autoWhisper", auto), false)
    eq(config:GetSetting("autoWhisper").findTpl, "你好")
    local status = api:GetStatus()
    eq(status.active, addon.ThemeDefaults.id, "main scope reports actual fallback")
    eq(status.revision, addon.ThemeDefaults.revision)
    eq(status.selected, theme.id)
    eq(status.pending, true)
    eq(type(status.error), "string")
    eq(status.error:find("invalid main token", 1, true) ~= nil, true)
    eq(addon.Appearance:GetTheme("floating").size, 12)
    theme.appearance.floating.tokens.broken = true
    eq(addon.ThemeService:Load().error:find("invalid main token", 1, true) ~= nil, true)
end
