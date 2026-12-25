local function Noop() end

local widget = {
    RegisterForClicks = Noop, IsEnabled = function() return true end,
    ClearAllPoints = Noop, SetPoint = Noop, SetWidth = Noop, SetHeight = Noop, SetSize = Noop,
    SetWordWrap = Noop, SetMaxLines = Noop, SetJustifyH = Noop, SetTexture = Noop, SetVertexColor = Noop,
    HookScript = Noop, SetTextColors = Noop, SetValue = Noop, GetLeft = Noop,
    SetGutter = Noop, SetStyle = Noop, SetState = Noop, SetViewport = Noop, SetAvailableWidth = Noop, Update = Noop,
}
widget.__index = widget
function widget:SetScript(name, fn)
    self.scripts = self.scripts or {}
    self.scripts[name] = fn
end
function widget:SetRotation(value) self.rotation = value end
function widget:SetAlpha(value) self.alpha = value end
function widget:SetText(value) self.text = value end
function widget:SetTextColor(...) self.color = table.concat({ ... }, ",") end
function widget:GetStringWidth() return #(self.text or "") * 6 end
function widget:Hide() self.shown = false end
function widget:Show() self.shown = true end
function widget:SetShown(value) self.shown = value end
function widget:IsShown() return self.shown end

local function Widget()
    return setmetatable({ shown = true }, widget)
end

local function Control()
    local control = Widget()
    control.icon, control.label, control.track, control.box = Widget(), Widget(), Widget(), Widget()
    return control
end

