local function Noop() end
local function True() return true end
local function One() return 1 end
local function Empty() return {} end
local function Forbidden() error("Preview attempted a live action") end

local widget = {
    GetWidth = function(self) return self.width or 1040 end, GetHeight = function(self) return self.height or 620 end, GetFrameLevel = One,
    GetAlpha = One, GetEffectiveScale = One,
    GetStringHeight = function() return 16 end, GetTextHeight = function() return 16 end,
    GetValue = One, GetVerticalScroll = One, GetVerticalScrollRange = One, IsMouseEnabled = True, IsEnabled = True,
    DoesClipChildren = Noop, UpdateScrollChildRect = Noop, RegisterEvent = Noop, UnregisterEvent = Noop, UnregisterAllEvents = Noop,
    ClearAllPoints = Noop, ClearFocus = Noop, HighlightText = Noop, Select = Noop, Update = Noop, Layout = Noop, HasFocus = Noop,
    IsDragging = Noop, IsMouseOver = Noop, RegisterForClicks = Noop, GetLeft = Noop, GetTop = Noop,
}
widget.__index = function(_, key)
    if widget[key] then return widget[key] end
    if key:match("^Set") or key:match("^Enable") then return Noop end
end
local function Widget(kind)
    return setmetatable({ kind = kind or "Frame", scripts = {}, children = {}, regions = {}, shown = true }, widget)
end
function widget:GetObjectType() return self.kind end
function widget:GetRect() return unpack(self.rect or { 0, 0, 1040, 620 }) end
function widget:GetRegions() return unpack(self.regions) end
function widget:GetChildren() return unpack(self.children) end
function widget:CreateTexture() return Widget("Texture") end
function widget:GetTexture() return self.texture end
function widget:GetAtlas() end
function widget:IsTruncated() return self.truncated end
function widget:IsVisible() return self.shown end
function widget:IsShown() return self.shown end
function widget:SetShown(shown) if shown then self:Show() else self:Hide() end end
function widget:Show() self.shown = true end
function widget:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function widget:SetScript(key, fn) self.scripts[key] = fn end
function widget:HookScript(key, fn)
    local old = self.scripts[key]
    self.scripts[key] = function(...) if old then old(...) end; fn(...) end
end
function widget:Click() self.scripts.OnClick(self) end
function widget:SetWidth(width) self.width = width end
function widget:SetHeight(height) self.height = height end
function widget:SetSize(width, height) self.width, self.height = width, height end
function widget:SetPoint(point, relative, relativePoint, x, y)
    self.lastPoint = point
    self.relativeTo = type(relative) == "table" and relative or nil
    self.relativePoint, self.x, self.y = relativePoint, x, y
    if type(relative) == "number" then self.x, self.y = relative, relativePoint end
end
function widget:SetEnabled(enabled) self.enabled = enabled end
widget.SetAvailable = widget.SetEnabled
function widget:SetPlaceholder(text) self.placeholder:SetText(text) end
function widget:SetText(text) self.text = text end
function widget:GetText() return self.text or "" end
function widget:GetStringWidth(text) return self.textWidths and self.textWidths[text or self.text] or 64 end
widget.GetUnboundedStringWidth = widget.GetStringWidth
function widget:SetRowInitializer(init) self.init = init end
function widget:Clear() self.rows, self.ids = {}, {} end
function widget:SetItems(keys, render)
    self.ids, self.rows = keys, {}
    for i, key in ipairs(keys) do
        local row = Widget("Button")
        row.title, row.meta = Widget(), Widget()
        row.alternate, row.hover = Widget(), Widget()
        if self.init then self.init(row) end
        row.key, row._hitVisible = key, true
        self.rows[i] = row
        render(row, key)
    end
end

local function Control()
    local w = Widget()
    w.icon, w.label, w.box, w.track, w.mark = Widget(), Widget(), Widget(), Widget(), Widget()
    return w
end
local function Edit()
    local w = Control()
    w.placeholder = Widget()
    return w
end
local function Button(_, text, width, fn, options)
    local w = Control()
    w:SetSize(width, options and options.height or 40)
    w.label:SetText(text)
    w:SetScript("OnClick", fn)
    return w
