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
        SetLineHeight = Noop, InvalidateLayout = Noop, MeasureTextWidth = widget.GetStringWidth,
    }
    function C.Segmented() local w = Widget(); w.buttons = { Widget(), Widget(), Widget() }; return w end
    function C.TableHeader(_, definitions)
        local header, x = Widget(), 0
        header.columns = {}
        for _, column in ipairs(definitions) do
            header.columns[column.key] = { x = x, width = column.width }
            x = x + column.width
        end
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
    local syncing = true
    function group:IsResultsSyncing() return syncing end
    page.visible, page.total = 0, 0
    page:UpdateStatus()
    eq(emptyLabel.text, A:T("searching"), "done with pending initial flush shows searching instead of noListings")
    eq(emptyLabel:IsShown(), true)
    eq(page.list:IsShown(), false)
    syncing = false
    page:UpdateStatus()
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

    group.isGuideSandbox = true
    page:Select(17, "RightButton", row)
    eq(FindMenuItem(openedMenu, "invite"), nil, "guide sandbox omits invite action")
    group.isGuideSandbox = nil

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
    widget.CreateTexture, widget.SetColorTexture, widget.GetRect = Widget, Noop, Noop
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
        rosterMembers = { { class = "PALADIN", assignedRole = "NONE", nameKey = "p1", isLeader = true } },
    }
    squad:Update(soloTank.rosterMembers, nil, 5, nil, "p1", 1, 101, soloTank)
    eq(squad.isParty, true, "5-man solo uses slot layout")
    eq(squad.slots[1].icon:IsShown(), true, "solo class icon shown")
    eq(squad.slots[1].icon._memberClass, "PALADIN")
    eq(squad.slots[1].role:IsShown(), false, "solo class icon has no corner role badge")
    eq(squad.slots[1].leader:IsShown(), false, "solo player hides leader crown")
    eq(squad.slots[2].icon:IsShown(), false)
    eq(squad.slots[2].role:IsShown(), true, "solo advertised tank shown in slot 2")
    eq(squad.slots[2].role._role, "TANK")
    eq(squad.slots[2].role.desaturated, false, "solo role icon is full color")
    eq(squad.slots[2].role.alpha, 1, "solo role icon is full alpha")
    eq(squad.slots[3].role:IsShown(), false, "unused solo slot 3 hidden")
    eq(squad.slots[4].role:IsShown(), false, "unused solo slot 4 hidden")
    eq(squad.slots[5].role:IsShown(), false, "unused solo slot 5 hidden")

    local soloDual = {
        id = 102, numMembers = 1, maxNumPlayers = 5, leaderClass = "PRIEST", leaderKey = "p2",
        LEADER_ROLE_TANK = false, LEADER_ROLE_HEALER = true, LEADER_ROLE_DAMAGER = true,
        rosterMembers = { { class = "PRIEST", assignedRole = "NONE", nameKey = "p2", isLeader = true } },
    }
    squad:Update(soloDual.rosterMembers, nil, 5, nil, "p2", 1, 102, soloDual)
    eq(squad.slots[2].role:IsShown(), true)
    eq(squad.slots[2].role._role, "HEALER", "solo dual-role shows healer")
    eq(squad.slots[3].role:IsShown(), true)
    eq(squad.slots[3].role._role, "DAMAGER", "solo dual-role shows damager")
    eq(squad.slots[4].role:IsShown(), false)

    local soloRaid = {
        id = 103, numMembers = 1, maxNumPlayers = 10, leaderClass = "PALADIN", leaderKey = "p3",
        LEADER_ROLE_TANK = false, LEADER_ROLE_HEALER = true, LEADER_ROLE_DAMAGER = false,
        rosterCounts = { TANK = 0, HEALER = 0, DAMAGER = 1, LEADER_ROLE_HEALER = true },
    }
    squad:Update(nil, soloRaid.rosterCounts, 10, nil, "p3", 1, 103, soloRaid)
    eq(squad.isParty, true, "10-man solo renders solo icon + role instead of raid counts")
    eq(squad.counts[1].icon:IsShown(), false, "raid counts hidden for solo")
    eq(squad.raidToggle:IsShown(), false, "raid toggle hidden for solo")
    eq(squad.slots[1].icon:IsShown(), true)
    eq(squad.slots[1].icon._memberClass, "PALADIN")
    eq(squad.slots[2].role:IsShown(), true)
    eq(squad.slots[2].role._role, "HEALER", "10-man solo healer shows healer instead of 0/0/1 dps")
    eq(squad.slots[2].role.desaturated, false)
    eq(squad.slots[3].role:IsShown(), false)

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
    eq(squad.slots[3].role.alpha, 0.34, "empty party role placeholder uses dim alpha")
    eq(squad.slots[5].role:IsShown(), true, "all 5 party seats populated")

    local tipSolo = {
        id = 105, rev = 1, partyGUID = "P105", categoryID = 2, numMembers = 1, maxNumPlayers = 5,
        leaderName = "Solo Priest", leaderKey = "solo priest", leaderClass = "PRIEST", leaderLevel = 60,
        LEADER_ROLE_TANK = false, LEADER_ROLE_HEALER = true, LEADER_ROLE_DAMAGER = true,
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
    eq(memberRow.leaderIcon:IsShown(), false, "solo tooltip hides leader crown")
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
        if r.memberData == original then r.scripts.OnClick(r); break end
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

    local liveSet = { [701] = true }
    env.C_LFGList = { GetSearchResultInfo = function(id) return liveSet[id] and { id = id } or nil end }
    local liveTitle, liveFallback = A.Presentation.GroupTitle({ id = 701, comment = "|Kt18868|k", fullActivityName = "Stratholme" })
    eq(liveTitle, "|Kt18868|k", "live KString comment is preserved")
    eq(liveFallback, false)
    local deadTitle, deadFallback = A.Presentation.GroupTitle({ id = 702, comment = "|Kt17874|k", fullActivityName = "Stratholme" })
    eq(deadTitle, "Stratholme", "evicted KString comment falls back to activity name instead of UNKNOWNOBJECT")
    eq(deadFallback, true)
    env.C_LFGList = nil
end
