local function Noop() end
local function Empty() return {} end

local widget = {
    SetAllPoints = Noop, ClearAllPoints = Noop, SetHeight = Noop,
    SetFrameStrata = Noop, SetFrameLevel = Noop, EnableMouse = Noop, RegisterForClicks = Noop, SetHitRectInsets = Noop,
    SetWordWrap = Noop, SetMaxLines = Noop, SetTexture = Noop, SetRotation = Noop, SetVertexColor = Noop, SetJustifyH = Noop, SetColorTexture = Noop,
    SetGutter = Noop, SetStyle = Noop, SetViewport = Noop, SetPixelOffset = Noop,
    SetRadius = Noop, SetSurfaceColors = Noop, SetTextColor = Noop,
    SetRowInitializer = function(self, fn) self.rowInit = fn end,
    SetActive = function(self, value) self.active = value == true end,
    SetPrimary = function(self, value) self.primary = value == true end,
    SetAlpha = function(self, value) self.alpha = value end,
    SetParent = function(self, parent) self.parent = parent end,
    GetParent = function(self) return self.parent end,
    GetFrameLevel = function() return 1 end, GetWidth = function() return 800 end,
    GetHeight = function() return 600 end, GetTop = Noop, IsMouseOver = Noop,
}
widget.__index = widget
function widget:SetPoint(point, relative)
    if point == "RIGHT" then self.rightAnchor = relative end
end
function widget:GetStringWidth() return #(self.text or "") * 9 end
function widget:SetWidth(width) self.width = width end
function widget:SetSize(width, height) self.width, self.height = width, height end
function widget:CreateTexture() return setmetatable({ scripts = {}, shown = true }, widget) end
function widget:SetScript(name, action) self.scripts[name] = action end
function widget:HookScript(name, action)
    local old = self.scripts[name]
    self.scripts[name] = function(...)
        if old then old(...) end
        action(...)
    end
end
function widget:Show() self.shown = true end
function widget:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function widget:IsShown() return self.shown end
function widget:SetShown(value) if value then self:Show() else self:Hide() end end
function widget:SetEnabled(value) self.enabled = value end
local Widget
function widget:SetItems(items, render)
    self.items = items
    self.rendered = {}
    if self.renderRows and render and self.rowInit then
        for index, key in ipairs(items or {}) do
            local row = Widget()
            row.title, row.meta = Widget(), Widget()
            self.rowInit(row)
            render(row, key)
            self.rendered[index] = row
        end
    end
end
function widget:Clear() self.items = {} end

Widget = function()
    return setmetatable({ shown = true, enabled = true, scripts = {} }, widget)
end

local function Button(_, label, width, action)
    local button = Widget()
    button.label = Widget()
    button.label.text, button.width = label, width
    button:SetScript("OnClick", action)
    return button
end

local function Checkbox(_, onChange)
    local box = Widget()
    box.mark = Widget()
    box.value = false
    function box:SetValue(value) self.value = value == true end
    function box:Toggle()
        self.value = not self.value
        if onChange then onChange(self.value) end
    end
    return box
end

