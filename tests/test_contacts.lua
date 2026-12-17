return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences", "Core", "Presentation")
    local host = {}
    A.UI = host
    A.Loader = { MarkReady = function() return true end }
    A.locale = "zhCN"
    for _, name in ipairs({ "Locale", "Theme", "Components", "Host", "OverlayHost", "Contacts" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. name .. ".lua")), env)()
    end
    local order, menu, modal = "", true, true
    host.overlays = host.OverlayHost:New({}, {})
    function host.overlays:HasModal() return modal end
    function host.overlays:CloseTop()
        if modal then modal = false; order = order .. "modal"; return true end
    end
    function host:GetContext() return { IsMenuOpen = function() return menu end } end
    function host:CloseMenu() menu = false; order = order .. "menu" end
    function host:Hide() order = order .. "host" end
    function host:RefreshWindowSize() end
    host.dockWidth = 352
    host.dock = { Close = function() order = order .. "dock" end }
    host.contactProvider = { Detach = function(_, owner) eq(owner, host.dock) end }
    for i = 1, 4 do host:HandleEscape() end
    eq(order, "modalmenudockhost")
    eq(host.dockWidth, nil)

    local function Noop() end
    local methods = {
        ClearAllPoints = Noop, SetColor = Noop, SetColorTexture = Noop,
        GetUnboundedStringWidth = function(self) return #(self.text or "") * 6 end,
        SetJustifyH = Noop, SetMaxBytes = Noop, SetFocus = Noop, ClearFocus = Noop,
        EnableMouse = Noop, HookScript = Noop, SetValue = Noop,
        Clear = Noop, GetHeight = function(self) return self.height or 600 end,
    }
    methods.GetStringWidth = methods.GetUnboundedStringWidth
    function methods:SetStyle(style) self.style = style end
    function methods:SetMaxLines(value) self.maxLines = value end
    function methods:SetWordWrap(value) self.wrap = value end
    function methods:SetNonSpaceWrap(value) self.wrapLongWords = value end
    function methods:GetStringHeight()
        local lines = self.wrap and self.width and math.ceil(self:GetStringWidth() / self.width) or 1
        return math.min(self.maxLines or lines, lines) * (self.lineHeight or 16)
    end
    function methods:SetScrollChild(child) self.child = child end
    function methods:EnableMouseWheel(value) self.wheel = value end
    function methods:UpdateScrollChildRect() self.range = math.max(0, self.child.height - self.height) end
    function methods:GetVerticalScrollRange() return self.range or 0 end
    function methods:GetVerticalScroll() return self.offset or 0 end
    function methods:SetVerticalScroll(value) self.offset = value end
    function methods:SetWidth(width) self.width = width end
    function methods:SetHeight(height) self.height = height end
    function methods:SetSize(width, height) self.width, self.height = width, height end
    function methods:SetInset(inset) self.inset = inset end
    function methods:SetPoint(...) self.anchor = { ... } end
    function methods:SetViewport(height) self.viewport = height end
    function methods:SetScript(name, fn) self[name] = fn end
    function methods:SetText(value) self.text = value end
    function methods:SetTextColor(r, g, b) self.r, self.g, self.b = r, g, b end
    function methods:GetText() return self.text end
    function methods:Show() self.shown = true end
    function methods:Hide() self.shown = false end
    function methods:SetShown(value) self.shown = value end
    local function Widget() return setmetatable({}, { __index = methods }) end
    methods.CreateTexture = Widget
    function methods:SetRowInitializer(fn) self.init = fn end
    function methods:SetItems(keys, render)
        for index, key in ipairs(keys) do
            local row = self.rows[index]
            if not row then
                row = Widget()
                row.title, row.meta = Widget(), Widget()
                row.alternate, row.hover = Widget(), Widget()
                self.init(row)
                self.rows[index] = row
            end
            render(row, key)
        end
    end
    local input, tabs, buttons, lists = nil, nil, {}, {}
    local function Button(_, name, width, click, style)
        local button = Widget()
        button.label, button.click, button.style, button.width = Widget(), click, style, width
        if name then buttons[name] = button end
        return button
    end
    local C = { Button = Button, IconButton = Button, Panel = Widget, Shadow = Noop }
    local labels = {}
    function C.Text()
        local label = Widget()
        labels[#labels + 1] = label
        return label
    end
    function C.List(parent, _, _, rowHeight)
        lists[parent] = Widget()
        lists[parent].rowHeight = rowHeight
        lists[parent].rows = {}
        return lists[parent]
    end
    function C.Edit(_, width)
        local w = Widget()
        input = Widget()
        w.box, w.placeholder = input, Widget()
        function w:GetWidth() return width end
        function w:SetPlaceholder(value) self.placeholder:SetText(value); input.hint = value end
        return w
    end
    function C.Segmented(_, _, _, change)
        tabs = Widget()
        tabs.buttons, tabs.change = { Button(), Button(), Button() }, change
        return tabs
    end
    local ctx = { C = C, fontLayouts = {}, Theme = { brand = { 1, 0, 0 }, text = { 0.9, 0.8, 0.7 } }, SetText = function(_, label, value) label:SetText(value) end, Color = Noop }
    env.RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.7, b = 1 }, DRUID = { r = 1, g = 0.5, b = 0 } }
    local history, rows = nil, {}
    function env.CreateFrame(kind, _, parent)
        local frame = Widget()
        if kind == "ScrollFrame" then history = frame
        elseif history and parent == history.child then rows[#rows + 1] = frame end
        return frame
    end
    env.GetTime = function() return 120 end
    ctx.Theme.scrollDuration = .14
    ctx.Motion = {}
    function ctx.Motion:Start(key, fn) self[key] = fn end
    function ctx.Motion:Stop(key) self[key] = nil end
    function ctx.Motion:IsRunning(key) return self[key] ~= nil end
    function ctx:IsReducedMotion() return self.reduced end
    function host:GetContext() return ctx end
    host.dock, host.contactProvider = nil, nil
    host.contactsButton, host.contactsDot, host.frame = Widget(), Widget(), Widget()
    local thread = { key = "A", name = "Alice", classFile = "MAGE", status = "unread", messages = { { text = "hello", dir = "in" } } }
    local view = { keys = { "A" }, byKey = { A = { thread = thread } } }
    local group = {}
    function group:Subscribe(fn) self.changed = fn; return function() self.changed = nil end end
    function group:GetContactCounts() return 1, self.read and 0 or 1 end
    function group:MarkAllContactsRead() self:MarkContactRead() end
    function group:GetActiveApplicationCount() return 0 end
    function group:GetApplicationForGUID(guid)
        local app = view.byKey.A.application
        if app and app.partyGUID == guid then return app end
    end
    function group:CanAcceptInvite() return false end
    function group:GetContactsView(tab)
        if tab == "applications" and not view.byKey.A.application or tab == "unread" and self.read then return { keys = {}, byKey = {} } end
        return view
    end
    function group:GetContact(key) return view.byKey[key] and view.byKey[key].thread end
    function group:MarkContactRead() self.read = true; self.changed("whispers") end
    function group:ReplyContact(key, text) self.sent = key .. text; return true end
    function group:Attach(owner, kind) self.owner = owner; eq(kind, "contacts") end
    function group:Detach(owner) eq(self.owner, owner); self.owner = nil end
    A.Registry:RegisterService("group", group)
    host:BindContacts()
    eq(host.dock, nil, "binding the unread badge is lazy")
    eq(host.contactsDot.shown, true)
    host:OpenContacts("A")
    local dock = host.dock
    eq(host.contactsDot.shown, false)
    eq(dock.key, "A")
    eq(input.hint, "回复 Alice", "reply placeholder identifies the selected conversation")
    local function CheckNames(r, g, b)
        local matches = 0
        for _, label in ipairs(labels) do
            if label.text == "Alice" then
                eq(label.r, r, "contact name red")
                eq(label.g, g, "contact name green")
                eq(label.b, b, "contact name blue")
                matches = matches + 1
            end
        end
        eq(matches, 2, "both list row and conversation header show the contact")
    end
    CheckNames(0.2, 0.7, 1)
    local long = "你好，奥妮克希亚的巢穴还缺输出吗？13级法师，已经在副本门口了，队里还有位置的话请邀请我。"
    local messages = thread.messages
    messages[1] = { text = long, dir = "in", at = 60 }
    messages[2] = { text = "ok", dir = "out", at = 120 }
    messages[3] = { text = "thanks", dir = "in", at = 120 }
    group.changed("whispers")
    local first, second = rows[1], rows[2]
    local line = first.line
    eq(line.text, long)
    eq(line.maxLines, nil, "long chat text has no line cap")
    eq(line.wrap and line.wrapLongWords, true)
    eq(line:GetStringHeight() > 32, true, "the whole message wraps beyond two lines")
    eq(first.bubble.width, 248)
    eq(first.bubble.height, line:GetStringHeight() + 16)
    eq(second.bubble.height, 36)
    eq(first.stamp.text, "1 分钟前")
    eq(second.stamp.text, "刚刚")
    eq(first.stamp.anchor[3], "BOTTOMLEFT")
    eq(second.stamp.anchor[3], "BOTTOMRIGHT")
    eq(first.stamp.anchor[5], -2)
    eq(first.height, first.bubble.height + 2 + math.ceil(first.stamp:GetStringHeight() * 0.85))
    eq(second.anchor[3], -first.height - 8)
    eq(history.child.height, first.height + second.height + rows[3].height + 16)
    eq(history.wheel, true)
    eq(history.offset, history.child.height - history.height, "new messages scroll to the bottom")
    history.OnMouseWheel(history, 1)
    local bottom = history.offset
    eq(ctx.Motion[history](.07), false)
    eq(history.offset > 0 and history.offset < bottom, true, "the wheel moves smoothly")
    eq(ctx.Motion[history](.07), true)
    ctx.Motion:Stop(history)
    local offset = history.offset
    group.changed("applications")
    eq(history.offset, offset, "an unrelated refresh preserves the reading position")
    ctx.reduced = true
    history.OnMouseWheel(history, 99)
    eq(history.offset, 0)
    history.OnMouseWheel(history, -99)
    eq(history.offset, bottom)
    history.OnMouseWheel(history, 99)
    messages[4] = { text = "here", dir = "out", at = 120 }
    group.changed("whispers")
    eq(history.offset, history.child.height - history.height, "a reply follows the newest bubble")
    line.lineHeight = 20
    dock:LayoutFonts()
    eq(first.bubble.height, line:GetStringHeight() + 16, "font changes resize wrapped messages")
    eq(history.offset, history.child.height - history.height)
    for i = 5, 10 do messages[i] = { text = "hi", dir = "in", at = 120 } end
    group.changed("whispers")
    history.OnMouseWheel(history, 99)
    local recycled = table.remove(messages, 1)
    recycled.dir, recycled.text = "out", "newest"
    messages[10] = recycled
    group.changed("whispers")
    eq(history.offset, history.child.height - history.height, "a full inbox still follows a new message")
    eq(rows[10].line.text, "newest")
    eq(first.stamp.anchor[3], "BOTTOMRIGHT", "a recycled row switches sides")
    history.OnMouseWheel(history, 99)
    view.byKey.B = { thread = { key = "B", name = "Bob", messages = { messages[1], messages[2], messages[10] } } }
    host:OpenContacts("B")
    eq(history.offset, history.child.height - history.height, "switching conversations starts at the bottom")
    eq(rows[4].shown, false)
    host:OpenContacts("A")
    eq(rows[4].shown, true)
    eq(#rows, 10, "the dock reuses its message frames")
    eq(lists[dock].style.alternateRows, false, "unselected contact cards have a uniform background")
    thread.classFile = nil
    view.byKey.A.application = { partyGUID = "party", leaderClass = "DRUID", status = "applied" }
    host:OpenContacts("A", "applications")
    CheckNames(1, 0.5, 0)
    local card = lists[dock].rows[1]
    eq(lists[dock].rowHeight, 64, "contact row leaves room for a name and preview")
    eq(card.hover.inset + card.alternate.inset, 6, "adjacent hover and stripe leave a gap")
    eq(card.pill.height, 22)
    eq(card.pill.width - card.state:GetStringWidth(), 20, "three character badge padding")
    view.byKey.A.application.status = "invited"
    group.changed("applications")
    eq(card.pill.width - card.state:GetStringWidth(), 20, "reused row fits the longer invite badge")
    eq(card.pill.anchor[4], -14)
    eq(card.pill.anchor[5], -10)
    card.state.GetStringWidth = function() return 85.5 end
    dock:LayoutFonts()
    eq(card.pill.width, 106, "font changes resize an open contact badge")
    card.state.GetStringWidth = nil
    view.byKey.A.application = nil
    host:OpenContacts("A")
    eq(card.pill.shown, false, "reused row clears the status for a normal contact")
    CheckNames(unpack(ctx.Theme.text))
    thread.name = "这是一个很长很长的角色名称 这是一个很长的服务器名称"
    group.changed("whispers")
    eq(input.hint, "回复", "long names keep a readable reply prompt")
    thread.name = "Alice"
    group.read = false
    group.changed("whispers")
    local mark, templates, list = buttons[host:T("markAll")], buttons[host:T("whisperTemplate")], lists[dock]
    local opened
    function host:OpenAutoWhisper() opened = true end
    eq(templates.style.variant, "text")
    templates.click()
    eq(opened, true, "template shortcut still opens the editor")
    eq(tabs.buttons[2].label.text, "未读 1")
    eq(mark.shown, false, "All has no mark-all control")
    local top, height = list.anchor[3], list.viewport
    tabs.change("unread")
    eq(mark.shown, true)
    eq(mark.anchor[2], tabs, "mark-all sits directly under the tabs")
    eq(mark.anchor[3], "BOTTOMRIGHT")
    eq(list.anchor[3], top - 24, "the unread list clears the action")
    eq(list.viewport, height - 24, "the list keeps its bottom edge above the conversation")
    tabs.change("applications")
    eq(mark.shown, false)
    eq(list.anchor[3], top)
    eq(list.viewport, height)
    tabs.change("unread")
    mark.click()
    eq(mark.shown, false)
    eq(#dock.view.keys, 0)
    eq(tabs.buttons[2].label.text, "未读")
    eq(host.contactsDot.shown, false)
    eq(list.anchor[3], top)
    eq(list.viewport, height)
    eq(dock.key, "A", "reading all keeps the current conversation open")
    local ready, wait, thanks = buttons[host:T("quickReady")], buttons[host:T("quickWait")], buttons[host:T("quickThanks")]
    eq(wait.anchor[4] - ready.anchor[4] - ready.width, 8)
    eq(thanks.anchor[4] - wait.anchor[4] - wait.width, 8)
    eq(ready.anchor[5], 8, "quick replies clear the message input")
    buttons[host:T("quickReady")].click()
    input.OnEnterPressed()
    eq(group.sent, "A" .. host:T("quickReady"))
    eq(input.text, "")
    input:SetText("draft")
    ctx.reduced = false
    history.OnMouseWheel(history, 1)
    eq(ctx.Motion:IsRunning(history), true)
    host:CloseContacts()
    eq(ctx.Motion:IsRunning(history), false, "closing the dock stops wheel motion")
    eq(first.shown, false)
    eq(group.owner, nil)
    host:OpenContacts("A")
    eq(host.dock, dock)
    eq(history.offset, history.child.height - history.height, "reopening shows the newest message")
    eq(#rows, 10)
    eq(input.text, "draft")
    local sandbox = setmetatable({}, { __index = group })
    host:SetSandboxProviders(sandbox)
    eq(group.owner, nil)
    eq(host.dockWidth, nil)
    host:ClearSandboxProviders()
    eq(group.owner, dock, "restore a previously open dock")
    host:CloseContacts()
    host:SetSandboxProviders(sandbox)
    host:OpenContacts()
    host:ClearSandboxProviders()
    eq(host.dockWidth, nil, "discard a sandbox-only dock")
    host:UnbindContacts()
    eq(group.changed, nil)
end
