local function StandaloneFixture()
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local core = {}
    local function Load(...)
        for index = 1, select("#", ...) do
            local path = "addon/LycheeGroupForever/" .. select(index, ...) .. ".lua"
            setfenv(assert(loadfile(path)), env)("LycheeGroupForever", core)
        end
        return env.LycheeGroupForever
    end
    return env, Load
end

local function LoadGroup(env, group, ...)
    for index = 1, select("#", ...) do
        local path = "addon/LycheeGroupForever_Group/" .. select(index, ...) .. ".lua"
        setfenv(assert(loadfile(path)), env)("LycheeGroupForever_Group", group)
    end
    return group
end

local function TestDomain(eq)
    local env, load = StandaloneFixture()
    load("Locale", "Core/Events", "Platform/Compat", "Platform/WorldData", "Configuration", "FindPreferences")
    local group = LoadGroup(env, {}, "Domain/Preferences", "Domain/FilterSort")
    local P, F = group.Preferences, group.FilterSort
    for _, category in ipairs({ 2, 114, 116, 118, 120 }) do
        eq(P.CategoryID(tostring(category)), category)
    end
    eq(P.CategoryID(3), nil)
    eq(P.CategoryID(0 / 0), nil)
    eq(P.Normalize().category, "2")
    eq(P.Normalize({ category = "114" }, 116).category, "116")
    local filters = P.Normalize({
        category = "118", minLevel = "80.7", maxLevel = 12, onlySelectedDungeons = true, lycheeOnly = true,
        tank = 1, healer = true, dps = false, rolesMode = "bad", sort = "bad",
        searchMode = "bad", notes = "bad", keyword = "  ZF   ",
        selectedActivities = { ["805"] = true, [811] = true, [-2] = true, [1.5] = true, [2] = 1 },
        selectedGroups = { ["20"] = true, [22] = false },
    })
    eq(filters.category, "118")
    eq(filters.minLevel, 12)
    eq(filters.maxLevel, 80)
    eq(filters.onlySelectedDungeons, true)
    eq(filters.lycheeOnly, true)
    eq(filters.tank, false)
    eq(filters.healer, true)
    eq(filters.dps, false)
    eq(filters.rolesMode, "any")
    eq(filters.sort, "default")
    eq(filters.searchMode, "activity")
    eq(filters.notes, nil)
    eq(filters.keyword, "ZF")
    eq(filters.selectedActivities[805], true)
    eq(filters.selectedActivities[811], true)
    eq(filters.selectedActivities[-2], nil)
    eq(filters.selectedActivities[1.5], nil)
    eq(filters.selectedActivities[2], nil)
    eq(filters.selectedGroups[20], true)
    eq(filters.selectedGroups[22], nil)
    eq(P.Normalize({ minLevel = -3, maxLevel = 9999 }).minLevel, 1)
    eq(P.Normalize({ minLevel = -3, maxLevel = 9999 }).maxLevel, 999)
    eq(P.Normalize({ minLevel = math.huge }).minLevel, false)
    eq(P.Normalize({ maxLevel = 0 / 0 }).maxLevel, false)
    eq(P.Validate(filters), true)
    eq(P.Validate({ category = "3" }), false)
    eq(P.Validate({ unknown = true }), false)
    eq(P.Validate({ minLevel = 40, maxLevel = 30 }), false)
    eq(P.Validate({ minLevel = "20" }), false)
    eq(P.Validate({ lycheeOnly = "bad" }), false)
    eq(P.Validate({ selectedGroups = { ["20"] = true } }), false)
    eq(P.Validate({ selectedActivities = { [10] = false } }), false)

    local scarlet = { id = 805, groupKey = 805, name = "Scarlet Monastery" }
    local library = { id = 827, groupKey = 805, name = "Scarlet Monastery Library", shortName = "Lib" }
    local direMaul = { id = 813, groupKey = 813, name = "Dire Maul" }
    local rows = {
        {
            id = 14, rev = 1, categoryID = 2, isLychee = false, leaderLevel = 60, leaderName = "Zed Surname",
            leaderKey = "Zed Surname", leaderClass = "MAGE", leaderSpecID = 63, age = 30, activityName = scarlet.name, activities = { scarlet },
            comment = "bring water [%", memberCounts = { DAMAGER_REMAINING = 1 }, isFriend = true,
            noteType = "neutral",
        },
        {
            id = 9, rev = 1, categoryID = 2, isLychee = true, leaderLevel = 45, leaderName = "Anna Surname",
            leaderKey = "Anna Surname", leaderClass = "WARRIOR", age = 25, activityName = library.name, activities = { library, direMaul },
            memberCounts = { TANK_REMAINING = 1, HEALER_REMAINING = 2, DAMAGER_REMAINING = 0 },
            classes = { SHAMAN = true, DRUID = true }, specs = { [105] = true }, numGuildMates = 1,
            noteType = "neutral",
        },
        {
            id = 5, rev = 1, categoryID = 2, isLychee = false, leaderName = "Tara Surname",
            leaderKey = "Tara Surname", leaderClass = "DRUID", age = 12, activityName = direMaul.name, activities = { direMaul },
            memberCounts = { TANK_REMAINING = 1 }, classes = { MAGE = true, EVOKER = true },
        },
        {
            id = 6, rev = 1, categoryID = 2, isLychee = true, leaderName = "Ben Surname",
            leaderKey = "Ben Surname", leaderClass = "SHAMAN", age = 12, activityName = direMaul.name, activities = { direMaul },
            memberCounts = { HEALER_REMAINING = 1 }, numBNetFriends = 2, noteType = "neutral",
        },
        { id = 20, rev = 1, categoryID = 114, leaderLevel = 60 },
        { id = 21, rev = 1, categoryID = 2, leaderLevel = 60, hasSelf = true },
        { id = 22, rev = 1, categoryID = 2, leaderLevel = 60, isDelisted = true },
    }

    local function Select(expected, options, player, blockedLeaders)
        local ids = {}
        for index, row in ipairs(F.Select(rows, P.Normalize(options), player or {}, nil, blockedLeaders)) do ids[index] = row.id end
        eq(table.concat(ids, ","), expected)
    end

    Select("6,9,14,5")
    Select("6,9,5", nil, nil, { ["Zed Surname"] = true })
    Select("20", { category = "114" })
    Select("14", { minLevel = 50, maxLevel = 60 })
    Select("9", { minLevel = 45, maxLevel = 45 })
    Select("", { minLevel = 61 })
    Select("6,9", { lycheeOnly = true })
    Select("9,14", { keyword = "  sCaRlEt  " })
    Select("9", { keyword = "lib" })
    Select("14", { keyword = "WATER" })
    Select("14", { keyword = "[%" })
    Select("", { keyword = "anna" })
    Select("9", { keyword = "ANN", searchMode = "leader" })
    Select("6,9,5", { tank = true, healer = true })
    Select("9", { tank = true, healer = true, rolesMode = "all" })
    Select("14", { dps = true })
    Select("6,14", { friendsOnly = true })
    Select("9", { guildOnly = true })
    Select("6,9", { bloodlust = true })
    Select("6,9", { sameClass = true }, { class = "MAGE" })
    Select("6,14,5", { sameSpec = true }, { specID = 105 })
    rows[1].numMembers, rows[2].numMembers, rows[3].numMembers = 1, 5, 4
    rows[1].LEADER_ROLE_TANK = true
    Select("14", { intent = "solo", soloRole = "TANK", minMembers = 3, healer = true })
    Select("", { intent = "solo", soloRole = "HEALER" })
    Select("6,9,5", { intent = "team" })
    rows[1].isLychee = true
    Select("6,9,14", { intent = "lychee" })
    Select("", { intent = "solo" })
    rows[1].isLychee, rows[1].numMembers = false, 2
    F.AddClassRole(rows[2].classes, "WARRIOR", "TANK")
    F.AddClassRole(rows[2].classes, "SHAMAN", "DAMAGER")
    F.AddClassRole(rows[3].classes, "WARRIOR", "DAMAGER")
    F.AddClassRole(rows[3].classes, "WARRIOR", "HEALER")
    F.AddClassRole(rows[3].classes, "WARRIOR", "DAMAGER")
    Select("6,9,14", { sameClassRole = true }, { class = "WARRIOR", role = "DAMAGER" })
    Select("6,14,5", { sameClassRole = true }, { class = "WARRIOR", role = "TANK" })
    Select("6,9,14", { sameClassRole = true }, { class = "WARRIOR", role = "HEALER" })
    Select("6,9,14,5", { sameClassRole = true }, { class = "WARRIOR" })
    Select("6,9,5", { includedClasses = { WARRIOR = true, SHAMAN = true } })
    Select("", { includedClasses = { PRIEST = true, WARLOCK = true } })
    Select("9", { includedClasses = { WARRIOR = true, SHAMAN = true }, minMembers = 5, maxMembers = 5 })
    Select("9,5", { minMembers = 4, maxMembers = 5 })
    rows[1].numMembers = 1
    Select("14", { maxMembers = 1 })
    rows[1].numMembers = 2
    Select("9", { selectedActivities = { [827] = true } })
    Select("9,14", { selectedGroups = { [805] = true } })
    Select("14", { selectedGroups = { [805] = true }, onlySelectedDungeons = true })
    Select("9,14", { selectedGroups = { [805] = true, [813] = true }, selectedActivities = { [805] = true },
        onlySelectedDungeons = true, keyword = "scarlet" })
    Select("14,9,5,6", { sort = "oldest" })
    Select("5,6,9,14", { sort = "newest" })
    Select("14,9,5,6", { sort = "level" })
    Select("9,14,5,6", { sort = "level", sortDescending = true })
    Select("6,9,5", nil, nil, { ["zed surname"] = true })
    Select("5,6,14,9", { sort = "activity" })
    Select("9,6,5,14", { sort = "leader" })

    local prior = { rows[1], rows[2], rows[3] }
    local current = F.Copy(prior)
    eq(next(F.ChangedKeys(prior, current)), nil)
    current[1].rev = 2
    current[3] = rows[4]
    local diff = F.ChangedKeys(prior, current)
    eq(diff[14], true)
    eq(diff[9], nil)
    eq(diff[5], true)
    eq(diff[6], true)
    eq(rows[1].rev, 1)
    current[2], current[3] = current[3], current[2]
    eq(F.ChangedKeys(prior, current)[9], true)

    rows[1].name = "A/B/C"
    Select("", { keyword = "a/b/c", searchMode = "leader" })
    local matches = F.Select(rows, P.Normalize({ keyword = "a/b/c" }), {})
    eq(matches[1] and matches[1].id, 14, "keyword matches listing name")

    local before = { rev = 1, activityID = 1, activityName = "A +3", fullActivityName = "A / B / C / D", name = "" }
    local after = F.Copy(before)
    eq(F.RowEqual(before, after), true)
    after.fullActivityName = "A / B / E / F"
    eq(F.RowEqual(before, after), false, "RowEqual after only full activity name changes")
    after.fullActivityName, after.name = before.fullActivityName, "A/B/C"
    eq(F.RowEqual(before, after), false, "RowEqual after only listing name changes")
end

