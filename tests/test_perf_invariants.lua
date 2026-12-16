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

local function MeasureKB(fn, warm)
    collectgarbage("collect")
    collectgarbage("collect")
    collectgarbage("stop")
    if warm then warm() end
    local before = collectgarbage("count")
    fn()
    local after = collectgarbage("count")
    collectgarbage("restart")
    return after - before
end

local function TestResultsPooling(eq)
    local env, Load = StandaloneFixture()
    env.GetLocale = function() return "zhCN" end
    env.UnitLevel = function() return 60 end
    env.UnitClass = function() return "Warrior", "WARRIOR", 1 end
    env.UnitName = function() return "Me" end
    env.UnitFullName = function() return "Me", "Realm" end
    local searchIDs, infoByID, leaderByID, playersByID, countsByID = {}, {}, {}, {}, {}
    local function Dungeon(id)
        local leader = "Leader" .. id .. " Surname"
        infoByID[id] = {
            isDelisted = false,
            activityIDs = { 805 },
            numMembers = 3,
            partyGUID = "Party-" .. id,
            leaderName = leader,
            age = 120 + (id % 30),
            comment = "run",
            voiceMode = 2,
            newPlayerFriendly = true,
            generalPlaystyle = 4,
            numBNetFriends = 0,
            numCharFriends = 0,
            numGuildMates = 0,
            hasSelf = false,
        }
        leaderByID[id] = { name = leader, classFilename = "WARRIOR", level = 60 }
        playersByID[id] = {
            { name = leader, classFilename = "WARRIOR", assignedRole = "TANK", isLeader = true },
            { name = "Heal" .. id .. " Surname", classFilename = "PRIEST", assignedRole = "HEALER", isLeader = false },
            { name = "Dps" .. id .. " Surname", classFilename = "MAGE", assignedRole = "DAMAGER", isLeader = false },
        }
    end
    for id = 1, 120 do
        searchIDs[id] = id
        Dungeon(id)
    end
    for id = 121, 140 do
        searchIDs[id] = id
        local leader = "Raid" .. id .. " Surname"
        infoByID[id] = {
            isDelisted = false,
            activityIDs = { 901 },
            numMembers = 15,
            partyGUID = "Raid-" .. id,
            leaderName = leader,
            age = 60,
            comment = "mc",
            numBNetFriends = 0,
            numCharFriends = 0,
            numGuildMates = 0,
            hasSelf = false,
        }
        leaderByID[id] = { name = leader, classFilename = "PALADIN", level = 60 }
        countsByID[id] = {
            TANK = 2, TANK_REMAINING = 0,
            HEALER = 4, HEALER_REMAINING = 1,
            DAMAGER = 9, DAMAGER_REMAINING = 4,
        }
    end
    env.C_LFGList = {
        GetSearchResults = function() return #searchIDs, searchIDs end,
        GetSearchResultInfo = function(id) return infoByID[id] end,
        GetSearchResultLeaderInfo = function(id) return leaderByID[id] end,
        GetSearchResultPlayerInfo = function(id, idx) return playersByID[id] and playersByID[id][idx] end,
        GetSearchResultMemberCounts = function(id) return countsByID[id] end,
    }
    Load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences")
    local A = env.LycheeGroupForever
    A.GetSetting = function() return false end
    local actDungeon = { id = 805, categoryID = 2, name = "ZF", maxNumPlayers = 5, mapID = 209 }
    local actRaid = { id = 901, categoryID = 2, name = "UBRS", maxNumPlayers = 15, mapID = 229 }
    local g = {
        Game = { Schedule = function() end, Cancel = function() end },
        Relations = { Decorate = function() end },
        Catalog = {
            GetGroups = function() return {} end,
            GetActivity = function(_, id) return id == 901 and actRaid or actDungeon end,
            IsRecommended = function() return false end,
        },
        Notify = function() end,
    }
    LoadGroup(env, g, "Domain/Preferences", "Domain/FilterSort", "Domain/ApplyProtocol", "Results")
    g.Results:Reset(2)
    g.Results:QueueFull()
    g.Results:Flush()

    local view = g.Results:GetView()
    eq(#view.rows, 140, "initial visible count")
    local dRow = g.Results:GetRawResult(1)
    local dActIDs, dActs = dRow.activityIDs, dRow.activities
    local dMembers, dSlot1 = dRow.rosterMembers, dRow.rosterMembers[1]
    local rRow = g.Results:GetRawResult(121)
    local rCounts = rRow.rosterCounts

    for _ = 1, 3 do
        g.Results:QueueFull()
        g.Results:Flush()
    end

    local steadyKB = MeasureKB(function()
        for _ = 1, 10 do
            g.Results:QueueFull()
            g.Results:Flush()
        end
    end)

    collectgarbage("collect")
    collectgarbage("collect")
    local liveBefore = collectgarbage("count")
    for _ = 1, 10 do
        g.Results:QueueFull()
        g.Results:Flush()
    end
    collectgarbage("collect")
    collectgarbage("collect")
    local liveDeltaKB = collectgarbage("count") - liveBefore

    eq(g.Results:GetView() == view, true, "viewCache identity reused")
    eq(g.Results:GetRawResult(1) == dRow, true, "dungeon row pooled in-place")
    eq(dRow.activityIDs == dActIDs, true, "activityIDs reused in-place")
    eq(dRow.activities == dActs, true, "activities reused in-place")
    eq(dRow.rosterMembers == dMembers, true, "rosterMembers reused in-place")
    eq(dRow.rosterMembers[1] == dSlot1, true, "member slot reused in-place")
    eq(g.Results:GetRawResult(121) == rRow, true, "raid row pooled in-place")
    eq(rRow.rosterCounts == rCounts, true, "raid rosterCounts reused in-place")
    eq(steadyKB < 8, true, "10 steady 140-row full refreshes gross alloc must be < 8 KB, got " .. tostring(steadyKB))
    eq(liveDeltaKB < 2, true, "10 steady 140-row full refreshes live delta must be < 2 KB, got " .. tostring(liveDeltaKB))

    local recycled = {}
    for id = 1, 40 do recycled[g.Results:GetRawResult(id)] = true end
    local churnIDs = {}
    for id = 41, 140 do churnIDs[#churnIDs + 1] = id end
    searchIDs = churnIDs
    g.Results:QueueFull()
    g.Results:Flush()

    for id = 201, 240 do
        local leader = "New" .. id .. " Surname"
        infoByID[id] = {
            isDelisted = false,
            activityIDs = { 805 },
            numMembers = 2,
            partyGUID = "New-" .. id,
            leaderName = leader,
            age = 15,
            comment = "new",
            numBNetFriends = 0,
            numCharFriends = 0,
            numGuildMates = 0,
            hasSelf = false,
        }
        leaderByID[id] = { name = leader, classFilename = "MAGE", level = 60 }
        playersByID[id] = {
            { name = leader, classFilename = "MAGE", assignedRole = "DAMAGER", isLeader = true },
            { name = "Sub" .. id .. " Surname", classFilename = "WARRIOR", assignedRole = "TANK", isLeader = false },
        }
        churnIDs[#churnIDs + 1] = id
    end
    g.Results:QueueFull()
    g.Results:Flush()

    local reusedFromPool = 0
    for id = 201, 240 do
        if recycled[g.Results:GetRawResult(id)] then reusedFromPool = reusedFromPool + 1 end
    end
    eq(reusedFromPool, 40, "dropped rows must be recycled and popped for new listings")

    countsByID[201] = {
        TANK = 0, TANK_REMAINING = 1,
        HEALER = 0, HEALER_REMAINING = 1,
        DAMAGER = 1, DAMAGER_REMAINING = 2,
    }
    searchIDs = { 201 }
    g.Results:Reset(2)
    g.Results:SetFilters({ tank = true })
    g.Results:QueueFull()
    g.Results:Flush()
    local mcFirst = g.Results:GetRawResult(201).memberCounts
    eq(type(mcFirst), "table", "role filter allocates memberCounts on 5-man row")
    g.Results:QueueFull()
    g.Results:Flush()
    local mcSecond = g.Results:GetRawResult(201).memberCounts
    eq(mcSecond == mcFirst, true, "canReuseRoster recycles memberCounts back to countsPool")

    local oldLeaderKey = A.Platform.Identity.CanonicalKey(infoByID[201].leaderName)
    eq(g.Results:GetIDsForNote(oldLeaderKey)[201], true, "initial leader indexed in leaderIDs")
    infoByID[201].leaderName = "Transferred Surname"
    leaderByID[201].name = "Transferred Surname"
    playersByID[201][1].name = "Transferred Surname"
    local newLeaderKey = A.Platform.Identity.CanonicalKey("Transferred Surname")
    g.Results:QueueUpdate(201)
    g.Results:Flush()
    eq(g.Results:GetIDsForNote(oldLeaderKey)[201], nil, "old leader evicted on pending leader transfer")
    eq(g.Results:GetIDsForNote(newLeaderKey)[201], true, "new leader indexed on pending leader transfer")

    local row = g.Results:GetRawResult(201)
    eq(row.leaderKeyLower, newLeaderKey:lower(), "transferred leader lower-case key")
    g.Results:SetFilters({ minMembers = 2, maxMembers = 2 })
    g.Results:Flush()
    for _, size in ipairs({ 1, 3, 2 }) do
        infoByID[201].numMembers = size
        g.Results:QueueUpdate(201)
        g.Results:Flush()
        eq(g.Results:GetRawResult(201), row)
        eq(row.filterMismatch == true, size ~= 2, "live membership range")
    end
    infoByID[201].activityIDs = { 901 }
    g.Results:QueueBackgroundRefresh()
    g.Results:Flush()
    eq(row.rosterMembers, nil, "capacity change discards compact roster")
    eq(row.rosterCounts.TANK_REMAINING, 1)
    infoByID[201].activityIDs = { 805 }
    g.Results:QueueFull()
    g.Results:Flush()
    eq(#row.rosterMembers, 2, "compact roster rebuilt on return")
    eq(row.rosterCounts, nil)
    g.Results:SetFilters({ tank = true })
    g.Results:Flush()
    local delistedRow = g.Results:GetRawResult(201)
    infoByID[201].isDelisted = true
    g.Results:QueueUpdate(201)
    g.Results:Flush()
    eq(g.Results:GetRawResult(201) == delistedRow, true, "delisted visible row stays pooled in place")
    eq(delistedRow.isDelisted, true, "delisted visible row flagged isDelisted")
    eq(g.Results:GetIDsForNote(newLeaderKey)[201], true, "delisted placeholder retains leader index until purge")
    g.Results:SetFilters({ tank = true })
    g.Results:Flush()
    eq(g.Results:GetRawResult(201), nil, "explicit filter redraw purges delisted placeholder")
    eq(g.Results:GetIDsForNote(newLeaderKey)[201], nil, "purged delisted placeholder releases leader index")
    infoByID[201].isDelisted = false

    do
        local notifications = 0
        g.Results:SetFilters({})
        g.Results:QueueFull()
        g.Results:Flush()
        g.Apply = { OnListingDelisted = function(_, guid)
            notifications = notifications + 1
            eq(guid, infoByID[201].partyGUID)
            local view = g.Results:GetView()
            eq(view.total, 2, "publish the complete view before notifying applications")
            eq(view.byID[202].id, 202)
            if notifications == 1 then
                eq(view.byID[201].isDelisted, true)
            else
                eq(view.byID[201], nil, "resume releases the placeholder before calling the observer")
                eq(#view.rows, 1)
            end
        end }
        searchIDs = { 201, 202 }
        infoByID[201].isDelisted = true
        g.Results:QueueBackgroundRefresh()
        g.Results:Flush()
        g.Results:Suspend()
        g.Results:Resume()
        g.Results:Flush()
        eq(notifications, 2)
        infoByID[201].isDelisted = false
        g.Apply = nil
    end

    for id = 141, 200 do Dungeon(id) end
    for id = 1, 220 do searchIDs[id] = id end
    g.Results:SetFilters({})
    g.Results:QueueFull()
    g.Results:Flush()
    eq(#g.Results:GetView().rows, 220, "party filter stress list")
    local partyFilters = { includedClasses = { MAGE = true }, sameSpec = true }
    local function TogglePartyFilters()
        g.Results:SetFilters(partyFilters)
        g.Results:Flush()
        eq(#g.Results:GetView().rows, 200, "listings with a Mage")
        g.Results:SetFilters({})
        g.Results:Flush()
        eq(#g.Results:GetView().rows, 220, "unfiltered listings")
    end
    for _ = 1, 3 do TogglePartyFilters() end
    local toggleKB = MeasureKB(TogglePartyFilters)
    eq(toggleKB < 12, true, "one warm 220-row party filter toggle must allocate < 12 KB, got " .. tostring(toggleKB))

    for id = 1, 190 do
        infoByID[id].name = "UniqueMixedTitle" .. id
    end
    g.Results:QueueFull()
    g.Results:Flush()
    local rows = g.Results:GetView().byID
    local fMiss = g.Preferences.Normalize({ keyword = "nomatch-token-xyz" })
    local fHit = g.Preferences.Normalize({ keyword = "uniquemixedtitle190" })
    local out = {}
    local function RunNameKeywordPass()
        g.FilterSort.Select(rows, fMiss, {}, out)
        eq(#out, 0, "miss keyword returns 0")
        g.FilterSort.Select(rows, fHit, {}, out)
        eq(#out, 1, "hit keyword matches listing name")
    end
    for _ = 1, 2 do RunNameKeywordPass() end
    local nameFilterKB = MeasureKB(function()
        for _ = 1, 5 do RunNameKeywordPass() end
    end)
    eq(nameFilterKB < 1, true, "5 warm 190-row name keyword filter passes must allocate < 1 KB, got " .. tostring(nameFilterKB))
end

local function TestFilterSortZeroClosure(eq)
    local env, Load = StandaloneFixture()
    Load("Locale", "Core/Events", "Platform/Compat", "Platform/WorldData", "Configuration", "FindPreferences")
    local group = LoadGroup(env, {}, "Domain/Preferences", "Domain/FilterSort")
    local P, F = group.Preferences, group.FilterSort
    local records = {}
    local act = { id = 805, groupKey = 805, name = "ZF", shortName = "ZF" }
    for id = 1, 140 do
        records[id] = {
            id = id, rev = 1, categoryID = 2, isLychee = (id % 4 == 0),
            leaderLevel = 40 + (id % 21), leaderName = "L" .. id, leaderKey = "L" .. id, leaderKeyLower = "l" .. id,
            leaderClass = "WARRIOR", age = (id * 17) % 600, numMembers = 2 + (id % 4),
            activityName = "ZF", activities = { act }, comment = "go",
        }
    end
    local out = {}
    local modes = { "default", "level", "age", "members", "leader" }
    local filters = P.Normalize({ category = "2" })
    local player = {}
    for _, mode in ipairs(modes) do
        filters.sort = mode
        local returned = F.Select(records, filters, player, out)
        eq(returned == out, true, "FilterSort.Select reuses out buffer for " .. mode)
        eq(#returned, 140, "FilterSort.Select output length for " .. mode)
    end
    local sortKB = MeasureKB(function()
        for round = 1, 40 do
            filters.sort = modes[(round % #modes) + 1]
            F.Select(records, filters, player, out)
        end
    end)
    eq(sortKB < 8, true, "40 sorts of 140 rows must allocate < 8 KB, got " .. tostring(sortKB))
end

local function TestGroupZeroCopyGetters(eq)
    local env, Load = StandaloneFixture()
    env.GetLocale = function() return "zhCN" end
    env.C_LFGList = {
        GetAvailableCategories = function() return { 2 } end,
        GetLfgCategoryInfo = function(id) return { name = "Dungeons", autoChooseActivity = false, showPlaystyleDropdown = false } end,
        GetAvailableActivityGroups = function() return { 20 } end,
        GetActivityGroupInfo = function() return "Scarlet", 1 end,
        GetAvailableActivities = function() return { 805 } end,
        GetActivityInfoTable = function()
            return {
                fullName = "Scarlet Monastery", shortName = "SM", categoryID = 2,
                groupFinderActivityGroupID = 20, maxNumPlayers = 5, minLevel = 30, maxLevel = 42, mapID = 189,
            }
        end,
        HasActiveEntryInfo = function() return false end,
        GetActiveEntryInfo = function() return nil end,
        GetApplications = function() return {} end,
        RequestAvailableActivities = function() return true end,
    }
    env.C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end }
    env.CreateFrame = function()
        return {
            RegisterEvent = function() end,
            UnregisterEvent = function() end,
            UnregisterAllEvents = function() end,
            SetScript = function() end,
            Show = function() end,
            Hide = function() end,
        }
    end
    env.C_Timer = { NewTimer = function() return { Cancel = function() end } end }
    env.UnitInParty = function() return false end
    env.UnitInRaid = function() return false end
    env.UnitIsGroupLeader = function() return false end
    Load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/Identity", "Platform/WorldData", "Platform/Roster", "Configuration", "FindPreferences", "Core")
    local A = env.LycheeGroupForever
    A.Loader:RegisterManifest("group", "LycheeGroupForever_Group")
    A.Configuration:Bind()
    local g = {}
    LoadGroup(env, g, "Locale", "Domain/Preferences", "Domain/FilterSort", "Domain/ApplyProtocol", "Domain/WhisperInbox", "Domain/WhisperTemplates", "AutoWhisper", "Catalog", "Relations", "Results", "Search", "Voice", "Listing", "Whisper", "Apply", "WhisperMonitor", "CreationPresets", "Game", "Group")
    local applicants, order = g.Apply:GetApplicantIndex()
    for i = 1, 40 do
        local key = "Player" .. i .. " Name"
        g.WhisperMonitor:Track({ leaderName = key, partyGUID = "Party" .. i }, key)
        order[i] = key
        applicants[key] = { key = key, name = key, level = 60, ilvl = 70, roles = { tank = true }, status = "pending" }
    end
    local contacts, incoming = g:GetContactsView("all"), g:GetIncomingView()
    eq(#contacts.keys, 40)
    eq(#incoming.keys, 40)
    local firstThread, firstApplicant = contacts.pool[1], incoming.pool[1]
    local function RefreshContacts()
        for i = 1, 200 do
            g:GetContactsView("all")
            g:GetIncomingView()
            g.AutoWhisper:Incoming("A")
        end
    end
    RefreshContacts()
    local kb = MeasureKB(RefreshContacts, RefreshContacts)
    eq(contacts.pool[1], firstThread)
    eq(incoming.pool[1], firstApplicant)
    eq(kb < 1, true, "cached views and disabled triggers, KB " .. kb)
    eq(g:GetCategories() == g:GetCategories(), true, "GetCategories returns cached table")
    eq(g:GetActivityGroups(2) == g:GetActivityGroups(2), true, "GetActivityGroups returns cached table")
    eq(g:GetActivities(2) == g:GetActivities(2), true, "GetActivities returns cached table")
    eq(g:GetActivity(805) == g:GetActivity(805), true, "GetActivity returns cached table")
    local f1 = g:GetFilters(2)
    local f2 = g:GetFilters(2)
    eq(f1 == f2, true, "GetFilters returns cached table")
    local ok = g:SetFilters({ minLevel = 35 })
    eq(ok, true, "SetFilters succeeds")
    local f3 = g:GetFilters(2)
    eq(f3 ~= f1, true, "SetFilters invalidates filterCache")
    eq(f3.minLevel, 35, "updated filter value")
    eq(g:GetFilters(2) == f3, true, "subsequent GetFilters hits new cache")
end

local function TestIdentityAndPresentationCaches(eq)
    local env, Load = StandaloneFixture()
    env.GetLocale = function() return "zhCN" end
    local regional = false
    env.RegionalUniqueNamesEnabled = function() return regional end
    Load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences", "Core", "Presentation")
    local A = env.LycheeGroupForever
    local I, P = A.Platform.Identity, A.Presentation
    A.Configuration:Bind()

    local k1 = I.CanonicalKey("Alice Surname")
    eq(k1 ~= nil, true, "canonical key computed")
    local idKB = MeasureKB(function()
        for _ = 1, 500 do
            local k = I.CanonicalKey("Alice Surname")
            if k ~= k1 then error("cache mismatch") end
        end
    end)
    eq(idKB < 1, true, "500 cached Identity.CanonicalKey hits must allocate < 1 KB, got " .. tostring(idKB))

    for i = 1, 700 do
        local k = I.CanonicalKey("Unique" .. i .. " Surname")
        if not k then error("unexpected nil canonical key") end
    end
    eq(I.CanonicalKey("Alice Surname"), k1, "CanonicalKey accurate after bounded cache reset")

    regional = true
    local rk = I.CanonicalKey("Alice-Surname")
    eq(rk ~= nil, true, "regional mode flip invalidates canonical cache")

    local ageText = P.FormatAge(185)
    local ageKB = MeasureKB(function()
        for _ = 1, 500 do
            if P.FormatAge(185) ~= ageText then error("age mismatch") end
        end
    end)
    eq(ageKB < 1, true, "500 cached FormatAge hits must allocate < 1 KB, got " .. tostring(ageKB))

    local val = A:GetSetting("fontScale")
    local cfgKB = MeasureKB(function()
        for _ = 1, 500 do
            if A:GetSetting("fontScale") ~= val then error("setting mismatch") end
        end
    end)
    eq(cfgKB < 1, true, "500 cached GetSetting hits must allocate < 1 KB, got " .. tostring(cfgKB))
end

return function(eq)
    local env = StandaloneFixture()
    local W = LoadGroup(env, {}, "Domain/WhisperInbox").WhisperInbox
    local box = W.NewState()
    local entry = W.Track(box, "A", "A", "A")
    for i = 1, 10 do W.RecordOutgoing(box, "A", "hello", i) end
    local first = entry.messages[1]
    W.RecordOutgoing(box, "A", "hello", 11)
    eq(entry.messages[10], first)
    local function AppendMessages()
        for i = 1, 500 do W.RecordOutgoing(box, "A", "hello", i) end
    end
    AppendMessages()
    local allocated = MeasureKB(AppendMessages, AppendMessages)
    eq(allocated < 1, true, "steady contact history reuses messages, KB " .. allocated)
    W.Clear(box)
    eq(W.Track(box, "B", "B", "B"), entry)
    eq(#entry.messages, 0)
    eq(entry.lastText, nil)
    TestResultsPooling(eq)
    TestFilterSortZeroClosure(eq)
    TestGroupZeroCopyGetters(eq)
    TestIdentityAndPresentationCaches(eq)
end