local function Components(rendered)
    local C = {
        Button = Control, IconButton = Control, Navigation = Control, Edit = Control, Check = Control,
        Panel = Noop, Text = Widget, Icon = Widget, GameIcon = Widget, Glyph = Widget,
        SetFont = Noop, SetLineHeight = Noop, InvalidateLayout = Noop, MeasureTextWidth = widget.GetStringWidth,
    }
    function C.Segmented() local w = Widget(); w.buttons = { Widget(), Widget(), Widget() }; return w end
    function C.TableHeader(_, definitions, options)
        local header, x = Widget(), 0
        header.columns, header.definitions, header.buttons, header.handles = {}, definitions, {}, {}
        for i, column in ipairs(definitions) do
            local button = Control()
            function button:SetPoint(_, left) self.left = left end
            function button:SetWidth(width) self.width = width end
            button.EnableMouse = Noop
            header.buttons[i] = button
            header.handles[i] = { CreateTexture = function() error("column resize handles must stay invisible") end }
            header.columns[column.key] = { x = x, width = column.width }
            x = x + column.width
        end
        C.header = header
        function header:Paint() options.onLayout(self) end
        return header
    end
    function C.List()
        local list = Widget()
        list.rows = {}
        function list:SetRowInitializer(init) self.initialize = init end
        function list:SetItems(ids, render)
            for index, key in ipairs(ids) do
                local row = self.rows[index]
                if not row then
                    row = Widget()
                    row.title, row.meta = Widget(), Widget()
                    self.initialize(row)
                    self.rows[index] = row
                end
                row.key = key
                render(row, key)
                rendered[key] = row
            end
        end
        return list
    end
    return C
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Libs/LycheeUI/Core", "Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat",
        "Platform/Identity", "Platform/WorldData", "Configuration", "FindPreferences", "Core", "Presentation")
    env.CreateFrame = Widget
    widget.CreateTexture, widget.SetColorTexture = Widget, Noop
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    local rendered = {}
    local theme = { media = "", text = { 1, 1, 1, 1 }, muted = { 0.5, 0.5, 0.5, 1 }, dim = { 0.4, 0.4, 0.4, 1 } }
    local ctx = setmetatable({ C = Components(rendered), Theme = theme }, env.LycheeUI.Context)
    A.Appearance = { GetTableState = Noop }
    local emptyLabel
    local origText = ctx.C.Text
    ctx.C.Text = function(parent, text, size, color)
        local w = origText(parent, text, size, color)
        if size == "font24" and color == "muted" then emptyLabel = w end
        return w
    end
    A.UI = {
        T = function(_, key) return A:T(key) end,
        PageText = function(_, key) return key end,
        SetRoleIcon = Noop, SetActivityIcon = Noop,
        GetAvailableRoles = function() return true, true, true end,
        StatusColor = function() return theme.text end,
        Members = { CreateMarks = Widget, CreateRoster = Widget, BindGroupMarks = Noop },
    }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/Page.lua")), env)("LycheeGroupForever_UI", {})
    local group = {}
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/FilterSort.lua")), env)("LycheeGroupForever_Group", group)

    local full = "通灵学院 / 斯坦索姆 / 厄运之槌 / 黑石塔上层"
    local compact = "通灵学院 +3"
    local result = {
        id = 17, partyGUID = "P17", comment = "", name = "", activityName = compact, fullActivityName = full,
        activities = { { id = 1, name = "通灵学院" }, { id = 2, name = "斯坦索姆" },
            { id = 3, name = "厄运之槌" }, { id = 4, name = "黑石塔上层" } },
    }
    local app = { partyGUID = "P17", status = "applied", comment = "", activityName = compact, fullActivityName = full }
    function group:GetResultsView() return { rows = { result }, byID = { [17] = result }, total = 1 } end
    function group:GetFilters() return { selectedActivities = { [4] = true }, selectedGroups = {} } end
    function group:GetSearchState() return "done" end
    function group:GetActiveApplicationCount() return 1 end
    function group:GetApplications() return { app } end
    function group:GetContact() end
    function group:GetApplicationForGUID(guid) if guid == app.partyGUID then return app end end

    local host = { Element = Noop, overlays = { HasModal = Noop } }
    local page = A.UI.Pages.find(host, Widget(), ctx)
    page.group, page.category = group, 2
    local header = ctx.C.header
    header:Paint()
    for index = 2, #header.buttons do
        local prev = header.buttons[index - 1]
        eq(header.buttons[index].left - prev.left - prev.width, 10, "column drag handles have dedicated space")
    end
    local syncing = true
    local spin, reset, spinningIcon
    ctx.IsReducedMotion = function() return true end
    ctx.Motion = {
        IsRunning = function(_, key) return spin ~= nil and key == spinningIcon end,
        Start = function(_, key, step, finish) spinningIcon, spin, reset = key, step, finish end,
        Stop = function(_, key) if key == spinningIcon and spin then spin = nil; reset() end end,
    }
    function group:IsResultsSyncing() return syncing end
    page.visible, page.total = 0, 0
    page:UpdateStatus()
    eq(type(spin), "function", "progress still animates with reduced transitions")
    spin(0.225)
    eq(math.abs(spinningIcon.rotation + math.pi / 2) < 0.001, true, "quarter turn")
    page:UpdateStatus()
    spin(0.225)
    eq(math.abs(spinningIcon.rotation + math.pi) < 0.001, true, "status update preserves rotation")
    eq(emptyLabel.text, A:T("searching"), "done with pending initial flush shows searching instead of noListings")
    eq(emptyLabel:IsShown(), true)
    eq(page.list:IsShown(), false)
    syncing = false
    page:UpdateStatus()
    eq(spin, nil, "no progress job when done")
    eq(spinningIcon.rotation, 0, "restores orientation")
    eq(emptyLabel.text, "noListings", "done with 0 rows after flush shows noListings")
    syncing = true
    page:SyncApplications()
    page:UpdateResults(nil, true)
    eq(page.list:IsShown(), true, "retained results stay visible during resume sync")
    eq(emptyLabel:IsShown(), false)
    syncing = false
    local row = rendered[17]
    eq(row.actPairs[1].label.text, "黑石塔上层", "Find selected activity")
    eq(row.actPairs[1].label:IsShown(), true)
    eq(row.actPairs[2].label:IsShown(), false)
    eq(row.activityMore.text, "+3", "Find other activities")
    eq(row.activityMore:IsShown(), true)
    eq(rendered.P17, nil, "applications moved out of results")
    eq(row.cells.title.color, table.concat(theme.muted, ","), "Find default title color")
    eq(row.cells.title.text, full, "Find default title")
    eq(page.intentLychee ~= nil, true)

    result.name = "通灵学院/斯坦索姆/黑石塔上层"
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.name, "Find listing name")
    eq(row.cells.title.color, table.concat(theme.muted, ","), "Find listing name color")
    result.comment = "黑上G团 蓝10起"
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.comment, "Find custom title")
    eq(row.cells.title.color, table.concat(theme.text, ","), "Find custom title color")

    result.commentSecret, result.rawComment = true, {}
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.rawComment, "Find secret comment passed to SetText")
    result.commentSecret = false
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.comment, "Find restores the public title on a reused row")

    result.isFriend = true
    page:UpdateResults(nil, true)
    local friendColor = row.cells.title.color
    eq(friendColor ~= table.concat(theme.text, ","), true, "friend color overrides custom title color")
    result.comment = ""
    page:UpdateResults(nil, true)
    eq(row.cells.title.color, friendColor, "same friend color on a default title")
    eq(friendColor ~= table.concat(theme.muted, ","), true, "friend color overrides default title color")

    result.isBNetFriend = true
    page:UpdateResults(nil, true)
    local bnetColor = row.cells.title.color
    eq(bnetColor ~= friendColor, true, "local BNet friend uses BNet blue instead of char friend purple")
    result.isBNetFriend, result.isFriend, result.isGuildMate = nil, nil, true
    page:UpdateResults(nil, true)
    local guildColor = row.cells.title.color
    eq(guildColor ~= bnetColor and guildColor ~= friendColor, true, "guild mate uses distinct guild green")
    result.isGuildMate = nil

    function group:GetFilters() return { selectedActivities = {}, selectedGroups = {} } end
    result.activities = { { id = 11, name = "血色大教堂" }, { id = 12, name = "血色军械库" } }
    page:UpdateResults(nil, true)
    eq(row.actPairs[1].label.text, "血色大教堂", "unfiltered multi-activity shows primary only")
    eq(row.actPairs[2].label:IsShown(), false, "second activity pair stays hidden")
    eq(row.activityMore.text, "+1", "remaining activities collapse into +N")
    eq(row.activityMore:IsShown(), true, "more indicator shown for multi-activity row")

    local openedMenu, menuAction, invitedArgs
    ctx.OpenMenu = function(_, _, items, onPick) openedMenu, menuAction = items, onPick end
    local canInviteSolo = true
    function group:CanInviteResult(rec) return canInviteSolo and (rec.numMembers or 0) == 1 end
    function group:InviteResult(id, guid, leader)
        invitedArgs = { id, guid, leader }
        return true
    end
    A.UI.HideTooltip = Noop
    A.UI.ShowNotice = Noop

    local function FindMenuItem(items, value)
        for _, item in ipairs(items or {}) do
            if item.value == value then return item end
        end
    end

    result.leaderName, result.leaderKey, result.numMembers = "Jaina Proudmoore", "jaina proudmoore", 4
    page:UpdateResults(nil, true)
    page:Select(17, "RightButton", row)
    eq(FindMenuItem(openedMenu, "invite"), nil, "multi-member group omits invite action")

    result.numMembers = 1
    canInviteSolo = true
    page:UpdateResults(nil, true)
    page:Select(17, "RightButton", row)
    local inviteItem = FindMenuItem(openedMenu, "invite")
    eq(inviteItem ~= nil and inviteItem.disabled == false, true, "solo listing shows enabled invite action")
    menuAction("invite")
    eq(invitedArgs and invitedArgs[1], 17, "invite menu triggers group:InviteResult with id")
    eq(invitedArgs and invitedArgs[2], "P17", "invite menu passes partyGUID")
    eq(invitedArgs and invitedArgs[3], "Jaina Proudmoore", "invite menu passes leaderName")

    canInviteSolo = false
    page:Select(17, "RightButton", row)
    inviteItem = FindMenuItem(openedMenu, "invite")
    eq(inviteItem ~= nil and inviteItem.disabled == true, true, "solo listing disables invite without permission")

    group.isSandbox = true
    page:Select(17, "RightButton", row)
    eq(FindMenuItem(openedMenu, "invite"), nil, "sandbox omits invite action")
    group.isSandbox = nil

    local whispered = 0
    function host:ContactResult() whispered = whispered + 1; return true end
    row._hitVisible = true
    local status = app.status
    app.status = "cancelled"
    row.action.scripts.OnEnter()
    eq(row.cells.age.text, A.UI:T("whisper"))
    row.action.scripts.OnMouseDown()
    result.partyGUID = "replacement"
    row.action.scripts.OnClick(row.action, "LeftButton")
    eq(whispered, 0, "stale hover action rejected")
    result.partyGUID = "P17"
    row.action.scripts.OnMouseDown()
    row.action.scripts.OnClick(row.action, "LeftButton")
    eq(whispered, 1, "time column action contacts the selected player")
    whispered, app.status = 0, status
    row.action.scripts.OnLeave()
    local reports = 0
    function group:ReportResult() reports = reports + 1; return true end
    page:Select(17, "RightButton", row)
    result.leaderName = "Another Player"
    menuAction("advertisement")
    eq(reports, 0, "recycled rows cannot submit a report")
    result.leaderName = "Jaina Proudmoore"
    result.filterMismatch = true
    page:UpdateResults(nil, true)
    eq(row.alpha, 0.65, "live mismatch is dimmed")
    page:Select(17, "LeftButton", row)
    row._hitVisible = true
    row.scripts.OnDoubleClick(row, "LeftButton")
    eq(whispered, 1, "live mismatch still allows double-click whisper")
    result.isDelisted, result.isLychee, result.numMembers = true, true, 1
    function group:GetApplicationForGUID() return nil end
    page:UpdateResults(nil, true)
    eq(row.alpha, 0.45, "delisted row renders dimmed")
    eq(row.cells.age.text, A:T("delisted"), "delisted row displays delisted label")
    page:Select(17, "LeftButton", row)
    row._hitVisible = true
    row.scripts.OnDoubleClick(row, "LeftButton")
    eq(whispered, 1, "double-click on delisted row does nothing")
    page:Select(17, "RightButton", row)
    eq(FindMenuItem(openedMenu, "apply"), nil, "delisted row omits apply action")
    eq(FindMenuItem(openedMenu, "invite"), nil, "delisted row omits invite action")
    local whisperItem = FindMenuItem(openedMenu, "whisper")
    eq(whisperItem ~= nil and whisperItem.disabled == true, true, "delisted row disables whisper action")
    result.isDelisted, result.filterMismatch = false, nil
    page:UpdateResults(nil, true)
    eq(row.alpha, 1, "reused live row restores full alpha")
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Tooltip.lua")), env)()
    local tip = A.UI.Tooltip
    local reads, fades, closes = 0, 0, 0
    local details = { members = {} }
    function group:GetResultDetails(id)
        eq(id, 17)
        reads = reads + 1
        return details
    end
    function host:IsOpen() return true end
    function host:GetContext() return ctx end
    function host:GetGroup() return group end
    function host.overlays:Register(_, frame, options)
        self.frame, self.options = frame, options
    end
    function host.overlays:Show()
        self.frame:Show()
        self.options.reflow()
    end
    function host.overlays:Close()
        closes = closes + 1
        self.frame:Hide()
        self.options.onClose()
        return true
    end
    function A.UI:ShowTooltip(anchor, data, opts) return tip:Show(host, anchor, data, opts) end
    ctx.IsMenuOpen, ctx.C.Shadow = Noop, Noop
    ctx.Motion = { Stop = Noop, Alpha = function() fades = fades + 1 end }
    theme.tooltipGroupWidth, theme.tooltipMaxHeight = 360, 240
    env.UIParent = Widget()
    env.GetCursorPosition = function() return 10, 20 end
    widget.SetFrameStrata, widget.EnableMouse, widget.SetScrollChild, widget.EnableMouseWheel = Noop, Noop, Noop, Noop
    widget.GetRect = Noop
    widget.RegisterEvent, widget.UnregisterEvent, widget.IsVisible = Noop, Noop, widget.IsShown
    function widget:GetEffectiveScale() return 1 end
    function widget:GetWidth() return 1024 end
    function widget:GetHeight() return 768 end
    function widget:GetVerticalScroll() return self.scrollY or 0 end
    function widget:SetVerticalScroll(value) self.scrollY = value end
    function widget:GetVerticalScrollRange() return self.range or 100 end
    tip.Listing = Noop
    local player
    function tip:Player(member) player = member end
    result.rev = 1
    page:Tooltip(row, 17)
    eq(tip:IsOwned(row), true)
    eq(reads, 1)
    local track = tip.frame.scripts.OnUpdate
    tip.scroll:SetVerticalScroll(72)
    page:UpdateResults(nil, true)
    eq(reads, 1, "unchanged listing skips detail fetch")
    result.rev, details, result.leaderName = 2, { members = {} }, nil
    page:UpdateResults({ [17] = true })
    eq(tip.details, details)
    eq(reads, 2, "search details refresh even while the leader name is unavailable")
    eq(tip.leader, nil)
    eq(tip.scroll:GetVerticalScroll(), 72)
    eq(tip.frame.scripts.OnUpdate, track, "live revision preserves mouse tracking")
    local cached, member = details, { name = "Another Member" }
    tip:Pin()
    tip.member = member
    result.rev, details = 3, nil
    page:UpdateResults({ [17] = true })
    eq(tip.details, cached, "missing live detail keeps the last successful result")
    eq(reads, 3)
    eq(player, member)
    eq(tip.scroll:GetVerticalScroll(), 72)
    result.isDelisted, result.rev = true, 4
    tip.scroll.range = 40
    page:UpdateResults({ [17] = true })
    eq(tip.scroll:GetVerticalScroll(), 40, "delist clamps the previous offset")
    eq(tip.details, cached)
    eq(reads, 3, "delist skips detail fetch")
    eq(tip.member, member)
    eq(tip.pinned, true)
    eq(fades, 1)
    eq(closes, 0)
    result.partyGUID, result.isDelisted = "new-party", false
    page:UpdateResults(nil, true)
    eq(tip.details == cached, false, "reused listing ID cannot inherit another party's details")
    eq(tip.member, nil)
    eq(tip.pinned, nil)
    eq(tip.scroll:GetVerticalScroll(), 0)
    eq(closes, 1)
    tip:Hide(true)
    result.rev = 5
    page:UpdateResults({ [17] = true })
    eq(tip:IsOwned(row), false, "result updates cannot reopen a closed tooltip")
    eq(page.tooltipRow, nil)
    eq(page.tooltipID, nil)
    eq(tip.listingID, nil)
    eq(tip.partyGUID, nil)
    eq(tip.dataRev, nil)

    A.UI.Components = {
        GetRole = function(member)
            if not member then return nil end
            local r = member.assignedRole or member.role
            if r == "TANK" or r == "HEALER" or r == "DAMAGER" then return r end
        end,
    }
    A.UI.GetContext = function() return ctx end
    A.UI.productMedia = function(name) return name end
    A.UI.GetMemberBorderPath = function() return "border" end
    A.UI.SetMemberIcon = function(_, icon, member) icon._memberClass = member and (member.class or member.classFile) end
    A.UI.SetRoleIcon = function(_, icon, role)
        if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
            icon._role = role
            return true
        end
        icon._role = nil
        return false
    end
    A.UI.SetFactionIcon = function() return false end
    A.UI.SpecName = Noop
    A.UI.ClassColor = function() return 1, 1, 1, 1 end
    ctx.ResolveValue = function(_, v) return type(v) == "number" and v or 22 end
    theme.rosterRoleSize, theme.rosterCountIconSize, theme.rosterCountStride, theme.rosterCountGap = 11, 16, 42, 4
    widget.SetDrawLayer, widget.SetScale, widget.RegisterForClicks, widget.SetAllPoints = Noop, Noop, Noop, Noop
    function widget:SetDesaturated(flag) self.desaturated = flag end
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Members.lua")), env)()
    local squad = A.UI.Members:CreateRoster(Widget(), 23, 4)

    local soloTank = {
        id = 101, numMembers = 1, maxNumPlayers = 5, leaderClass = "PALADIN", leaderKey = "p1",
        LEADER_ROLE_TANK = true, LEADER_ROLE_HEALER = false, LEADER_ROLE_DAMAGER = false,
        rosterMembers = { { class = "PALADIN", assignedRole = "TANK", nameKey = "p1", isLeader = true } },
    }
    squad:Update(soloTank.rosterMembers, nil, 5, nil, "p1", 1, 101, soloTank)
    eq(squad.isParty, true, "5-man solo uses uniform 5-slot party layout")
    eq(squad.slots[1].icon:IsShown(), true, "solo class icon shown")
    eq(squad.slots[1].icon._memberClass, "PALADIN")
    eq(squad.slots[1].role:IsShown(), true, "solo class icon shows corner role badge")
    eq(squad.slots[1].role._role, "TANK")
    eq(squad.slots[2].icon:IsShown(), false)
    eq(squad.slots[2].role:IsShown(), true, "remaining party healer slot shown dimmed")
    eq(squad.slots[2].role._role, "HEALER")
    eq(squad.slots[2].role.desaturated, true, "empty party role placeholder is desaturated")
    eq(squad.slots[2].role.alpha, 0.54, "empty party role placeholder uses dim alpha")
    eq(squad.slots[5].role.alpha, 0.70, "empty damage role remains readable after slot reuse")
    eq(squad.slots[5].role:IsShown(), true, "all 5 party seats populated")

    local soloRaid = {
        id = 103, numMembers = 1, maxNumPlayers = 10, leaderClass = "PALADIN", leaderKey = "p3",
        LEADER_ROLE_TANK = false, LEADER_ROLE_HEALER = true, LEADER_ROLE_DAMAGER = false,
        rosterCounts = { TANK = 0, HEALER = 1, DAMAGER = 0, LEADER_ROLE_HEALER = true },
    }
    squad:Update(nil, soloRaid.rosterCounts, 10, nil, "p3", 1, 103, soloRaid)
    eq(squad.isParty, false, "10-man listing uses raid count layout")
    eq(squad.raidToggle:IsShown(), true, "raid toggle shown for 10-man listing")
    local function CheckRaidDisplay(showTotal)
        eq(squad.totalText:IsShown(), showTotal, "raid size is visible only in total mode")
        for i = 1, 3 do
            local count = squad.counts[i]
            eq(count.icon:IsShown(), not showTotal, "raid role icon visibility")
            eq(count.text:IsShown(), not showTotal, "raid role count visibility")
            eq(count.text.text, tostring(soloRaid.rosterCounts[count.role]), "raid role count")
        end
    end
    CheckRaidDisplay(false)
    squad.raidToggle.scripts.OnClick()
    CheckRaidDisplay(true)
    eq(squad.totalText.text, "1 / 10", "raid size includes spaces around the separator")
    squad:Update(nil, soloRaid.rosterCounts, 20, nil, "p3", 1, 103)
    eq(squad.totalText:IsShown(), true, "same listing keeps the selected display on refresh")
    eq(squad.totalText.text, "1 / 20")
    squad.raidToggle.scripts.OnClick()
    CheckRaidDisplay(false)

    local partyMembers = {
        { class = "WARRIOR", assignedRole = "TANK", nameKey = "t1", isLeader = true },
        { class = "MAGE", assignedRole = "DAMAGER", nameKey = "d1", isLeader = false },
    }
    squad:Update(partyMembers, nil, 5, nil, "t1", 2, 104, { id = 104, numMembers = 2 })
    eq(squad.slots[1].icon:IsShown(), true)
    eq(squad.slots[1].role._role, "TANK")
    eq(squad.slots[2].icon:IsShown(), true)
    eq(squad.slots[2].role._role, "DAMAGER")
    eq(squad.slots[3].icon:IsShown(), false)
    eq(squad.slots[3].role:IsShown(), true, "recycled party slot restores empty healer placeholder")
    eq(squad.slots[3].role._role, "HEALER")
    eq(squad.slots[3].role.desaturated, true, "empty party role placeholder is desaturated")
    eq(squad.slots[3].role.alpha, 0.54, "empty party role placeholder uses dim alpha")
    eq(squad.slots[5].role.alpha, 0.70, "empty damage role remains readable after slot reuse")
    eq(squad.slots[5].role:IsShown(), true, "all 5 party seats populated")

    squad:Update(partyMembers, nil, 0, nil, "t1", 2, 106)
    eq(squad.slots[2].icon:IsShown(), true, "unknown capacity keeps actual members")
    eq(squad.slots[3].role:IsShown(), false, "custom listing has no empty dungeon slots")
    squad:Update(nil, { TANK = 1, HEALER = 2, DAMAGER = 5 }, 0, nil, "t1", 8, 107)
    eq(squad.isParty, false, "reported count selects raid layout even without member details")
    squad.raidToggle.scripts.OnClick()
    eq(squad.totalText.text, "8", "unknown maximum has no denominator")
    squad:Update(partyMembers, nil, nil, nil, "t1", 2, 108)
    eq(squad.slots[3].role:IsShown(), true, "default party still shows empty dungeon slots")

    local tipSolo = {
        id = 105, rev = 1, partyGUID = "P105", categoryID = 2, numMembers = 1, maxNumPlayers = 5,
        leaderName = "Solo Priest", leaderKey = "solo priest", leaderClass = "PRIEST", leaderLevel = 60,
        LEADER_ROLE_TANK = false, LEADER_ROLE_HEALER = true, LEADER_ROLE_DAMAGER = true,
        rosterCounts = { LEADER_ROLE_TANK = true },
        activityName = "Stratholme", fullActivityName = "Stratholme", comment = "LFG",
    }
    widget.SetJustifyV, widget.GetStringHeight, widget.IsMouseOver, widget.EnableMouse = Noop, function() return 16 end, function() return false end, Noop
    ctx.C.SetFont, ctx.C.Panel = Noop, Widget
    ctx.GetLineHeight = function() return 20 end
    A.UI.Tooltip = nil
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Tooltip.lua")), env)()
    local soloTip = A.UI.Tooltip
    soloTip.frame = nil
    local soloHost = {
        IsOpen = function() return true end,
        GetContext = function() return ctx end,
        GetGroup = function() return { GetResultDetails = function() return { members = { { name = "Solo Priest", nameKey = "solo priest", class = "PRIEST", assignedRole = "NONE", level = 60, isLeader = true } } } end } end,
        overlays = {
            Register = function(self, _, f, o) self.frame, self.options = f, o end,
            Show = function(self) self.frame:Show(); self.options.reflow() end,
            Close = function(self) self.frame:Hide(); self.options.onClose(); return true end,
            HasModal = Noop,
        },
    }
    local tipAnchor = Widget()
    soloTip:Show(soloHost, tipAnchor, tipSolo, { source = "search" })
    local memberRow
    for _, r in ipairs(soloTip.rows) do
        if r:IsShown() and r.memberData then memberRow = r; break end
    end
    eq(memberRow ~= nil, true, "solo tooltip renders leader row")
    eq(memberRow.leaderIcon:IsShown(), true, "listing owner keeps crown alongside advertised roles")
    eq(memberRow.roles[1]:IsShown(), true, "solo tooltip shows first advertised role")
    eq(memberRow.roles[1]._role, "HEALER")
    eq(memberRow.roles[2]:IsShown(), true, "solo tooltip shows second advertised role")
    eq(memberRow.roles[2]._role, "DAMAGER")
    eq(memberRow.roles[3]:IsShown(), false, "solo tooltip hides unselected third role")

    local original = { name = "Other Player", nameKey = "Other Player", class = "MAGE", level = 50 }
    local roster = { original }
    function soloHost:GetGroup() return group end
    function group:GetResultDetails() return { members = roster } end
    tipSolo.rev, tipSolo.numMembers = 2, 2
    soloTip:Show(soloHost, tipAnchor, tipSolo, { source = "search" })
    for _, r in ipairs(soloTip.rows) do
        if r.memberData == original then
            eq(r.leaderIcon:IsShown(), false, "ordinary member has no crown")
            r.scripts.OnClick(r)
            break
        end
    end
    eq(soloTip.pinned, true)
    eq(soloTip.member, original)
    local whisper
    for _, button in ipairs(soloTip.controls) do
        if button:IsShown() and button.label.text == A.UI:T("whisper") then whisper = button end
    end
    eq(whisper ~= nil, true, "pinned player has a whisper action")
    roster = { { name = "Other Player", nameKey = "Other Player", class = "MAGE", level = 51 } }
    tipSolo.rev = 3
    soloTip:Show(soloHost, tipAnchor, tipSolo, { source = "search" })
    eq(soloTip.member.level, 51, "pinned detail follows refreshed player")
    roster, tipSolo.rev = { { name = "New Player", nameKey = "New Player" } }, 4
    soloTip:Show(soloHost, tipAnchor, tipSolo, { source = "search" })
    eq(soloTip.member, nil, "departed member returns to listing")
    eq(soloTip.pinned, true)
    eq(whisper:IsShown(), false)
    eq(whisper.callback, nil, "departed member has no whisper action")

    local listing = { id = 701, partyGUID = "P701", name = "|Kt18867|k", comment = "|Kt18868|k", activityName = "深穴" }
    local info = { partyGUID = "P701", name = listing.name, comment = listing.comment }
    env.C_LFGList = { GetSearchResultInfo = function(id) if id == 701 then return info end end }
    local liveTitle, liveFallback = A.Presentation.GroupTitle(listing)
    eq(liveTitle, "|Kt18868|k", "live KString comment is preserved")
    eq(liveFallback, false)
    local deadTitle, deadFallback = A.Presentation.GroupTitle({ id = 702, comment = "|Kt17874|k", fullActivityName = "Stratholme" })
    eq(deadTitle, "Stratholme", "evicted KString comment falls back to activity name instead of UNKNOWNOBJECT")
    eq(deadFallback, true)
    eq(A.Presentation.LiveComment({ comment = listing.comment }), nil, "a KString without a search ID cannot be verified")
    info.isDelisted = true
    eq(A.Presentation.GroupTitle(listing), "深穴", "delisted KStrings are discarded")
    info.isDelisted, info.partyGUID = false, "P702"
    eq(A.Presentation.GroupTitle(listing), "深穴", "a reused search ID cannot validate the previous party's KStrings")
    info.partyGUID, info.comment = "P701", "|Kt18869|k"
    eq(A.Presentation.LiveComment(listing), nil, "rotated comment is discarded")
    eq(A.Presentation.GroupTitle(listing), listing.name, "a live name replaces a rotated comment")
    info.name = "|Kt18870|k"
    eq(A.Presentation.GroupTitle(listing), "深穴", "rotated name and comment fall back to the activity")
    local opts = { source = "search", details = { members = {} } }
    soloTip:Show(soloHost, tipAnchor, listing, opts)
    eq(soloTip.rows[1].text.text, "深穴", "tooltip never renders a rotated name")
    eq(soloTip.rowCount, 1, "tooltip never restores a rotated description")
    listing.rev, listing.name, listing.comment = 2, info.name, info.comment
    soloTip:Show(soloHost, tipAnchor, listing, opts)
    eq(soloTip.rows[1].text.text, info.name, "tooltip keeps a valid listing name")
    eq(soloTip.rows[3].text.text, info.comment, "tooltip keeps a distinct live comment")
    listing.rev, listing.name = 3, nil
    soloTip:Show(soloHost, tipAnchor, listing, opts)
    eq(soloTip.rows[1].text.text, info.comment, "tooltip uses the live comment when the name is absent")
    eq(soloTip.rowCount, 2, "tooltip does not repeat the title as its description")
    env.C_LFGList = nil

    local function RectBox(l, b, w, h)
        local box = Widget()
        box._l, box._b, box._w, box._h = l, b, w, h
        function box:GetRect() return self._l, self._b, self._w, self._h end
        function box:GetWidth() return self._w end
        function box:GetHeight() return self._h end
        function box:SetSize(nw, nh) self._w, self._h = nw, nh end
        function box:SetPoint(...) self.placed = { ... } end
        return box
    end
    local savedUIParent = env.UIParent
    env.UIParent = RectBox(0, 0, 1920, 1080)
    soloHost.frame = RectBox(440, 200, 1040, 680)
    soloTip.frame = nil
    soloTip:Build(soloHost)
    function soloTip.frame:SetSize(nw, nh) self._w, self._h = nw, nh end
    function soloTip.frame:GetWidth() return self._w or 0 end
    function soloTip.frame:GetHeight() return self._h or 0 end
    function soloTip.frame:SetPoint(...) self.placed = { ... } end
    local raidRowAnchor = RectBox(680, 620, 760, 52)
    local raid17 = {}
    for idx = 1, 17 do
        raid17[idx] = { name = "Member " .. idx, nameKey = "member " .. idx, class = "MAGE", assignedRole = "DAMAGER", level = 60, isLeader = idx == 1 }
    end
    local raidListing = {
        id = 801, rev = 1, partyGUID = "P801", categoryID = 114, numMembers = 17, maxNumPlayers = 20,
        leaderName = "Member 1", leaderKey = "member 1", leaderClass = "MAGE", leaderLevel = 60,
        activityName = "Mount Hyjal", fullActivityName = "Mount Hyjal", comment = "17/20 raid",
    }
    local singleListing = {
        id = 802, rev = 1, partyGUID = "P802", categoryID = 114, numMembers = 1, maxNumPlayers = 20,
        leaderName = "Leader 1", leaderKey = "leader 1", leaderClass = "SHAMAN", leaderLevel = 60,
        activityName = "Mount Hyjal", fullActivityName = "Mount Hyjal", comment = "1/20 raid",
    }
    local raidCols = {}
    local origListing = soloTip.Listing
    function soloTip:Listing(members, compact, cols)
        raidCols[#raidCols + 1] = cols
        return origListing(self, members, compact, cols)
    end

    soloTip:Show(soloHost, raidRowAnchor, singleListing, { source = "search", details = { members = { { name = "Leader 1", nameKey = "leader 1", class = "SHAMAN", assignedRole = "HEALER", level = 60, isLeader = true } } } })
    eq(soloTip.frame.placed[4], 1488, "centered window places 1-man tooltip outside right edge")
    eq(soloTip.frame:GetWidth(), 400, "1-man tooltip keeps full group width when right space suffices")

    soloTip:Show(soloHost, raidRowAnchor, raidListing, { source = "search", details = { members = raid17 } })
    eq(soloTip.frame.placed[4], 1488, "17-man raid stays outside the same right edge instead of covering list")
    eq(soloTip.frame:GetWidth(), 424, "17-man raid adapts width to available right margin")
    eq(raidCols[#raidCols], 2, "424px outer raid tooltip keeps 2 compact columns")

    soloTip:Hide(true)
    soloHost.frame._l = 680
    soloTip:Show(soloHost, raidRowAnchor, raidListing, { source = "search", details = { members = raid17 } })
    eq(soloTip.frame:GetWidth(), 624, "window on right half gives 17-man raid full width on left")
    eq(soloTip.frame.placed[4] + soloTip.frame:GetWidth(), 672, "tooltip anchors cleanly outside left edge")

    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 336, 1248
    soloTip:Show(soloHost, raidRowAnchor, raidListing, { source = "search", details = { members = raid17 } })
    eq(soloTip.frame.placed[4], 1592, "narrow outer margin keeps raid tooltip outside right edge")
    eq(soloTip.frame:GetWidth(), 320, "raid tooltip shrinks to 320px to stay outside")
    eq(raidCols[#raidCols], 1, "320px outer raid tooltip drops cleanly to 1 column")

    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 440, 1040
    soloHost.dock = RectBox(1488, 200, 344, 680)
    soloHost.dock:Show()
    soloTip:Show(soloHost, raidRowAnchor, raidListing, { source = "search", details = { members = raid17 } })
    eq(soloTip.frame.placed[4] + soloTip.frame:GetWidth(), 432, "open right Contacts dock flips tooltip outside left edge")
    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 320, 760
    soloHost.dock._l = 1088
    local searchOpts = { source = "search", details = { members = raid17 } }
    soloTip:Show(soloHost, raidRowAnchor, raidListing, searchOpts)
    eq(soloTip.frame.placed[4] + soloTip.frame:GetWidth(), 312, "prefer the near left side even when more room exists beyond Contacts")

    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 16, 976
    soloHost.dock._l = 1000
    local nearRow = RectBox(104, 610, 850, 48)
    env.GetCursorPosition = function() return 270, 632 end
    soloTip:Show(soloHost, nearRow, raidListing, searchOpts)
    eq(soloTip.frame.placed[4], 288, "left-aligned search opens next to the pointer without crossing Contacts")
    eq(soloTip.frame.placed[5], 618, "preview starts just below the pointer")
    env.GetCursorPosition = function() return 340, 620 end
    function nearRow:IsMouseOver() return true end
    soloTip:Track()
    eq(soloTip.departureX, 340, "mouse tracking still updates the travel path to the preview")
    raidListing.rev = raidListing.rev + 1
    soloTip:Show(soloHost, nearRow, raidListing, searchOpts)
    eq(soloTip.frame.placed[4], 288, "result refresh does not chase the pointer")
    eq(soloTip.frame.placed[5], 618)

    soloTip:Hide(true)
    nearRow._b = 40
    env.GetCursorPosition = function() return 370, 60 end
    soloTip:Show(soloHost, nearRow, raidListing, searchOpts)
    eq(soloTip.frame.placed[5] - soloTip.frame:GetHeight(), 74, "flip above the cursor at the bottom")
    eq(soloTip.frame.placed[4] + soloTip.frame:GetWidth() <= 992, true, "shrink the raid preview before covering Contacts")
    soloTip:Hide(true)
    function soloTip.frame:GetEffectiveScale() return 0.8 end
    soloTip:Show(soloHost, nearRow, singleListing, { source = "search", details = { members = {} } })
    eq(math.abs(soloTip.frame.placed[4] - 480.5) < 0.001, true, "scaled preview applies the pointer offset in tooltip units")
    soloTip.frame.GetEffectiveScale = nil
    soloHost.dock:Hide()
    soloTip:Hide(true)
    soloTip:Show(soloHost, nearRow, raidListing, searchOpts)
    eq(soloTip.frame.placed[4], 1000, "closing Contacts restores normal outside placement")

    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 40, 1840
    soloTip:Show(soloHost, raidRowAnchor, raidListing, { source = "search", details = { members = raid17 } })
    eq(soloTip.frame.placed[4] + soloTip.frame:GetWidth(), 1912, "fullscreen fallback aligns to screen right edge away from title column")

    soloTip:Hide(true)
    soloHost.frame._l, soloHost.frame._w = 440, 1040
    local btnAnchor = RectBox(900, 700, 100, 32)
    soloTip:Show(soloHost, btnAnchor, { kind = "hint", title = "Hint", body = "Below button" }, { width = 268, preferBelow = true })
    eq(soloTip.frame.placed[4], 816, "preferBelow hint remains centered under button")
    eq(soloTip.frame.placed[5], 692, "preferBelow hint anchors below button")

    soloTip.Listing = origListing
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Locale.lua")), env)()
    local partial = { raid17[1], { name = "Unassigned", assignedRole = "NONE" } }
    local preview = { id = 803, rev = 1, categoryID = 114, numMembers = 2, maxNumPlayers = 20 }
    local details = { members = partial }
    soloTip:Hide(true)
    soloTip:Show(soloHost, raidRowAnchor, preview, { source = "search", details = details })
    eq(soloTip.summaryBar.roles[3].label.text, "1", "unassigned player is not a damage dealer")
    preview.rev, preview.numMembers = 2, 8
    preview.rosterCounts = { TANK = 1, HEALER = 2, DAMAGER = 5 }
    soloTip:Show(soloHost, raidRowAnchor, preview, { source = "search", details = details })
    eq(soloTip.summaryBar.count.text, A.UI:T("raidCountCapacity", 8, 20), "partial details retain raid total")
    eq(soloTip.summaryBar.roles[2].label.text, "2", "partial details use raid role counts")
    details.counts, preview.rosterCounts, preview.rev = preview.rosterCounts, nil, 3
    soloTip:Show(soloHost, raidRowAnchor, preview, { source = "search", details = details })
    eq(soloTip.summaryBar.roles[3].label.text, "5", "details counts fill a partial roster")
    preview.rev, preview.categoryID, preview.numMembers, preview.maxNumPlayers = 4, 116, 2, 0
    soloTip:Show(soloHost, raidRowAnchor, preview, { source = "search", details = { members = partial } })
    eq(soloTip.rows[2].text.text:find("/0", 1, true), nil, "unknown capacity heading omits zero denominator")
    env.UIParent = savedUIParent
end
