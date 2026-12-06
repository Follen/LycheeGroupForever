local function Noop() end
local function Zero() return 0 end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Platform/Compat", "Platform/WorldData")
    local width, checks, hint, hovered = 560, {}, nil, false
    local buttons, inputs, changes, focused = {}, {}, {}, nil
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
            self.scripts[name] = function(...)
                if prior then prior(...) end
                callback(...)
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
    function components.Button(_, label, _, click)
        local button = Widget()
        button:SetScript("OnClick", click)
        buttons[label] = button
        return button
    end
    function components.Number(_, _, _, onChange)
        local field, box = Widget(), Widget()
        field.box = box
        function field:SetPlaceholder(label) inputs[label] = box end
        function box:HasFocus() return focused == self end
        function box:SetFocus()
            focused = self
            if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
        end
        function box:ClearFocus()
            if focused ~= self then return end
            focused = nil
            self.scripts.OnEditFocusLost(self)
        end
        function box:SetText(text, userInput)
            self.text = text
            if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, userInput == true) end
        end
        function box:GetText() return self.text end
        box:SetScript("OnTextChanged", function() if onChange then onChange(box:GetText()) end end)
        return field
    end
    env.CreateFrame = Widget
    local overlays = {}
    function overlays:Register(_, frame, opts) self.frame, self.opts = frame, opts end
    function overlays:Show() self.frame:Show(); self.opts.reflow() end
    function overlays:Close()
        self.frame:Hide()
        self.opts.onClose()
        if focused then focused:ClearFocus() end
    end
    local host = {
        frame = Widget(), overlays = overlays,
        ShowHintTooltip = function(_, anchor, title, body, opts)
            if overlays.frame:IsShown() and opts and opts.allowModal then hint = { anchor, title, body } end
        end,
        HideTooltip = function(_, immediate) if immediate then hint = nil end end,
    }
    A.UI = { T = function(_, key) return A:T(key) end, PageText = function(_, key) return key end, SetRoleIcon = Noop }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/FilterDrawer.lua")), env)()
    local ctx = { C = components, Theme = {}, Motion = Widget(), SetText = Noop, CloseMenu = Noop }
    local drawer = A.UI:NewFilterDrawer(host, ctx, function(update) changes[#changes + 1] = update end)
    local minLevel, done, reset = inputs[A:T("minLevel")], buttons.done, buttons[A:T("reset")]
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

    drawer:Open(2, {}, 0)
    minLevel:SetFocus()
    minLevel:SetText("55", true)
    overlays:Close()
    eq(#changes, 1, "Escape commits the focused level edit once")
    eq(changes[1] and changes[1].minLevel, 55, "minimum level committed on Escape")
    for key in pairs(changes[1] or {}) do eq(key, "minLevel", "Escape commits only the edited field") end

    changes = {}
    drawer:Open(2, { minLevel = 55 }, 0)
    minLevel:SetFocus()
    overlays:Close()
    eq(#changes, 0, "Escape on an unchanged level leaves filters alone")

    changes = {}
    drawer:Open(2, { minLevel = 55 }, 0)
    minLevel:SetFocus()
    minLevel:SetText("60", true)
    done.scripts.OnClick(done)
    eq(#changes, 1, "Done commits the focused level edit once")
    eq(changes[1] and changes[1].minLevel, 60, "minimum level committed on Done")

    changes = {}
    drawer:Open(2, { minLevel = 60, tank = true, includedClasses = { MAGE = true }, sort = "level", sortDescending = true }, 0)
    reset.scripts.OnClick(reset)
    eq(#changes, 1, "Reset emits one filter change")
    local resetFilters = changes[1]
    eq(resetFilters.minLevel, false)
    eq(resetFilters.tank, false)
    eq(type(resetFilters.includedClasses), "table")
    eq(next(resetFilters.includedClasses), nil)
    eq(resetFilters.sort, nil, "Reset preserves the sort column")
    eq(resetFilters.sortDescending, nil, "Reset preserves the sort direction")
    drawer:Close()
end