end
local function Host(env, A)
    local C = { Notice = Control, Button = Button, Navigation = Button, IconButton = Button, Shadow = Noop, Panel = Control,
        Check = Control, Checkbox = Control, Edit = Edit, Icon = Control, GameIcon = Control, Glyph = Control,
        Number = Edit, Choice = Control, ChoiceTrigger = Control, Slider = Control, Selection = Control,
        Field = Control, ScrollBar = Control, Element = Noop, Fill = Noop, SetFont = Noop, SetLineHeight = Noop,
        MeasureTextWidth = widget.GetStringWidth }
    function C.Text(parent, text)
        local label = Widget("FontString")
        label:SetText(text)
        parent.regions[#parent.regions + 1] = label
        return label
    end
    function C.List(_, _, _, _, _, _, options)
        local w = Widget()
        w.init = options and options.initializeRow
        w:Clear()
        return w
    end
    function C.Segmented(_, width, entries, change)
        local w = Control()
        w.buttons = {}
        for i, entry in ipairs(entries) do
            local button = Control()
            button.parent = w
            button.label:SetText(entry[2])
            button:SetScript("OnClick", function() change(entry[1]) end)
            w.buttons[i] = button
        end
        function w:SetWidth(value)
            self.width = value
            for _, button in ipairs(self.buttons) do button:SetWidth((value - 14) / #entries) end
        end
        w:SetWidth(width)
        return w
    end
    function C.TableHeader(_, definitions)
        local w, x = Widget(), 0
        w.columns, w.state = {}, {}
        for _, def in ipairs(definitions) do
            w.columns[def.key] = { x = x, width = def.width }
            x = x + def.width
        end
        return w
    end
    local rgb = { 1, 1, 1 }
    local ctx = {
        C = C, GetLineHeight = One, fontLayouts = {}, Theme = { tooltipMaxHeight = 480, tooltipGroupWidth = 340, media = "", dim = rgb, text = rgb, muted = rgb, brand = rgb, accent = rgb, good = rgb, warning = rgb, primary = rgb, outlineVariant = rgb, pageInset = 12, headerHeight = 48 },
        Motion = { StopAll = Noop, Stop = Noop, SetPresence = Noop, Presence = Noop, FinishPlacement = Noop,
            Reveal = Noop, IsRunning = True, Start = Noop, FinishRect = Noop, Alpha = Noop,
            Rect = function(_, frame, x, y, width, height)
                frame:SetSize(width, height)
                if frame.scripts.OnSizeChanged then frame.scripts.OnSizeChanged(frame, width, height) end
            end },
        Color = Noop, CloseMenu = Noop, CloseMenuFor = Noop, ClearFocus = Noop, IsHiding = Noop, IsMenuOpen = Noop,
        Hide = Noop, Resume = Noop, RoundIcon = Noop, IsReducedMotion = True,
        SetText = function(_, region, text) region:SetText(text) end,
    }
    env.C_Timer = { NewTimer = function() return { Cancel = function(self) self.cancelled = true end } end }
    env.CreateFrame = Widget
    env.C_AddOns = { GetAddOnMetadata = Noop }
    env.GetBindingKey, env.InCombatLockdown = Noop, Noop
    env.C_KeyBindings = { GetBindingContextForAction = Noop }
    env.GetBindingText = tostring
    env.RAID_CLASS_COLORS = {}
    env.UnitGetAvailableRoles = function() return true, true, true end
    A.API = { Theme = { List = Empty, GetStatus = Empty }, Floating = { Subscribe = Noop, IsAvailable = True } }
    A.Fonts = { GetScale = One, Choices = Empty }
    A.Appearance = { GetTableState = Empty, GetRailCollapsed = True, SaveRailCollapsed = Forbidden }
    A.UI = { Resize = { Stop = Noop }, Native = { ReleaseComment = Noop, ClearFocus = Noop, AcquireComment = Forbidden },
        productMedia = A.Media, Members = { NoteIcon = Widget, BindMemberMarks = One, CreateRoster = Control, CreateMarks = Control, BindGroupMarks = Noop, ClearMarks = Noop },
        GetTheme = function() return ctx.Theme end, GetContext = function() return ctx end, GetMotion = function() return ctx.Motion end, RevealPage = Noop,
        Theme = ctx.Theme, C = C, Element = Noop, controllers = {}, frame = Widget(), content = Widget(), blocker = Widget(),
        contactsButton = Widget(), contactsDot = Widget(), drag = { Stop = Noop }, brandMotion = { Play = Noop, Stop = Noop } }
    local host = A.UI
    host.frame:Hide()
    for _, file in ipairs({ "Locale", "Components", "OverlayHost", "Tooltip", "Host", "Contacts", "AutoWhisper", "Find/ActivityPicker",
        "Find/FilterDrawer", "Find/Page", "Create/PresetsDrawer", "Create/Whispers", "Create/Page", "Notes/Page", "Settings/Page" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. file .. ".lua")), env)()
    end
    host.ClampPosition, host.RefreshWindowSize, host.UpdateNavigation = Noop, Noop, Noop
    host.SetMemberIcon, host.SetRoleIcon, host.SetActivityIcon, host.SetClassIcon = Noop, Noop, Noop, Noop
    host.overlays = host.OverlayHost:New(host.frame, ctx)
    env.UIParent, env.GetCursorPosition = Widget(), One
    return host
end

local function Providers(eq, sandbox)
    local g = sandbox:New()
    eq(g.isSandbox, true)
    eq(g.notes.isSandbox, true)
    eq(#g:GetResultsView().rows, 8)
    for _, row in ipairs(g.view.rows) do eq(row.categoryID, 2) end
    eq(g.view.modeTotal, 8)
    eq(#g:GetFavorites(), 2)
    eq(#g:GetCreationPresets(), 2)
    eq(#g:GetContactsView("all").keys, 5)
    eq(#g:GetContactsView("unread").keys, 2)
    eq(#g:GetContactsView("applications").keys, 3)
    eq(g:GetActiveApplicationCount(), 2)
    local first = g.view.rows[1]
    eq(g:ApplyToResult(first.id, first.partyGUID, first.leaderName), true)
    eq(g:GetActiveApplicationCount(), 3)
    eq(g:CancelApplication(first.partyGUID), true)
    eq(g:CanAcceptInvite(g.results[4].partyGUID), true)
    eq(g:AcceptApplicationInvite(g.results[4].partyGUID), true)
    eq(g:ReplyContact(g.invitedKey, "ok"), true)
    eq(g:GetContact(g.invitedKey).lastText, "ok")
    g:SetFilters({ intent = "lychee" })
    eq(#g.view.rows, 5)
    for _, row in ipairs(g.view.rows) do eq(row.isLychee, true) end
    g:SetFilters({ intent = "solo" })
    eq(#g.view.rows, 9)
    local classes = {}
    for _, row in ipairs(g.view.rows) do
        eq(classes[row.leaderClass], nil)
        classes[row.leaderClass] = true
    end
    eq(g:CanInviteResult(g.view.rows[1]), true)
    eq(g:CanInviteResult(g.view.rows[2]), false)
    g:SetFilters({ soloRole = { TANK = true } })
    eq(#g.view.rows, 3)
    eq(g.view.modeTotal, 9)
    g:SetFilters({ includedClasses = { DRUID = true } })
    eq(#g.view.rows, 1)
    g:SetFilters({ intent = "team", includedClasses = {}, selectedActivities = { [902] = true } })
    eq(#g.view.rows, 2)
    g:SetFilters({ onlySelectedDungeons = true })
    eq(#g.view.rows, 1)
    local notes = g.notes
    eq(#notes:List(), 6)
    local saved = notes:Save({ nameKey = "River Spring" }, { classFile = "DRUID", note = "Tank" })
    eq(notes:Find("River Spring"), saved)
    notes:Save(saved.key, { note = "Healer" })
    eq(#notes:List({ query = "Healer" }), 1)
    eq(notes:Remove(saved.key), true)
    eq(notes:Find(saved.key), nil)
    local inbox = sandbox:New({ create = "active_whispers" })
    local n, unread = inbox:GetWhisperCount()
    eq(n, 4)
    eq(unread, 2)
    local key = inbox:GetIncomingView("HEALER").keys[1]
    eq(inbox:MarkWhispersRead(key), true)
    eq(inbox:ReplyWhisper(key, "Ready"), true)
    eq(inbox:InviteWhisper(key), true)
    eq(inbox:DismissWhisper(key), true)
    inbox:ClearWhispers()
    eq(inbox:GetWhisperCount(), 0)
    local apps = sandbox:New({ create = "active_applicants" })
    eq(#apps:GetApplicants(), 4)
    eq(apps:GetIncomingView().uninvited, 3)
    eq(#apps:GetIncomingView(nil, true).keys, 3)
    eq(#apps:GetIncomingView({ TANK = true }, true).keys, 1)
    eq(apps:InviteApplicant(apps.applicants[1].key), true)
    eq(apps:GetIncomingView().uninvited, 2)
    eq(apps:RemoveListing(), true)
    eq(apps:GetIncomingView().total, 0)
    eq(sandbox:New({ create = "draft_member" }):Publish({}), false)
end

local function Slash(eq, fixture, installed)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Configuration")
    env.CreateFrame, env.SlashCmdList = Widget, {}
    local loaded, delegated
    env.C_AddOns = {
        GetAddOnInfo = function(name) if installed and name == "LycheeGroupForever_Test" then return name end end,
        LoadAddOn = function(name)
            loaded = name
            A.TestSuite = { RunSlash = function(_, rest) delegated = rest end }
            return true
        end,
    }
    A.Print = Noop
    load("Entrypoints")
    eq(loaded, nil)
    env.SlashCmdList.LYCHEEGROUPFOREVER("test find_solo")
    eq(loaded, installed and "LycheeGroupForever_Test" or nil)
    eq(delegated, installed and "find_solo" or nil)
end

local function RoleFilter(eq, page, ctx)
    local bar, tabs = page.intentBar, page.intentSolo.parent
    local solo, team
    for _, label in ipairs({ bar:GetRegions() }) do
        if label:GetText() == "Role filter" then solo = label end
        if label:GetText() == "Your role" then team = label end
    end
    eq(bar:GetHeight(), 44)
    eq(solo ~= nil, true, "the role filter label belongs to the intent bar")
    eq(solo.lastPoint, "RIGHT")
    eq(solo.relativePoint, "LEFT")
    eq(solo.x, -8)
    eq(solo.y, 0)
    local roles = solo.relativeTo
    eq(roles.buttons[1].label:GetText(), "Any")
    local template, lychee = roles.relativeTo, page.intentLychee
    lychee.label.textWidths = { ["Lychee Premade"] = 120, Lychee = 52 }
    local function CheckWidth(width)
        page:Reflow(width, 600)
        eq(solo:IsShown(), true)
        eq(team:IsShown(), false)
        local templateLeft = width - 208 - 16 - 48 + template.x - template:GetWidth()
        local labelLeft = templateLeft + roles.x - roles:GetWidth() + solo.x - solo:GetStringWidth()
        eq(tabs.x + tabs:GetWidth() + 8 <= labelLeft, true, "role filter clears the tabs at width " .. width)
        eq(lychee.label:GetStringWidth() <= lychee:GetWidth(), true, "last tab text fits at width " .. width)
        eq(roles.buttons[1].label:GetWidth() >= 39, true, "Any fits at the largest font size")
    end
    for _, width in ipairs({ 820, 891, 892, 1040 }) do CheckWidth(width) end
    ctx.fontScale = 1.2
    CheckWidth(1120)
    eq(lychee.icon:IsShown(), true, "tab icons remain visible at 120% font scale when space permits")
    ctx.fontScale = 1.3
    solo.textWidths = { ["Role filter"] = 101 }
    lychee.label.textWidths.Lychee = 69
    CheckWidth(894)
    ctx.fontScale, solo.textWidths, lychee.label.textWidths = 1, nil, nil
    CheckWidth(1040)
    eq(lychee.label:GetText(), "Lychee Premade", "the full title returns when it fits")
    page.intentTeam:Click()
    eq(solo:IsShown(), false)
    eq(team:IsShown(), true)
    page.intentLychee:Click()
    eq(solo:IsShown(), false)
    eq(team:IsShown(), false)
    page.intentSolo:Click()
    eq(solo:IsShown(), true)
    eq(team:IsShown(), false)
end

local function Geometry(eq, suite, host)
    local first, second, row = Widget("Button"), Widget("Button"), Widget("Button")
    first.rect, second.rect, row.rect = { 0, 0, 30, 30 }, { 28, 28, 30, 30 }, { 1000, 100, 45, 30 }
    row._hitVisible = true
    for _, w in ipairs({ first, row }) do
        local label = Widget("FontString")
        label.rect, label.text, label.truncated = { w.rect[1], w.rect[2], 26, 20 }, "Repeated", true
        w.regions[1] = label
    end
    local iconButton, icon = Widget("Button"), Widget("Texture")
    iconButton.rect, icon.texture = { 60, 60, 20, 20 }, 625999
    iconButton.regions[1] = icon
    local hidden = Widget("Button")
    hidden:Hide()
    host.frame.children = { first, second, row, iconButton, hidden }
    local menu = Widget()
    menu.rect = { 1100, 0, 30, 30 }
    host:GetContext().menu = menu
    host.frame.children[6] = menu
    local report = suite:AuditCurrentState()
    eq(#report.truncated, 2)
    eq(report.truncated[1].isControlLabel, true)
    eq(report.truncated[2].isListCell, true)
    eq(#report.clipped, 1)
    eq(#report.overlaps, 1)
    eq(report.overlaps[1].width, 2)
    eq(#report.blankControls, 1)
    eq(#report.visibleTexts, 1)
    eq(report.visibleTexts[1], "Repeated")
    host.frame.children, host:GetContext().menu = {}, nil
end

return function(eq, fixture)
    Slash(eq, fixture, false)
    Slash(eq, fixture, true)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat", "Platform/Identity",
        "Platform/WorldData", "Configuration", "FindPreferences", "Core", "ActivityLabels", "Presentation")
    env.GetTime, env.time, env.date = os.clock, os.time, os.date
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end; return t end
    env.C_PartyInfo, env.C_LFGList, env.C_ChatInfo = { InviteUnit = Forbidden }, {}, { SendChatMessage = Forbidden }
    A.GetLocale = function() return "enUS" end
    A.SetSetting, A.Platform.Compat.SendTell = Forbidden, Forbidden
    local blocked, private = {}, {}
    A.BlockedLeaders = blocked
    for _, name in ipairs({ "Sandbox", "States", "Harness" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_Test/" .. name .. ".lua")), env)("LycheeGroupForever_Test", private)
    end
    Providers(eq, private.Sandbox)
    local host, suite = Host(env, A), A.TestSuite
    local realGroup, realNotes = { Subscribe = Forbidden }, {}
    A.Registry:RegisterService("group", realGroup)
    A.Registry:RegisterService("notes", realNotes)
    local states, ids = suite:GetStates(), {}
    eq(#states, 36)
    for _, state in ipairs(states) do
        eq(ids[state.id], nil, state.id)
        ids[state.id] = true
        local ok, err = suite:Open(state.id, { headless = true })
        assert(ok, state.id .. " " .. tostring(err))
        eq(host.noticeTimer, nil)
        local audit = suite:AuditCurrentState()
        eq(audit.stateId, state.id)
        eq(host:GetGroup().isSandbox, true)
        eq(A.BlockedLeaders == blocked, state.id ~= "settings_blocked")
        eq(host.dockWidth ~= nil, state.group == "contacts")
        local page = host.current.controller
        if state.id == "find_solo" then
            RoleFilter(eq, page, host:GetContext())
        elseif state.id == "find_apply_modal" then
            page:EnsureApplyDialog():Confirm()
            eq(host.dock.tab, "applications")
            eq(host:GetGroup():GetActiveApplicationCount(), 3)
        elseif state.id == "find_team_empty" or state.id == "find_solo_empty" then eq(page.visible, 0)
        elseif state.id == "find_tooltip_solo" or state.id == "find_tooltip_lychee" then
            eq(host.Tooltip.pinned, true)
            eq(host.Tooltip.frame.scripts.OnUpdate, nil)
        elseif state.id == "contacts_empty" then eq(#host.dock.view.keys, 0)
        elseif state.id == "create_draft_party" then
            eq(page.rolePollButton:IsShown(), true)
            eq(page.rosterRoleWarn:IsShown(), true)
            eq(page.readOnly, false)
            eq(page.submitButton.enabled, true)
        elseif state.id == "create_draft_member" then
            eq(page.rolePollButton:IsShown(), false)
            eq(page.readOnly, true)
            eq(page.submitButton.enabled, false)
            eq(page.rosterRoleWarn:IsShown(), true)
        elseif state.id == "notes_new" or state.id == "notes_empty" then
            eq(page.key, nil)
            if state.id == "notes_empty" then eq(#page.list.ids, 0) end
            eq(page.readTarget:IsShown(), true, "the target action remains visible in preview")
            eq(page.readTarget.enabled, false, "the sandbox cannot read a live target")
        elseif state.id == "host_sidebar_collapsed" then eq(page.collapsed, true) end
    end
    Geometry(eq, suite, host)
    eq(suite.bar, nil)
    eq(suite:ShowState("unknown"), false)
    eq(suite:RunSlash("next"), true)
    eq(suite.stateId, "find_team")
    eq(suite:RunSlash("prev"), true)
    eq(suite.stateId, "host_sidebar_collapsed")
    eq(suite:RunSlash("settings_blocked"), true)
    eq(suite.bar:IsShown(), true)
    eq(suite:Close(), true)
    eq(suite:Close(), true)
    eq(suite.bar:IsShown(), false)
    eq(host:IsOpen(), false)
    eq(host.sandboxGroup, nil)
    eq(host.sandboxNotes, nil)
    eq(host.contactProvider, nil)
    eq(host:GetGroup(), realGroup)
    eq(host:GetNotes(), realNotes)
    eq(host.controllers.find.controller.collapsed, true)
    eq(suite:RunSlash(""), true)
    eq(suite.stateId, "find_team")
    eq(suite:RunSlash(""), true)
    eq(host:IsOpen(), false)
    eq(host:GetGroup(), realGroup)
    A.GetLocale = function() return "zhCN" end
    eq(suite:Open("find_team", { headless = true }), true)
    eq(host:GetGroup().view.rows[1].leaderName, "苏野 星河")
    eq(suite:ShowState("contacts_all"), true)
    local contacts = host.dock.view.byKey
    for name, class in pairs({ ["霜叶 寒江"] = "MAGE", ["清风 拂柳"] = "PRIEST", ["暮雪 青衫"] = "HUNTER",
        ["赤焰 狂澜"] = "WARLOCK", ["月影 灵歌"] = "DRUID" }) do
        local item = contacts[name]
        eq(item.thread.classFile, class, name)
        if item.application then eq(item.application.leaderClass, class, name) end
    end
    eq(suite:ShowState("create_draft_member"), true)
    eq(host.current.controller.rosterRoleWarn:GetText(), "1 人未设职责，发布按输出显示")
    eq(suite:ShowState("notes_empty"), true)
    local notes = host.current.controller
    eq(notes.empty:GetText(), "暂无笔记")
    eq(notes.nameLabel:GetText(), "玩家")
    eq(notes.name.placeholder:GetText(), "名字 姓氏")
    eq(notes.status:GetText(), "")
    notes.name.box:SetText("苏野 星河")
    notes.note.box:SetText("准时")
    notes:Save()
    eq(notes.heading:GetText(), "苏野 星河")
    eq(notes.details:GetText():match("^更新于 %d%d%d%d%-%d%d%-%d%d$") ~= nil, true)
    eq(notes.status:GetText(), "笔记已保存。")
    eq(notes.note.relativeTo, notes.status, "a save message has space below the note")
    notes:Edit(nil, true)
    eq(notes.status:GetText(), "")
    eq(notes.note.relativeTo, nil, "a fresh note releases the status space")
    env.GetBindingKey = function() return ";" end
    eq(suite:ShowState("settings_general"), true)
    local general = host.current.controller.panel.rows
    eq(general[1].label.lastPoint, "LEFT", "a single-line label is vertically centered")
    eq(general[2].label.lastPoint, "TOPLEFT", "the binding label leaves room for its current key")
    eq(general[2].help:GetText(), "当前按键：[ ; ]")
    eq(general[3].label.lastPoint, "LEFT")
    local settings, binding = host.current.controller, general[2]
    local change, cancel = binding.control, binding.cancel
    eq(change.lastPoint, "RIGHT", "the binding actions share the row center")
    eq(change.x, -16)
    eq(change.y, 0)
    eq(cancel:IsShown(), true)
    eq(cancel.lastPoint, "RIGHT")
    eq(cancel.relativeTo, change)
    eq(cancel.relativePoint, "LEFT")
    eq(cancel.x, -8)
    eq(cancel.y, 0)
    eq(cancel:GetHeight(), change:GetHeight())
    change.label.textWidths = { ["修改按键"] = 88.5, ["覆盖按键"] = 96 }
    cancel.label.textWidths = { ["解除绑定"] = 84.5 }
    settings:Reflow(680, 540)
    eq(change:GetWidth(), 121)
    eq(cancel:GetWidth(), 113)
    eq(binding.label:GetWidth(), binding.help:GetWidth())
    eq(binding.label.x + binding.label:GetWidth() + 8 < binding:GetWidth() - 16 - change:GetWidth() - 8 - cancel:GetWidth(),
        true, "the text clears both binding actions at minimum width")
    env.GetBindingAction, env.GetBindingName = function() return "JUMP" end, tostring
    settings:ApplyBinding("SPACE")
    eq(change.label:GetText(), "覆盖按键")
    eq(change:GetWidth(), 128)
    eq(cancel.label:GetText(), "取消")
    cancel:Click()
    eq(change.label:GetText(), "修改按键")
    env.GetBindingKey = Noop
    settings:Sync()
    eq(cancel:IsShown(), false)
    eq(change:GetWidth(), math.floor(binding:GetWidth() * .38), "unbound control recovers full action width")
    eq(suite:ShowState("settings_blocked"), true)
    eq(A.BlockedLeaders:Count(), 3)
    eq(host.current.controller.panel.search.placeholder:GetText(), "搜索队长")
    eq(host.current.controller.panel.addInput.placeholder:GetText(), "名字 姓氏（空格分隔）")
    local blockPanel = host.current.controller.panel
    blockPanel.modes.buttons[2]:Click()
    eq(blockPanel.addInput.placeholder:GetText(), "输入一个关键词，例如：超级效率")
    eq(blockPanel.search.placeholder:GetText(), "搜索关键词")
    blockPanel.modes.buttons[1]:Click()
    eq(blockPanel.search.placeholder:GetText(), "搜索队长")
    local theme = { id = "lycheegroupforever.default" }
    A.API.Theme.List = function() return { theme } end
    A.API.Theme.GetStatus = function() return { selected = theme.id } end
    eq(suite:ShowState("settings_transfer"), true)
    local transfer = host.current.controller.panel.rows
    eq(transfer[1].help:GetText(), "导入后自动切换，需重载界面")
    eq(transfer[2].help:GetText(), "当前主题 · 默认深色")
    local metadata = { Version = "1.2.1", Author = "FollenFang" }
    env.C_AddOns.GetAddOnMetadata = function(_, key) return metadata[key] end
    eq(suite:ShowState("settings_about"), true)
    local about = host.current.controller.panel.rows[1]
    eq(about.label:GetText(), "荔枝组队")
    eq(about.meta:GetText(), "版本 1.2.1 · FollenFang")
    eq(about.help:GetText(), "无限服 (16001) · /lgf")
    eq(suite:ShowState("settings_credits"), true)
    local rows = host.current.controller.panel.rows
    eq(#rows, 2)
    eq(rows[1].label:GetText(), "@露露缇娅")
    eq(rows[2].label:GetText(), "@灵魂复苏")
    for _, row in ipairs(rows) do
        eq(row.section, nil)
        eq(row.links[1].label:IsShown(), true)
        eq(row.links[1].label:GetText(), "哔哩哔哩")
        eq(row.links[2].label:IsShown(), true)
        eq(row.links[2].label:GetText(), "抖音")
    end
    rows[1].links[1]:Click()
    eq(rows[1].copy.edit.box:GetText(), "https://space.bilibili.com/455259")
    rows[2].links[2]:Click()
    eq(rows[2].copy.edit.box:GetText(), "https://v.douyin.com/UD4dIzYrhao/")
    eq(host:Hide(), true)
    host:FinishHide()
    eq(host:GetGroup(), realGroup)
    eq(A.BlockedLeaders, blocked)
    eq(env.LycheeGroupForeverDB, nil)
    eq(env.LycheeGroupForeverPrefsDB, nil)
end
