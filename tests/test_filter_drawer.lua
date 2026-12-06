local function Noop() end
local function Zero() return 0 end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Platform/Compat", "Platform/WorldData")
    local width, checks, choices, hint, hovered = 560, {}, {}, nil, false
    local methods = setmetatable({
        GetWidth = function() return width end,
        GetHeight = function() return 800 end,
        GetFrameLevel = Zero, GetValue = Zero,
        IsShown = function(self) return self.shown end,
        SetShown = function(self, shown) self.shown = shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetPoint = function(self, point, parent, relative, x, y) self.x, self.y = x, y end,
        SetValue = function(self, value, label) self.value, self.choiceLabel = value, label end,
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
    function components.Choice(_, _, entries, onChange)
        local choice = Widget()
        choice.entries, choice.onChange = entries, onChange
        choices[#choices + 1] = choice
        return choice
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
    local closedMenu, changes
    local ctx = {
        C = components, Theme = {}, Motion = Widget(), SetText = Noop, CloseMenu = Noop,
        CloseMenuFor = function(_, anchor) closedMenu = anchor end,
    }
    local drawer = A.UI:NewFilterDrawer(host, ctx, function(value) changes = value end)
    drawer:Open(2, {}, 0)
    eq(drawer:IsOpen(), true, "filter drawer opened")
    eq(checks.PALADIN.y == checks.WARRIOR.y, true, "two classes share the narrow first row")
    eq(checks.HUNTER.y < checks.WARRIOR.y, true, "third class wraps in a 382-pixel grid")
    width = 800
    drawer:Reflow()
    eq(checks.HUNTER.y == checks.WARRIOR.y, true, "third class fits in a 462-pixel grid")

    local target = choices[2]
    local classY = checks.WARRIOR.y
    eq(target:IsShown(), false, "role choice is hidden while exclusion is off")
    drawer:Sync(2, { sameClassRole = true }, 0)
    eq(target:IsShown(), true, "enabling exclusion reveals role choice")
    eq(target.value, false, "role choice defaults to automatic")
    eq(target.choiceLabel, A:T("roleMatchAuto"), "automatic role is localized")
    eq(checks.WARRIOR.y, classY - 44, "showing the choice reflows without resizing the drawer")
    target.onChange("HEALER")
    eq(changes.sameClassRoleTarget, "HEALER", "manual role is sent to the filter handler")
    drawer:Sync(2, { sameClassRole = true, sameClassRoleTarget = "HEALER" }, 0)
    eq(target.choiceLabel, A:T("healer"), "saved manual role is restored in the choice")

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
    drawer:Sync(2, { sameClassRoleTarget = "HEALER" }, 0)
    eq(target:IsShown(), false, "disabling exclusion hides the role choice")
    eq(closedMenu, target, "hiding the role choice closes its menu")
    eq(checks.WARRIOR.y, classY, "hiding the choice restores the original layout")
    drawer:Close()
    eq(drawer:IsOpen(), false, "filter drawer closed")
end
