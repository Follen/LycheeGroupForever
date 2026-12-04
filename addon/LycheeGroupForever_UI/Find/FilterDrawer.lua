local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI

local sections = {
    { key = "relations", options = { "friendsOnly", "guildOnly" } },
    { key = "notes", options = { "hideBlocked" } },
    { key = "requirements", options = { "bloodlust", "sameClass", "sameSpec" } },
}
local roles = { "tank", "healer", "dps" }
local kinds = { "all", "group", "solo" }
local sorts = { "default", "oldest", "newest", "level", "activity", "leader" }

local function Choices(values, labels)
    local entries = {}
    for index, value in ipairs(values) do
        entries[index] = { value = value, label = UI:T(labels and labels[index] or value) }
    end
    return entries
end

function UI:NewFilterDrawer(host, ctx, apply)
    local C = ctx.C
    local parent, overlays = host.frame, host.overlays
    local drawer = {}
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints()
    scrim:SetFrameStrata("DIALOG")
    C.Fill(scrim, { 0, 0, 0, 0.18 })
    scrim:SetScript("OnClick", function() drawer:Close() end)
    scrim:Hide()

    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -20, -76)
    frame:EnableMouse(true)
    C.Shadow(frame, 28)
    local surface = C.Panel(frame, "panel", 28)
    C.Element(frame, "find.filterPanel", { scope = "find", slots = { root = frame, surface = surface } })
    local title = C.Text(frame, UI:T("filters"), "font24", "text")
    title:SetPoint("TOPLEFT", 20, -20)
    local close = C.IconButton(frame, "close", 36, function() drawer:Close() end)
    close:SetPoint("TOPRIGHT", -14, -14)

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 20, -72)
    scroll:SetPoint("BOTTOMRIGHT", -38, 72)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(1, 1)
    scroll:SetScrollChild(body)
    local slider = C.ScrollBar(frame)
    slider:SetPoint("TOPRIGHT", -20, -72)
    slider:SetPoint("BOTTOMRIGHT", -20, 72)
    slider:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) slider:SetValue(slider:GetValue() - delta * 48) end)

    local labels, fields, checks = {}, {}, {}
    local function Label(key, text)
        local label = C.Text(body, text or UI:T(key), "font16", "text", nil, "line22")
        label:SetWordWrap(false)
        labels[key] = label
        return label
    end
    local function Check(key, parent)
        local check = C.Check(parent or body, UI:T(key), function(value) apply({ [key] = value }) end)
        check:SetHeight(40)
        checks[key] = check
        return check
    end

    Label("listingKind")
    local kind = C.Segmented(body, 400, Choices(kinds), function(value) apply({ listingKind = value }) end,
        { height = 44, selectionMotion = false })
    Label("level")
    for _, key in ipairs({ "minLevel", "maxLevel" }) do
        local field = C.Number(body, 120, 44)
        field:SetPlaceholder(UI:T(key))
        field.box:SetMaxLetters(3)
        field.box:HookScript("OnEditFocusLost", function(box)
            if drawer:IsOpen() and not drawer.syncing then apply({ [key] = tonumber(box:GetText()) or false }) end
        end)
        field.box:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
        fields[key] = field
    end
    local dungeonOnly = Check("onlySelectedDungeons")
    local recommended = Check("recommendedOnly")

    Label("role")
    local roleMode = C.Choice(body, 208, Choices({ "any", "all" }, { "roleMatchAny", "roleMatchAll" }),
        function(value) apply({ rolesMode = value }) end)
    roleMode:SetHeight(40)
    local roleButtons = {}
    for index, key in ipairs(roles) do
        roleButtons[index] = C.Button(body, UI:T(key), 100, function(button) apply({ [key] = not button.active }) end,
            { variant = "tonal", height = 44, radius = 10 })
    end
    for _, section in ipairs(sections) do
        Label(section.key)
        for _, key in ipairs(section.options) do Check(key) end
    end
    Label("sort")
    local sort = C.Choice(body, 400, Choices(sorts), function(value) apply({ sort = value }) end)
    sort:SetHeight(44)

    local status = C.Text(frame, "", "font14", "muted")
    status:SetPoint("BOTTOMLEFT", 20, 32)
    local done = C.Button(frame, UI:PageText("done"), 88, function() drawer:Close() end,
        { variant = "filled", height = 40 })
    done:SetPoint("BOTTOMRIGHT", -20, 20)
    local reset = C.Button(frame, UI:T("reset"), 88, function()
        local changes = {
            minLevel = false, maxLevel = false, listingKind = "all", rolesMode = "any", sort = "default", notes = false,
        }
        for key in pairs(checks) do changes[key] = false end
        for _, key in ipairs(roles) do changes[key] = false end
        apply(changes)
    end, { height = 40 })
    reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
    status:SetPoint("RIGHT", reset, "LEFT", -8, 0)
    status:SetWordWrap(false)

    function drawer:Reflow()
        if not self:IsOpen() then return end
        local wide = self.category == 2 and parent:GetWidth() >= 680
        local width = math.min(wide and 640 or 460, math.max(340, parent:GetWidth() - 40))
        local height = math.min(746, math.max(180, parent:GetHeight() - 96))
        if self.width == width and self.height == height and self.wide == wide and self.layoutCategory == self.category then return end
        self.width, self.height, self.wide, self.layoutCategory = width, height, wide, self.category
        frame:SetSize(width, height)
        local span = width - 58
        body:SetWidth(span)
        local y = 0
        local function Put(control, x, top, w)
            control:ClearAllPoints()
            control:SetPoint("TOPLEFT", body, "TOPLEFT", x, -top)
            if w then control:SetWidth(w) end
        end
        Put(labels.listingKind, 0, y)
        Put(kind, 0, y + 26, span)
        y = y + 84
        Put(labels.level, 0, y)
        local half = (span - 8) / 2
        Put(fields.minLevel, 0, y + 26, half)
        Put(fields.maxLevel, half + 8, y + 26, half)
        y = y + 78
        dungeonOnly:SetShown(self.category == 2)
        if self.category == 2 then
            Put(dungeonOnly, 0, y, wide and half or span)
            if not wide then y = y + 40 end
        end
        Put(recommended, wide and half + 8 or 0, y, wide and half or span)
        y = y + 52
        Put(labels.role, 0, y + 9)
        Put(roleMode, span - 208, y, 208)
        local third = (span - 16) / 3
        for index, button in ipairs(roleButtons) do Put(button, (index - 1) * (third + 8), y + 46, third) end
        y = y + 104
        local function Section(section, x, top, columns, width)
            Put(labels[section.key], x, top)
            local gap = columns == 2 and 8 or 0
            local cell = (width - gap) / columns
            for index, key in ipairs(section.options) do
                local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
                Put(checks[key], x + column * (cell + gap), top + 24 + row * 36, cell)
            end
            return top + 34 + math.ceil(#section.options / columns) * 36
        end
        if wide then
            Section(sections[2], half + 8, y, 1, half)
            y = Section(sections[1], 0, y, 1, half)
            y = Section(sections[3], 0, y, 2, span)
        else
            for _, section in ipairs(sections) do y = Section(section, 0, y, 1, span) end
        end
        Put(labels.sort, 0, y)
        Put(sort, 0, y + 26, span)
        local contentHeight = y + 70
        body:SetHeight(contentHeight)
        local maximum = math.max(0, contentHeight - height + 144)
        slider:SetMinMaxValues(0, maximum)
        slider:SetValue(math.min(maximum, slider:GetValue()))
        slider:SetShown(maximum > 0)
    end

    function drawer:Sync(category, filters, count)
        self.category, self.syncing = category, true
        local enabled = 0
        for key, check in pairs(checks) do
            check:SetValue(filters[key])
            if filters[key] and (category == 2 or key ~= "onlySelectedDungeons") then enabled = enabled + 1 end
        end
        for index, key in ipairs(roles) do
            roleButtons[index]:SetActive(filters[key])
            if filters[key] then enabled = enabled + 1 end
        end
        for key, field in pairs(fields) do
            if not field.box:HasFocus() then field.box:SetText(filters[key] and tostring(filters[key]) or "") end
            if filters[key] then enabled = enabled + 1 end
        end
        kind:SetValue(filters.listingKind)
        roleMode:SetValue(filters.rolesMode, UI:T(filters.rolesMode == "all" and "roleMatchAll" or "roleMatchAny"))
        sort:SetValue(filters.sort, UI:T(filters.sort))
        if filters.listingKind ~= "all" then enabled = enabled + 1 end
        if filters.sort ~= "default" then enabled = enabled + 1 end
        ctx:SetText(status, UI:PageText("filterCount", enabled, count or 0))
        self.syncing = nil
        self:Reflow()
    end

    function drawer:IsOpen() return scrim:IsShown() end

    function drawer:Open(category, filters, count)
        slider:SetValue(0)
        self:Sync(category, filters, count)
        overlays:Show("find.filters")
    end

    function drawer:Close()
        for _, field in pairs(fields) do field.box:ClearFocus() end
        ctx:CloseMenu()
        overlays:Close("find.filters", "dismissed")
    end

    overlays:Register("find.filters", scrim, {
        modal = true, escape = true, reflow = function() drawer:Reflow() end,
        onClose = function() ctx:CloseMenu() end,
    })

    return drawer
end
