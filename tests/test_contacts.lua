return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry")
    local host = {}
    A.UI = host
    A.Loader = { MarkReady = function() return true end }
    for _, name in ipairs({ "Host", "OverlayHost", "Contacts" }) do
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
        SetPoint = Noop, ClearAllPoints = Noop, SetWidth = Noop, SetHeight = Noop, SetSize = Noop,
        SetJustifyH = Noop, SetWordWrap = Noop, SetMaxBytes = Noop, SetFocus = Noop, ClearFocus = Noop,
        EnableMouse = Noop, SetViewport = Noop, SetPixelOffset = Noop, HookScript = Noop, SetValue = Noop,
        Clear = Noop, GetHeight = function() return 600 end,
    }
    function methods:SetScript(name, fn) self[name] = fn end
    function methods:SetText(value) self.text = value end
    function methods:GetText() return self.text end
    function methods:Show() self.shown = true end
    function methods:Hide() self.shown = false end
    function methods:SetShown(value) self.shown = value end
    local function Widget() return setmetatable({}, { __index = methods }) end
    function methods:SetRowInitializer(fn) self.init = fn end
    function methods:SetItems(keys, render)
        for _, key in ipairs(keys) do
            local row = Widget()
            row.title, row.meta = Widget(), Widget()
            self.init(row)
            render(row, key)
        end
    end
    local input, buttons = nil, {}
    local function Button(_, name, _, click)
        local button = Widget()
        button.label, button.click = Widget(), click
        if name then buttons[name] = button end
        return button
    end
    local C = { Button = Button, IconButton = Button, Text = Widget, Panel = Noop, Shadow = Noop, List = Widget }
    function C.Edit() local w = Widget(); input = Widget(); w.box = input; return w end
    function C.Segmented() local w = Widget(); w.buttons = { Button(), Button(), Button() }; return w end
    local ctx = { C = C, Theme = {}, SetText = function(_, label, value) label:SetText(value) end, Color = Noop }
    env.CreateFrame = Widget
    function host:GetContext() return ctx end
    function host:T(key) return key end
    host.dock, host.contactProvider = nil, nil
    host.contactsButton, host.contactsDot, host.frame = Widget(), Widget(), Widget()
    local thread = { key = "A", name = "Alice", status = "unread", messages = { { text = "hello", dir = "in" } } }
    local view = { keys = { "A" }, byKey = { A = { thread = thread } } }
    local group = {}
    function group:Subscribe(fn) self.changed = fn; return function() self.changed = nil end end
    function group:GetContactCounts() return 1, self.read and 0 or 1 end
    function group:GetActiveApplicationCount() return 0 end
    function group:GetContactsView() return view end
    function group:GetContact(key) return key == "A" and thread or nil end
    function group:MarkContactRead() self.read = true; self.changed("whispers") end
    function group:ReplyContact(key, text) self.sent = key .. text; return true end
    function group:Attach(owner, kind) self.owner = owner; eq(kind, "contacts") end
    function group:Detach(owner) eq(self.owner, owner); self.owner = nil end
    function host:GetGroup() return self.guideGroup or group end
    host:BindContacts()
    eq(host.dock, nil, "binding the unread badge is lazy")
    eq(host.contactsDot.shown, true)
    host:OpenContacts("A")
    local dock = host.dock
    eq(host.contactsDot.shown, false)
    eq(dock.key, "A")
    buttons.quickReady.click()
    input.OnEnterPressed()
    eq(group.sent, "AquickReady")
    eq(input.text, "")
    input:SetText("draft")
    host:CloseContacts()
    eq(group.owner, nil)
    host:OpenContacts("A")
    eq(host.dock, dock)
    eq(input.text, "draft")
    local sandbox = setmetatable({}, { __index = group })
    host:SetGuideProviders(sandbox)
    eq(group.owner, nil)
    eq(host.dockWidth, nil)
    host:SetGuideProviders(nil)
    eq(group.owner, dock, "restore a previously open dock")
    host:CloseContacts()
    host:SetGuideProviders(sandbox)
    host:OpenContacts()
    host:SetGuideProviders(nil)
    eq(host.dockWidth, nil, "discard a guide-only dock")
    host:UnbindContacts()
    eq(group.changed, nil)
end
