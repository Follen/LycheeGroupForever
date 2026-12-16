local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI

local roleDefs = {
    { key = "tank", role = "TANK" },
    { key = "healer", role = "HEALER" },
    { key = "dps", role = "DAMAGER" },
}
local classRoleValues = { false, "TANK", "HEALER", "DAMAGER" }
local classRoleLabels = { "roleMatchAuto", "tank", "healer", "dps" }
local classIDs = A.Platform.WorldData.ClassIDs
local classes = {}
for class in pairs(classIDs) do classes[#classes + 1] = class end
table.sort(classes, function(left, right) return classIDs[left] < classIDs[right] end)

local numberSections = {
    { label = "leaderLevel", min = "minLevel", max = "maxLevel", digits = 3 },
    { label = "groupSize", min = "minMembers", max = "maxMembers", digits = 2 },
}
local sections = {
    { key = "classFilter", options = { "sameClass", "sameClassRole" } },
    { key = "socialFilter", options = { "friendsOnly", "guildOnly" } },
}

local function Choices(keys, labels)
    local items = {}
    for index, value in ipairs(keys) do
        items[index] = { value = value, label = UI:T(labels and labels[index] or value) }
    end
    return items
end

function UI:NewFilterDrawer(host, ctx, onChange, onToggle)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local drawer = {}
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("DIALOG")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
    C.Fill(scrim, { 0, 0, 0, 0.18 })
    scrim:SetScript("OnClick", function() drawer:Close() end)
    scrim:Hide()

    local frame = CreateFrame("Frame", nil, scrim)
    drawer.frame = frame
    frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -20, -76)
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:EnableMouse(true)
    C.Shadow(frame, 28)
    local surface = C.Panel(frame, "panel", 28)
    C.Element(frame, "find.filterPanel", { scope = "find", slots = { root = frame, surface = surface } })
    local title = C.Text(frame, UI:T("filters"), "font24", "text")
    title:SetPoint("TOPLEFT", 20, -20)
    local close = C.IconButton(frame, "close", 36, function() drawer:Close() end)
    close:SetPoint("TOPRIGHT", -12, -12)

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 20, -68)
    scroll:SetPoint("BOTTOMRIGHT", -38, 76)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(400, 420)
    scroll:SetScrollChild(body)
    local slider = C.ScrollBar(frame)
    slider:SetPoint("TOPRIGHT", -14, -70)
    slider:SetPoint("BOTTOMRIGHT", -14, 78)
    slider:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        local _, maximum = slider:GetMinMaxValues()
        slider:SetValue(math.max(0, math.min(maximum, slider:GetValue() - delta * 36)))
    end)

    local labels, checks, fields, syncedNumbers = {}, {}, {}, {}
    local function apply(changes)
        if not drawer.syncing then onChange(changes) end
    end
    local function Label(key, text)
        local label = C.Text(body, text or UI:T(key), "font16", "text", nil, "line22")
        label:SetWordWrap(false)
        labels[key] = label
        return label
    end
    local function Check(key)
        local check = C.Check(body, UI:T(key), function(value)
            local changes = { [key] = value }
            if value and key == "sameClass" then changes.sameClassRole = false end
            if value and key == "sameClassRole" then changes.sameClass = false end
            apply(changes)
        end)
        check:SetHeight(40)
        checks[key] = check
        return check
    end

    local intentControl = C.Segmented(body, 320, {
        { "team", UI:T("findTeam") }, { "solo", UI:T("findSolo") }, { "lychee", UI:T("findLychee") },
    }, function(value) apply({ intent = value }) end, { height = 38 })
    local uiMedia = A.UIMedia or A.Media
    local intentIcons = {
        uiMedia and uiMedia("intent-team.tga"),
        uiMedia and uiMedia("intent-solo.tga"),
        A.Media and A.Media("lychee-logo.tga"),
    }
    for index, button in ipairs(intentControl.buttons or {}) do
        if button.label then
            button.label:ClearAllPoints()
            button.label:SetPoint("CENTER", 10, 0)
            button.label:SetWidth(0)
            if button.label.SetJustifyH then button.label:SetJustifyH("CENTER") end
            local icon = C.Icon(button, 16)
            if intentIcons[index] then icon:SetTexture(intentIcons[index]) end
            icon:SetPoint("RIGHT", button.label, "LEFT", -5, 0)
            button.icon = icon
        end
    end
    local dungeonOnly = Check("onlySelectedDungeons")
    local function NumberField(key, digits)
        local field = C.Number(body, 120, 44)
        field:SetPlaceholder(UI:T(key))
        field.box:SetMaxLetters(digits)
        field.box:HookScript("OnEditFocusLost", function(box)
            if not drawer.opened or drawer.syncing then return end
            local value = tonumber(box:GetText()) or false
            if value ~= syncedNumbers[key] then
                syncedNumbers[key] = value
                apply({ [key] = value })
            end
        end)
        field.box:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
        fields[key] = field
    end
    for _, section in ipairs(numberSections) do
        Label(section.label)
        NumberField(section.min, section.digits)
        NumberField(section.max, section.digits)
    end

    Label("missingRoles")
    local roleMode = C.Choice(body, 120, Choices({ "any", "all" }, { "roleMatchAny", "roleMatchAll" }),
        function(value) apply({ rolesMode = value }) end)
    roleMode:SetHeight(36)
    local roleButtons = {}
    for index, def in ipairs(roleDefs) do
        local key, roleToken = def.key, def.role
        local button = C.Button(body, UI:T(key), 100, function(control)
            if drawer.intent == "solo" then
                local nextSet = {}
                if type(drawer.soloRole) == "table" then
                    for token, enabled in pairs(drawer.soloRole) do
                        if enabled then nextSet[token] = true end
                    end
                elseif type(drawer.soloRole) == "string" then
                    nextSet[drawer.soloRole] = true
                end
                nextSet[roleToken] = not control.active and true or nil
                apply({ soloRole = nextSet })
            else
                apply({ [key] = not control.active })
            end
        end,
            { height = 40, radius = 10, surfaceColors = { "surfaceHigh", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
        local icon = C.Icon(button, 16)
        icon:SetPoint("LEFT", 16, 0)
        UI:SetRoleIcon(icon, def.role)
        button.roleIcon = icon
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        roleButtons[index] = button
    end
    drawer.roleButtons = roleButtons
    drawer.healerBtn = roleButtons[2]
    drawer.intentControl = intentControl
    for _, section in ipairs(sections) do
        Label(section.key)
        for _, key in ipairs(section.options) do Check(key) end
    end
    checks.sameClassRole:HookScript("OnEnter", function(check)
        host:ShowHintTooltip(check, UI:T("sameClassRole"), UI:T("sameClassRoleHint"), { allowModal = true })
    end)
    checks.sameClassRole:HookScript("OnLeave", function() host:HideTooltip(true) end)
    local classRoleLabel = Label("roleMatchTarget")
    local classRoleTarget = C.Choice(body, 120, Choices(classRoleValues, classRoleLabels),
        function(value) apply({ sameClassRoleTarget = value }) end)
    classRoleTarget:SetHeight(36)
    classRoleLabel:Hide()
    classRoleTarget:Hide()
    Label("includedClasses")
    local classChecks, checkedClasses = {}, nil
    local classNames = _G.LOCALIZED_CLASS_NAMES_MALE or {}
    for index, class in ipairs(classes) do
        local classLabel = classNames[class] or class
        local button = CreateFrame("Button", nil, body)
        button:SetSize(42, 42)
        button:RegisterForClicks("LeftButtonUp")
        local r, g, b = 0.85, 0.25, 0.3
        if UI.ClassColor then
            local cr, cg, cb = UI:ClassColor(class)
            if cr then r, g, b = cr, cg, cb end
        end
        local icon = C.GameIcon(button, 34)
        icon:SetPoint("CENTER")
        local ring = C.Icon(button, 1)
        ring:SetTexture(UI.GetMemberBorderPath and UI:GetMemberBorderPath(ctx, false) or ((ctx.Theme.media or "") .. "icon-mask.tga"))
        ring:SetDrawLayer("OVERLAY", 0)
        ring:SetAllPoints(icon)
        ring:SetVertexColor(r, g, b, 1)
        if UI.SetClassIcon then UI:SetClassIcon(icon, class) end
        button.classKey, button.classIcon, button.classRing = class, icon, ring
        local function Paint()
            local active = button.checked == true
            if icon.SetDesaturated then icon:SetDesaturated(not active) end
            if icon.SetAlpha then icon:SetAlpha(active and 1 or (button.hovered and 0.78 or 0.45)) end
            if ring and ring.SetShown then ring:SetShown(active) end
        end
        function button:SetValue(value)
            self.checked = value == true
            Paint()
        end
        button:SetScript("OnClick", function()
            local selected = {}
            for chosen in pairs(checkedClasses or {}) do selected[chosen] = true end
            selected[class] = not button.checked and true or nil
            apply({ includedClasses = selected })
        end)
        button:SetScript("OnEnter", function()
            button.hovered = true
            Paint()
            host:ShowHintTooltip(button, classLabel, "", { allowModal = true })
        end)
        button:SetScript("OnLeave", function()
            button.hovered = nil
            Paint()
            host:HideTooltip(true)
        end)
        Paint()
        classChecks[index] = button
    end
    drawer.classButtons = classChecks

    local status = C.Text(frame, "", "font14", "muted")
    status:SetPoint("BOTTOMLEFT", 20, 32)
    local done = C.Button(frame, UI:PageText("done"), 88, function() drawer:Close() end,
        { variant = "primary", height = 40 })
    done:SetPoint("BOTTOMRIGHT", -20, 20)
    local reset = C.Button(frame, UI:T("reset"), 88, function()
        drawer.syncing = true
        for _, field in pairs(fields) do field.box:ClearFocus() end
        drawer.syncing = nil
        local changes = {
            minLevel = false, maxLevel = false, rolesMode = "any", soloRole = {},
            bloodlust = false, sameSpec = false, minMembers = false, maxMembers = false, includedClasses = {},
            sameClassRoleTarget = false,
        }
        for key in pairs(checks) do changes[key] = false end
        for _, def in ipairs(roleDefs) do changes[def.key] = false end
        apply(changes)
    end, { variant = "tonal", height = 40 })
    reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
    status:SetPoint("RIGHT", reset, "LEFT", -8, 0)
    status:SetWordWrap(false)

    function drawer:Reflow()
        if not self:IsOpen() then return end
        local wide = parent:GetWidth() >= 680
        local maxWidth = math.max(260, parent:GetWidth() - 40)
        local width = math.min(wide and 520 or 440, maxWidth)
        local height = math.min(620, math.max(240, parent:GetHeight() - 96))
        if self.width == width and self.height == height and self.wide == wide and self.layoutCategory == self.category
            and self.layoutIntent == self.intent and self.layoutClassRoleTarget == self.showClassRoleTarget then return end
        self.width, self.height, self.wide, self.layoutCategory = width, height, wide, self.category
        self.layoutIntent, self.layoutClassRoleTarget = self.intent, self.showClassRoleTarget
        frame:SetSize(width, height)
        local span = width - 58
        body:SetWidth(span)
        local half = (span - 12) / 2
        local y = 0
        local function Put(control, x, top, w)
            control:ClearAllPoints()
            control:SetPoint("TOPLEFT", body, "TOPLEFT", x, -top)
            if w then control:SetWidth(w) end
        end

        Put(intentControl, 0, y, span)
        y = y + 48
        local showDungeonOnly = self.category == 2
        dungeonOnly:SetShown(showDungeonOnly)
        if showDungeonOnly then
            Put(dungeonOnly, 0, y, span)
            y = y + 44
        end

        local isSolo = self.intent == "solo"
        for _, section in ipairs(numberSections) do
            local showSection = not (isSolo and section.label == "groupSize")
            labels[section.label]:SetShown(showSection)
            fields[section.min]:SetShown(showSection)
            fields[section.max]:SetShown(showSection)
            if showSection then
                Put(labels[section.label], 0, y)
                Put(fields[section.min], 0, y + 26, half)
                Put(fields[section.max], half + 12, y + 26, half)
                y = y + 84
            end
        end

        Put(labels.missingRoles, 0, y + 7)
        roleMode:SetShown(not isSolo)
        if not isSolo then Put(roleMode, span - 120, y, 120) end
        local third = (span - 16) / 3
        for index, button in ipairs(roleButtons) do Put(button, (index - 1) * (third + 8), y + 44, third) end
        y = y + 100

        local function Section(section, x, top, cols, sectionWidth)
            Put(labels[section.key], x, top)
            local gap = cols == 2 and 12 or 0
            local cell = (sectionWidth - gap) / cols
            for index, key in ipairs(section.options) do
                local col, row = (index - 1) % cols, math.floor((index - 1) / cols)
                Put(checks[key], x + col * (cell + gap), top + 26 + row * 42, cell)
            end
            return top + 34 + math.ceil(#section.options / cols) * 42
        end

        y = Section(sections[1], 0, y, wide and 2 or 1, span)
        classRoleLabel:SetShown(self.showClassRoleTarget)
        classRoleTarget:SetShown(self.showClassRoleTarget)
        if self.showClassRoleTarget then
            Put(classRoleLabel, 0, y + 7)
            Put(classRoleTarget, span - 120, y, 120)
            y = y + 44
        end
        Put(labels.includedClasses, 0, y)
        local iconSize, iconGap = 42, 8
        local classColumns = span >= 442 and 9 or span >= 242 and 5 or math.max(1, math.floor((span + iconGap) / (iconSize + iconGap)))
        for index, button in ipairs(classChecks) do
            local column = (index - 1) % classColumns
            local line = math.floor((index - 1) / classColumns)
            Put(button, column * (iconSize + iconGap), y + 26 + line * (iconSize + iconGap))
        end
        y = y + 34 + math.ceil(#classChecks / classColumns) * (iconSize + iconGap)
        y = Section(sections[2], 0, y, wide and 2 or 1, span)

        local contentHeight = y + 8
        body:SetHeight(contentHeight)
        local maximum = math.max(0, contentHeight - (height - 144))
        slider:SetMinMaxValues(0, maximum)
        slider:SetValue(math.min(maximum, slider:GetValue()))
        slider:SetShown(maximum > 0)
    end

    function drawer:Sync(category, filters, count)
        self.category, self.syncing = category, true
        local intent = filters.intent or (filters.lycheeOnly and "lychee" or "team")
        local isSolo = intent == "solo"
        if self.intent ~= "solo" and isSolo then ctx:CloseMenuFor(roleMode) end
        self.intent, self.soloRole = intent, filters.soloRole
        intentControl:SetValue(intent)
        ctx:SetText(labels.missingRoles, UI:T(isSolo and "hasRoles" or "missingRoles"))
        local showClassRoleTarget = filters.sameClassRole == true
        if self.showClassRoleTarget and not showClassRoleTarget then ctx:CloseMenuFor(classRoleTarget) end
        self.showClassRoleTarget = showClassRoleTarget
        local target = filters.sameClassRoleTarget or false
        for index, value in ipairs(classRoleValues) do
            if value == target then
                classRoleTarget:SetValue(value, UI:T(classRoleLabels[index]))
                break
            end
        end
        local enabled = 0
        for key, check in pairs(checks) do
            check:SetValue(filters[key])
            if filters[key] and (category == 2 or key ~= "onlySelectedDungeons") then enabled = enabled + 1 end
        end
        local soloSet = type(filters.soloRole) == "table" and filters.soloRole
            or (type(filters.soloRole) == "string" and { [filters.soloRole] = true } or nil)
        for index, def in ipairs(roleDefs) do
            local active = isSolo and (soloSet and soloSet[def.role] == true or false) or (filters[def.key] == true)
            local button = roleButtons[index]
            button:SetActive(active)
            button:SetPrimary(active)
            if button.roleIcon then button.roleIcon:SetAlpha(active and 1 or 0.6) end
            if active then enabled = enabled + 1 end
        end
        for key, field in pairs(fields) do
            syncedNumbers[key] = filters[key] or false
            if not field.box:HasFocus() then field.box:SetText(filters[key] and tostring(filters[key]) or "") end
            if filters[key] and (not isSolo or (key ~= "minMembers" and key ~= "maxMembers")) then enabled = enabled + 1 end
        end
        checkedClasses = filters.includedClasses
        for index, class in ipairs(classes) do classChecks[index]:SetValue(checkedClasses and checkedClasses[class]) end
        if checkedClasses and next(checkedClasses) then enabled = enabled + 1 end
        roleMode:SetValue(filters.rolesMode, UI:T(filters.rolesMode == "all" and "roleMatchAll" or "roleMatchAny"))
        ctx:SetText(status, UI:PageText("filterCount", enabled, count or 0))
        self.syncing = nil
        self:Reflow()
    end

    function drawer:IsOpen() return scrim:IsShown() end

    function drawer:Open(category, filters, count)
        self.opened = true
        slider:SetValue(0)
        self:Sync(category, filters, count)
        if overlays:Show("find.filters") == false then self.opened = nil; return end
        if onToggle then onToggle(true) end
        ctx.Motion:Reveal(frame, "TOPRIGHT", parent, "TOPRIGHT", -20, -76, theme.findFilterMotionOffset or 8, 0,
            theme.findFilterMotionDuration or 0.18)
    end

    function drawer:Close()
        ctx:CloseMenu()
        overlays:Close("find.filters", "dismissed")
    end

    overlays:Register("find.filters", scrim, {
        modal = true, escape = true, content = frame, reflow = function() drawer:Reflow() end,
        onClose = function()
            for _, field in pairs(fields) do
                if field.box:HasFocus() then field.box:ClearFocus() end
            end
            ctx.Motion:FinishPlacement(frame)
            ctx:CloseMenu()
            if onToggle then onToggle(false) end
            drawer.opened = nil
        end,
    })

    return drawer
end
