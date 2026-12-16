local function Noop() end
local function True() return true end
local function One() return 1 end
local function Empty() return {} end
local function Forbidden() error("Preview attempted a live action") end

local widget = {
    GetWidth = function() return 1040 end, GetHeight = function() return 620 end, GetFrameLevel = One,
    GetAlpha = One, GetEffectiveScale = One, GetStringWidth = function() return 64 end,
    GetStringHeight = function() return 16 end, GetTextHeight = function() return 16 end,
    GetValue = One, GetVerticalScroll = One, GetVerticalScrollRange = One, IsMouseEnabled = True, IsEnabled = True,
    DoesClipChildren = Noop, RegisterEvent = Noop, UnregisterEvent = Noop, UnregisterAllEvents = Noop,
    ClearAllPoints = Noop, ClearFocus = Noop, Select = Noop, Update = Noop, Layout = Noop, HasFocus = Noop,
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
function widget:SetText(text) self.text = text end
function widget:GetText() return self.text or "" end
function widget:SetRowInitializer(init) self.init = init end
function widget:Clear() self.rows, self.ids = {}, {} end
function widget:SetItems(keys, render)
    self.ids, self.rows = keys, {}
    for i, key in ipairs(keys) do
        local row = Widget("Button")
        row.title, row.meta = Widget(), Widget()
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
local function Button(_, _, _, fn)
    local w = Control()
    w:SetScript("OnClick", fn)
    return w
end
local function Host(env, A)
    local C = { Notice = Control, Text = Control, Button = Button, Navigation = Button, IconButton = Button, Shadow = Noop, Panel = Control,
        Check = Control, Checkbox = Control, Edit = Control, Icon = Control, GameIcon = Control, Glyph = Control,
        Number = Control, Choice = Control, ChoiceTrigger = Control, Slider = Control, Selection = Control,
        Field = Control, ScrollBar = Control, Element = Noop, Fill = Noop, SetFont = Noop, SetLineHeight = Noop,
        MeasureTextWidth = widget.GetStringWidth }
    function C.List(_, _, _, _, _, _, options)
        local w = Widget()
        w.init = options and options.initializeRow
        w:Clear()
        return w
    end
    function C.Segmented(_, _, entries)
        local w = Control()
        w.buttons = {}
        for i in ipairs(entries) do w.buttons[i] = Control() end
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
            Reveal = Noop, Spin = Noop, Rect = Noop, FinishRect = Noop, Alpha = Noop },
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
        productMedia = A.Media, Members = { BindMemberMarks = One, CreateRoster = Control, CreateMarks = Control, BindGroupMarks = Noop, ClearMarks = Noop },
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
    eq(#g:GetResultsView().rows, 10)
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
    eq(#g.view.rows, 6)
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
    eq(#apps:GetIncomingView({ TANK = true }, true).keys, 1)
    eq(apps:InviteApplicant(apps.applicants[1].key), true)
    eq(apps:GetIncomingView().uninvited, 1)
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
        if state.id == "find_apply_modal" then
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
        elseif state.id == "create_draft_member" then eq(page.rolePollButton:IsShown(), false)
        elseif state.id == "notes_new" then eq(page.key, nil)
        elseif state.id == "notes_empty" then eq(#page.list.ids, 0)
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
    eq(suite:ShowState("settings_blocked"), true)
    eq(A.BlockedLeaders:Count(), 3)
    eq(host:Hide(), true)
    host:FinishHide()
    eq(host:GetGroup(), realGroup)
    eq(A.BlockedLeaders, blocked)
    eq(env.LycheeGroupForeverDB, nil)
    eq(env.LycheeGroupForeverPrefsDB, nil)
end
