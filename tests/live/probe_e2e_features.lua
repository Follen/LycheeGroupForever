local probe = ...
assert(probe:Async(20))
local A = assert(LycheeGroupForever, "Core is unavailable")
local compat = A.Platform.Compat
local slash = assert(SlashCmdList.LYCHEEGROUPFOREVER, "/lgf is unavailable")
local function Solo()
    return IsLoggedIn() and compat.CleanValue(IsInGroup(), true) == false and not compat.HasActiveListing()
end
assert(probe:Guard(Solo, { "GROUP_ROSTER_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "PLAYER_LEAVING_WORLD" },
    "character_must_be_solo_without_a_listing"))
assert(not A:IsOpen(), "close the addon before running the probe")

local packages = { "LycheeGroupForever", "LycheeGroupForever_Group", "LycheeGroupForever_Notes",
    "LycheeGroupForever_UI" }
local evidence = { probe = "probe_e2e_features", memory = {}, peakMemoryBytes = 0, fontSizes = {} }
local failures = {}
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
    probe:Log(stage, sample.bytes)
    assert(sample.bytes > 0 and sample.bytes <= 20000000, "natural memory exceeded 20000000 bytes at " .. stage)
end

local ui, ctx, findDrivers, notes, timer
local fixtures = {
    { name = "Verify Alpha", text = "verify-lgf-live fixture alpha" },
    { name = "Verify Beta", text = "verify-lgf-live fixture beta" },
}
local owned = {}
local originalFont = A:GetSetting("fontScale")
local originalStrata = A:GetSetting("windowStrata")
local originalWidth, originalHeight = A.Appearance:GetWindowSize()
local ownedFavKey
assert(probe:OnCleanup(function()
    local host = ui or A.UI
    if host and host.frame and host.frame:IsShown() then host:FinishHide() end
end))
assert(probe:OnCleanup(function()
    if ownedFavKey and A.FindPreferences and A.FindPreferences.RemoveFavorite then
        A.FindPreferences:RemoveFavorite(ownedFavKey)
    end
end))
assert(probe:OnCleanup(function()
end))
assert(probe:OnCleanup(function()
    if A:GetSetting("fontScale") ~= originalFont then assert(A:SetSetting("fontScale", originalFont)) end
    if A:GetSetting("windowStrata") ~= originalStrata then assert(A:SetSetting("windowStrata", originalStrata)) end
end))
assert(probe:OnCleanup(function()
    for _, fixture in ipairs(fixtures) do
        if owned[fixture.name] then
            local record = notes:Find(fixture.name)
            if record and record.note == fixture.text then assert(notes:Remove(fixture.name)) end
        end
    end
end))
assert(probe:OnCleanup(function()
    if timer then timer:Cancel() end
end))

local function Click(button)
    assert(button and not button:IsForbidden() and not button:IsProtected()
        and button:IsVisible() and button:IsEnabled(), "expected an available addon button")
    button:Click("LeftButton")
end

local function OpenPage(id)
    Click(ui.navItems[id])
    assert(ui.pageID == id and ui.current and ui.current.container:IsVisible(), "could not open " .. id)
    return ui.current.controller
end

local function Frames()
    local count, frames = 0, {}
    local frame = EnumerateFrames()
    while frame do
        count = count + 1
        assert(count <= 40000, "too many frames to observe addon drivers")
        frames[frame] = true
        frame = EnumerateFrames(frame)
    end
    return frames
end

local function VerifyIdle(waited)
    local checked, updates, queues = {}, 0, 0
    local function Inspect(frame)
        if not frame or checked[frame] then return end
        checked[frame] = true
        if frame:IsVisible() and frame:GetScript("OnUpdate") then updates = updates + 1 end
        for _, child in ipairs({ frame:GetChildren() }) do Inspect(child) end
    end
    for _, owner in ipairs({ A.Floating, A.Minimap, ui }) do
        Inspect(owner.frame)
        Inspect(owner.button)
        Inspect(owner.panel)
        local context = owner.context
        if context then
            Inspect(context.Motion.driver)
            Inspect(context:GetMenu())
            local scheduler = context.layoutScheduler
            if scheduler then
                Inspect(scheduler.driver)
                queues = queues + #scheduler.queue + #scheduler.notifications
            end
        end
    end
    for _, driver in ipairs(findDrivers) do Inspect(driver) end
    local group = ui:GetGroup()
    local timers = (A.Floating.hideTask and 1 or 0) + (ui.noticeTimer and 1 or 0)
        + (group.Search.inFlight and group.Search.inFlight.timer and 1 or 0)
        + (group.Search.retryTimer and 1 or 0) + (group:IsListingPending() and 1 or 0)
    assert(not ui.dockWidth and not group:HasViews("contacts") and not group.AutoWhisper:HasDeadline(), "contacts still active")
    local lease = ui.Native:GetLeaseState()
    probe:Log("post-close", waited, updates, timers, queues, lease)
    assert(not ui.frame:IsShown() and not ui.current and waited > 0.45, "window did not finish closing")
    assert(updates == 0 and timers == 0 and queues == 0 and lease == "idle", "addon is not idle after close")
    return { waitedSeconds = waited, onUpdates = updates, timers = timers, layoutQueues = queues, lease = lease,
        findDrivers = #findDrivers }
end

Sample("before_open")
local beforeFrames = Frames()
assert(slash(""), "/lgf failed")
ui = assert(A.UI, "UI is unavailable")
assert(ui:IsOpen() and ui.pageID == "find", "/lgf did not open Find")
ctx = ui:GetContext()
findDrivers = {}
for frame in pairs(Frames()) do
    if not beforeFrames[frame] and compat.CleanValue(frame:IsForbidden(), true) == false
        and compat.CleanValue(frame:IsProtected(), true) == false then
        local parent = frame:GetParent()
        if not compat.IsSecret(parent) and (parent == nil or parent == UIParent) then
            findDrivers[#findDrivers + 1] = frame
        end
    end
end
beforeFrames = nil
assert(#findDrivers > 0 and C_AddOns.IsAddOnLoaded("LycheeGroupForever_Group"), "Find did not create its cold drivers")
Sample("open_find")

local steps = {}
local function Step(delay, action) steps[#steps + 1] = { delay = delay, action = action } end
Step(0.5, function()
    local find = ui.current.controller
    local categories, observed, missing, available, availableSet, unavailable = {}, {}, {}, {}, {}, {}
    for _, button in ipairs(find.categoryButtons) do
        if button:IsVisible() then categories[button.category] = button end
    end
    for _, id in ipairs(compat.CleanValue(C_LFGList.GetAvailableCategories(), {})) do
        id = compat.CleanValue(id)
        if type(id) == "number" then
            available[#available + 1] = id
            availableSet[id] = true
        end
    end
    local findGroup = ui:GetGroup()
    for _, id in ipairs({ 2, 114, 116, 118, 120 }) do
        if availableSet[id] then
            local button = categories[id]
            if button then
                local catInfo = findGroup:GetCategory(id)
                local catActs = findGroup:GetActivities(id) or {}
                local directSwitch = id == 120 or (catInfo and catInfo.autoChooseActivity) or #catActs <= 1
                Click(button)
                if directSwitch then
                    local picker = ui.overlays.entries["find.activityPicker"]
                    assert(not picker or not picker.frame:IsShown(),
                        "Direct-switch category " .. id .. " should not open an activity picker")
                    assert(find.category == id, "Direct-switch category " .. id .. " did not switch directly")
                    observed[#observed + 1] = id
                    Sample("find_category_" .. id)
                else
                    local picker = assert(ui.overlays.entries["find.activityPicker"], "Find picker is unavailable")
                    assert(picker.frame:IsVisible(), "Find picker did not open for " .. id)
                    if id == 2 and picker.titleBtn and picker.list and #picker.list.ids >= 2 then
                        local firstBefore = picker.list.ids[1]
                        Click(picker.titleBtn)
                        assert(picker.reversed == true and picker.list.ids[1] ~= firstBefore,
                            "ActivityPicker title click did not reverse list order")
                        Click(picker.titleBtn)
                        assert(picker.reversed == false and picker.list.ids[1] == firstBefore,
                            "ActivityPicker second title click did not restore list order")
                        evidence.pickerReverseSort = { category = id, first = firstBefore, verified = true }
                    end
                    observed[#observed + 1] = id
                    Sample("find_category_" .. id)
                    ui:HandleEscape()
                    assert(not picker.frame:IsShown() and ui.pageID == "find", "Escape did not dismiss Find picker")
                end
            else
                missing[#missing + 1] = id
            end
        else
            unavailable[#unavailable + 1] = id
        end
    end
    probe:Log("Find categories opened", table.concat(observed, ","), "client reports", table.concat(available, ","))
    if #observed < 4 then failures[#failures + 1] = "Find opened fewer than 4 available Forever categories" end
    if #missing > 0 then failures[#failures + 1] = "Find is missing available categories " .. table.concat(missing, ", ") end
    evidence.categoryIds = observed
    evidence.unavailableCategoryIds = unavailable
    assert(ui.navItems.find and ui.navItems.find.fill == nil, "Primary nav button still creates a filled box")
    assert(ui.underline and ui.underline:IsShown(), "Active nav underline is not visible")
    local mapArtClassic = A.ActivityLabels.ActivityArt(389)
    local mapArtAV, avWide = A.ActivityLabels.ActivityArt(30)
    local mapArtCamelot, isWide = A.ActivityLabels.ActivityArt(3001)
    assert(mapArtClassic == 136350 and mapArtAV == 236388 and avWide == false
        and mapArtCamelot == 7963783 and isWide == true, "DB2 dungeon art lookup mismatch")
    local group = ui:GetGroup()
    local proto = group.ApplyProtocol
    assert(proto.IsLycheeBeacon(2, true, 4) and not proto.IsLycheeBeacon(0, true, 4), "Three-way beacon mismatch")
    local benchState = proto.NewState()
    proto.SetListingState(benchState, true, true, "Party-Live-1")
    local sampleMsg = proto.Decode(proto.EncodeApply("Party-Live-1", "MAGE", 63, { dps = true }, 60, 62, "60法求组"))
    assert(sampleMsg and sampleMsg.kind == "APPLY", "P2P apply codec failed live")
    for idx = 1, 50 do
        proto.ReceiveApply(benchState, "Applicant" .. idx .. " Test", "Applicant" .. idx .. " Test", sampleMsg, idx)
    end
    assert(#benchState.applicantOrder == 50, "Applicant intake failed under 50-applicant burst")
    evidence.visualAndProtocol = {
        navTextOnly = true, underlineShown = true, classicArt = mapArtClassic, camelotArt = mapArtCamelot,
        burstApplicants = #benchState.applicantOrder,
    }
    assert(find.favButton and find.favNav and math.abs(find.intentBar:GetHeight() - 44) < 0.01, "Find intent controls missing")
    local original = group:GetFilters().intent
    Click(find.intentSolo)
    assert(group:GetFilters().intent == "solo", "solo intent did not apply")
    Click(find.intentLychee)
    assert(group:GetFilters().intent == "lychee" and group:GetFilters().lycheeOnly, "direct applications not selected")
    Click(find.intentTeam)
    assert(group:GetFilters().intent == "team", "team intent did not apply")
    assert(find:Apply({ intent = original }))
    Click(ui.contactsButton)
    assert(ui.dock:IsVisible() and group:HasViews("contacts"), "contact dock not attached")
    ui:OpenAutoWhisper("solo")
    assert(ui.whisperEditor:IsVisible(), "auto whisper editor not visible")
    ui:HandleEscape()
    assert(not ui.whisperEditor:IsVisible() and ui.dock:IsVisible(), "modal must close before dock")
    ui:HandleEscape()
    assert(not group:HasViews("contacts") and not ui.dock:IsVisible(), "dock still attached")
    local curF = group:GetFilters()
    local wasFav, _, favKey = A.FindPreferences:IsFavorite(find.category, curF.selectedActivities, curF.selectedGroups)
    if not wasFav then
        ownedFavKey = favKey
        Click(find.favButton)
        assert(find.currentFavorite == true and A.FindPreferences:IsFavorite(find.category, curF.selectedActivities, curF.selectedGroups),
            "Find favorite star did not save favorite")
        Click(find.favNav)
        local favPicker = ui.overlays.entries["find.favoritesPicker"]
        assert(favPicker and favPicker.frame:IsVisible(), "Favorites flyout did not open")
        ui:HandleEscape()
        assert(not favPicker.frame:IsShown(), "Escape did not dismiss Favorites flyout")
        Click(find.favButton)
        assert(find.currentFavorite == false, "Second star click did not remove favorite")
        ownedFavKey = nil
    end
    evidence.favoritesAndPill = { lycheePillToggled = true, favoriteFlyoutVerified = not wasFav }
    local filterBtn = find.filterBtn
    assert(filterBtn, "Find filter button missing")
    Click(filterBtn)
    local filterOverlay = ui.overlays.entries["find.filters"]
    assert(filterOverlay and filterOverlay.frame:IsVisible(), "FilterDrawer did not open")
    local classBtns = {}
    local function CollectClassBtns(frame)
        if not frame then return end
        if frame.classKey then classBtns[frame.classKey] = frame end
        for _, child in ipairs({ frame:GetChildren() }) do CollectClassBtns(child) end
    end
    CollectClassBtns(filterOverlay.frame)
    local classCount = 0
    for _ in pairs(classBtns) do classCount = classCount + 1 end
    assert(classCount == 9 and classBtns.MAGE and classBtns.MAGE.classIcon and classBtns.MAGE.classRing,
        "FilterDrawer did not render 9 class icon buttons")
    local origMage = group:GetFilters().includedClasses and group:GetFilters().includedClasses.MAGE == true
    Click(classBtns.MAGE)
    local afterClick = group:GetFilters().includedClasses and group:GetFilters().includedClasses.MAGE == true
    assert(afterClick == (not origMage) and classBtns.MAGE.classRing:IsShown() == afterClick,
        "FilterDrawer class icon click did not toggle class filter and ring")
    Click(classBtns.MAGE)
    local afterRestore = group:GetFilters().includedClasses and group:GetFilters().includedClasses.MAGE == true
    assert(afterRestore == origMage and classBtns.MAGE.classRing:IsShown() == origMage,
        "FilterDrawer class icon second click did not restore class filter")
    ui:HandleEscape()
    assert(not filterOverlay.frame:IsShown(), "Escape did not close FilterDrawer")
    assert(group.WhisperMonitor and not group.WhisperMonitor:IsActive(),
        "WhisperMonitor should be idle when no listing is active")
    local parsedLevel, parsedRole = group.WhisperInbox.ParseHints("39防战", "WARRIOR")
    assert(parsedLevel == 39 and parsedRole == "TANK", "WhisperInbox.ParseHints failed live")
    assert(type(group.CanInviteResult) == "function" and type(group.InviteResult) == "function",
        "Solo right-click invite API missing")
    assert(group:CanInviteResult({ numMembers = 1, leaderName = "Verify Solo", isDelisted = false, hasSelf = false }) == true,
        "CanInviteResult rejected eligible solo listing")
    assert(group:CanInviteResult({ numMembers = 2, leaderName = "Verify Group", isDelisted = false, hasSelf = false }) == false,
        "CanInviteResult accepted multi-member listing")
    assert(group:CanInviteResult({ numMembers = 1, leaderName = "Verify Delisted", isDelisted = true, hasSelf = false }) == false,
        "CanInviteResult accepted delisted listing")
    assert(type(group.Results.QueueBackgroundRefresh) == "function",
        "Results.QueueBackgroundRefresh missing")
    local sqBorder = ui:GetMemberBorderPath(ui:GetContext(), false)
    assert(type(sqBorder) == "string" and sqBorder:find("member-square-border.tga", 1, true) ~= nil,
        "Square member border texture mismatch")
    assert(ui:T("delisted") ~= "delisted" and ui:T("invitePlayer") ~= "invitePlayer",
        "Delisted or invitePlayer localization missing")
    evidence.classIconsAndWhispers = {
        classIconCount = classCount, classToggleVerified = true,
        whisperMonitorIdle = true, parsedLevel = parsedLevel, parsedRole = parsedRole,
        soloInviteEligible = true, stableBgRefresh = true, squareBorderPath = sqBorder,
    }
    Sample("find_visual_and_protocol")
end)

Step(0.06, function()
    local stock = LFGListingFrame
    if stock then
        assert(not stock:IsVisible() and not stock.ActivityView.Comment.EditBox:HasText(),
            "close Blizzard Group Finder and clear its unsaved comment before running")
    end
    Click(ui.contactsButton)
    local create = OpenPage("create")
    assert(ui.dock:IsVisible(), "contact dock disappeared on navigation")
    ui:CloseContacts()
    assert(not create.mode.buttons[1]:IsEnabled() and create.mode.buttons[2]:IsEnabled(),
        "solo listing should only allow self mode")
    Click(create.mode.buttons[2])
    assert(create:Payload().mode == "self" and not create:Payload().lycheeBeacon, "self listing emits a beacon")
    assert(compat.IsVanillaStyle(), "client is missing VanillaStyle group finding")
    local native = ui.Native
    local comment = LFGListingFrame and LFGListingFrame.ActivityView.Comment
    local box = comment and comment.EditBox
    assert(box and create.comment == box and native:GetLeaseState() == "leased", "the native edit box was not leased")
    local lease = native.lease
    assert(comment:GetParent() == lease.shell and box:GetParent() == lease.stockBox.parent and box:IsVisible(),
        "the leased native edit box is not mounted in the Create form")
    assert(create.roleButtons and create.roleButtons.tank and create.roleButtons.healer and create.roleButtons.dps,
        "Create role selector buttons are missing")
    local soloRole, canTank, canHealer, canDPS = create:GetSoloRole()
    assert(soloRole == "TANK" or soloRole == "HEALER" or soloRole == "DAMAGER",
        "Create solo role resolved invalid")
    assert((not canTank) == (not create.roleButtons.tank:IsEnabled())
        and (not canHealer) == (not create.roleButtons.healer:IsEnabled())
        and (not canDPS) == (not create.roleButtons.dps:IsEnabled()),
        "Create role button availability mismatch")
    local payload = create:Payload()
    if not create.rosterIsGrouped then
        local activeCount = (payload and payload.roles and payload.roles.tank and 1 or 0)
            + (payload and payload.roles and payload.roles.healer and 1 or 0)
            + (payload and payload.roles and payload.roles.dps and 1 or 0)
        assert(activeCount == 1, "Solo Create payload must carry exactly one selected role")
    end
    local selfRow = create.rosterList and create.rosterList.rows and create.rosterList.rows[1]
    assert(selfRow and selfRow:IsVisible() and selfRow.roleIcon and selfRow.roleIcon:IsShown()
        and (selfRow.roleToken == "TANK" or selfRow.roleToken == "HEALER" or selfRow.roleToken == "DAMAGER"),
        "Create roster self row did not render a role icon")
    assert(compat.SetPlayerRole("NONE") == false, "Compat.SetPlayerRole accepted invalid NONE role")
    evidence.createRoles = {
        grouped = create.rosterIsGrouped == true,
        soloRole = soloRole,
        rosterRole = selfRow.roleToken,
        payloadSynced = true,
    }
    Sample("create_leased")
    OpenPage("notes")
    assert(native:GetLeaseState() == "idle" and not native.lease, "lease did not return to idle")
    for _, pair in ipairs({ { comment, lease.stockComment }, { box, lease.stockBox } }) do
        local frame, saved = pair[1], pair[2]
        assert(frame:GetParent() == saved.parent and frame:GetNumPoints() == #saved.points
            and frame:IsShown() == saved.shown, "VanillaStyle ownership, anchors or visibility were not restored")
        for index, point in ipairs(saved.points) do
            local actual = { frame:GetPoint(index) }
            for field = 1, 5 do
                assert(actual[field] == point[field], "VanillaStyle anchor was not restored")
            end
        end
    end
    for _, script in ipairs(lease.scripts) do
        assert(script[1]:GetScript(script[2]) == script[3], "VanillaStyle script was not restored")
    end
    evidence.commentLease = { widget = "LFGListingFrame.ActivityView.Comment.EditBox", acquired = true, released = true }
    probe:Log(evidence.commentLease.widget, "leased and returned")
    Sample("open_notes")
end)

Step(0.06, function()
    local page = ui.current.controller
    notes = ui:GetNotes()
    for _, fixture in ipairs(fixtures) do
        assert(not notes:Find(fixture.name), "a verification note already exists for " .. fixture.name)
    end
    for _, fixture in ipairs(fixtures) do
        Click(page.actions[3])
        page.name.box:SetText(fixture.name)
        page.note.box:SetText(fixture.text)
        owned[fixture.name] = true
        Click(page.actions[1])
        local record = notes:Find(fixture.name)
        assert(record and record.key == fixture.name and record.note == fixture.text and page.key == fixture.name,
            "could not save " .. fixture.name)
    end
    page.search.box:SetText("Verify")
    page:RefreshList()
    local keys = {}
    for _, key in ipairs(page.list.ids) do keys[key] = true end
    assert(keys[fixtures[1].name] and keys[fixtures[2].name], "Notes search merged matching first names")
    assert(not notes:Find("Verify"), "a first name alone resolved a Forever identity")
    Sample("note_query")
    for _, fixture in ipairs(fixtures) do
        page.search.box:SetText(fixture.name)
        page:RefreshList()
        local target
        for _, row in ipairs(page.list.rows) do
            if row.key == fixture.name and row:IsVisible() then target = row; break end
        end
        assert(target, "Notes query did not show " .. fixture.name)
        Click(target)
        assert(page.key == fixture.name and page.note.box:GetText() == fixture.text, "wrong note opened")
        Click(page.delete)
        assert(page.deletePending and notes:Find(fixture.name), "the first delete click should only ask for confirmation")
        Click(page.delete)
        assert(not notes:Find(fixture.name) and not page.records[fixture.name], "note survived confirmed delete")
        owned[fixture.name] = nil
    end
    evidence.notes = { names = { fixtures[1].name, fixtures[2].name }, separateKeys = true, deleted = true }
    probe:Log(fixtures[1].name, fixtures[2].name, "saved, queried and deleted independently")
    Sample("notes_deleted")
end)

local settings, font, theme, strataRow
Step(0.06, function()
    settings = OpenPage("settings")
    Click(settings.buttons.blockedLeaders)
    local panel = settings.panel
    Click(panel.modes.buttons[2])
    assert(panel.keyword and panel:Rules() == A.BlockedLeaders.Keywords, "member keywords unavailable")
    Click(panel.modes.buttons[1])
    assert(not panel.keyword and panel:Rules() == A.BlockedLeaders, "leader list unavailable")
    Click(settings.buttons.display)
    assert(settings.selected == "display", "Appearance and Scale did not open")
    assert(settings.panel.frame:GetWidth() > 200 and settings.panel.frame:GetHeight() > 200,
        "Settings panel collapsed to zero size")
    for _, row in ipairs(settings.panel.rows) do
        if row.definition.key == "fontScale" then font = row end
        if row.definition.key == "windowStrata" then strataRow = row end
        if row.definition.choices and row.definition.set and not row.definition.key then theme = row end
    end
    assert(font and theme and strataRow, "font, theme or windowStrata controls are unavailable")
    Click(theme.control)
    assert(ctx:IsMenuOpen(theme.control), "theme picker did not open")
    local ids = {}
    for _, entry in ipairs(ctx:GetMenu().items) do ids[entry.value] = true end
    assert(ids["lycheegroupforever.default"] and ids["lycheegroupforever.frosted"], "built-in themes are missing")
    ui:CloseMenu()
    evidence.themeIds = { "lycheegroupforever.default", "lycheegroupforever.frosted" }
    probe:Log("themes", table.concat(evidence.themeIds, ","))
    local strataChecks = {
        { value = "MEDIUM", level = 20, top = true },
        { value = "LOW", level = 1, top = false },
        { value = "HIGH", level = 500, top = true },
    }
    evidence.windowStrata = {}
    for _, spec in ipairs(strataChecks) do
        Click(strataRow.control)
        assert(ctx:IsMenuOpen(strataRow.control), "windowStrata menu did not open")
        local menu = ctx:GetMenu()
        local picked
        for _, row in ipairs(menu.list.rows) do
            local entry = row:IsShown() and row.key and menu.items[row.key]
            if entry and entry.value == spec.value then picked = row; break end
        end
        assert(picked, "windowStrata option missing: " .. spec.value)
        Click(picked)
        assert(A:GetSetting("windowStrata") == spec.value, "windowStrata setting did not update")
        assert(ui.frame:GetFrameStrata() == spec.value, "host frame strata mismatch")
        assert(ui.frame:IsToplevel() == spec.top, "host frame toplevel mismatch")
        assert(ui.Resize.handle:GetFrameStrata() == spec.value, "resize handle strata mismatch")
        assert(ui.Resize.handle:GetFrameLevel() == ui.frame:GetFrameLevel() + 20, "resize handle level mismatch")
        assert(ui.blocker:GetFrameStrata() == spec.value, "blocker strata mismatch")
        evidence.windowStrata[#evidence.windowStrata + 1] = {
            value = spec.value, strata = ui.frame:GetFrameStrata(), level = ui.frame:GetFrameLevel(),
            top = ui.frame:IsToplevel(), handleLevel = ui.Resize.handle:GetFrameLevel(),
        }
    end
    if A:GetSetting("windowStrata") ~= originalStrata then assert(A:SetSetting("windowStrata", originalStrata)) end
    Click(settings.buttons.about)
    assert(settings.selected == "about" and #settings.panel.rows > 0, "Settings About tab did not render")
    local aboutRow = settings.panel.rows[1]
    assert(aboutRow and aboutRow.aboutHeader and aboutRow.label and (aboutRow.label:GetText() or "") ~= "",
        "Settings About header did not populate text")
    evidence.aboutTabRendered = true
    Click(settings.buttons.display)
    assert(settings.selected == "display", "Could not return to Display settings")
    Sample("open_settings")
end)

for _, value in ipairs({ 70, 100, 130 }) do
    Step(0.06, function()
        font.control.slider:SetValue(value)
        assert(A:GetSetting("fontScale") == value and ctx.fontScale == value / 100
            and settings.scale == value / 100 and font.value:GetText() == value .. "%", "font scale did not reflow")
        local _, size = font.label:GetFont()
        local previous = evidence.fontSizes[#evidence.fontSizes]
        assert(size > 0 and (not previous or previous.points < size), "rendered font size did not increase")
        evidence.fontSizes[#evidence.fontSizes + 1] = { percent = value, points = size }
        probe:Log("font", value, size)
        Sample("font_" .. value)
    end)
end

local closeAt
Step(0.06, function()
    local beforeWidth, beforeHeight = ui.frame:GetSize()
    local width, height = ui.Resize:Fit(ui, beforeWidth + 40, beforeHeight + 30)
    if width == beforeWidth then width, height = ui.Resize:Fit(ui, beforeWidth - 40, beforeHeight - 30) end
    local beforeContent = settings.contentWidth
    assert(ui:SetWindowSize(width, height), "viewport has no space for a resize sample")
    assert(math.abs(ui.frame:GetWidth() - width) < 1 and settings.contentWidth ~= beforeContent,
        "native resize did not reflow Settings")
    evidence.resize = { beforeWidth = beforeWidth, beforeHeight = beforeHeight, width = width, height = height,
        beforeContentWidth = beforeContent, contentWidth = settings.contentWidth }
    probe:Log("resize", beforeWidth, beforeHeight, width, height)
    Sample("window_resize")
    font.control.slider:SetValue(originalFont)
    ui:RefreshWindowSize()
    local savedWidth, savedHeight = A.Appearance:GetWindowSize()
    assert(A:GetSetting("fontScale") == originalFont and savedWidth == originalWidth and savedHeight == originalHeight,
        "original font scale or saved window size changed")
    Click(settings.buttons.general)
    local editorButton
    for _, row in ipairs(settings.panel.rows) do
        if row.definition.id == "autoWhisper" then editorButton = row.control end
    end
    Click(editorButton)
    assert(ui.whisperEditor:IsVisible(), "settings did not open auto whisper editor")
    ui:HandleEscape()
    Click(ui.closeButton)
    closeAt = GetTimePreciseSec()
    Sample("window_closing")
end)

Step(0.55, function()
    local waited = GetTimePreciseSec() - closeAt
    if waited <= 0.45 then return false end
    evidence.idle = VerifyIdle(waited)
    Sample("window_closed")
    if #failures > 0 then probe:Fail(table.concat(failures, "; ")) else probe:Finish(evidence) end
end)

local index, advance = 0
advance = assert(probe:Callback(function()
    timer = nil
    if steps[index].action() == false then
        timer = C_Timer.NewTimer(0.06, advance)
    else
        index = index + 1
        if steps[index] then timer = C_Timer.NewTimer(steps[index].delay, advance) end
    end
end))
index = 1
timer = C_Timer.NewTimer(steps[index].delay, advance)
