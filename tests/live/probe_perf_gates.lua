local probe = ...
assert(probe:Async(25))
local A = assert(LycheeGroupForever, "Core is unavailable")
local lib = assert(A:GetUI(), "LycheeUI is unavailable")
local ui = assert(A.UI, "run the cold-login and functional probes first")
local compat = A.Platform.Compat
assert(probe:Guard(function()
    return IsLoggedIn() and compat.CleanValue(IsInGroup(), true) == false and not compat.HasActiveListing()
end, { "GROUP_ROSTER_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "PLAYER_LEAVING_WORLD" }, "unexpected_client_state"))
assert(lib.version >= 10002, "fixed-list dirty-key support is unavailable")

local evidence = { probe = "probe_perf_gates", memory = {}, peakMemoryBytes = 0, scenes = {}, children = 24 }
local packages = { "LycheeGroupForever", "LycheeGroupForever_Group", "LycheeGroupForever_Notes",
    "LycheeGroupForever_UI" }
local function Sample(stage)
    UpdateAddOnMemoryUsage()
    local sample = { stage = stage, packages = {}, bytes = 0 }
    for _, name in ipairs(packages) do
        local bytes = C_AddOns.IsAddOnLoaded(name) and math.ceil(GetAddOnMemoryUsage(name) * 1024) or 0
        sample.packages[name] = bytes
        sample.bytes = sample.bytes + bytes
    end
    evidence.memory[#evidence.memory + 1] = sample
    evidence.peakMemoryBytes = math.max(evidence.peakMemoryBytes, sample.bytes)
    probe:Log(stage, sample.bytes, sample.packages.LycheeGroupForever, sample.packages.LycheeGroupForever_Group,
        sample.packages.LycheeGroupForever_Notes, sample.packages.LycheeGroupForever_UI)
    assert(sample.bytes > 0 and sample.bytes <= 20000000, "natural memory exceeded 20000000 bytes at " .. stage)
end

local function AssertClosed()
    assert(not ui.frame:IsShown() and not ui.current and ui.Native:GetLeaseState() == "idle", "window must be closed and lease idle")
    local group = ui:GetGroup()
    assert(not ui.dockWidth and not group:HasViews("contacts") and not group.AutoWhisper:HasDeadline(), "contact work after close")
    assert(not ui.noticeTimer and not A.Floating.hideTask and not group.Search.inFlight
        and not group.Search.retryTimer and not group:IsListingPending(),
        "addon owns an outstanding timer or request")
    for _, owner in ipairs({ ui, A.Floating, A.Minimap }) do
        local context = owner.context
        local motion = context and context.Motion
        local layout = context and context.layoutScheduler
        assert(not motion or not motion.running, "a motion driver is active")
        assert(not layout or (#layout.queue == 0 and #layout.notifications == 0
            and (not layout.driver or not layout.driver:GetScript("OnUpdate"))), "a layout queue is active")
    end
end

AssertClosed()
Sample("before_benchmark")

local root = CreateFrame("Frame", nil, UIParent)
root:SetSize(960, 660)
root:SetPoint("TOPLEFT")
root:SetAlpha(0)
local context, fixed, textLayout, widthLayout, list
local instrumented = {}
assert(probe:OnCleanup(function()
    root:SetScript("OnUpdate", nil)
end))
assert(probe:OnCleanup(function()
    if list then list:Release() end
    if fixed then fixed:Release() end
    if textLayout then textLayout:Release() end
    if widthLayout then widthLayout:Release() end
    if context then context:Hide() end
    root:Hide()
    for _, hook in ipairs(instrumented) do hook.object[hook.method] = hook.original end
end))

local function Timed(action)
    local start = debugprofilestop()
    action()
    return debugprofilestop() - start
end

local failures = {}
local function Gate(passed, reason)
    if not passed then failures[#failures + 1] = reason end
end

local function Benchmark(name, action, limit)
    local durations, maxBatch = {}, 0
    return function()
        local started = debugprofilestop()
        for index = #durations + 1, #durations + 20 do
            local before = debugprofilestop()
            action(index)
            durations[index] = debugprofilestop() - before
        end
        maxBatch = math.max(maxBatch, debugprofilestop() - started)
        if #durations < 300 then return false end

        local sorted, samples = { unpack(durations) }, {}
        table.sort(sorted)
        for index, duration in ipairs(durations) do samples[index] = string.format("%.5f", duration) end
        local result = { p95Ms = sorted[math.ceil(#sorted * 0.95)], maxMs = sorted[#sorted], batch20MaxMs = maxBatch,
            samplesMs = durations }
        evidence.scenes[name] = result
        probe:Log(name, "p95", result.p95Ms, "max", result.maxMs, "batch20", result.batch20MaxMs)
        probe:Log(name, "samples_ms", table.concat(samples, ","))
        Gate(result.p95Ms <= limit and result.maxMs <= 3 and maxBatch <= 12, name .. " exceeded its CPU budget")
    end
end

local fixedItems, textItems, widthItems, objects = {}, {}, {}, {}
local rows, wide, narrow, height = evidence.children, 960, 720, 620

local function ChangeFixed(index)
    fixedItems[1].height = 16 + index % 2
    fixed:Invalidate("fixed-size-change")
    fixed:Layout(wide, height)
end

local function CreateFixtures()
    local C = context.C
    for index = 1, rows do
        local object
        if index % 2 == 1 then
            object = CreateFrame("Frame", nil, root)
        else
            object = root:CreateFontString(nil, "OVERLAY")
            object:SetFont(STANDARD_TEXT_FONT, 14, "")
            object:SetText("L" .. index)
            object:SetWordWrap(false)
        end
        object:SetSize(20, 16)
        object:Show()
        objects[index] = object
        local isText = index % 2 == 0
        fixedItems[index] = { frame = object, width = 20, height = 16 }
        textItems[index] = { frame = object, width = isText and "content" or 20, height = isText and "content" or 16 }
        widthItems[index] = { frame = object, width = "fill", height = 16 }
    end
    fixed = C.Column(root, fixedItems, { mode = "flex", gap = 3, height = height })
    textLayout = C.Column(root, textItems, { mode = "flex", gap = 3, height = height })
    widthLayout = C.Column(root, widthItems, { mode = "flex", gap = 3, height = height })
    fixed:Layout(wide, height)
    textLayout:Layout(wide, height)
    widthLayout:Layout(wide, height)
    assert(#textLayout.active == rows and objects[rows]:GetHeight() > 0,
        "text fixture has no measured geometry")
end

local function FirstCreate()
    evidence.firstCreateMs = Timed(function()
        context = lib:CreateContext({ addon = "LycheeGroupForever", parent = root, reducedMotion = true })
        CreateFixtures()
    end)
    probe:Log("first_create", evidence.firstCreateMs)
    Gate(evidence.firstCreateMs <= 12, "first create exceeded 12 ms")
    assert(#fixed.active == rows and objects[rows]:GetNumPoints() == 1, "fixed fixture was not laid out")
end

local function ChangeText(index)
    objects[2]:SetText(index % 2 == 1 and "Short" or "Listing title text")
    textLayout:Layout(wide, height)
end

local function ToggleWidth(index)
    widthLayout:Layout(index % 2 == 1 and narrow or wide, height)
end

local writes, measures = 0, 0
local function CountMethod(object, method, count)
    local original = object[method]
    if not original then return end
    instrumented[#instrumented + 1] = { object = object, method = method, original = original }
    object[method] = function(self, ...)
        count()
        return original(self, ...)
    end
end

local function CountSteady()
    local function CountWrite() writes = writes + 1 end
    local function CountMeasurement() measures = measures + 1 end
    for _, item in ipairs(textItems) do
        for _, method in ipairs({ "SetWidth", "SetHeight", "SetSize", "SetPoint", "ClearAllPoints" }) do
            CountMethod(item.frame, method, CountWrite)
        end
    end
    for _, region in ipairs({ root:GetRegions() }) do
        for _, method in ipairs({ "GetUnboundedStringWidth", "GetStringWidth", "GetStringHeight" }) do
            CountMethod(region, method, CountMeasurement)
        end
    end
    ToggleWidth(1)
    assert(writes > 0, "steady-layout instrumentation missed a known width change")
    ChangeText(1)
    assert(measures > 0, "steady-layout instrumentation missed a known text change")
    textLayout:Layout(wide, height)
    writes, measures = 0, 0
    for _ = 1, 20 do textLayout:Layout(wide, height) end
    local result = evidence.scenes.steady_reflow
    result.geometryWrites, result.textMeasurements = writes, measures
    probe:Log("steady_reflow", "geometry writes", writes, "text measurements", measures)
    Gate(writes == 0 and measures == 0, "steady reflow performed geometry writes or text measurements")
end

local function FixedList()
    local ids, data, rendered = {}, {}, {}
    local reads, comparisons, setItemsCalls, fullRefreshes = 0, 0, 0, 0
    local keyOrder = { __lt = function(left, right)
        comparisons = comparisons + 1
        return left.index < right.index
    end }
    for index = 1, 200 do
        local key = setmetatable({ index = index }, keyOrder)
        ids[index] = key
        data[key] = "Result " .. index
    end
    list = context.C.List(root, 400, 160, 32)
    local function Render(row, key)
        reads = reads + 1
        rendered[key] = (rendered[key] or 0) + 1
        row.title:SetText(data[key])
    end
    list:SetItems(ids, Render)
    assert(reads > 1, "fixed-list fixture has fewer than two rendered rows")
    local dirty = assert(list.rows[2].key, "second visible row has no key")
    rendered, reads = {}, 0
    data[dirty] = "Updated result"
    list:SetItems(ids, Render, { [dirty] = true })
    assert(reads == 1 and rendered[dirty] == 1 and list.rows[2].title:GetText() == data[dirty],
        "single dirty key repainted unchanged visible rows or missed the dirty row")

    local setItems, refresh = list.SetItems, list.Refresh
    list.SetItems = function(self, ...)
        setItemsCalls = setItemsCalls + 1
        return setItems(self, ...)
    end
    list.Refresh = function(self, positionOnly, ...)
        if not positionOnly then fullRefreshes = fullRefreshes + 1 end
        return refresh(self, positionOnly, ...)
    end
    rendered, reads, comparisons = {}, 0, 0
    local scrolled, scrollError = pcall(list:GetScript("OnMouseWheel"), list, -1)
    list.SetItems, list.Refresh = setItems, refresh
    assert(scrolled, scrollError)
    assert(list.pixelOffset > 0 and list.rows[1].key ~= ids[1], "wheel did not advance the fixed list")
    assert(list.ids == ids and reads > 0 and reads <= #list.rows, "scroll read beyond its visible row pool")
    assert(setItemsCalls == 0 and fullRefreshes == 0 and comparisons == 0, "scroll rebuilt or re-sorted fixed-list data")
    evidence.fixedList = { inputRows = #ids, dirtyRenders = 1, scrollRowReads = reads, scrollFullReads = fullRefreshes,
        scrollSetItemsCalls = setItemsCalls, scrollSortComparisons = comparisons }
    probe:Log("fixed list", "dirty renders", 1, "scroll row reads", reads, "full reads", fullRefreshes,
        "set items", setItemsCalls, "sort comparisons", comparisons)
end

local function Dense200Churn()
    local group = A:EnsureModule("group")
    assert(group and group.FilterSort and group.Preferences and group.ApplyProtocol, "Group module unavailable")
    local F, P, Proto = group.FilterSort, group.Preferences, group.ApplyProtocol
    local rows = {}
    local act = { id = 816, groupKey = 816, name = "斯坦索姆（主门）", shortName = "斯坦索姆", mapID = 329, categoryID = 2 }
    local acts = { act }
    for i = 1, 200 do
        rows[i] = {
            id = i, rev = i, categoryID = 2, activityID = 816, activity = act, activities = acts,
            activityName = act.name, mapID = 329, maxNumPlayers = 5,
            leaderName = "玩家" .. i .. " 姓氏", leaderKey = "玩家" .. i .. " 姓氏",
            leaderClass = i % 2 == 0 and "MAGE" or "WARRIOR", leaderLevel = 60,
            partyGUID = "Party-Bench-" .. i, numMembers = (i % 4) + 2,
            comment = "60级全通来TN " .. i, age = i * 3, isDelisted = false, hasSelf = false,
            isLychee = i % 3 ~= 0, voiceMode = 2, newPlayerFriendly = true, generalPlaystyle = 4,
        }
    end
    local filters = P.Normalize({ category = "2", sort = "default" })
    local prevPos, prevRev, nextPos, nextRev, diff, selected, emptyPlayer = {}, {}, {}, {}, {}, {}, {}
    local start = GetTimePreciseSec()
    for cycle = 1, 25 do
        local dirty = ((cycle - 1) % 200) + 1
        rows[dirty].rev = rows[dirty].rev + 1
        rows[dirty].age = rows[dirty].age + 1
        selected = F.Select(rows, filters, emptyPlayer, selected)
        wipe(diff)
        wipe(nextPos)
        wipe(nextRev)
        for index = 1, #selected do
            local row = selected[index]
            local id = row.id
            nextPos[id], nextRev[id] = index, row.rev
            if prevPos[id] ~= index or prevRev[id] ~= row.rev then diff[id] = true end
        end
        for id in pairs(prevPos) do
            if not nextPos[id] then diff[id] = true end
        end
        assert(#selected == 200 and diff[dirty] == true, "200-row churn diff mismatch")
        prevPos, nextPos = nextPos, prevPos
        prevRev, nextRev = nextRev, prevRev
    end
    local elapsedMs = (GetTimePreciseSec() - start) * 1000
    local protoState = Proto.NewState()
    Proto.SetListingState(protoState, true, true, "Party-Bench-1")
    local raw = Proto.EncodeApply("Party-Bench-1", "MAGE", 63, { dps = true }, 60, 62, "熟练法师求组")
    for i = 1, 100 do
        local msg = Proto.Decode(raw)
        Proto.ReceiveApply(protoState, "申请" .. i .. " 玩家", "申请" .. i .. " 玩家", msg, i)
    end
    assert(#protoState.applicantOrder == Proto.MAX_APPLICANTS, "Applicant cap not enforced")
    evidence.dense200 = { rows = 200, cycles = 25, elapsedMs = elapsedMs, cappedApplicants = #protoState.applicantOrder }
    probe:Log("dense_200_churn", "elapsed_ms", elapsedMs, "capped_applicants", #protoState.applicantOrder)
end

local function LiveListRefreshStress()
    local group = A:EnsureModule("group")
    assert(group and group.Results, "Group Results unavailable")
    local R = group.Results
    local origGetResults = C_LFGList.GetSearchResults
    local origGetInfo = C_LFGList.GetSearchResultInfo
    local origGetLeader = C_LFGList.GetSearchResultLeaderInfo
    local origGetPlayer = C_LFGList.GetSearchResultPlayerInfo
    local origGetCounts = C_LFGList.GetSearchResultMemberCounts
    local ownedContacts, category = {}, A.FindPreferences:InitialCategory()
    local searchState, restored = group.Search.state, false
    assert(group:GetContactCounts() == 0, "contact stress requires an empty inbox")
    local function RestoreLFG()
        if restored then return end
        for _, key in ipairs(ownedContacts) do group:DismissContact(key) end
        wipe(ownedContacts)
        C_LFGList.GetSearchResults = origGetResults
        C_LFGList.GetSearchResultInfo = origGetInfo
        C_LFGList.GetSearchResultLeaderInfo = origGetLeader
        C_LFGList.GetSearchResultPlayerInfo = origGetPlayer
        C_LFGList.GetSearchResultMemberCounts = origGetCounts
        if ui and ui.frame and ui.frame:IsShown() then ui:FinishHide() end
        if A.FindPreferences:InitialCategory() ~= category then group:SetCategory(category) end
        group.Search.state, restored = searchState, true
    end
    assert(probe:OnCleanup(RestoreLFG))

    local ids, infos, leaders, players, counts = {}, {}, {}, {}, {}
    local classes = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "HUNTER", "PALADIN", "DRUID", "WARLOCK" }
    local roles = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }
    local actList = group.Catalog:GetActivities(2)
    local act1 = (actList and actList[1] and actList[1].id) or 816
    local act2 = (actList and actList[2] and actList[2].id) or act1
    local act3 = (actList and actList[3] and actList[3].id) or act1
    local actSets = { { act1 }, { act1, act2 }, { act1, act2, act3 } }
    for i = 1, 190 do
        ids[i] = 90000 + i
        local numM = i % 15 == 0 and 8 or ((i % 4) + 2)
        local cls = classes[(i % #classes) + 1]
        infos[ids[i]] = {
            searchResultID = ids[i], activityIDs = actSets[(i % 3) + 1],
            leaderName = "刷队" .. i .. " 测试", numMembers = numM,
            partyGUID = "Party-Refresh-" .. i, comment = "60级全通效率来TN " .. i,
            age = i * 5, isDelisted = false, hasSelf = false,
            numBNetFriends = 0, numCharFriends = 0, numGuildMates = 0,
            voiceMode = i % 3 == 0 and 2 or 0, newPlayerFriendly = i % 3 == 0, generalPlaystyle = i % 3 == 0 and 4 or 0,
        }
        leaders[ids[i]] = { name = "刷队" .. i .. " 测试", classFilename = cls, level = 60, assignedRole = "TANK", isLeader = true }
        local plist = {}
        for m = 1, math.min(numM, 5) do
            plist[m] = { name = "队员" .. i .. "_" .. m .. " 姓氏", classFilename = classes[((i + m) % #classes) + 1], level = 60, assignedRole = roles[m], isLeader = m == 1 }
        end
        players[ids[i]] = plist
        counts[ids[i]] = { TANK = 1, HEALER = 1, DAMAGER = math.max(0, numM - 2), TANK_REMAINING = 0, HEALER_REMAINING = 0, DAMAGER_REMAINING = math.max(0, 5 - numM) }
    end
    C_LFGList.GetSearchResults = function() return 190, ids end
    C_LFGList.GetSearchResultInfo = function(id) return infos[id] end
    C_LFGList.GetSearchResultLeaderInfo = function(id) return leaders[id] end
    C_LFGList.GetSearchResultPlayerInfo = function(id, idx) local p = players[id]; return p and p[idx] end
    C_LFGList.GetSearchResultMemberCounts = function(id) return counts[id] end

    assert(A:Open("find"), "could not open Find for all-dungeons scroll stress")
    local findPage = assert(ui.current and ui.current.controller, "Find controller unavailable")
    local findList = assert(findPage.list, "Find list unavailable")
    findPage:SetCategory(2)
    R:SetFilters({ intent = "team", category = "2" })
    group.Search.state = "done"

    Sample("all_dungeons_before")
    local beforeBytes = evidence.memory[#evidence.memory].bytes
    R:Reset(2)
    R:QueueFull()
    R:Flush()
    local body = string.rep("组", 83) .. "ab"
    for i = 1, 40 do
        local info = infos[ids[i]]
        local thread = assert(group:TrackContact(ids[i], info.partyGUID, info.leaderName))
        ownedContacts[i] = thread.key
        for j = 1, 10 do
            group.WhisperMonitor:OnWhisperOutgoing(("%02d%02d"):format(i, j) .. body, thread.whisperTarget)
        end
        assert(#thread.messages == 10, "contact history not filled")
    end
    ui:OpenContacts(ownedContacts[1])
    assert(ui.dock:IsVisible() and #group:GetContactsView().keys == 40, "contact dock stress setup failed")
    Sample("all_dungeons_with_contacts")
    local start = GetTimePreciseSec()
    local peakBytes, round1Bytes = beforeBytes, nil
    local totalScrollSteps, round2Bytes, steadyPeak = 0, nil, 0

    for round = 1, 5 do
        for k = 1, 15 do
            local idx = ((round * 15 + k - 1) % 190) + 1
            infos[ids[idx]].age = infos[ids[idx]].age + 3
        end
        R:QueueFull()
        R:Flush()
        assert(R:GetCount() == 190, "all-dungeons refresh count mismatch on round " .. round)
        findList:SetPixelOffset(0, false)
        local maxScroll = math.max(0, findList:GetContentHeight() - findList:GetHeight())
        local step = math.max(53, math.floor(findList:GetHeight() * 0.5))
        local pos = 0
        while pos < maxScroll do
            pos = math.min(maxScroll, pos + step)
            findList:SetPixelOffset(pos, false)
            totalScrollSteps = totalScrollSteps + 1
        end
        assert(findList.pixelOffset >= maxScroll - 1, "did not reach bottom of all-dungeons list")
        Sample("all_dungeons_round_" .. round)
        local cur = evidence.memory[#evidence.memory].bytes
        peakBytes = math.max(peakBytes, cur)
        if round == 1 then round1Bytes = cur end
        if round == 2 then round2Bytes = cur end
        if round >= 2 then steadyPeak = math.max(steadyPeak, cur) end
    end

    local elapsedMs = (GetTimePreciseSec() - start) * 1000
    ui:FinishHide()
    R:Reset(nil)
    RestoreLFG()
    Sample("all_dungeons_after_close")
    peakBytes = math.max(peakBytes, evidence.memory[#evidence.memory].bytes)
    local steadyDelta = steadyPeak - round2Bytes
    evidence.liveListRefresh = {
        rows = 190, rounds = 5, contacts = 40, messages = 400, round2Bytes = round2Bytes, scrollSteps = totalScrollSteps, elapsedMs = elapsedMs,
        beforeBytes = beforeBytes, round1Bytes = round1Bytes, peakBytes = peakBytes,
        deltaBytes = peakBytes - beforeBytes, steadyDeltaBytes = steadyDelta,
    }
    probe:Log("all_dungeons_5x_scroll_refresh", "rounds", 5, "rows", 190, "scroll_steps", totalScrollSteps,
        "elapsed_ms", elapsedMs, "before", beforeBytes, "round1", round1Bytes, "peak", peakBytes,
        "delta", peakBytes - beforeBytes, "steady_delta", steadyDelta)
end

local phases = {
    function()
        FirstCreate()
        Sample("after_fixed")
    end,
    Benchmark("fixed", ChangeFixed, 0.5),
    Benchmark("text", ChangeText, 0.5),
    function()
        Sample("after_text")
    end,
    Benchmark("width_toggle", ToggleWidth, 0.5),
    Benchmark("steady_reflow", function() textLayout:Layout(wide, height) end, 0.1),
    function()
        CountSteady()
        Sample("after_reflow")
    end,
    function()
        FixedList()
        Dense200Churn()
        Sample("after_scroll")
        LiveListRefreshStress()
        AssertClosed()
        probe:Log("max_frame_interval_ms", evidence.maxFrameIntervalMs)
        if #failures > 0 then probe:Fail(table.concat(failures, "; ")) else probe:Finish(evidence) end
    end,
}
local index = 1
evidence.maxFrameIntervalMs = 0
root:SetScript("OnUpdate", assert(probe:Callback(function(_, elapsed)
    evidence.maxFrameIntervalMs = math.max(evidence.maxFrameIntervalMs, elapsed * 1000)
    if phases[index]() ~= false then index = index + 1 end
end)))
