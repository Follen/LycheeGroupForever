local function Noop() end
local function Zero() return 0 end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Platform/Compat", "Platform/WorldData")
    local width, checks, hint, hovered = 560, {}, nil, false
    local methods = setmetatable({
        GetWidth = function() return width end,
        GetHeight = function() return 800 end,
        GetFrameLevel = Zero, GetValue = Zero,
        IsShown = function(self) return self.shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetPoint = function(self, point, parent, relative, x, y) self.x, self.y = x, y end,
        SetScript = function(self, name, callback) self.scripts[name] = callback end,
        HookScript = function(self, name, callback)
            local prior = self.scripts[name]
            self.scripts[name] = function(control)
                if prior then prior(control) end
                callback(control)
            end
        end,
    }, { __index = function() return Noop end })
    local function Widget()
        local widget = setmetatable({ scripts = {}, shown = true }, { __index = methods })
        widget.box, widget.label = widget, widget
        return widget
    end
    local components = setmetatable({}, { __index = function() return Widget end })
    function components.Check(_, label)
        local check = Widget()
        check:SetScript("OnEnter", function() hovered = true end)
        check:SetScript("OnLeave", function() hovered = false end)
        checks[label] = check
        return check
    end
    env.CreateFrame = Widget
    local overlays = {}
    function overlays:Register(_, frame, opts) self.frame, self.opts = frame, opts end
    function overlays:Show() self.frame:Show(); self.opts.reflow() end
    function overlays:Close() self.frame:Hide(); self.opts.onClose() end
    local host = {
        frame = Widget(), overlays = overlays,
        ShowHintTooltip = function(_, anchor, title, body, opts)
            if overlays.frame:IsShown() and opts and opts.allowModal then hint = { anchor, title, body } end
        end,
        HideTooltip = function(_, immediate) if immediate then hint = nil end end,
    }
    A.UI = { T = function(_, key) return A:T(key) end, PageText = Noop, SetRoleIcon = Noop }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/FilterDrawer.lua")), env)()
    local ctx = { C = components, Theme = {}, Motion = Widget(), SetText = Noop, CloseMenu = Noop }
    local drawer = A.UI:NewFilterDrawer(host, ctx, Noop)
    drawer:Open(2, {}, 0)
    eq(drawer:IsOpen(), true, "filter drawer opened")
    eq(checks.PALADIN.y == checks.WARRIOR.y, true, "two classes share the narrow first row")
    eq(checks.HUNTER.y < checks.WARRIOR.y, true, "third class wraps in a 382-pixel grid")
    width = 800
    drawer:Reflow()
    eq(checks.HUNTER.y == checks.WARRIOR.y, true, "third class fits in a 462-pixel grid")

    local check = checks[A:T("sameClassRole")]
    for _, locale in ipairs({ "enUS", "zhCN", "zhTW" }) do
        A.locale = locale
        check.scripts.OnEnter(check)
        eq(hovered, true, "checkbox hover style")
        eq(hint and hint[1], check, "role hint opens over the modal drawer")
        eq(hint and hint[2], A:T("sameClassRole"), "localized role hint title")
        eq(hint and hint[3], A:T("sameClassRoleHint"), "localized role hint text")
        eq(A:T("sameClassRoleHint") ~= "sameClassRoleHint", true, "translated role hint exists")
        check.scripts.OnLeave(check)
        eq(hint, nil, "role hint closes on leave")
        eq(hovered, false, "checkbox hover style clears")
    end
    drawer:Close()
    eq(drawer:IsOpen(), false, "filter drawer closed")
end