local function TestMissingRoles(eq, fixture)
    local env, load = fixture()
    load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences")
    env.LycheeGroupForever.GetSetting = function() return false end
    local activities = {
        [1978] = { id = 1978, categoryID = 2, name = "塑造者之台", maxNumPlayers = 5 },
        [901] = { id = 901, categoryID = 2, name = "UBRS", maxNumPlayers = 10 },
        [701] = { id = 701, categoryID = 114, name = "Raid", maxNumPlayers = 20 },
    }
    local ids = { 1 }
    local info = { isDelisted = false, activityIDs = { 1978 }, numMembers = 2, leaderName = "Lead Player", partyGUID = "P1" }
    local leader = { name = info.leaderName, classFilename = "WARRIOR", assignedRole = "TANK" }
    local members = { leader, { classFilename = "SHAMAN", assignedRole = "HEALER" } }
    local counts = { TANK = 1, HEALER = 1, TANK_REMAINING = 1, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 }
    env.C_LFGList = {
        GetSearchResults = function() return #ids, ids end,
        GetSearchResultInfo = function() return info end,
        GetSearchResultLeaderInfo = function() return leader end,
        GetSearchResultPlayerInfo = function(_, index) return members[index] end,
        GetSearchResultMemberCounts = function() return counts end,
    }
    local function Noop() end
    local group = {
        Game = { Schedule = Noop, Cancel = Noop }, Relations = { Decorate = Noop }, Notify = Noop,
        Catalog = { GetGroups = Noop, GetActivity = function(_, id) return activities[id] end },
    }
    LoadGroup(env, group, "Domain/Preferences", "Domain/FilterSort", "Domain/ApplyProtocol", "Results")
    local results = group.Results
    local function Check(filters, expected, message)
        results:SetFilters(filters)
        results:Flush()
        eq(results:GetCount(), expected, message)
    end
    results:Reset(2)
    results:QueueFull()
    Check({ tank = true }, 0, "1978 already has a tank despite TANK_REMAINING")
    Check({ healer = true }, 0, "occupied healer slot")
    Check({ dps = true }, 1, "missing damage despite zero remaining")
    counts = { DAMAGER = 3, DAMAGER_REMAINING = 1, TANK_REMAINING = 1, HEALER_REMAINING = 1 }
    info.numMembers = 4
    results:QueueFull()
    Check({ dps = true }, 0, "three damage slots filled")
    Check({ tank = true, healer = true, rolesMode = "all" }, 0, "one open seat cannot fit both roles")
    Check({ tank = true, healer = true, rolesMode = "any" }, 1, "one open seat fits either role")
    counts = { HEALER = 2, DAMAGER = 3, TANK_REMAINING = 1 }
    results:QueueFull()
    Check({ tank = true }, 0, "role counts can prove the party full before numMembers updates")
    counts, info.numMembers = { TANK_REMAINING = 1 }, 2
    results:QueueFull()
    Check({ tank = true }, 0, "roster overrides remaining when role totals are unavailable")
    Check({ dps = true }, 1, "roster identifies a missing damage slot")

    info.activityIDs = { 1978, 901 }
    results:QueueBackgroundRefresh()
    Check({ tank = true }, 1, "mixed activities allow a second tank")
    eq(results:GetResult(1).maxNumPlayers, 10, "largest matching capacity wins")
    results:QueueBackgroundRefresh()
    results:Flush()
    eq(results:GetResult(1).maxNumPlayers, 10, "unchanged activities keep the larger capacity")
    info.activityIDs = { 901, 1978 }
    results:QueueFull()
    results:Flush()
    counts = { TANK_REMAINING = 0 }
    results:QueueBackgroundRefresh()
    results:Flush()
    eq(results:GetResult(1).filterMismatch, true, "background role changes dim the same-size group")
    members = {}
    Check({ bloodlust = true }, 1, "cached raid shaman survives native member eviction")
    Check({}, 1, "clearing class filters restores the listing")
    info.activityIDs = { 701 }
    results:QueueBackgroundRefresh()
    results:Flush()
    eq(results:GetResult(1).activityIDs[1], 901, "foreign result ID reuse preserves selected activities")
    local second = results:GetResult(1).activities[2]
    eq(second and second.id, 1978, "foreign result ID reuse preserves activity details")
    results:QueueBackgroundRefresh()
    Check({ selectedActivities = { [901] = true } }, 1, "foreign buffer keeps the matching listing")
    results:QueueBackgroundRefresh()
    Check({ selectedActivities = { [805] = true } }, 0, "foreign buffer still applies a pending filter")
    Check({ selectedActivities = { [805] = true } }, 0, "nonmatching selection hides the listing")
    ids = {}
    results:QueueBackgroundRefresh()
    Check({}, 1, "empty buffer still applies a pending filter")

    ids, info.activityIDs, info.numMembers = { 1 }, { 901 }, 9
    counts = { TANK_REMAINING = 1, HEALER_REMAINING = 1 }
    results:QueueFull()
    Check({ tank = true, healer = true, rolesMode = "all" }, 0, "UBRS has only one seat")
    info.numMembers = 10
    results:QueueFull()
    Check({ tank = true }, 0, "full UBRS cannot need a role")
    Check({}, 1, "full listings remain visible without role filters")

    info.activityIDs, info.numMembers, counts = { 1978 }, 2, nil
    results:QueueFull()
    Check({ tank = true }, 0, "missing counts do not imply a vacancy")
    counts = { TANK = 0, HEALER = 1, DAMAGER = 1, TANK_REMAINING = 1 }
    Check({ tank = true }, 1, "rebuilding retries a transient missing count")

    info.numMembers, counts = 1, nil
    local solo = { intent = "solo", soloRole = { TANK = true } }
    results:QueueFull()
    Check(solo, 0, "unknown solo roles do not match")
    counts = { LEADER_ROLE_TANK = true }
    Check(solo, 1, "solo role counts recover after a transient nil")
    leader.lfgRoles = { tank = false, healer = true, dps = false }
    results:QueueFull()
    Check(solo, 0, "explicit solo opt-out overrides stale counts")
end