local function TestPicker(eq, UI, host, ctx, A)
    local anchor, calls = Widget(), {}
    local function Confirm(category, ids, activities, groups)
        calls[#calls + 1] = { category = category, ids = ids, activities = activities, groups = groups }
    end
    local picker = UI:NewActivityPicker(host, ctx, Confirm, false)
    local function ConfirmAll(scenario, button)
        calls = {}
        eq(button.enabled, true, scenario .. " enables the action")
        button.scripts.OnClick(button)
        eq(#calls, 1, scenario .. " confirms once")
        eq(picker:IsOpen(), false, scenario .. " closes the picker")
        if calls[1] then
            eq(calls[1].category, 2)
            eq(calls[1].ids, nil, scenario .. " searches all activities")
            eq(next(calls[1].activities), nil)
            eq(next(calls[1].groups), nil)
        end
    end
    picker:Open(anchor, 2, {}, {})
    eq(picker.allLevelsCheck:IsShown(), true, "dungeon picker shows All levels toggle")
    eq(picker.allLevelsCheck.value, false, "All levels defaults to off")
    picker.allLevelsCheck:Toggle()
    eq(picker.allLevelsCheck.value, true, "toggling All levels updates checkbox")
    eq(A:GetSetting("searchAllLevels"), true, "toggling All levels persists setting")
    picker.allLevelsCheck:Toggle()
    eq(A:GetSetting("searchAllLevels"), false, "toggling All levels off persists setting")
    ConfirmAll("Empty Find selection", picker.confirm)
    picker:Open(anchor, 2, { [805] = true }, {})
    ConfirmAll("All dungeons with one selected", picker.all)
    picker:Open(anchor, 2, { [805] = true }, {})
    eq(picker.all.label.text, "全部地下城")
    eq(picker.all.width, 148)
    eq(picker.confirm.width, 136)
    eq(picker.confirm.enabled, true, "selected dungeon enables Search")
    picker:Choose(805)
    ConfirmAll("Unchecking the last dungeon", picker.confirm)

    picker:Open(anchor, 2, {}, {})
    picker.titleBtn.scripts.OnClick(picker.titleBtn)
    eq(picker.reversed, true)
    eq(picker.list.items[1], 827, "reversing dungeons changes visible order")
    picker:Close()
    picker:Open(anchor, 2, {}, {})
    eq(picker.reversed, true, "reopening dungeons remembers reverse order")
    eq(picker.list.items[1], 827)
    picker:Close()
    picker:Open(anchor, 116, {}, {})
    eq(picker.allLevelsCheck:IsShown(), true, "quest picker shows All levels toggle")
    eq(picker.reversed, false, "quests start in default order")
    picker:Close()
    picker:Open(anchor, 2, {}, {})
    eq(picker.reversed, true, "visiting quests preserves dungeon order")
    eq(picker.list.items[1], 827)
    picker:Close()

    calls = {}
    picker:Open(anchor, 114, {}, {})
    eq(picker.allLevelsCheck:IsShown(), false, "raid picker hides All levels toggle")
    eq(picker.multi, true, "Find raid category enables multi-select")
    eq(#picker.list.items, 2, "Find raid category lists individual raid sub-areas")
    picker:Choose(-838)
    eq(#calls, 0, "Find raid multi-select waits for Search click")
    picker:Choose(-839)
    eq(picker.all.label.text, "全部团队副本")
    eq(picker.confirm.label.text, "搜索", "Search keeps its label after multi-select")
    picker.confirm.scripts.OnClick(picker.confirm)
    eq(#calls, 1, "Find raid multi-select commits once")
    eq(calls[1].category, 114)
    eq(#calls[1].ids, 2, "Find raid multi-select passes both raid IDs")
    eq(calls[1].ids[1], 838)
    eq(calls[1].ids[2], 839)

    calls = {}
    local create = UI:NewActivityPicker(host, ctx, Confirm, true)
    create:Open(anchor, 2, {}, {})
    create:Commit()
    eq(#calls, 0, "Create requires an activity")
    create:Open(anchor, 2, {}, {})
    create:Choose(805)
    eq(create.confirm.label.text, "完成 (1)")
    eq(#calls, 0, "Create multi-select waits for confirm")
    eq(create.confirm.enabled, true, "Create enables confirm once at least one activity is selected")
    create:Choose(827)
    create:Commit()
    eq(#calls, 1, "Create commits multi-selected activities in same category")
    eq(#calls[1].ids, 2)
    eq(calls[1].ids[1], 805)
    eq(calls[1].ids[2], 827)
    create:Open(anchor, 2, { [805] = true }, {})
    create:SetCategory(114)
    eq(next(create.activities), nil, "Switching 1st-level category clears previous category selections")
    create:Close()
end

local function TestDraft(eq, UI, host, ctx, group)
    local clears, comment = 0, Widget()
    UI.Native = {
        IsAuthenticated = function() return true end, AcquireComment = function() return comment end, ReleaseComment = Noop,
        ClearText = function() clears = clears + 1 end,
    }
    UI.NewWhispersView = function() return { frame = Widget(), Resize = Noop, Sync = Noop, Hide = Noop } end
    group.T = function(_, key) return key end
    local page = UI.Pages.create(host, Widget(), ctx)
    page:Enter()
    eq(page.draft.categoryID, 114, "new real draft uses the default category")
    eq(#page.draft.activityIDs, 0)
    eq(clears, 1, "first entry clears the native comment once")
    page:ApplyPreset({ categoryID = 2, activityIDs = { 805 } })
    eq(page.draft.categoryID, 2)
    eq(page.draft.activityIDs[1], 805)
    local clearsBeforeReopen = clears
    page:Leave()
    page:Enter()
    eq(page.draft.categoryID, 2, "reopening Create keeps the draft category")
    eq(page.draft.activityIDs[1], 805, "reopening Create keeps the selected dungeon")
    eq(clears, clearsBeforeReopen, "reopening Create keeps the native comment")
    page:Leave()

    local sandbox = setmetatable({
        isSandbox = true, GetCategories = function() return { { id = 116 } } end,
        GetSandboxActivities = function() return { 903 } end, GetSandboxComment = function() return "Preview" end,
    }, { __index = group })
    UI.GetGroup = function() return sandbox end
    page:Enter()
    eq(page.draft.categoryID, 116, "entering the sandbox starts a new draft")
    eq(page.draft.activityIDs[1], 903)
    page:Leave()
    UI.GetGroup = function() return group end
    local clearsBeforeReturn = clears
    page:Enter()
    eq(page.draft.categoryID, 114, "returning from the sandbox starts a real draft")
    eq(#page.draft.activityIDs, 0)
    eq(clears, clearsBeforeReturn + 1, "new real draft clears the native comment once")
    page:Leave()

    local activeListing = { categoryID = 2, activityID = 805, activityIDs = { 805 }, activityName = "Graveyard", comment = "Live" }
    group.GetListing = function() return activeListing end
    UI.Native.CopyActiveEntryToFields = Noop
    page:Enter()
    page:Edit()
    eq(page.draft.activityIDs[1], 805, "editing loads the active listing activity")
    page:Leave()
    activeListing = nil
    local clearsBeforeDelistReturn = clears
    page:Enter()
    eq(#page.draft.activityIDs, 0, "delisting outside Create clears stale listing activities")
    eq(clears, clearsBeforeDelistReturn + 1, "delisting outside Create clears the native comment")
    page:Leave()
    group.GetListing = Noop
end

local function TestWhispers(eq, env, group, host, ctx)
    local A, UI = env.LycheeGroupForever, env.LycheeGroupForever.UI
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Create/Whispers.lua")), env)()
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/WhisperInbox.lua")), env)("", group)
    local W = group.WhisperInbox
    local state = W.NewState()
    W.SetListingState(state, true, true)
    local notify, input, list, replied, tooltip
    local buttons = {}
    function group:Subscribe(callback) notify = callback end
    function group:GetIncomingView(_, uninvited)
        local total, _, pending = W.GetCounts(state)
        local view = { keys = {}, byKey = state.byKey, total = total, uninvited = pending }
        for i, entry in ipairs(W.GetEntries(state, uninvited and "uninvited")) do
            entry.canInvite = entry.status == "read" or entry.status == "unread"
            view.keys[i] = entry.key
        end
        return view
    end
    function group:GetWhisperCount() return W.GetCounts(state) end
    function group:MarkWhispersRead(key)
        local changed
        if key then changed = W.MarkRead(state, key) else changed = W.MarkAllRead(state) end
        if changed then notify("whispers") end
        return changed
    end
    function group:ReplyWhisper(key, text) replied = { key, text }; return true end
    function group:InviteWhisper(key) W.MarkInvited(state, key); notify("whispers"); return true end
    function group:DismissWhisper(key) W.RemoveSender(state, key); notify("whispers") end
    function group:ClearWhispers() W.Clear(state); notify("whispers") end
    function group:GetListing() return { activityID = 805, categoryID = 2, comment = "Live" } end
    local function Receive(key, text)
        W.ReceiveIncoming(state, { key = key, name = key, whisperTarget = key, text = text }, 10)
        if notify then notify("whispers") end
    end
    env.GetTime = function() return 20 end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end end
    A.Presentation = { FormatAge = tostring }
    ctx.Theme.primary = { 1, 0, 0, 1 }
    ctx.Theme.media = ""
    UI.ClassColor = function() return 1, 1, 1 end
    UI.SetMemberIcon = Noop
    UI.ShowHintTooltip = function(_, _, _, body) tooltip = body end
    ctx.SetText = function(_, region, text) region.text = text end
    function ctx.C.Button(parent, label, width, callback)
        local b = Button(parent, label, width, callback)
        b.label.text = label
        buttons[#buttons + 1] = b
        return b
    end
    local function Click(label)
        for _, b in ipairs(buttons) do
            if b.label.text == label then return b.scripts.OnClick(b) end
        end
        error("Button missing: " .. label)
    end
    function ctx.C.Edit()
        local shell = Widget()
        input = Widget()
        input.HasFocus = function(self) return self.focused == true end
        input.SetFocus = function(self) self.focused = true end
        input.ClearFocus = function(self) self.focused = false end
        input.SetText = function(self, text) self.text = text end
        input.GetText = function(self) return self.text end
        input.SetMaxBytes = Noop
        shell.box, shell.SetPlaceholder = input, Noop
        return shell
    end
    function ctx.C.IconButton(parent, _, _, callback)
        local b = Button(parent, "", 30, callback)
        b.icon = Widget()
        return b
    end
    local geometry = 0
    function ctx.C.List(_, _, _, height, selectRow, hover)
        if not hover then return Widget() end
        list = Widget()
        list.row = Widget()
        list.row.title, list.row.meta = Widget(), Widget()
        list.row.CreateTexture = function() local t = Widget(); t.SetColorTexture = Noop; return t end
        list.rows = { list.row }
        list.selectRow, list.hover = selectRow, hover
        list.SetRowHeight = function(self, stride, body) self.gap = stride - body end
        list.SetRowHeightResolver = function(self, resolve) self.resolveHeight = resolve end
        list.RefreshGeometry = function(self)
            if self.resolveHeight and self.row.key then self.rowHeight = self.resolveHeight(self.row.key) end
        end
        list.SetRowInitializer = function(self, init)
            init(self.row)
            self.row.name.SetTextColor = Noop
        end
        list.SetItems = function(self, keys, render)
            self.items, self.row.key = keys, keys[1]
            if keys[1] then render(self.row, keys[1]) end
            if self.resolveHeight and keys[1] then self.rowHeight = self.resolveHeight(keys[1]) end
        end
        list.SetWidth = function() geometry = geometry + 1 end
        list.SetViewport = list.SetWidth
        return list
    end
    ctx.C.TableHeader = function() local h = Widget(); h.Layout = Noop; return h end
    UI.NewPresetsDrawer = function()
        return { frame = Widget(), Enter = Noop, Leave = Noop, SetEnabled = Noop, Reflow = Noop, GetHeight = function() return 180 end }
    end
    Receive("Mae", "39奶")
    local page = UI.Pages.create(host, Widget(), ctx)
    page:Enter()
    page:Reflow(820, 500)
    eq(list ~= nil, true, "active listing opens merged inbox")
    list.selectRow("Mae")
    eq(state.unreadCount, 0)
    eq(list.row.level.text, UI:T("levelValue", 39))
    local ageWidth = list.row.history.width
    eq(list.gap, 12, "separation between applicant cards")
    eq(list.rowHeight, 100, "collapsed whisper card height")
    list.row.reply.scripts.OnClick()
    eq(list.rowHeight, 154, "expanded whisper card height")
    input:SetText("come along")
    Receive("Ana", "hi")
    eq(list.row.name.text, "Ana", "incoming rebinds the visible row")
    eq(list.row.unread:IsShown(), true)
    eq(input.focused, true)
    eq(input:GetText(), "come along")
    input.scripts.OnEnterPressed(input)
    eq(replied[1], "Mae")
    eq(replied[2], "come along")
    eq(input:GetText(), "")
    eq(input.focused, false, "reply box closes after send")
    eq(list.rowHeight, 100, "card collapses back after send")
    list.selectRow("Ana")
    eq(state.unreadCount, 0)
    for i = 1, 7 do Receive("Ana", "line " .. i) end
    local ana = state.byKey.Ana
    ana.name, ana.level, ana.role, ana.noteType = "Ana Sun", 60, "HEALER", "good"
    notify("whispers")
    local inlineWidth = list.row.history.width
    eq(inlineWidth >= list.row.count:GetStringWidth() + list.row.age:GetStringWidth() + 40, true, "message count and time have padding on both sides")
    eq(list.row.history.width > ageWidth, true, "history expands for multiple messages")
    list.row.scripts.OnSizeChanged(list.row, 454)
    eq(list.row.arrow:IsShown(), false, "narrow cards stack the count and time")
    eq(list.row.history.width < inlineWidth, true)
    eq(list.row.history.width >= list.row.count:GetStringWidth() + 20, true)
    local noteRight = 62 + list.row.name:GetStringWidth() + 8 + list.row.levelChip.width + 24 + 8 + list.row.ratingChip.width
    eq(noteRight + 6 + list.row.history.width + 6 <= 454, true, "the history button clears the note on a narrow card")
    list.row.scripts.OnSizeChanged(list.row, 800)
    eq(list.row.arrow:IsShown(), true)
    eq(list.row.history.width, inlineWidth, "wide cards recover the inline history control")
    list.hover(list.row, "Ana")
    eq(tooltip:find("line 1", 1, true), nil)
    eq(tooltip:find("line 2", 1, true) ~= nil, true)
    eq(tooltip:find("line 7", 1, true) ~= nil, true)
    local before = geometry
    page:Reflow(820, 500)
    eq(geometry, before, "repeated layout leaves the whisper viewport alone")
    list.row.invite.scripts.OnClick()
    eq(list.row.status.text, "Invited")
    Click("Uninvited (1)")
    eq(list.row.name.text, "Mae")
    eq(list.row.count:IsShown(), false)
    eq(list.row.arrow:IsShown(), false)
    eq(list.row.history.width, ageWidth, "reusing a row for a single message restores the smaller button")
    list.row.dismiss.scripts.OnClick()
    eq(input.focused, false)
    Click("All (1)")
    list.row.reply.scripts.OnClick()
    input:SetText("another reply")
    Click("Send")
    eq(replied[1], "Ana")
    eq(replied[2], "another reply")
    eq(input.focused, false)
    Click("Clear list")
    eq(#list.items, 0)
    Receive("Cal", "1")
    list.row.reply.scripts.OnClick()
    page:Leave()
    eq(input.focused, false)
    eq(#list.items, 0)
    A.locale = "zhTW"
    eq(UI:T("whispers"), "密語消息")
end

local function TestCreateRoles(eq, env, A, host, ctx)
    local settings = { applyRoleTank = false, applyRoleHealer = false, applyRoleDps = true }
    function A:GetSetting(key) return settings[key] end
    function A:SetSetting(key, value) settings[key] = value end
    A.Media = function(name) return name end
    A.UIMedia = function(name) return name end
    A.Platform.WorldData = { GetSpec = Noop, FindSpec = Noop }

    local canTank, canHealer, canDPS = false, false, true
    local grouped = false
    local nativeRoles = { tank = false, healer = false, dps = false }
    local setRolesCalls, setUnitRoleCalls = {}, {}
    local assignedRole = "NONE"
    local rosterMembers = {
        { unit = "player", guid = "self", name = "MageSelf", isSelf = true, class = "MAGE", level = 20, role = "NONE" },
    }
    local subscribers = {}

    local partyGUID = "p2"
    env.UnitGUID = function(unit) if unit == "party2" then return partyGUID end end
    env.UnitGetAvailableRoles = function() return canTank, canHealer, canDPS end
    env.IsInGroup = function() return grouped end
    env.LE_PARTY_CATEGORY_HOME = 1
    env.UnitGroupRolesAssigned = function() return assignedRole end
    env.InCombatLockdown = function() return false end
    env.UnitSetRole = function(unit, role)
        setUnitRoleCalls[#setUnitRoleCalls + 1] = unit .. ":" .. role
        assignedRole = role
        rosterMembers[1].role = role
    end

    local activeListing = nil
    local group = {
        GetCategories = function() return { { id = 2 } } end,
        GetActivities = function() return { { id = 805, name = "Graveyard", categoryID = 2 } } end,
        GetActivity = function(_, id) if id == 805 then return { id = 805, name = "Graveyard", categoryID = 2 } end end,
        GetCategory = Noop, GetListing = function() return activeListing end,
        GetApplicants = Empty, ConsumeListingResult = Noop, IsListingPending = Noop,
        GetWhisperCount = function() return 0, 0, 0 end,
        CanManageListing = function() return true end, Attach = Noop, Detach = Noop,
        Subscribe = function(_, fn) subscribers[#subscribers + 1] = fn end,
        GetRoles = function() return { tank = nativeRoles.tank, healer = nativeRoles.healer, dps = nativeRoles.dps } end,
        SetRoles = function(_, roles)
            setRolesCalls[#setRolesCalls + 1] = roles
            if grouped then return false end
            nativeRoles = { tank = roles.tank == true, healer = roles.healer == true, dps = roles.dps == true }
            return true
        end,
    }

    local openedMenu, menuCallback, labelTexts = nil, nil, {}
    local roleCtx = setmetatable({
        SetText = function(_, region, text) labelTexts[region], region.text = text, text end,
        OpenMenu = function(_, anchor, items, callback)
            openedMenu = { anchor = anchor, items = items }
            menuCallback = callback
        end,
    }, { __index = ctx })

    local realUI = A.UI
    group.T = function(_, key) return key end
    local roleUI = {
        NewWhispersView = function() return { frame = Widget(), Resize = Noop, Sync = Noop, Hide = Noop } end,
        GetGroup = function() return group end,
        GetTheme = function() return ctx.Theme end,
        T = function(_, key, ...)
            if key == "publishSolo" then return "Find a Group" end
            if key == "rolePoll" then return "Role check" end
            if key == "roleUnset" then return "No role" end
            if key == "unassignedRolesNotice" then return ("%d without role"):format(...) end
            return A:T(key, ...)
        end,
        PageText = function(_, key) return key end,
        PageCategory = tostring,
        ClassColor = function() return 1, 1, 1 end,
        SetActivityIcon = Noop,
        SetMemberIcon = Noop,
        Members = { NoteIcon = Widget, CreateRoster = Widget },
        NewPresetsDrawer = function() return { frame = Widget(), Enter = Noop, Leave = Noop, SetEnabled = Noop, GetHeight = function() return 56 end } end,
        Native = { AcquireComment = Noop, ReleaseComment = Noop, SyncFont = Noop, ClearText = Noop, CopyActiveEntryToFields = Noop },
    }
    A.UI = roleUI
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Components.lua")), env)("LycheeGroupForever_UI", {})
    roleUI.SetActivityIcon = Noop
    roleUI.SetMemberIcon = Noop
    roleUI.SetRoleIcon = function(_, icon, role)
        icon.roleToken = role
        return true
    end
    local savedRoster = A.Platform.Roster
    A.Platform.Roster = {
        Get = function() return rosterMembers end,
        GetAuthority = function() return { isGrouped = grouped, isRaid = false, isLeader = grouped, canManageRoles = grouped } end,
        Acquire = Noop, Release = Noop,
    }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Create/Page.lua")), env)("LycheeGroupForever_UI", {})

    local page = roleUI.Pages.create(host, Widget(), roleCtx)
    page.rosterList.renderRows = true
    page:Enter()

    eq(page.roleSection:IsShown(), true, "roleSection shown in form mode")
    eq(page:Payload().mode, "self", "solo defaults to self listing mode")
    eq(page:Payload().lycheeBeacon, false)
    eq(labelTexts[page.submitButton.label], "Find a Group", "self mode uses publishSolo label")
    eq(page.mode.buttons[1].enabled, false, "solo disables listTeam button")
    eq(page.mode.buttons[2].enabled, true, "solo enables listSelf button")
    page.mode.change("recruit")
    eq(page:Payload().mode, "self", "solo cannot switch to recruit mode")
    eq(page.rolePollButton:IsShown(), false, "solo hides role poll button")
    eq(page.rosterRoleWarn:IsShown(), false, "solo hides unassigned role warning")

    eq(page.roleButtons.dps.active, true, "pure DPS solo defaults to DPS even when native roles are empty")
    eq(page.roleButtons.tank.enabled, false, "pure DPS disables tank toggle")
    eq(page.roleButtons.healer.enabled, false, "pure DPS disables healer toggle")
    eq(page.rosterList.rendered[1].roleIcon:IsShown(), true, "solo roster shows self role icon")
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "DAMAGER", "solo Mage roster shows DAMAGER icon")
    eq(page.rosterList.rendered[1].roleToken, "DAMAGER", "solo roster row reports its displayed role")
    eq(page:Payload().roles.dps, true, "solo payload includes resolved DPS role")
    eq(page:Payload().roles.tank, false)
    eq(page:Payload().roles.healer, false)

    page:ToggleRole("dps", "DAMAGER")
    eq(page.roleButtons.dps.active, true, "clicking active solo role is a no-op")
    eq(#setRolesCalls, 0, "clicking already-selected role does not call SetRoles")

    canTank, canHealer, canDPS = true, true, true
    nativeRoles = { tank = true, healer = false, dps = true }
    for _, fn in ipairs(subscribers) do fn("roles") end
    eq(page.roleButtons.tank.active, true, "solo hybrid reduces multi native roles to single canonical role")
    eq(page.roleButtons.healer.active, false)
    eq(page.roleButtons.dps.active, false)
    eq(page.rosterList.rendered[1].roleIcon:IsShown(), true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "TANK")

    page:ToggleRole("dps", "DAMAGER")
    eq(#setRolesCalls, 1, "switching solo role writes single-select C_LFGListRoles")
    eq(nativeRoles.tank, false)
    eq(nativeRoles.healer, false)
    eq(nativeRoles.dps, true)
    eq(settings.applyRoleTank, false, "switching solo role updates character preference exclusively")
    eq(settings.applyRoleDps, true)
    eq(page.roleButtons.tank.active, false)
    eq(page.roleButtons.dps.active, true)
    eq(page.rosterList.rendered[1].roleIcon:IsShown(), true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "DAMAGER")

    nativeRoles = { tank = false, healer = true, dps = false }
    page:ToggleRole("healer", "HEALER")
    eq(page.roleButtons.healer.active, true, "clicking desynced solo role reconciles stale UI state")
    eq(page.roleButtons.dps.active, false)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "HEALER")

    page:ToggleRole("dps", "DAMAGER")
    eq(page.roleButtons.dps.active, true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "DAMAGER")
    eq(labelTexts[page.submitButton.label], "Find a Group", "solo mode locks submit to publishSolo")
    eq(page.rolePollButton:IsShown(), false)
    eq(page.rosterRoleWarn:IsShown(), false)

    grouped = true
    assignedRole = "HEALER"
    rosterMembers = {
        { unit = "player", guid = "self", name = "DruidSelf", isSelf = true, class = "DRUID", level = 60, role = "HEALER" },
        { unit = "party1", guid = "p1", name = "TankMate", isSelf = false, class = "WARRIOR", level = 60, role = "TANK" },
        { unit = "party2", guid = "p2", name = "Unassigned", isSelf = false, class = "MAGE", level = 60, role = "NONE" },
    }
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    eq(page:Payload().mode, "recruit", "grouped mode switches to recruit")
    eq(page.mode.buttons[1].enabled, true, "grouped enables listTeam")
    eq(page.mode.buttons[2].enabled, false, "grouped disables listSelf")
    eq(labelTexts[page.submitButton.label], A:T("publish"), "grouped mode uses publish label")
    eq(page.roleButtons.healer.active, true, "grouped mode follows assigned party role")
    eq(page.roleButtons.tank.active, false)
    eq(page.roleButtons.dps.active, false)
    eq(page:Payload().roles, nil, "grouped payload does not overwrite solo C_LFGListRoles")
    eq(page.rosterList.rendered[1].roleIcon:IsShown(), true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "HEALER")
    eq(page.rosterList.rendered[2].roleIcon:IsShown(), true)
    eq(page.rosterList.rendered[2].roleIcon.roleToken, "TANK")
    eq(page.rosterList.rendered[3].roleIcon:IsShown(), false)
    eq(page.rosterList.rendered[3].unsetText:IsShown(), true, "unassigned party member shows roleUnset label")
    local unset = page.rosterList.rendered[3]
    eq(unset.roleBtn.width >= unset.unsetText:GetStringWidth() + 20, true, "unassigned role has room on both sides")
    eq(unset.nameText.rightAnchor, unset.roleBtn, "roster name stops before the role badge")
    eq(unset.subText.rightAnchor, unset.roleBtn, "roster subtitle stops before the role badge")
    eq(page.rolePollButton:IsShown(), true, "leader sees role poll button when grouped")
    eq(page.rosterRoleWarn:IsShown(), true, "unassigned member triggers rosterRoleWarn")
    eq(labelTexts[page.submitButton.label], A:T("publish"), "grouped Create uses publish label")

    assignedRole, rosterMembers[1].role = "NONE", "NONE"
    canTank, canHealer = false, false
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    eq(page.roleButtons.dps.active, false, "unassigned grouped player has no highlighted solo role")
    eq(page.rosterList.rendered[1].roleToken, nil, "unassigned roster row clears its previous role")
    eq(page.rosterList.rendered[1].unsetText:IsShown(), true)
    page:OpenMemberRoleMenu(page.rosterList.rendered[1].roleBtn, "self")
    eq(openedMenu.items[1].disabled, true)
    eq(openedMenu.items[2].disabled, true)
    eq(openedMenu.items[3].disabled, false)
    menuCallback("TANK")
    eq(#setUnitRoleCalls, 0, "grouped pure DPS cannot request tank")
    menuCallback("DAMAGER")
    eq(setUnitRoleCalls[1], "player:DAMAGER")
    canTank, canHealer = true, true
    page:OpenMemberRoleMenu(page.rosterList.rendered[3].roleBtn, "p2")
    partyGUID = "replacement"
    menuCallback("TANK")
    eq(#setUnitRoleCalls, 1, "shifted party slot rejects a stale role menu")
    partyGUID = "p2"
    page:OpenMemberRoleMenu(page.rosterList.rendered[3].roleBtn, "p2")
    eq(openedMenu ~= nil and #openedMenu.items == 3, true, "leader opens teammate role menu")
    menuCallback("TANK")
    eq(setUnitRoleCalls[#setUnitRoleCalls], "party2:TANK", "selecting teammate role calls UnitSetRole on party2")

    rosterMembers[3].guid, rosterMembers[3].nameKey = nil, "Unassigned"
    local unitName = "Other"
    env.UnitName = function() return unitName end
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    page:OpenMemberRoleMenu(page.rosterList.rendered[3].roleBtn, "Unassigned")
    menuCallback("HEALER")
    eq(#setUnitRoleCalls, 2, "missing GUID still requires a matching name")
    unitName = "Unassigned"
    page:OpenMemberRoleMenu(page.rosterList.rendered[3].roleBtn, "Unassigned")
    menuCallback("HEALER")
    eq(setUnitRoleCalls[3], "party2:HEALER", "matching canonical name permits the write without GUID")

    activeListing = { active = true, activityID = 805, activityIDs = { 805 }, categoryID = 2, activityName = "Graveyard", comment = "LFG" }
    page:SyncListing()
    eq(page.roleSection:IsShown(), true, "roleSection stays permanently visible in summary mode")
    activeListing = nil
    page:SyncListing()

    local prevSetRoles = #setRolesCalls
    page:ToggleRole("tank", "TANK")
    eq(#setRolesCalls, prevSetRoles, "grouped role click does not mutate C_LFGListRoles")
    eq(setUnitRoleCalls[#setUnitRoleCalls], "player:TANK", "grouped role click calls UnitSetRole")
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    eq(page.roleButtons.tank.active, true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "TANK")

    grouped = false
    assignedRole = "NONE"
    rosterMembers = {
        { unit = "player", guid = "self", name = "DruidSelf", isSelf = true, class = "DRUID", level = 60, role = "NONE" },
    }
    A.Events:Emit(A.Events.ROSTER_CHANGED)
    eq(page.roleButtons.dps.active, true, "leaving group restores single solo role")
    eq(page.roleButtons.tank.active, false)
    eq(page.rosterList.rendered[1].roleIcon:IsShown(), true)
    eq(page.rosterList.rendered[1].roleIcon.roleToken, "DAMAGER")
    eq(labelTexts[page.submitButton.label], "Find a Group", "solo mode locks submit to publishSolo")
    eq(page.rolePollButton:IsShown(), false)
    eq(page.rosterRoleWarn:IsShown(), false)

    page:Leave()
    A.Platform.Roster = savedRoster
    A.UI = realUI
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/Identity",
        "Platform/WorldData", "Configuration", "FindPreferences", "Core", "ActivityLabels")
    env.CreateFrame = Widget
    local first = { id = 805, groupKey = 805, name = "Graveyard" }
    local second = { id = 827, groupKey = 827, name = "Library" }
    local catalog = {
        { key = 805, name = first.name, variants = { first } },
        { key = 827, name = second.name, variants = { second } },
    }
    local raidOny = { id = 838, groupKey = 290, areaKey = 1000838, name = "Onyxia" }
    local raidMC = { id = 839, groupKey = 290, areaKey = 1000839, name = "Molten Core" }
    local raidCatalog = {
        {
            key = 290, name = "Classic Raids", variants = { raidOny, raidMC },
            children = {
                { key = 1000838, parentKey = 290, name = "Onyxia", activity = raidOny, variants = { raidOny } },
                { key = 1000839, parentKey = 290, name = "Molten Core", activity = raidMC, variants = { raidMC } },
            },
        },
    }
    local group = {
        GetActivityGroups = function(_, id) return id == 2 and catalog or (id == 114 and raidCatalog or {}) end,
        GetCategories = function() return { { id = 114 }, { id = 2 } } end,
        GetActivities = function(_, id) return id == 2 and { first, second } or {} end,
        GetActivity = function(_, id) if id == 805 then return first end end,
        GetCategory = Noop, GetListing = Noop, GetApplicants = Empty, ConsumeListingResult = Noop, IsListingPending = Noop,
        GetWhisperCount = function() return 0, 0, 0 end,
        CanManageListing = function() return true end, Attach = Noop, Detach = Noop, Subscribe = Noop,
    }
    A.Platform.Roster = { Get = Empty, GetAuthority = Empty, Acquire = Noop, Release = Noop }
    A.UI = {
        GetGroup = function() return group end, T = function(_, key) return A:T(key) end,
        Members = { NoteIcon = Widget, CreateRoster = Widget }, SetActivityIcon = Noop, SetRoleIcon = Noop,
        NewPresetsDrawer = function() return { frame = Widget(), Enter = Noop, Leave = Noop, SetEnabled = Noop } end,
    }
    local components = {
        Segmented = function(_, _, entries, change)
            local frame = Widget()
            frame.buttons, frame.SetValue, frame.change = {}, Noop, change
            for i in ipairs(entries) do frame.buttons[i] = Widget() end
            return frame
        end,
        Fill = Noop, Shadow = Noop, Element = Noop, Panel = Widget, Text = Widget, Icon = Widget, List = Widget,
        IconButton = Button, Button = Button, Navigation = Button, GameIcon = Widget, Checkbox = Checkbox,
        ChoiceTrigger = function(parent, width, action) return Button(parent, "", width, action) end,
        Field = Widget, TableHeader = Widget, MeasureTextWidth = function() return 48 end,
    }
    local ctx = {
        C = components, Theme = { media = "", muted = { 1, 1, 1 }, text = { 1, 1, 1 } },
        Motion = { Reveal = Noop, FinishPlacement = Noop, Stop = Noop, Alpha = Noop },
        SetText = function(_, region, text) region.text = text end, CloseMenu = Noop, Color = Noop, IsHiding = Noop,
    }
    for _, file in ipairs({ "OverlayHost", "Find/ActivityPicker", "Create/Page" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. file .. ".lua")), env)()
    end
    local host = { frame = Widget() }
    host.overlays = A.UI.OverlayHost:New(host.frame, ctx)
    A.locale = "zhCN"
    TestPicker(eq, A.UI, host, ctx, A)
    A.locale = "enUS"
    TestDraft(eq, A.UI, host, ctx, group)
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Locale.lua")), env)()
    for locale, label in pairs({ enUS = "Role filter", zhCN = "职责过滤", zhTW = "职责过滤" }) do
        A.locale = locale
        eq(A.UI:T("roleFilterLabel"), label, locale)
    end
    A.locale = "enUS"
    TestWhispers(eq, env, group, host, ctx)
    TestCreateRoles(eq, env, A, host, ctx)
end
