local function Noop() end
local function Zero() return 0 end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Platform/Compat", "Platform/WorldData")
    local width, checks, classButtons, hint, hovered = 560, {}, {}, nil, false
    local buttons, inputs, changes, focused = {}, {}, {}, nil
    local choices, closedMenu = {}, nil
    local methods = setmetatable({
        GetWidth = function() return width end,
        GetHeight = function() return 800 end,
        GetFrameLevel = Zero, GetValue = Zero,
        IsShown = function(self) return self.shown end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, value) self.shown = value == true end,
        SetDesaturated = function(self, value) self.desaturated = value == true end,
        SetAlpha = function(self, value) self.alpha = value end,
        SetPoint = function(self, point, parent, relative, x, y) self.x, self.y = x, y end,
        SetActive = function(self, value) self.active = value == true end,
        SetValue = function(self, value, label) self.value, self.choiceLabel = value, label end,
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
    methods.CreateTexture = Widget
    local components = setmetatable({}, { __index = function() return Widget end })
    function components.Segmented() local w = Widget(); w.buttons = { Widget(), Widget(), Widget() }; return w end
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
    env.CreateFrame = function()
        local w = Widget()
        classButtons[#classButtons + 1] = w
        return w
    end
    function components.Choice(_, _, entries, onChange)
        local choice = Widget()
        choice.entries, choice.onChange = entries, onChange
        choices[#choices + 1] = choice
        return choice
    end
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
    A.UI = {
        T = function(_, key) return A:T(key) end,
        PageText = function(_, key) return key end,
        SetRoleIcon = Noop,
        ClassColor = function() return 0.78, 0.61, 0.43 end,
        SetClassIcon = function(_, icon, class) icon.classTexture = class end,
    }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/FilterDrawer.lua")), env)()
    local ctx = {
        C = components, Theme = {}, Motion = Widget(), SetText = Noop, CloseMenu = Noop,
        CloseMenuFor = function(_, anchor) closedMenu = anchor end,
    }
    local drawer = A.UI:NewFilterDrawer(host, ctx, function(update) changes[#changes + 1] = update end)
    local byClass = {}
    for _, w in ipairs(classButtons) do
        if w.classKey then byClass[w.classKey] = w end
    end
    local minLevel, done, reset = inputs[A:T("minLevel")], buttons.done, buttons[A:T("reset")]
    drawer:Open(2, {}, 0)
    eq(drawer:IsOpen(), true, "filter drawer opened")
    eq(byClass.WARRIOR.classIcon.desaturated, true, "unselected class icon is gray")
    eq(byClass.WARRIOR.classRing:IsShown(), false, "unselected class ring is hidden")
    eq(byClass.PRIEST.y == byClass.WARRIOR.y, true, "five classes share the narrow first row")
    eq(byClass.SHAMAN.y < byClass.WARRIOR.y, true, "sixth class wraps in a 382-pixel grid")
    width = 800
    drawer:Reflow()
    eq(byClass.DRUID.y == byClass.WARRIOR.y, true, "all nine class icons fit in one wide row")
    byClass.MAGE.scripts.OnClick(byClass.MAGE)
    eq(changes[#changes] and changes[#changes].includedClasses and changes[#changes].includedClasses.MAGE, true, "clicking class icon selects it")
    drawer:Sync(2, { includedClasses = { MAGE = true } }, 0)
    eq(byClass.MAGE.classIcon.desaturated, false, "selected class icon is colored")
    eq(byClass.MAGE.classRing:IsShown(), true, "selected class ring is visible")
    byClass.MAGE.scripts.OnEnter(byClass.MAGE)
    eq(hint and hint[1], byClass.MAGE, "class icon hover opens tooltip")
    byClass.MAGE.scripts.OnLeave(byClass.MAGE)
    eq(hint, nil, "class icon leave closes tooltip")
    changes = {}

    local target = choices[2]
    local classY = byClass.WARRIOR.y
    eq(target:IsShown(), false, "role choice is hidden while exclusion is off")
    drawer:Sync(2, { sameClassRole = true }, 0)
    eq(target:IsShown(), true, "enabling exclusion reveals role choice")
    eq(target.value, false, "role choice defaults to automatic")
    eq(target.choiceLabel, A:T("roleMatchAuto"), "automatic role is localized")
    eq(byClass.WARRIOR.y, classY - 44, "showing the choice reflows without resizing the drawer")
    target.onChange("HEALER")
    eq(changes[1] and changes[1].sameClassRoleTarget, "HEALER", "manual role is sent to the filter handler")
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
    eq(byClass.WARRIOR.y, classY, "hiding the choice restores the original layout")
    drawer:Close()
    eq(drawer:IsOpen(), false, "filter drawer closed")

    changes = {}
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
    eq(type(resetFilters.soloRole), "table")
    eq(next(resetFilters.soloRole), nil)
    drawer:Close()

    changes = {}
    drawer:Open(2, { intent = "solo", healer = true, soloRole = { TANK = true } }, 0)
    eq(choices[1]:IsShown(), false, "solo mode hides missing-role any/all choice")
    eq(drawer.roleButtons[1].active, true, "solo tank button reflects soloRole")
    eq(drawer.healerBtn.active, false, "solo healer button ignores team missing-healer filter")
    drawer.healerBtn.scripts.OnClick(drawer.healerBtn)
    eq(changes[1] and changes[1].soloRole and changes[1].soloRole.TANK, true, "solo role preserves existing selection")
    eq(changes[1] and changes[1].soloRole and changes[1].soloRole.HEALER, true, "solo role adds toggled role")
    changes = {}
    drawer:Sync(2, { intent = "team", healer = false }, 0)
    eq(choices[1]:IsShown(), true, "team mode restores missing-role any/all choice")
    drawer.healerBtn.scripts.OnClick(drawer.healerBtn)
    eq(changes[1] and changes[1].healer, true, "team mode toggles missing healer filter")
    drawer:Close()

    load("Core/Events", "Configuration", "FindPreferences")
    local group, available = {}, { 11, 12, 13 }
    env.C_LFGList = {
        GetAvailableCategories = function() return { 114 } end,
        GetLfgCategoryInfo = function() return { name = "Raids" } end,
        GetAvailableActivities = function() return available end,
        GetActivityGroupInfo = function() return "Keep" end,
        GetActivityInfoTable = function(id)
            local name = id == 11 and "Keep" or "Wing " .. id
            return { categoryID = 114, groupFinderActivityGroupID = 8, fullName = name, shortName = name }
        end,
    }
    for _, file in ipairs({ "Domain/Preferences", "Catalog" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_Group/" .. file .. ".lua")), env)("Group", group)
    end
    local notify, submitted, rows
    group.Attach, group.SetCategory = Noop, Noop
    function group:Subscribe(fn) notify = fn end
    function group:GetCategory(id) return self.Catalog:GetCategory(id) end
    function group:GetActivities(id) return self.Catalog:GetActivities(id) end
    function group:GetActivityGroups(id) return self.Catalog:GetGroups(id) end
    function group:GetFilters() return { selectedActivities = { [13] = true }, selectedGroups = { [8] = true } } end
    A.UI.GetGroup = function() return group end
    A.Appearance = { GetRailCollapsed = Noop, GetTableState = Noop }
    A.ActivityLabels = { Category = function() return "Raids" end }
    A.GetSetting = function(_, key) return A.Configuration:GetSetting(key) end
    A.UIMedia, A.Media, host.Element = Noop, Noop, Noop
    ctx.Theme = { media = "", muted = { 1, 1, 1 }, text = { 1, 1, 1 } }
    ctx.Color, components.MeasureTextWidth = Noop, Zero
    function components.List()
        local list = Widget()
        function list:SetItems(ids) rows = ids end
        return list
    end
    components.IconButton = function()
        local button = Widget()
        button.icon = Widget()
        return button
    end
    components.Navigation = components.IconButton
    components.Check = function()
        local button = Widget()
        button.track = Widget()
        return button
    end
    for _, file in ipairs({ "ActivityPicker", "Page" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/" .. file .. ".lua")), env)()
    end
    local page = A.UI.Pages.find(host, Widget(), ctx)
    page.SetRailCollapsed, page.RefreshCategories, page.RefreshFavorites = Noop, Noop, Noop
    page.SyncPreferences, page.SyncApplications, page.UpdateResults = Noop, Noop, Noop
    page.SetCategory = Noop
    function page:Apply(filters) submitted = filters; return true end
    function page:Search(ids) submitted.ids = ids end
    page:Enter()
    page:OpenPicker(nil, 114)
    eq(table.concat(rows, ","), "-11,-12,-13", "group namesake remains selectable")
    available = { 11, 12, 14 }
    group.Catalog:Invalidate()
    notify("activities")
    eq(table.concat(rows, ","), "-11,-12,-14", "open picker refreshes available activities")
    available = { 11, 14 }
    group.Catalog:Invalidate()
    buttons[A.UI:T("search")].scripts.OnClick()
    eq(table.concat(submitted.ids, ","), "11,14", "commit uses the latest catalog")
    eq(submitted.selectedGroups[8], true)
    eq(submitted.selectedActivities[13], nil)
    local picker = A.UI:NewActivityPicker(host, ctx, function(_, ids, acts, groups)
        submitted = { ids = ids, acts = acts, groups = groups }
    end)
    picker:Open(nil, 114, { [12] = true }, { [8] = true, [1000012] = true, [999] = true })
    picker:Choose(-11)
    picker:Commit()
    eq(table.concat(submitted.ids, ","), "14", "namesake can be deselected independently")
    eq(submitted.acts[14], true)
    eq(submitted.acts[12], nil)
    eq(next(submitted.groups), nil)
    picker:Open(nil, 114, { [11] = true, [14] = true }, { [1000014] = true })
    available = { 11 }
    group.Catalog:Invalidate()
    picker:Commit()
    eq(table.concat(submitted.ids, ","), "11")
    eq(submitted.acts[11], true)
    eq(submitted.acts[14], nil, "commit drops recently removed activity")
    eq(next(submitted.groups), nil, "commit drops recently removed area key")
end