local function TestAdapters(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat",
        "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences", "BlockedLeaders", "Core")
    local now, timers, frame, calls, tells, invites = 0, {}, nil, {}, {}, {}
    local bulkReads, rowReads, friendReads, activityRequests = 0, 0, 0, 0
    local pending, active, grouped, authority, assistant, locked = nil, nil, false, true, false, false
    local voiceProvider, voiceChannel, voiceEnabled, writes = "10", nil, true, {}
    local playerClass, playerRole, secret = "MAGE", "NONE", {}
    env.issecretvalue = function(value) return value == secret end
    env.RegionalUniqueNamesEnabled = function() return true end
    env.WOW_PROJECT_ID, env.BNET_CLIENT_WOW = 18, "WoW"
    env.LE_PARTY_CATEGORY_HOME = 1
    env.Enum = {
        PremadeGroupFinderStyle = { Vanilla = 1 },
        LFGEntryVoiceMode = { None = 0, Legacy = 1, Discord = 2, Custom = 3 },
        VoiceProviderID = { Legacy = 10, Discord = 20 },
    }
    env.Constants = { LFGConstsExposed = { GROUP_FINDER_MAX_ACTIVITY_CAPACITY = 4 } }
    env.GetTime = function() return now end
    env.C_Timer = { NewTimer = function(delay, callback)
        local timer = { at = now + delay, callback = callback }
        function timer:Cancel() self.cancelled = true end
        timers[#timers + 1] = timer
        return timer
    end }
    env.CreateFrame = function()
        frame = { scripts = {}, events = {} }
        function frame:SetScript(name, callback) self.scripts[name] = callback end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        return frame
    end
    local function Emit(name, ...)
        if frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
    end
    local function Advance(dt)
        now = now + dt
        for _, timer in ipairs(timers) do
            if not timer.cancelled and not timer.fired and timer.at <= now then
                timer.fired = true
                timer.callback()
            end
        end
        if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, dt) end
    end
    local rosterOwner
    A.Platform.Roster = {
        Get = function() return { { nameKey = "Jaina Proudmoore", guid = "player-guid" } } end,
        Acquire = function(_, owner) rosterOwner = owner end,
        Release = function() rosterOwner = nil end,
        CanManageListing = function() return authority end,
    }
    env.IsInGroup = function() return grouped end
    env.IsInRaid = function() return false end
    env.UnitIsGroupLeader = function() return authority end
    env.UnitIsGroupAssistant = function() return assistant end
    env.C_PartyInfo = { InviteUnit = function(target) invites[#invites + 1] = target end }
    env.GetNumGroupMembers = function() return grouped and 3 or 0 end
    env.UnitLevel = function() return 60 end
    env.UnitClass = function() return "Mage", playerClass end
    env.UnitGroupRolesAssigned = function(unit) eq(unit, "player"); return playerRole end
    env.C_SpecializationInfo = {
        GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 63, "Fire", nil, 1, "DAMAGER" end,
        GetNumSpecializationsForClassID = function(class) return class == 8 and 1 or 0 end,
        GetSpecializationInfoForClassID = function() return 63, "Fire", nil, 1, "DAMAGER" end,
    }
    env.InCombatLockdown = function() return false end
    env.C_LFGInfo = { CanPlayerUsePremadeGroup = function() return true end }
    local chatSent = {}
    env.C_ChatInfo = {
        InChatMessagingLockdown = function() return locked end,
        SendChatMessage = function(msg, chatType, lang, target)
            chatSent[#chatSent + 1] = { msg = msg, chatType = chatType, lang = lang, target = target }
        end,
    }
    env.ChatFrameUtil = { SendTell = function(target) tells[#tells + 1] = target end }
    env.C_Discord = { IsVoiceEnabled = function() return voiceEnabled end }
    env.C_VoiceChat = {
        GetActiveChannelID = function() return voiceChannel end,
        GetActiveVoiceProviderID = function() return tonumber(voiceProvider) end,
    }
    env.GetCVar = function() return voiceProvider end
    env.SetCVar = function(name, value)
        eq(name, "voiceProvider")
        writes[#writes + 1], voiceProvider = value, tostring(value)
    end
    env.C_FriendList = {
        IsLegacyFriendSystemEnabled = function() return true end,
        GetNumFriends = function() friendReads = friendReads + 1; return 1 end,
        GetFriendInfoByIndex = function() return { name = "Jaina Proudmoore" } end,
    }
    env.BNGetNumFriends = function() return 1 end
    env.C_BattleNet = {
        GetFriendNumGameAccounts = function() return 1 end,
        GetFriendGameAccountInfo = function()
            return { clientProgram = "WoW", wowProjectID = 18, isOnline = true, isInCurrentRegion = true,
                characterName = "Thrall Warchief", playerGuid = "player-guid" }
        end,
    }
    env.C_Club = {
        GetGuildClubId = function() return 1 end,
        GetClubMembers = function() return { secret, 2 } end,
        GetMemberInfo = function(_, id)
            eq(id, 2)
            return { name = "Jaina Proudmoore" }
        end,
    }
    local activities = {
        [805] = { categoryID = 2, fullName = "Scarlet Monastery Graveyard", minLevelSuggestion = 28 },
        [999] = { categoryID = 2, fullName = "Gnomeregan", minLevelSuggestion = 29 },
        [827] = { categoryID = 2, fullName = "Scarlet Monastery Library", minLevelSuggestion = 33 },
        [701] = { categoryID = 114, fullName = "Molten Core", maxNumPlayers = 40 },
        [903] = { categoryID = 116, fullName = "Westfall - A", shortName = "Westfall", mapID = 45, groupFinderActivityGroupID = 4 },
        [904] = { categoryID = 116, fullName = "Westfall - A", shortName = "Westfall", mapID = 45, groupFinderActivityGroupID = 4 },
    }
    local categoryIDs = { [2] = { 827, 999, 805, secret }, [114] = { 701 }, [116] = { 903 } }
    env.LFGUtil_GetFilteredActivities = function(id) return categoryIDs[id] end
    local nativeRows, nativeIDs, nativeLeaders, nativeMembers, nativeCounts = {}, {}, {}, {}, {}
    local create, update, remove, search
    local savedRoles = { tank = false, healer = true, dps = false }
    env.C_LFGListRoles = {
        GetRoles = function() return pending end,
        GetSavedRoles = function() return savedRoles end,
        SetRoles = function(roles) pending = roles; return true end,
    }
    env.C_LFGList = {
        GetPremadeGroupFinderStyle = function() return 1 end,
        RequestAvailableActivities = function() activityRequests = activityRequests + 1 end,
        GetAvailableCategories = function() return { 120, 114, 2, 3, 116, 118 } end,
        GetLfgCategoryInfo = function(id) return { name = "Category " .. id } end,
        GetActivityInfoTable = function(id) return activities[id] end,
        GetActivityGroupInfo = function() return "Eastern Kingdoms" end,
        GetAvailableActivityGroups = function() return { 4 } end,
        GetAvailableActivities = function(id, group) return group and { 904 } or categoryIDs[id] end,
        HasActiveEntryInfo = function() return active ~= nil end,
        GetActiveEntryInfo = function() return active end,
        CreateListing = function(payload) return create(payload) end,
        UpdateListing = function(payload) return update(payload) end,
        RemoveListing = function() return remove() end,
        Search = function(...)
            calls[#calls + 1] = { n = select("#", ...), ... }
            if search then return search() end
        end,
        GetSearchResults = function()
            bulkReads = bulkReads + 1
            return #nativeIDs, nativeIDs
        end,
        GetSearchResultInfo = function(id) rowReads = rowReads + 1; return nativeRows[id] end,
        GetSearchResultLeaderInfo = function(id) return nativeLeaders[id] end,
        GetSearchResultPlayerInfo = function(id, index) return nativeMembers[id] and nativeMembers[id][index] end,
        GetSearchResultMemberCounts = function(id)
            if nativeCounts[id] ~= nil then return nativeCounts[id] or nil end
            return { LEADER_ROLE_DAMAGER = true, LEADER_ROLE_HEALER = true, TANK_REMAINING = 0 }
        end,
        GetSearchResultEncounterInfo = function() return { "Lucifron", secret, "Magmadar" } end,
    }
    local group = {}
    local toc = assert(io.open("addon/LycheeGroupForever_Group/LycheeGroupForever_Group.toc", "r"))
    for line in toc:lines() do
        if line:match("%.lua$") and not line:match("^Libs") then
            LoadGroup(env, group, (line:sub(1, -5):gsub("\\", "/")))
        end
    end
    toc:close()

    eq(A.Registry:GetService("group"), group)
    eq(A.Loader:GetState("group"), "ready")
    eq(A.Registry:GetFloatingProviders()[1].id, "group.listing")
    eq(frame.scripts.OnUpdate, nil)
    eq(frame.events.FRIENDLIST_UPDATE, nil)
    eq(friendReads, 0)
    eq(activityRequests, 0)
    eq(group:GetCategories()[1].id, 2)
    eq(group:GetCategories()[3].id, 116)
    eq(#group:GetCategories(), 5)
    eq(group:GetActivities(2)[1].id, 827)
    eq(group:GetActivities(2)[2].id, 805)
    eq(group:GetActivities(2)[3].id, 999)
    eq(#group:GetActivityGroups(2)[1].variants, 2)
    env.UnitLevel = function() return 28 end
    eq(group:GetActivities(2)[1].id, 805)
    eq(group:GetActivities(2)[2].id, 827)
    eq(group:GetActivities(2)[3].id, 999)
    env.UnitLevel = function() return 60 end
    eq(group:GetActivities(2)[1].id, 827)
    local area = group:GetActivityGroups(116)[1].children[1]
    eq(area.name, "Westfall")
    eq(area.parentKey, 4)
    eq(#area.variants, 2)
    eq(group:GetActivities(116)[2].areaKey, area.key)
    env.C_LFGList.GetLfgCategoryInfo = function() return { name = "Updated" } end
    Emit("LFG_LIST_AVAILABILITY_UPDATE")
    eq(group:GetCategories()[1].name, "Updated")

    local searchView, createView = {}, {}
    group:Attach(searchView, "search")
    eq(activityRequests, 1)
    eq(friendReads, 0)
    eq(frame.events.FRIENDLIST_UPDATE, true)
    group:Attach(createView, "create")
    eq(rosterOwner, group.Game)
    group:Detach(createView)
    eq(rosterOwner, nil)
    eq(frame.events.FRIENDLIST_UPDATE, true)

    eq(group:SearchFromClick(2, { 805, 805, 701 }), true)
    eq(group:GetSearchState(), "searching")
    eq(#calls, 1)
    eq(calls[1].n, 7)
    eq(calls[1][1], 2)
    eq(calls[1][2], 0)
    eq(calls[1][3], 0)
    eq(calls[1][4], nil)
    eq(calls[1][5], false)
    eq(calls[1][6], nil)
    eq(table.concat(calls[1][7], ","), "805")
    local firstTimer = timers[#timers]
    eq(group:SearchFromClick(2, 805), true)
    eq(group:SearchFromClick(2, 827), false)
    eq(group:SearchFromClick(2, 999), false)
    eq(#calls, 1, "one native search while waiting")
    eq(timers[#timers], firstTimer)
    Emit("LFG_LIST_SEARCH_FAILED", "throttled")
    eq(timers[#timers].cancelled, true)
    eq(group:GetSearchState(), "throttled")
    local delays = { 5, 10, 20, 40, 60, 60 }
    local baseCalls = #calls
    for index, delay in ipairs(delays) do
        local _, hasPending, remaining = group:GetSearchState()
        eq(hasPending, true)
        eq(remaining, delay)
        eq(group:SubmitPendingSearchFromClick(), false)
        eq(#calls, baseCalls + index - 1)
        Advance(delay)
        eq(#calls, baseCalls + index - 1)
        eq(group:SubmitPendingSearchFromClick(), true)
        eq(calls[#calls][7][1], 999)
        if index < #delays then Emit("LFG_LIST_SEARCH_FAILED", "SOME_RATE_LIMIT_ERROR") end
    end
    local countBeforeSwitch = #calls
    local preSwitchTimer = timers[#timers]
    eq(group:SearchFromClick(114, 701), false)
    eq(group:GetSearchState(), "searching")
    eq(preSwitchTimer.cancelled, true)
    eq(#calls, countBeforeSwitch)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(#calls, countBeforeSwitch + 1)
    eq(calls[#calls][1], 114)
    local raid = {
        activityIDs = { 701 }, leaderName = "Jaina Proudmoore", partyGUID = "party-guid",
        numMembers = 2, numBNetFriends = 2, numCharFriends = 1, numGuildMates = 3, age = 20,
        hasSelf = false, isDelisted = false, comment = "Fresh",
    }
    nativeRows[7] = raid
    nativeRows[9] = secret
    nativeIDs = { 7, 9, secret }
    nativeLeaders[7] = { name = raid.leaderName, classFilename = "MAGE", specName = "Fire", level = 59 }
    nativeMembers[7] = {
        { name = raid.leaderName, classFilename = "MAGE", level = 59, isLeader = true },
        { name = secret, classFilename = "SHAMAN", level = secret },
    }
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(timers[#timers].cancelled, true)
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    Advance(0.15)
    eq(#group:GetResultsView().rows, 0)
    eq(bulkReads, 0)
    Advance(0.06)
    eq(bulkReads, 1)
    eq(rowReads, 2)
    eq(#group:GetResultsView().rows, 1)
    eq(frame.scripts.OnUpdate, nil)
    local row = group:GetResult(7)
    eq(row.leaderLevel, 59)
    eq(row.numBNetFriends, 2)
    eq(row.numCharFriends, 1)
    eq(row.numGuildMates, 3)
    eq(row.isGuildMate, true)
    eq(row.isCharFriend, true)
    eq(group:GetIDsForNote("Jaina Proudmoore")[7], true)
    eq(group:GetSnapshot().changedKeys[7], true)
    local details = group:GetResultDetails(7)
    eq(details.members[2].class, "SHAMAN")
    eq(details.members[2].name, nil)
    eq(details.members[2].level, nil)
    eq(details.encounters[2], "Magmadar")
    eq(details.counts.TANK_REMAINING, 0)
    do
        local savedRow = nativeRows[7]
        nativeRows[7] = nil
        local cachedDetails = group:GetResultDetails(7)
        eq(cachedDetails ~= nil, true, "cached raid details survive native buffer wipe")
        eq(#cachedDetails.members, 2, "cached raid details keep all members")
        eq(cachedDetails.members[1].name, "Jaina Proudmoore")
        eq(cachedDetails.members[2].class, "SHAMAN")
        nativeRows[7] = { partyGUID = "other-guid", isDelisted = false }
        eq(group:GetResultDetails(7), nil, "mismatched partyGUID still rejects details")
        nativeRows[7] = { partyGUID = raid.partyGUID, isDelisted = true }
        eq(group:GetResultDetails(7), nil, "explicit delist still rejects details")
        nativeRows[7] = savedRow
    end
    eq(group:SetFilters({ bloodlust = true }), true)
    Advance(0)
    eq(#group:GetResultsView().rows, 1)
    eq(group:SetFilters({ sameClass = true }), true)
    Advance(0)
    eq(#group:GetResultsView().rows, 0)
    eq(group:SetFilters({ sameClass = false }), true)
    Advance(0)
    eq(group:SetFilters({ sameSpec = true }), true)
    Advance(0)
    eq(#group:GetResultsView().rows, 0)
    eq(group:SetFilters({ sameSpec = false }), true)
    Advance(0)

    local resultReads = rowReads
    raid.comment = "Second"
    nativeLeaders[7] = secret
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", secret)
    Advance(0)
    eq(rowReads, resultReads + 1)
    eq(bulkReads, 1)
    eq(group:GetResult(7).leaderLevel, nil)
    eq(group:GetResult(7).comment, "Second")
    eq(group:GetChangedResults()[7], true)
    eq(frame.scripts.OnUpdate, nil)

    local note = { rating = "none", note = "Avoid\nDetails" }
    A.Registry:RegisterService("notes", { Find = function(_, key) return key == raid.leaderName and note end })
    A.Events:Emit("notes:changed", { Unknown = true })
    eq(frame.scripts.OnUpdate, nil)
    A.Events:Emit("notes:changed", { [raid.leaderName] = true })
    Advance(0)
    eq(group:GetChangedResults()[7], true)
    eq(group:GetResult(7).noteType, "neutral")
    eq(group:GetResult(7).noteReason, "Avoid")
    eq(group:SetFilters({ hideBlocked = true }), false)

    do
        local words = A.BlockedLeaders.Keywords
        eq(words:Add("  "), nil)
        eq(words:Add(" 超级效率 ").key, "超级效率")
        eq(words:Count(), 1)
        Advance(0)
        eq(#group:GetResultsView().rows, 1, "unreadable name does not match")
        nativeMembers[7][2].name = "超级效率 职业团二"
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
        Advance(0)
        eq(#group:GetResultsView().rows, 0, "joined raid member hides party")
        eq(group:GetResultsView().modeTotal, 0)
        nativeMembers[7][2].name = secret
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
        Advance(0)
        eq(#group:GetResultsView().rows, 1, "leaving member restores party")
        eq(words:Add("PROUD").name, "PROUD")
        eq(select(2, words:Add("proud")), false)
        Advance(0)
        eq(#group:GetResultsView().rows, 0)
        eq(words:Remove("Proud"), true)
        eq(words:Add(".*").key, ".*")
        Advance(0)
        eq(#group:GetResultsView().rows, 1, "keywords are literal")
        eq(words:Clear(), 2)
        Advance(0)
    end
    local added, isNew = A.BlockedLeaders:Add(raid.leaderName, { classFile = "MAGE" })
    eq(added and added.key, "Jaina Proudmoore")
    eq(isNew, true)
    eq(A.BlockedLeaders:IsBlocked("jaina proudmoore"), true)
    eq(A.BlockedLeaders:Count(), 1)
    Advance(0)
    eq(#group:GetResultsView().rows, 0)
    eq(A.BlockedLeaders:Remove("JAINA PROUDMOORE"), true)
    eq(A.BlockedLeaders:Count(), 0)
    Advance(0)
    eq(#group:GetResultsView().rows, 1)
    eq(group:GetResult(7).noteType, "neutral")
    note = { note = "Good", classFile = "MAGE" }
    A.Events:Emit("notes:changed", { [raid.leaderName] = true })
    Advance(0)
    eq(group:GetResult(7).noteType, "neutral")
    eq(group:GetResult(7).noteReason, "Good")

    local id, guid, leader = 7, raid.partyGUID, raid.leaderName
    eq(group:WhisperResult(id, guid, leader), true)
    eq(group:GetContact(leader).classFile, "MAGE", "saved note supplies a missing leader class")
    eq(tells[1], "Jaina-Proudmoore")
    eq(#chatSent, 0)
    eq(group:WhisperResult(id, guid, leader, "   "), true)
    eq(#tells, 2)
    eq(#chatSent, 0)
    eq(group:WhisperResult(id, guid, leader, "  60法师求组  "), true)
    eq(#tells, 2)
    eq(#chatSent, 1)
    eq(chatSent[1].msg, "60法师求组")
    eq(chatSent[1].chatType, "WHISPER")
    eq(chatSent[1].target, "Jaina-Proudmoore")
    local readsBeforeLock = rowReads
    locked = true
    eq(group:WhisperResult(id, guid, leader), false)
    eq(group:WhisperResult(id, guid, leader, "60法师求组"), false)
    eq(#chatSent, 1)
    eq(rowReads, readsBeforeLock)
    locked = false
    eq(group:WhisperResult(id, secret, leader), false)
    eq(group:WhisperResult(id, "wrong", leader), false)
    eq(group:WhisperResult(id, guid, "wrong"), false)
    raid.partyGUID = "changed"
    eq(group:WhisperResult(id, guid, leader), false)
    raid.partyGUID, raid.leaderName = guid, "Other Leader"
    eq(group:WhisperResult(id, guid, leader), false)
    raid.leaderName, raid.isDelisted = leader, true
    eq(group:WhisperResult(id, guid, leader), false)
    raid.isDelisted, raid.hasSelf = false, true
    eq(group:WhisperResult(id, guid, leader), false)
    raid.hasSelf = secret
    eq(group:WhisperResult(id, guid, leader), false)
    raid.hasSelf = false
    nativeRows[id] = secret
    eq(group:WhisperResult(id, guid, leader), false)
    nativeRows[id] = raid
    eq(#tells, 2)
    eq(#chatSent, 1)

    local origMembers = raid.numMembers
    eq(group:CanInviteResult(group:GetResult(id)), false)
    eq(group:InviteResult(id, guid, leader), false)
    eq(#invites, 0)
    eq(group:SetFilters({ bloodlust = false }), true)
    local report
    env.LFGBrowseUtil_ReportListing = function(resultID, name) report = resultID .. name end
    eq(group:ReportResult(id, guid .. "stale", leader, "listing"), false)
    eq(report, nil)
    eq(group:ReportResult(id, guid, leader, "listing"), true)
    eq(report, id .. leader)
    env.C_AddOns = { LoadAddOn = function(name)
        eq(name, "Blizzard_GroupFinder_VanillaStyle")
        env.LFGBrowseUtil_ReportAdvertisement = function(resultID, name) report = name .. resultID end
    end }
    eq(group:ReportResult(id, guid, leader, "advertisement"), true)
    eq(report, leader .. id)
    raid.isDelisted = true
    eq(group:ReportResult(id, guid, leader, "advertisement"), false)
    raid.isDelisted = false
    eq(group:SetFilters({ intent = "solo" }), true)
    raid.numMembers = 1
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", id)
    Advance(0)
    grouped, authority, assistant = false, false, false
    eq(group:CanInviteResult(group:GetResult(id)), true)
    local settings = group:GetAutoWhisperSettings()
    settings.soloOn, settings.soloTpl = true, "邀请 {活动}"
    eq(group:SetAutoWhisperSettings(settings), true)
    eq(group:InviteResult(id, guid, leader), true)
    eq(#chatSent, 2, "enabled invitation template sent once")
    eq(chatSent[2].msg, "邀请 " .. group:GetResult(id).activityName)
    eq(chatSent[2].target, "Jaina-Proudmoore")
    eq(invites[1], "Jaina-Proudmoore")
    grouped, authority, assistant = true, false, false
    eq(group:CanInviteResult(group:GetResult(id)), false)
    eq(group:InviteResult(id, guid, leader), false)
    eq(#invites, 1)
    assistant = true
    eq(group:CanInviteResult(group:GetResult(id)), true)
    eq(group:InviteResult(id, guid, leader), true)
    eq(#invites, 2)
    eq(#chatSent, 2, "repeat invite obeys per-player cooldown")
    settings.soloOn = false
    eq(group:SetAutoWhisperSettings(settings), true)
    raid.numMembers = 2
    eq(group:InviteResult(id, guid, leader), false)
    eq(#invites, 2)
    eq(group:SetFilters({ intent = "team" }), true)
    raid.numMembers = origMembers
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", id)
    eq(group:SetFilters({ bloodlust = true }), true)
    Advance(0)
    grouped, authority, assistant = false, true, false

    nativeLeaders[7] = { name = raid.leaderName, classFilename = "MAGE", specName = "Fire", level = 59 }
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    Advance(0)
    eq(group:GetResult(7).leaderLevel, 59)
    local readsBeforeDetach = bulkReads
    eq(group:GetSearchState(), "done")
    eq(group:GetResultsView().rows[1].id, 7)
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    nativeLeaders[7].level = 60
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    eq(type(frame.scripts.OnUpdate), "function")
    group:Detach(searchView)
    eq(group:GetSearchState(), "done", "closing Find preserves a completed search")
    eq(#group:GetResultsView().rows, 1, "closing Find retains its result")
    local retained = group:GetResultsView().rows[1]
    eq(retained and retained.id, 7, "retained result ID")
    eq(frame.scripts.OnUpdate, nil)
    eq(frame.events.FRIENDLIST_UPDATE, nil)
    eq(frame.events.LFG_LIST_SEARCH_RESULT_UPDATED, nil)
    eq(frame.events.LFG_LIST_SEARCH_RESULTS_RECEIVED, nil)
    eq(frame.events.LFG_LIST_UPDATE_SEARCH_RESULTS, nil)
    eq(frame.events.ADDON_RESTRICTION_STATE_CHANGED, nil)
    Emit("LFG_LIST_AVAILABILITY_UPDATE")
    eq(frame.scripts.OnUpdate, nil, "availability change while Find is closed")
    A.Events:Emit("notes:changed", { [raid.leaderName] = true })
    eq(frame.scripts.OnUpdate, nil, "note change while Find is closed")
    group:Attach(createView, "create")
    for event in pairs(group.Relations.events) do
        eq(frame.events[event], true)
        Emit(event)
        eq(frame.scripts.OnUpdate, nil, event .. " schedules no Find work for Create alone")
    end
    Emit("LFG_LIST_ROLE_UPDATE")
    eq(frame.scripts.OnUpdate, nil)
    Emit("ADDON_RESTRICTION_STATE_CHANGED")
    Advance(1)
    eq(bulkReads, readsBeforeDetach, "restriction change with only Create open does no hidden Find reads")
    group:Detach(createView)
    eq(frame.scripts.OnUpdate, nil)

    raid.comment = "Updated while closed"
    group:Attach(searchView, "search")
    eq(group:GetSearchState(), "done", "reopening Find preserves a completed search")
    eq(#group:GetResultsView().rows, 1, "reopening Find shows its retained result")
    retained = group:GetResultsView().rows[1]
    eq(retained and retained.id, 7, "reopened result ID")
    eq(frame.events.LFG_LIST_UPDATE_SEARCH_RESULTS, true)
    eq(frame.events.LFG_LIST_SEARCH_RESULT_UPDATED, true)
    Advance(0)
    eq(bulkReads, readsBeforeDetach + 1, "reopening suspended Find refreshes from native cache")
    eq(group:GetResult(7).comment, "Updated while closed", "reopening Find picks up missed updates")
    eq(group:GetResult(7).leaderLevel, 60, "reopening Find refreshes queued leader/roster updates")
    local prevGetCounts = env.C_LFGList.GetSearchResultMemberCounts
    local raidCounts = { LEADER_ROLE_DAMAGER = true, LEADER_ROLE_HEALER = true, TANK_REMAINING = 0, TANK = 1, HEALER = 0, DAMAGER = 1 }
    env.C_LFGList.GetSearchResultMemberCounts = function() return raidCounts end
    raid.comment, nativeLeaders[7].level = "Fresh", 59
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 7)
    Advance(0)
    local revBeforeClose = group:GetResult(7).rev
    eq(group:GetResult(7).rosterCounts.TANK, 1)
    group:Detach(searchView)
    raidCounts.TANK, raidCounts.DAMAGER = 2, 0
    group:Attach(searchView, "search")
    Advance(0)
    eq(group:GetResult(7).rosterCounts.TANK, 2, "reopening Find refreshes silent raid role counts")
    eq(group:GetResult(7).rev > revBeforeClose, true, "silent raid count swap bumps row revision")
    eq(group:GetChangedResults()[7], true, "silent raid count swap marks visible row for redraw")
    env.C_LFGList.GetSearchResultMemberCounts = prevGetCounts
    eq(group:SetCategory(2), true)
    eq(group:GetSearchState(), "idle", "switching categories ends the search")
    eq(#group:GetResultsView().rows, 0)
    eq(group:GetChangedResults()[7], true, "switching categories removes the old result")

    local readsBeforeDebounce = bulkReads
    eq(group:SearchFromClick(114, 701), true)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(group:GetSearchState(), "done")
    eq(group:IsResultsSyncing(), true, "syncing stays true during 200ms initial debounce")
    eq(#group:GetResultsView().rows, 0, "before 200ms debounce flush")
    group:Detach(searchView)
    eq(group:IsResultsSyncing(), false, "detaching clears syncing flag")
    eq(frame.scripts.OnUpdate, nil, "detaching inside 200ms debounce cancels flush")
    Advance(1)
    eq(bulkReads, readsBeforeDebounce, "no read while detached after early leave")
    group:Attach(searchView, "search")
    eq(group:IsResultsSyncing(), true, "reopening after early leave marks syncing until resume flush")
    Advance(0)
    eq(group:IsResultsSyncing(), false, "syncing clears after resume flush")
    eq(bulkReads, readsBeforeDebounce + 1, "reopening after early leave flushes newly received results")
    eq(#group:GetResultsView().rows, 1, "newly received result is not lost")
    eq(group:GetResultsView().rows[1].id, 7)

    local searchNotifies = 0
    local unsubSearch = group:Subscribe(function(kind) if kind == "search" then searchNotifies = searchNotifies + 1 end end)
    group:Detach(searchView)
    group:Attach(searchView, "search")
    eq(group:IsResultsSyncing(), true)
    locked = true
    local beforeResumeLock = searchNotifies
    Advance(0)
    eq(group:IsResultsSyncing(), false, "lockdown during resume clears syncing")
    eq(#group:GetResultsView().rows, 0, "lockdown purges retained rows before resume")
    eq(searchNotifies > beforeResumeLock, true, "locked resume notifies search status")
    locked = false
    eq(group:SearchFromClick(114, 701), true)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(group:IsResultsSyncing(), true)
    local beforeLockNotify = searchNotifies
    locked = true
    Advance(0.21)
    eq(group:IsResultsSyncing(), false, "lockdown during initial flush clears syncing")
    eq(searchNotifies > beforeLockNotify, true, "lockdown during empty initial flush notifies search status")
    locked = false
    unsubSearch()
    do
        local savedIDs = nativeIDs
        local callsBeforeHijack = #calls
        eq(group:SetCategory(2), true)
        eq(group:SearchFromClick(2, { 805 }), true)
        eq(#calls, callsBeforeHijack + 1)
        nativeIDs = { 7 }
        Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        Advance(0.21)
        eq(#calls, callsBeforeHijack + 2, "foreign-category reply during full search retries once")
        eq(calls[#calls][1], 2)
        eq(group:GetSearchState(), "searching")
        nativeRows[88] = {
            activityIDs = { 805 }, leaderName = "Dungeon Leader", partyGUID = "dungeon-guid",
            numMembers = 2, age = 10, hasSelf = false, isDelisted = false, comment = "Scarlet",
        }
        nativeLeaders[88] = { name = "Dungeon Leader", classFilename = "WARRIOR", level = 35 }
        nativeIDs = { 88 }
        Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        Advance(0.21)
        eq(group:GetSearchState(), "done")
        eq(#group:GetResultsView().rows, 1)
        nativeIDs = {}
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        Advance(0.21)
        eq(#group:GetResultsView().rows, 1, "transient empty background refresh keeps visible rows")
        nativeIDs = { 7 }
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        Advance(0.21)
        eq(#group:GetResultsView().rows, 1, "foreign-category background refresh keeps visible rows")
        nativeIDs = {}
        local beforeRefresh = #calls
        eq(group:SearchFromClick(2, 805), true)
        eq(#group:GetResultsView().rows, 1, "same search keeps last page")
        Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        Advance(0.21)
        eq(#group:GetResultsView().rows, 1, "early empty keeps last page")
        nativeIDs = { 88 }
        Advance(0.6)
        eq(#calls, beforeRefresh + 1, "late buffer avoids network retry")
        eq(group:GetSearchState(), "done")
        eq(#group:GetResultsView().rows, 1)
        nativeIDs = {}
        eq(group:SearchFromClick(2, 805), true)
        Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        Advance(0.21)
        eq(group:SearchFromClick(2, 805), true)
        Advance(0.6)
        nativeIDs = { 88 }
        Advance(2.01)
        Advance(0.21)
        eq(#calls, beforeRefresh + 2, "late data before retry suppresses duplicate searches")
        eq(group:GetSearchState(), "done")
        eq(group:SearchFromClick(2, 805), true)
        eq(group:SearchFromClick(2, 827), false)
        eq(group:SearchFromClick(2, 999), false)
        Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        eq(calls[#calls][7][1], 999, "latest queued dungeon runs automatically")
        eq(#group:GetResultsView().rows, 0, "different dungeon clears previous rows")
        Emit("LFG_LIST_SEARCH_FAILED", "failed")
        nativeRows[88] = nil
        nativeLeaders[88] = nil
        local function EmptyReply()
            Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
            Advance(0.21)
            Advance(0.6)
        end
        local callsBeforeEmpty = #calls
        nativeIDs = {}
        eq(group:SearchFromClick(2, { 805 }), true)
        eq(#calls, callsBeforeEmpty + 1)
        EmptyReply()
        eq(group:GetSearchState(), "searching", "empty full search schedules retry 1 instead of flashing empty")
        eq(#calls, callsBeforeEmpty + 1)
        Advance(2.01)
        eq(#calls, callsBeforeEmpty + 2, "empty retry 1 fires after 2s")
        EmptyReply()
        eq(group:GetSearchState(), "searching", "empty retry 1 schedules retry 2")
        Advance(2.01)
        eq(#calls, callsBeforeEmpty + 3, "empty retry 2 fires after 2s")
        EmptyReply()
        eq(group:GetSearchState(), "done", "after max empty retries settles to done")
        eq(#group:GetResultsView().rows, 0)
        local callsBeforeDetachRetry = #calls
        eq(group:SearchFromClick(2, { 805 }), true)
        EmptyReply()
        eq(group:GetSearchState(), "searching")
        local pendingRetryTimer = timers[#timers]
        group:Detach(searchView)
        eq(pendingRetryTimer.cancelled, true, "detaching cancels pending empty retry timer")
        eq(group:GetSearchState(), "idle")
        Advance(3)
        eq(#calls, callsBeforeDetachRetry + 1, "detached search never fires retry")
        group:Attach(searchView, "search")
        nativeIDs = savedIDs
    end
    eq(group:SetCategory(2), true)

    local resetCalls = #calls
    eq(group:SearchFromClick(2, { 805 }), true)
    eq(#calls, resetCalls + 1)
    Emit("LFG_LIST_SEARCH_FAILED", "THROTTLED")
    local throttleState, throttlePending, throttleDelay = group:GetSearchState()
    eq(throttleState, "throttled")
    eq(throttlePending, true)
    eq(throttleDelay, 5)
    eq(group:SearchFromClick(114, 701), true)
    eq(#calls, resetCalls + 2)
    eq(group:GetSearchState(), "searching")
    local supersededTimer = timers[#timers]
    eq(group:SearchFromClick(114, 701), true)
    eq(timers[#timers], supersededTimer)
    local function ExpectIdleAfterDetach()
        group:Detach(searchView)
        local state, hasPending, delay = group:GetSearchState()
        eq(state, "idle")
        eq(hasPending, false)
        eq(delay, 0)
        eq(frame.scripts.OnUpdate, nil)
    end
    ExpectIdleAfterDetach()
    eq(timers[#timers].cancelled, true, "closing Find cancels the in-flight search timeout")
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(group:GetSearchState(), "idle", "late reply leaves the closed search idle")
    eq(frame.scripts.OnUpdate, nil)
    group:Attach(searchView, "search")
    eq(group:SearchFromClick(114, 701), true)
    Emit("LFG_LIST_SEARCH_FAILED", "THROTTLED")
    local state, hasPending, delay = group:GetSearchState()
    eq(state, "throttled")
    eq(hasPending, true)
    eq(delay, 5)
    ExpectIdleAfterDetach()

    eq(group:GetActiveVoiceMode(), 0)
    voiceChannel = 17
    eq(group:GetActiveVoiceMode(), 1)
    voiceEnabled = false
    eq(group:GetVoiceOptions()[3].enabled, false)
    eq(group:Publish({ activityID = 805, voiceMode = 2, lycheeBeacon = false }), false)
    eq(#writes, 0)
    voiceEnabled = true

    local listing = { activityIDs = { 805, 827 }, categoryID = 2, label = "  Scarlet run  ", newPlayerFriendly = true,
        generalPlaystyle = 1, voiceMode = 2, lycheeBeacon = false, roles = { dps = true } }
    grouped, authority = true, false
    local canPublish, why = group:Publish(listing)
    eq(canPublish, false)
    eq(why, group:T("listingPermission"))
    eq(#writes, 0)
    grouped, authority = false, true
    create = function(payload)
        eq(voiceProvider, "20")
        eq(payload.newPlayerFriendly, true)
        eq(payload.generalPlaystyle, 1)
        eq(table.concat(payload.activityIDs, ","), "805,827")
        return false
    end
    eq(group:Publish(listing), false)
    eq(group:IsListingPending(), false)
    eq(#writes, 2)
    eq(writes[1], 20)
    eq(writes[2], "10")
    eq(voiceProvider, "10")
    eq(group:ConsumeListingResult().kind, "publish")
    create = function()
        Emit("LFG_LIST_ENTRY_CREATION_FAILED")
        return true
    end
    eq(group:Publish(listing), false)
    eq(voiceProvider, "10")
    eq(group:IsListingPending(), false)

    eq(group:GetRoles().healer, true)
    eq(group:GetSavedRoles().dps, false)
    create = function() return true end
    eq(group:Publish(listing), true)
    eq(group:GetActiveVoiceMode(), 2)
    eq(group:GetRoles().dps, true)
    eq(group:IsListingPending(), true)
    local listingTimer = timers[#timers]
    eq(listingTimer.cancelled, nil)
    eq(listingTimer.at, now + 60)
    active = { activityIDs = { 805, 827 }, name = secret, voiceMode = 2, newPlayerFriendly = true }
    Emit("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
    eq(listingTimer.cancelled, true)
    eq(group:IsListingPending(), false)
    eq(group:GetListing().mode, "native")
    eq(group:Update({ activityID = 805, mode = "recruit" }), false)
    eq(group:GetListing().name, nil)
    eq(group:GetListing().voiceMode, 2)
    eq(A.Registry:GetFloatingProviders()[1].getSummary().recruiting, true)
    eq(group:ConsumeListingResult().error, nil)
    eq(group:ConsumeListingResult(), nil)
    update = function(payload)
        eq(payload.generalPlaystyle, nil)
        eq(payload.voiceMode, 2)
        return true
    end
    eq(group:Update({ activityIDs = { 805, 827 }, lycheeBeacon = false }), true)
    listingTimer = timers[#timers]
    Emit("LFG_LIST_ENTRY_CREATION_FAILED")
    eq(listingTimer.cancelled, true)
    eq(group:IsListingPending(), false)
    eq(group:ConsumeListingResult().error, group:T("updateFailed"))
    remove = function()
        active = nil
        Emit("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    end
    eq(group:RemoveListing(), true)
    eq(group:IsListingPending(), false)
    eq(group:GetListing(), nil)
    eq(A.Registry:GetFloatingProviders()[1].getSummary(), nil)

    do
        local captured, previousEpoch
        create = function(payload)
            captured, active = payload, payload
            Emit("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
            return true
        end
        grouped, authority = true, true
        eq(group:Publish({ activityID = 805, mode = "self" }), false)
        grouped = false
        for _, mode in ipairs({ "self", "recruit" }) do
            eq(group:Publish({ activityID = 805, mode = mode, lycheeBeacon = mode == "self",
                newPlayerFriendly = true, voiceMode = 2, generalPlaystyle = 4 }), true)
            local current = group:GetListing()
            eq(current.mode, mode)
            eq(current.lycheeBeacon, mode == "recruit")
            eq(group.ApplyProtocol.IsLycheeBeacon(captured.voiceMode, captured.newPlayerFriendly,
                captured.generalPlaystyle), mode == "recruit", "mode overrides supplied beacon fields")
            eq(group.Apply:HasActiveListing(), mode == "recruit")
            eq(current.listingEpoch ~= previousEpoch, true)
            previousEpoch = current.listingEpoch
            eq(group:RemoveListing(), true)
            group:ConsumeListingResult()
        end
    end
    listing.mode = "self"
    local success, presetID = group:SaveCreationPreset(listing)
    eq(success, true)
    eq(presetID, 1)
    eq(group:GetCreationPresets()[1].mode, "self")
    eq(group:GetCreationPresets()[1].label, "Scarlet run")
    eq(group:GetCreationPresets()[1].roles.dps, true)
    eq(env.LycheeGroupForeverGroupDB.creationPresets[1].voiceMode, 2)
    listing.label = "Updated"
    eq(group:SaveCreationPreset(listing, presetID), true)
    eq(group:GetCreationPresets()[1].label, "Updated")
    eq(group:RemoveCreationPreset(presetID), true)
    eq(#group:GetCreationPresets(), 0)
    eq(group:SaveCreationPreset({ label = "Broken" }), false)

    search = function() error("hardware event required") end
    eq(group:SearchFromClick(2, 805), false)
    eq(group:GetSearchError(), group:T("searchRestricted"))
    eq(timers[#timers].cancelled, true)
    search = nil
    eq(group:SearchFromClick(2, 805), true)
    Advance(40)
    eq(group:GetSearchState(), "searching")
    Advance(20)
    eq(group:GetSearchState(), "failed")
    eq(group:GetSearchError(), group:T("searchTimeout"))
    eq(group:SearchFromClick(2, 805), true)
    group.Search:EndBrowse()
    eq(group:GetSearchState(), "idle")
    eq(timers[#timers].cancelled, true)
    eq(frame.scripts.OnUpdate, nil)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eq(frame.events.LFG_LIST_SEARCH_RESULTS_RECEIVED, nil)
    eq(group:SetCategory(116), true)
    eq(group:SetFilters({ selectedGroups = { [area.key] = true } }), true)
    eq(group:SearchFromClick(), true)
    eq(calls[#calls][1], 116)
    eq(table.concat(calls[#calls][7], ","), "903,904")
    group.Search:EndBrowse()
    Emit("LFG_LIST_SEARCH_FAILED")

    group:Attach(searchView, "search")
    playerClass, playerRole = "WARRIOR", "DAMAGER"
    local function Party(id, count, leaderRole, members)
        local name = "Leader" .. id .. " Surname"
        nativeRows[id] = { activityIDs = { 805 }, leaderName = name, partyGUID = "party" .. id,
            numMembers = count, age = id, isDelisted = false }
        nativeLeaders[id] = { name = name, classFilename = "WARRIOR", level = 60, assignedRole = leaderRole }
        nativeMembers[id] = members
    end
    Party(71, 2, "TANK", { { classFilename = "MAGE", assignedRole = "DAMAGER" } })
    Party(72, 2, "DAMAGER", {})
    Party(73, 1, "NONE", {})
    nativeRows[73].voiceMode, nativeRows[73].newPlayerFriendly, nativeRows[73].generalPlaystyle = 2, true, 4
    Party(74, 2, "NONE", { { classFilename = "WARRIOR", assignedRole = secret } })
    nativeIDs = { 71, 72, 73, 74 }
    eq(group:SetCategory(2), true)
    eq(group:SetFilters({ sameClassRole = true }), true)
    eq(group:SearchFromClick(), true)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    Advance(0.21)
    local function Visible(expected, message)
        local ids = {}
        for index, result in ipairs(group:GetResultsView().rows) do ids[index] = result.id end
        eq(table.concat(ids, ","), expected, message)
    end
    Visible("71,74")

    nativeLeaders[71].assignedRole = "DAMAGER"
    nativeLeaders[72].assignedRole = "TANK"
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 71)
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 72)
    nativeMembers[74][1].assignedRole = "NONE"
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 74)
    Advance(0.21)
    Visible("71,74,72", "background keeps both current positions and appends a recovered group")
    eq(group:GetResult(71).filterMismatch, true)
    eq(group:GetChangedResults()[71], true)
    eq(group:GetChangedResults()[72], true)
    eq(group:GetChangedResults()[74], true)

    nativeMembers[74][1].assignedRole = "DAMAGER"
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 74)
    Advance(0)
    Visible("71,74,72", "single result mismatch keeps all positions")
    eq(group:GetResult(74).filterMismatch, true)
    nativeMembers[74][1].assignedRole = "TANK"
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 74)
    Advance(0)
    Visible("71,74,72", "a visible group recovers at its original position")
    eq(group:GetResult(74).filterMismatch, nil)
    nativeMembers[74][1].assignedRole = "DAMAGER"
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    Visible("71,74,72", "bulk-only update keeps positions")
    eq(group:GetResult(74).filterMismatch, true, "bulk-only update reads roles at unchanged party size")
    do
        local words = A.BlockedLeaders.Keywords
        nativeMembers[74][1].assignedRole = "TANK"
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 74)
        Advance(0)
        words:Add("超级效率")
        Advance(0)
        assert(group:GetResult(74))
        local previousName = nativeMembers[74][1].name
        nativeMembers[74][1].name = "超级效率 一"
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        Advance(0.21)
        eq(group:GetResult(74), nil, "same-size party replacement checks member keywords")
        nativeMembers[74][1].name = previousName
        words:Clear()
        Advance(0)
    end
    A.BlockedLeaders:Add(nativeRows[74].leaderName:upper())
    Advance(0)
    nativeMembers[74][1].assignedRole = "TANK"
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    Visible("72", "a blocked leader stays hidden when the matching DPS role leaves")
    A.BlockedLeaders:Remove(nativeRows[74].leaderName)
    Advance(0)
    Visible("72,74", "restored group with a tank Warrior after unblocking its leader")
    eq(group:SetFilters({ sameClassRole = false }), true)
    Advance(0)
    nativeMembers[74][1].assignedRole = "DAMAGER"
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    eq(group:SetFilters({ sameClassRole = true }), true)
    Advance(0)
    Visible("72", "enabling the filter reads current roles from existing search results")
    nativeMembers[74][1].assignedRole = "NONE"
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    Visible("72,74", "updated group returns before delisting")
    eq(group:SetFilters({ minLevel = 1 }), true)
    Advance(0)

    local priorModeTotal = group:GetResultsView().modeTotal
    nativeRows[74].isDelisted = true
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 74)
    Advance(0)
    eq(group:GetResultsView().modeTotal, priorModeTotal - 1, "single delist updates filtered denominator")
    Visible("72", "delisted row is removed immediately without leaving a zombie placeholder")
    eq(group:GetResult(74), nil, "delisted row removed from cache")
    eq(group:GetChangedResults()[74], true, "delisted row removal emits change")

    nativeIDs = { 71, 72, 73 }
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    Visible("72", "background list update keeps surviving live rows in stable order")

    do
        local reads = bulkReads
        for _, event in ipairs({ "GUILD_ROSTER_UPDATE", "BN_FRIEND_INFO_CHANGED", "PLAYER_LEVEL_UP",
            "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ROLES_ASSIGNED" }) do
            Emit(event)
            eq(type(frame.scripts.OnUpdate), "function", event .. " queues decoration")
            Advance(0)
            Visible("72", event .. " keeps surviving live rows stable")
        end
        Emit("LFG_LIST_AVAILABILITY_UPDATE")
        eq(frame.scripts.OnUpdate, nil, "activity availability schedules no result work")
        Visible("72")
        A.Events:Emit("notes:changed", { [nativeRows[72].leaderName] = true })
        eq(type(frame.scripts.OnUpdate), "function")
        Advance(0)
        Visible("72", "note changes preserve live order")
        eq(bulkReads, reads)
        nativeRows[72].comment = "unlocked"
        Emit("ADDON_RESTRICTION_STATE_CHANGED")
        Advance(0)
        Advance(0.21)
        eq(bulkReads, reads + 1)
        Visible("72", "unlock keeps live rows")
        eq(group:GetResult(72).comment, "unlocked")
        nativeRows[74].isDelisted = false
        nativeIDs = { 74, 72, 71, 73, 74 }
        nativeRows[74].hasSelf = false
        nativeRows[72].comment = "combined decoration"
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        Emit("GUILD_ROSTER_UPDATE")
        Advance(0.15)
        eq(bulkReads, reads + 1)
        Advance(0.06)
        eq(bulkReads, reads + 2, "background plus decoration reads once")
        eq(group:GetResult(72).comment, "combined decoration")
        Visible("72,74", "relisted eligible row appends cleanly at the tail")
        nativeIDs = { 71, 72, 73 }
        nativeRows[72].comment = "combined rebuild"
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        eq(group:SetFilters({ minLevel = false }), true)
        Emit("BN_FRIEND_INFO_CHANGED")
        Advance(0.21)
        eq(bulkReads, reads + 3, "explicit rebuild cannot swallow a background read")
        eq(group:GetResult(72).comment, "combined rebuild")
    end
    Visible("72", "explicit filter redraw keeps live results only")

    nativeRows[74].isDelisted = false
    nativeIDs = { 71, 72, 73, 74 }
    eq(group:SearchFromClick(), true)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    Advance(0.21)
    Visible("72,74", "explicit refresh rebuilds cleanly from live results")

    local function CheckRoles(mismatches, message)
        Visible("72,74,71,73", message)
        for _, id in ipairs({ 71, 72, 73, 74 }) do
            eq(group:GetResult(id).filterMismatch, mismatches[id], message)
        end
    end
    playerRole = "TANK"
    Emit("PLAYER_ROLES_ASSIGNED")
    Advance(0)
    CheckRoles({ [72] = true }, "tank appends both recovered groups behind the original rows")
    eq(group:GetChangedResults()[72], true)
    playerRole, pending = "NONE", { tank = true, dps = true }
    env.UnitGetAvailableRoles = function(unit)
        eq(unit, "player")
        return playerClass == "WARRIOR", false, true
    end
    local specRole = "DAMAGER"
    env.C_SpecializationInfo.GetSpecializationInfo = function() return 71, "Arms", nil, 1, specRole end
    Emit("GROUP_ROSTER_UPDATE")
    Advance(0)
    CheckRoles({ [71] = true, [73] = true }, "solo Warrior with two roles selected uses damage specialization")
    specRole = "TANK"
    Emit("PLAYER_TALENT_UPDATE")
    Advance(0)
    CheckRoles({ [72] = true }, "changing to a tank specialization refreshes the filter")
    pending = { tank = false, healer = false, dps = false }
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    CheckRoles({ [72] = true }, "a known specialization works without selected roles")
    env.C_SpecializationInfo.GetSpecialization = function() end
    Emit("ACTIVE_TALENT_GROUP_CHANGED")
    Advance(0)
    CheckRoles({}, "two available roles without a known specialization remain ambiguous")
    pending = nil
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    CheckRoles({ [73] = true }, "solo leader advertises every available role")
    pending = { dps = true }
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    CheckRoles({ [71] = true, [73] = true }, "explicit damage selection")

    nativeLeaders[73].lfgRoles = { tank = false, healer = false, dps = true }
    nativeCounts[73] = false
    Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 73)
    Advance(0)
    CheckRoles({ [71] = true, [73] = true }, "solo damage role without aggregate counts")

    nativeLeaders[73].lfgRoles.dps = false
    nativeLeaders[73].lfgRoles.tank = true
    nativeCounts[73] = { LEADER_ROLE_DAMAGER = true }
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    CheckRoles({ [71] = true }, "bulk refresh observes solo role change despite stale counts")
    eq(group:GetResult(73).LEADER_ROLE_TANK, true, "solo tank role recorded on row")
    eq(group:GetResult(73).LEADER_ROLE_DAMAGER, false, "solo dps role cleared on row")

    pending = { tank = true, dps = true }
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    CheckRoles({}, "ambiguous role clears mismatches")
    eq(group:SetFilters({ sameClassRoleTarget = "DAMAGER" }), true)
    Advance(0)
    Visible("73,72,74")
    eq(group:SetFilters({ sameClassRoleTarget = "TANK" }), true)
    Advance(0)
    Visible("71,74")
    eq(group:SetFilters({ sameClassRoleTarget = false }), true)
    Advance(0)
    eq(group:SetFilters({ sameClassRole = false }), true)
    Advance(0)
    local soloRevBefore = group:GetResult(73).rev
    nativeLeaders[73].lfgRoles.tank = false
    nativeLeaders[73].lfgRoles.healer = true
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    eq(group:GetResult(73).LEADER_ROLE_HEALER, true, "solo role updates even without role filter active")
    eq(group:GetResult(73).rev > soloRevBefore, true, "solo role change bumps rev for UI redraw")
    eq(group:GetChangedResults()[73], true, "solo role change marks row changed")
    nativeLeaders[73].lfgRoles.healer = false
    nativeLeaders[73].lfgRoles.tank = true
    eq(group:SetFilters({ sameClassRole = true }), true)
    Advance(0)

    playerClass, pending, savedRoles = "MAGE", nil, nil
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    Visible("73,71,72,74", "solo Mage without role preferences")
    eq(group:GetResult(71).filterMismatch, true)
    pending = { tank = false, healer = false, dps = false }
    Emit("LFG_LIST_ROLE_UPDATE")
    Advance(0)
    Visible("73,71,72,74", "solo Mage with no roles selected")
    eq(group:GetResult(71).filterMismatch, true)

    for index, name in ipairs({ "A", "B", "C", "D", "E", "F" }) do
        activities[index] = { categoryID = 2, fullName = name }
    end
    local listingInfo = nativeRows[72]
    listingInfo.activityIDs, listingInfo.name = { 1, 2, 3, 4 }, ""
    listingInfo.hasSelf, listingInfo.newPlayerFriendly = false, true
    listingInfo.voiceMode, listingInfo.generalPlaystyle = 2, 4
    local function RefreshListing()
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 72)
        Advance(0)
        return group:GetResult(72)
    end
    local before = RefreshListing()
    local rev, firstID = before.rev, before.activityID
    eq(before.activityName, "A +3")
    eq(before.fullActivityName, "A / B / C / D")
    listingInfo.activityIDs = { 1, 2, 5, 6 }
    local after = RefreshListing()
    eq(after.activityID, firstID)
    eq(after.activityName, "A +3")
    eq(after.fullActivityName, "A / B / E / F")
    eq(after.rev > rev, true, "results revision after only full activity name changes")

    rev = after.rev
    listingInfo.name = "A/B/C"
    local renamed = RefreshListing()
    eq(renamed.name, "A/B/C")
    eq(renamed.rev > rev, true, "results revision after only listing name changes")

    do
        local sends, code = 0, 0
        local recordedAtSend
        env.C_ChatInfo.SendAddonMessage = function(_, payload)
            if group.ApplyProtocol.Decode(payload).kind == "APPLY" then
                recordedAtSend = group:GetApplicationForGUID(renamed.partyGUID)
                sends = sends + 1
            end
            return code
        end
        local function Apply()
            return group:ApplyToResult(72, renamed.partyGUID, renamed.leaderName, { dps = true }, "")
        end
        listingInfo.generalPlaystyle = 3
        eq(Apply(), false, "cached beacon cannot authorize an unmarked listing")
        eq(sends, 0)
        listingInfo.generalPlaystyle = 4
        code = 12
        eq(Apply(), false)
        eq(group:GetApplicationForGUID(renamed.partyGUID), nil, "failed transmission leaves no application")
        code = 0
        local cap = group.ApplyProtocol.MAX_APPLICATIONS
        group.ApplyProtocol.MAX_APPLICATIONS = 0
        eq(Apply(), false)
        eq(sends, 1, "no transmission above the cap")
        group.ApplyProtocol.MAX_APPLICATIONS = cap
        nativeLeaders[72].classFilename = nil
        RefreshListing()
        eq(Apply(), true)
        local previous = group:GetApplicationForGUID(renamed.partyGUID)
        eq(recordedAtSend, previous, "application is recorded before transmission")
        eq(previous.leaderClass, nil)
        env.GetPlayerInfoByGUID = function(guid)
            if guid == "leader-guid" then return "Warrior", "WARRIOR" end
        end
        Emit("CHAT_MSG_WHISPER", "hello", renamed.leaderName, nil, nil, nil, "", nil, nil, nil, nil, nil, "leader-guid")
        eq(group:GetContact(renamed.leaderKey).classFile, "WARRIOR", "reply identifies the contact")
        eq(previous.leaderClass, "WARRIOR", "reply identifies the application leader")
        eq(group:TrackContact(72, renamed.partyGUID, renamed.leaderName).classFile, "WARRIOR", "tracking again preserves the known class")
        nativeLeaders[72].classFilename = "WARRIOR"
        RefreshListing()
        code = 12
        eq(Apply(), false)
        eq(group:GetApplicationForGUID(renamed.partyGUID), previous, "failed retry restores the active application")
        group:Detach(searchView)
        eq(frame.events.LFG_LIST_SEARCH_RESULT_UPDATED, true)
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 72)
        eq(previous.status, "applied")
        listingInfo.isDelisted = true
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 72)
        eq(previous.status, "declined_delisted", "detached delist closes the application")
        eq(frame.events.LFG_LIST_SEARCH_RESULT_UPDATED, nil)
        listingInfo.isDelisted = false
        group:Attach(searchView, "search")
        Advance(1)
        code = 0
    end
    eq(group:ApplyToResult(72, renamed.partyGUID, renamed.leaderName, { dps = true }, ""), true)
    local application = group:GetApplicationForGUID(renamed.partyGUID)
    eq(application.leaderClass, "WARRIOR", "application carries the Find leader class")
    eq(application.activityName, "A +3")
    eq(application.fullActivityName, "A / B / E / F", "ApplyToResult full activity name")
    eq(application.name, "A/B/C", "ApplyToResult listing name")
    group.Apply:OnPartyInviteRequest(renamed.leaderName)
    eq(group.Apply:CanAcceptInvite(renamed.partyGUID), true)
    group.Apply:OnPartyInviteRequest("Another Leader")
    eq(group:AcceptApplicationInvite(renamed.partyGUID), false)
    local accepted = 0
    env.AcceptGroup = function() accepted = accepted + 1 end
    Emit("PARTY_INVITE_REQUEST", renamed.leaderName)
    Emit("PARTY_INVITE_CANCEL")
    eq(group:AcceptApplicationInvite(renamed.partyGUID), false)
    Emit("PARTY_INVITE_REQUEST", renamed.leaderName)
    Advance(61)
    eq(group:AcceptApplicationInvite(renamed.partyGUID), false)
    eq(application.status, "applied")
    Emit("PARTY_INVITE_REQUEST", renamed.leaderName)
    eq(group:AcceptApplicationInvite(renamed.partyGUID), true)
    eq(group:AcceptApplicationInvite(renamed.partyGUID), false)
    eq(accepted, 1)
    eq(group:CancelApplication(renamed.partyGUID), true)
    eq(group:ApplyToResult(72, renamed.partyGUID, renamed.leaderName, { dps = true }, ""), true)
    local declined = 0
    env.DeclineGroup = function() declined = declined + 1 end
    Emit("PARTY_INVITE_REQUEST", renamed.leaderName)
    eq(group:DeclineApplicationInvite("unrelated"), false)
    eq(group:DeclineApplicationInvite(renamed.partyGUID), true)
    eq(group:DeclineApplicationInvite(renamed.partyGUID), false)
    eq(declined, 1)
    eq(group:GetActiveApplicationCount(), 0)
    eq(group:ApplyToResult(72, renamed.partyGUID, renamed.leaderName, { dps = true }, ""), true)
    Advance(group.ApplyProtocol.APPLICATION_TTL)
    eq(group:GetActiveApplicationCount(), 0)
    eq(frame.events.PARTY_INVITE_REQUEST, nil, "last expiry stops invite subscriptions")
    eq(frame.events.CHAT_MSG_SYSTEM, nil, "last expiry stops offline monitoring")

    playerClass, playerRole = "WARRIOR", "DAMAGER"
    do
        eq(group:SetFilters({ sameClassRole = false }), true)
        Advance(0)
        Emit("PLAYER_LEVEL_UP")
        Emit("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        Emit("PLAYER_ROLES_ASSIGNED")
        eq(frame.scripts.OnUpdate, nil, "inactive player filters schedule no work")
        local friend, guild
        env.C_BattleNet.GetFriendGameAccountInfo = function()
            return { clientProgram = "WoW", wowProjectID = 18, isOnline = true, isInCurrentRegion = true,
                characterName = friend }
        end
        env.C_Club.GetMemberInfo = function() return { name = guild } end
        for _, filter in ipairs({ "friendsOnly", "guildOnly" }) do
            local event = filter == "friendsOnly" and "BN_FRIEND_INFO_CHANGED" or "GUILD_ROSTER_UPDATE"
            friend, guild = nativeRows[74].leaderName, nativeRows[74].leaderName
            Emit(event)
            eq(group:SetFilters({ friendsOnly = filter == "friendsOnly", guildOnly = filter == "guildOnly" }), true)
            Advance(0)
            Visible("74")
            local rev74 = group:GetResult(74).rev
            friend, guild = nativeRows[71].leaderName, nativeRows[71].leaderName
            Emit(event)
            Advance(0)
            Visible("74,71", filter .. " appends a matching cached group below the former match")
            eq(group:GetResult(74).filterMismatch, true)
            eq(group:GetResult(74).rev > rev74, true)
            eq(group:GetChangedResults()[74], true)
            eq(group:GetChangedResults()[71], true)
            Emit(event)
            Advance(0)
            Visible("74,71", "repeated events do not duplicate rows")
            friend, guild = nativeRows[74].leaderName, nativeRows[74].leaderName
            Emit(event)
            Advance(0)
            Visible("74,71")
            eq(group:GetResult(74).filterMismatch, nil)
            eq(group:GetResult(71).filterMismatch, true)
        end
        eq(group:SetFilters({ guildOnly = false, minLevel = 60 }), true)
        Advance(0)
        nativeLeaders[71].level = 59
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 71)
        Advance(0)
        eq(group:GetResult(71).filterMismatch, true)
        eq(group:SetFilters({ minLevel = 60 }), true)
        Advance(0)
        Visible("72,73,74")
        nativeLeaders[71].level = 60
        Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
        Advance(0.21)
        Visible("72,73,74,71", "a level change restores a cached group at the bottom")
        eq(group:GetResult(71).filterMismatch, nil)
        local specID = 63
        env.C_SpecializationInfo.GetSpecialization = function() return 1 end
        env.C_SpecializationInfo.GetSpecializationInfo = function() return specID, "Fire", nil, 1, "DAMAGER" end
        nativeLeaders[71].classFilename, nativeLeaders[71].specName = "MAGE", "Fire"
        Emit("LFG_LIST_SEARCH_RESULT_UPDATED", 71)
        eq(group:SetFilters({ minLevel = false, sameSpec = true }), true)
        Advance(0)
        Visible("72,73,74")
        specID = 64
        Emit("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        Advance(0)
        Visible("72,73,74,71", "a spec change appends the previously excluded group")
        specID = 63
        Emit("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        Advance(0)
        Visible("72,73,74,71")
        eq(group:GetResult(71).filterMismatch, true)
        eq(group:GetChangedResults()[71], true)
        locked = true
        Emit("ADDON_RESTRICTION_STATE_CHANGED")
        Advance(0)
        Visible("", "lockdown clears cached results")
        locked = false
    end
    Party(75, 1, "NONE", {})
    nativeRows[75].activityIDs, nativeIDs = { 701 }, { 75 }
    local raidRoles = { LEADER_ROLE_DAMAGER = true }
    env.C_LFGList.GetSearchResultMemberCounts = function() return raidRoles end
    eq(group:SetCategory(114), true)
    eq(group:SetFilters({ intent = "solo", bloodlust = false, sameClassRole = false }), true)
    eq(group:SearchFromClick(), true)
    Emit("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    Advance(0.21)
    Visible("75", "solo raid before enabling the role filter")
    eq(group:SetFilters({ sameClassRole = true }), true)
    Advance(0)
    Visible("", "solo raid leader queued as damage")
    raidRoles = { LEADER_ROLE_TANK = true }
    Emit("LFG_LIST_UPDATE_SEARCH_RESULTS")
    Advance(0.21)
    Visible("75", "solo raid leader switched to tank before full refresh")

    group:Detach(searchView)
    eq(frame.events.PLAYER_ROLES_ASSIGNED, nil)
    eq(frame.events.GROUP_ROSTER_UPDATE, nil)
    eq(frame.events.PLAYER_TALENT_UPDATE, nil)
    eq(frame.events.ACTIVE_TALENT_GROUP_CHANGED, nil)
    eq(frame.events.LFG_LIST_ROLE_UPDATE, nil)

    local autoRoleCalls = {}
    local savedSetUnitRole = A.Platform.Compat.SetUnitRole
    A.Platform.Compat.SetUnitRole = function(unit, role)
        autoRoleCalls[#autoRoleCalls + 1] = unit .. ":" .. role
        return true
    end
    local savedInvite = A.Platform.Compat.InviteUnit
    A.Platform.Compat.InviteUnit = function() return true end
    local savedRosterGet = A.Platform.Roster.Get
    local mockRoster = {}
    A.Platform.Roster.Get = function() return mockRoster end
    active = { activityIDs = { 805 }, name = "AutoRole", voiceMode = 2, newPlayerFriendly = true, generalPlaystyle = 4, comment = "LF Tank", partyGUID = "Party-Auto" }
    grouped, authority = false, false
    group.Listing:Restore()
    group.Apply:SyncListing()
    local tankPayload = group.ApplyProtocol.EncodeApply("Party-Auto", "WARRIOR", 73, { tank = true }, 60, 62, "")
    local multiPayload = group.ApplyProtocol.EncodeApply("Party-Auto", "DRUID", 104, { tank = true, healer = true }, 60, 62, "")
    local healPayload = group.ApplyProtocol.EncodeApply("Party-Auto", "PRIEST", 257, { healer = true }, 60, 62, "")
    do
        local proto = group.ApplyProtocol
        eq(group.Listing:GetListing().partyGUID, "Party-Auto")
        active.partyGUID = secret
        group.Listing:Restore()
        eq(group.Listing:GetListing().partyGUID, "Party-Auto", "masked listing keeps its known GUID")
        active.partyGUID = "Party-Auto"
        group.Apply:OnAddonMessage(proto.PREFIX, proto.EncodeApply("Old", "MAGE"), "WHISPER", "Tank One")
        eq(group.Apply:GetApplicantCount(), 0)
        local key = A.Platform.Identity.CanonicalKey("Cancel One")
        for _, action in ipairs({ "cancel", "decline", "replace", "evict" }) do
            group.Apply:OnAddonMessage(proto.PREFIX, tankPayload, "WHISPER", "Cancel One")
            eq(group:InviteApplicant(key), true)
            group.Apply:OnAddonMessage(proto.PREFIX, proto.EncodeCancel("Old"), "WHISPER", "Cancel One")
            eq(group.Apply:HasApplicant(key), true, "stale cancellation ignored")
            if action == "cancel" then
                group.Apply:OnAddonMessage(proto.PREFIX, proto.EncodeCancel("Party-Auto"), "WHISPER", "Cancel One")
            elseif action == "decline" then
                eq(group:DeclineApplicant(key), true)
            elseif action == "replace" then
                group.Apply:OnAddonMessage(proto.PREFIX, multiPayload, "WHISPER", "Cancel One")
            else
                local cap = proto.MAX_APPLICANTS
                proto.MAX_APPLICANTS = 1
                group.Apply:OnAddonMessage(proto.PREFIX, multiPayload, "WHISPER", "Other One")
                proto.MAX_APPLICANTS = cap
            end
            mockRoster = { { nameKey = key, unit = "party1", role = "NONE" } }
            group.Apply:OnRosterChanged()
            eq(#autoRoleCalls, 0, action .. " clears the previous invitation role")
        end
    end
    group.Apply:OnAddonMessage(group.ApplyProtocol.PREFIX, tankPayload, "WHISPER", "Tank One")
    group.Apply:OnAddonMessage(group.ApplyProtocol.PREFIX, multiPayload, "WHISPER", "Multi Two")
    group.Apply:OnAddonMessage(group.ApplyProtocol.PREFIX, healPayload, "WHISPER", "Heal Three")
    local k1 = A.Platform.Identity.CanonicalKey("Tank One")
    local k2 = A.Platform.Identity.CanonicalKey("Multi Two")
    local k3 = A.Platform.Identity.CanonicalKey("Heal Three")
    eq(group:InviteApplicant(k1), true)
    eq(group:InviteApplicant(k2), true)
    eq(group:InviteApplicant(k3), true)
    grouped, authority = true, true
    mockRoster = {
        { unit = "player", nameKey = A.Platform.Identity.CanonicalKey("Self Leader"), isSelf = true, role = "DAMAGER" },
        { unit = "party1", nameKey = k1, isSelf = false, role = "NONE" },
        { unit = "party2", nameKey = k2, isSelf = false, role = "NONE" },
        { unit = "party3", nameKey = k3, isSelf = false, role = "DAMAGER" },
    }
    group.Apply:OnRosterChanged()
    eq(#autoRoleCalls, 1, "only single-role unassigned invited applicant auto-gets UnitSetRole")
    eq(autoRoleCalls[1], "party1:TANK", "invited tank auto-assigned TANK on join")
    group.Apply:OnRosterChanged()
    eq(#autoRoleCalls, 1, "pruned invitations cannot assign the same role twice")
    active = nil
    grouped, authority = false, false
    group.Listing:Restore()
    group.Apply:SyncListing()
    A.Platform.Roster.Get = savedRosterGet
    A.Platform.Compat.InviteUnit = savedInvite
    A.Platform.Compat.SetUnitRole = savedSetUnitRole
end

local function TestGroupTitle(eq, fixture)
    local _, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences", "Core", "Presentation")
    eq(type(A.Presentation.GroupTitle), "function", "Presentation.GroupTitle")
    local record = { comment = "Custom", name = "A/B/C", fullActivityName = "A / B / C / D", activityName = "A +3" }
    local function Title(expected, fallback)
        local text, isFallback = A.Presentation.GroupTitle(record)
        eq(text, expected, "group title")
        eq(isFallback, fallback, "group title fallback flag")
    end
    Title("Custom", false)
    record.commentSecret = true
    Title("A/B/C", true)
    record.commentSecret, record.comment = false, ""
    Title("A/B/C", true)
    record.comment = 42
    Title("A/B/C", true)
    record.name = ""
    Title("A / B / C / D", true)
    record.fullActivityName = ""
    Title("A +3", true)
    record.activityName = ""
    Title(A:T("unknown"), true)
end

local function TestRaidCatalogMultiSelect(eq, fixture)
    local env, load = fixture()
    local activities = {
        [838] = { categoryID = 114, fullName = "Onyxia's Lair", shortName = "Onyxia's Lair", mapID = 249, groupFinderActivityGroupID = 290, orderIndex = 1 },
        [839] = { categoryID = 114, fullName = "Molten Core", shortName = "Molten Core", mapID = 409, groupFinderActivityGroupID = 290, orderIndex = 2 },
        [1987] = { categoryID = 114, fullName = "Mount Hyjal", shortName = "Mount Hyjal", mapID = 2981, groupFinderActivityGroupID = 290, orderIndex = 3 },
    }
    env.C_LFGList = {
        GetAvailableCategories = function() return { 114 } end,
        GetLfgCategoryInfo = function() return { name = "Raids" } end,
        GetAvailableActivities = function(id) return id == 114 and { 838, 839, 1987 } or {} end,
        GetActivityInfoTable = function(id) return activities[id] end,
        GetActivityGroupInfo = function(id) return id == 290 and "Classic Raids" or nil end,
    }
    load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences", "Core")
    local G = LoadGroup(env, {}, "Domain/Preferences", "Catalog")
    local groups = G.Catalog:GetGroups(114)
    eq(#groups, 1, "shared groupID raids produce one parent group")
    eq(type(groups[1].children), "table", "raid category splits shared group into sub-areas")
    eq(#groups[1].children, 3, "every raid becomes an individually selectable sub-area")
    eq(groups[1].children[1].activity.id, 838)
    eq(groups[1].children[2].activity.id, 839)
    eq(groups[1].children[3].activity.id, 1987)
    local resolved = G.Catalog:ResolveActivityIDs(114, { 838, 1987 })
    eq(#resolved, 2, "Catalog resolves multiple selected raid IDs")
    eq(resolved[1], 838)
    eq(resolved[2], 1987)
end

local function TestAllLevelSearchScope(eq, fixture)
    local env, load = fixture()
    local playerLevel = 60
    env.UnitLevel = function() return playerLevel end
    local activities = {
        [1984] = { categoryID = 2, fullName = "Lord's Hall", minLevelSuggestion = 13, maxLevelSuggestion = 20, orderIndex = 1 },
        [805] = { categoryID = 2, fullName = "Scarlet Monastery", minLevelSuggestion = 28, maxLevelSuggestion = 40, orderIndex = 2 },
        [830] = { categoryID = 2, fullName = "Stratholme", minLevelSuggestion = 58, maxLevelSuggestion = 60, orderIndex = 3 },
        [831] = { categoryID = 2, fullName = "Scholomance", minLevelSuggestion = 58, maxLevelSuggestion = 60, orderIndex = 4 },
        [838] = { categoryID = 114, fullName = "Onyxia's Lair", minLevelSuggestion = 60, maxLevelSuggestion = 60, orderIndex = 1 },
    }
    env.C_LFGList = {
        GetAvailableCategories = function() return { 2, 114 } end,
        GetLfgCategoryInfo = function(id) return { name = "Cat " .. id } end,
        GetAvailableActivities = function(id)
            if id == 2 then return { 1984, 805, 830, 831 } end
            if id == 114 then return { 838 } end
            return {}
        end,
        GetActivityInfoTable = function(id) return activities[id] end,
        GetActivityGroupInfo = function() return nil end,
    }
    load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences", "Core")
    local G = LoadGroup(env, {}, "Domain/Preferences", "Catalog")

    local at60 = G.Catalog:ResolveSearchActivityIDs(2, nil, false)
    eq(#at60, 2, "level 60 All Dungeons searches only level-appropriate dungeons by default")
    eq(at60[1], 831)
    eq(at60[2], 830)

    local allAt60 = G.Catalog:ResolveSearchActivityIDs(2, nil, true)
    eq(#allAt60, 4, "allLevels enabled searches every dungeon in category")

    local manualLow = G.Catalog:ResolveSearchActivityIDs(2, { 1984 }, false)
    eq(#manualLow, 1, "manually selected low-level dungeon is never filtered out")
    eq(manualLow[1], 1984)

    playerLevel = 13
    local at13 = G.Catalog:ResolveSearchActivityIDs(2, nil, false)
    eq(#at13, 1, "level 13 All Dungeons searches only level 13 dungeon")
    eq(at13[1], 1984)

    local raidsAt13 = G.Catalog:ResolveSearchActivityIDs(114, nil, false)
    eq(#raidsAt13, 1, "raid category keeps all raids even below suggested level")

    playerLevel = 1
    local fallback = G.Catalog:ResolveSearchActivityIDs(2, nil, false)
    eq(#fallback, 4, "0 matching activities safely falls back to full category")
end

local function TestAsyncSoloRoles(eq, fixture)
    local env, Load = fixture()
    local now = 100
    local liveRoles = { tank = false, healer = false, dps = true }
    local queuedRoles = nil
    local setCalls = 0
    env.GetTime = function() return now end
    env.IsInGroup = function() return false end
    env.LE_PARTY_CATEGORY_HOME = 1
    env.CreateFrame = function()
        local f = { events = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:UnregisterEvent(e) self.events[e] = nil end
        function f:SetScript(name, fn) self[name] = fn end
        return f
    end
    env.C_LFGList = {
        HasActiveEntryInfo = function() return false end,
        GetActiveEntryInfo = function() return nil end,
    }
    env.C_LFGListRoles = {
        GetRoles = function() return { tank = liveRoles.tank, healer = liveRoles.healer, dps = liveRoles.dps } end,
        GetSavedRoles = function() return { tank = false, healer = false, dps = true } end,
        SetRoles = function(r)
            setCalls = setCalls + 1
            queuedRoles = { tank = r.tank == true, healer = r.healer == true, dps = r.dps == true }
            return true
        end,
    }
    Load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences")
    local G = {}
    for _, name in ipairs({ "Domain/Preferences", "Domain/FilterSort", "Domain/ApplyProtocol", "Listing" }) do
        local chunk = assert(loadfile("addon/LycheeGroupForever_Group/" .. name .. ".lua"))
        setfenv(chunk, env)("LycheeGroupForever_Group", G)
    end
    local L = G.Listing

    eq(L:GetRoles().dps, true)
    eq(L:SetRoles({ tank = false, healer = true, dps = false }), true)
    eq(setCalls, 1)
    eq(L:GetRoles().healer, true, "async SetRoles reflects healer immediately before native GetRoles catches up")
    eq(L:GetRoles().dps, false)

    eq(L:SetRoles({ tank = false, healer = false, dps = true }), true)
    eq(L:GetRoles().dps, true, "switching back while first async write is still in flight reflects dps immediately")
    eq(L:GetRoles().healer, false)

    eq(L:SetRoles({ tank = false, healer = true, dps = false }), true)
    liveRoles = queuedRoles
    L:OnRoleUpdate()
    eq(L:GetRoles().healer, true, "native catch-up clears pending role cleanly")

    liveRoles = { tank = true, healer = false, dps = false }
    L:OnRoleUpdate()
    eq(L:GetRoles().tank, true, "external native role update applies immediately after pending clears")

    eq(L:SetRoles({ tank = false, healer = true, dps = false }), true)
    eq(L:GetRoles().healer, true)
    now = now + 2.5
    eq(L:GetRoles().tank, true, "stale pending role expires back to native truth after TTL")
end

local function Suite(eq, fixture)
    TestDomain(eq)
    TestMissingRoles(eq, fixture)
    TestAdapters(eq, fixture)
    TestGroupTitle(eq, fixture)
    TestRaidCatalogMultiSelect(eq, fixture)
    TestAllLevelSearchScope(eq, fixture)
    TestAsyncSoloRoles(eq, fixture)
end

if arg and type(arg[0]) == "string" and arg[0]:match("test_group_domain%.lua$") then
    local count = 0
    local function Equal(actual, expected)
        count = count + 1
        if actual ~= expected then
            error("expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
        end
    end
    Suite(Equal, StandaloneFixture)
    print(("group_domain: %d assertions passed (%s)"):format(count, _VERSION))
end

return Suite
