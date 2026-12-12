local function Noop() end

local widget = {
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
        "Platform/WorldData", "Configuration", "FindPreferences", "Core", "Presentation")
    env.CreateFrame = Widget
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    local rendered = {}
    local theme = { media = "", text = { 1, 1, 1, 1 }, muted = { 0.5, 0.5, 0.5, 1 }, dim = { 0.4, 0.4, 0.4, 1 } }
    local ctx = setmetatable({ C = Components(rendered), Theme = theme }, env.LycheeUI.Context)
    A.Appearance = { GetTableState = Noop }
    A.UI = {
        T = function(_, key) return A:T(key) end, PageText = Noop, SetRoleIcon = Noop, SetActivityIcon = Noop,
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
    function group:GetApplicationForGUID(guid) if guid == app.partyGUID then return app end end

    local host = { Element = Noop, overlays = { HasModal = Noop } }
    local page = A.UI.Pages.find(host, Widget(), ctx)
    page.group, page.category = group, 2
    page:SyncApplications()
    page:UpdateResults(nil, true)
    local row = rendered[17]
    eq(row.actPairs[1].label.text, "黑石塔上层", "Find selected activity")
    eq(row.actPairs[1].label:IsShown(), true)
    eq(row.actPairs[2].label:IsShown(), false)
    eq(row.activityMore.text, "+3", "Find other activities")
    eq(row.activityMore:IsShown(), true)
    eq(rendered.P17.actLabel.text, compact, "My Applications activity")
    eq(row.cells.title.color, table.concat(theme.muted, ","), "Find default title color")
    eq(row.cells.title.text, full, "Find default title")
    eq(rendered.P17.titleCell.text, full, "My Applications default title")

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
    function group:WhisperResult() whispered = whispered + 1; return true end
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
end
