local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local P = A.Presentation
local E = A.Events
local Compat = A.Platform.Compat
local columns = {
    { key = "title", labelKey = "groupTitle", width = 290, min = 140 },
    { key = "activities", labelKey = "activity", width = 240, min = 132, sortable = true },
    { key = "leader", width = 150, min = 108, sortable = true },
    { key = "members", width = 146, min = 124, align = "CENTER", sortable = true },
    { key = "level", width = 52, min = 44, align = "CENTER", sortable = true },
    { key = "age", width = 88, min = 72, align = "RIGHT", sortable = true },
}
local colToSort = { activities = "activity", leader = "leader", members = "members", level = "level", age = "newest" }
local sortToCol = { activity = "activities", leader = "leader", members = "members", level = "level", newest = "age", oldest = "age" }
local relationColors = {
    blocked = { 1, 105 / 255, 112 / 255, 1 },
    bnet = { 104 / 255, 183 / 255, 1, 1 },
    friend = { 192 / 255, 138 / 255, 1, 1 },
    guild = { 124 / 255, 217 / 255, 155 / 255, 1 },
}
local noteColors = {
    recommended = "good", positive = "good", blocked = "warning", caution = "warning", neutral = "muted",
}
local classColorCache = {}
local roleSpecs = { { "tank", "TANK" }, { "healer", "HEALER" }, { "dps", "DAMAGER" } }

local function Text(ctx, parent, text, size, color)
    local label = ctx.C.Text(parent, text, size, color)
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
end

local function ClassColorTable(classFile, fallback)
    if not classFile then return fallback end
    local cached = classColorCache[classFile]
    if cached then return cached end
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = colors and colors[classFile]
    if not color then return fallback end
    cached = { color.r, color.g, color.b, 1 }
    classColorCache[classFile] = cached
    return cached
end

local function LeaderIdentity(result)
    return {
        name = result.leaderName, displayName = result.leaderName, nameKey = result.leaderKey,
        classFile = result.leaderClass, specID = result.leaderSpecID,
    }
end

local function EqualKeys(left, right)
    if not left then return false end
    for key in pairs(left) do if not right[key] then return false end end
    for key in pairs(right) do if not left[key] then return false end end
    return true
end

local function TitleRelationColor(result)
    if result.blocked then return relationColors.blocked end
    if (result.numBNetFriends or 0) > 0 then return relationColors.bnet end
    if result.isFriend or (result.numCharFriends or 0) > 0 then return relationColors.friend end
    if result.isGuildMate or (result.numGuildMates or 0) > 0 then return relationColors.guild end
end

local function SetSafeTitle(ctx, label, result)
    local relColor = TitleRelationColor(result)
    if result.commentSecret then
        label._text = nil
        label:SetText(result.rawComment)
        ctx:Color(label, relColor or ctx.Theme.text)
        return
    end
    local comment = result.comment
    if type(comment) == "string" and comment ~= "" then
        ctx:SetText(label, comment)
        ctx:Color(label, relColor or ctx.Theme.text)
    else
        local fallback = result.activityName ~= "" and result.activityName or UI:T("unknown")
        ctx:SetText(label, fallback)
        ctx:Color(label, relColor or ctx.Theme.muted)
    end
end

local function ReadSavedApplyRoles(group)
    local canTank, canHealer, canDPS = UI:GetAvailableRoles()
    local fallback = group and group.GetRoles and group:GetRoles() or nil
    local roles = {
        tank = canTank and (A:GetSetting("applyRoleTank") == true or (fallback and fallback.tank == true and A:GetSetting("applyRoleTank") == nil)) or false,
        healer = canHealer and (A:GetSetting("applyRoleHealer") == true or (fallback and fallback.healer == true and A:GetSetting("applyRoleHealer") == nil)) or false,
        dps = canDPS and (A:GetSetting("applyRoleDps") == true) or false,
    }
    if not (roles.tank or roles.healer or roles.dps) then
        if canDPS then roles.dps = true
        elseif canHealer then roles.healer = true
        elseif canTank then roles.tank = true end
    end
    return roles, canTank, canHealer, canDPS
end

local function SaveApplyPreferences(group, roles, note)
    A:SetSetting("applyRoleTank", roles.tank == true)
    A:SetSetting("applyRoleHealer", roles.healer == true)
    A:SetSetting("applyRoleDps", roles.dps == true)
    if type(note) == "string" then A:SetSetting("applyNote", note) end
    if group and group.SetRoles then group:SetRoles(roles) end
end

local function CreateApplyDialog(host, ctx, onSubmit, onSaveSettings)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local dialog = { roles = { tank = false, healer = false, dps = true }, avail = { tank = true, healer = true, dps = true }, mode = "apply" }
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("DIALOG")
    C.Fill(scrim, "modalScrim")
    scrim:SetScript("OnClick", function() dialog:Close() end)
    scrim:Hide()

    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetSize(440, 280)
    frame:SetPoint("CENTER", parent, "CENTER")
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:EnableMouse(true)
    C.Shadow(frame, 24)
    C.Panel(frame, "surface", 24)

    local title = Text(ctx, frame, UI:PageText("applySubmit"), "font20", "text")
    title:SetPoint("TOPLEFT", 24, -20)
    title:SetPoint("RIGHT", -56, 0)
    local close = C.IconButton(frame, "close", 32, function() dialog:Close() end)
    close:SetPoint("TOPRIGHT", -14, -14)
    local subtitle = Text(ctx, frame, "", "font13", "muted")
    subtitle:SetPoint("TOPLEFT", 24, -50)
    subtitle:SetPoint("RIGHT", -24, 0)
    subtitle:SetWordWrap(true)
    subtitle:SetMaxLines(2)

    local roleButtons = {}
    local function SyncRoleButtons()
        for key, button in pairs(roleButtons) do
            local avail = dialog.avail[key] == true
            local active = avail and dialog.roles[key] == true
            button:SetEnabled(avail)
            button:SetActive(active)
            button:SetPrimary(active)
            button:SetAlpha(avail and 1 or 0.35)
            if button.roleIcon then button.roleIcon:SetAlpha(active and 1 or 0.65) end
        end
    end
    for index, entry in ipairs(roleSpecs) do
        local key, role = entry[1], entry[2]
        local button = C.Button(frame, UI:T(key), 122, function()
            if not dialog.avail[key] then return end
            dialog.roles[key] = not dialog.roles[key]
            SyncRoleButtons()
        end, { variant = "compact", height = 38, radius = 10, surfaceColors = { "surfaceHigh", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
        button:SetPoint("TOPLEFT", 24 + (index - 1) * 134, -92)
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER", 11, 0)
        local icon = C.Icon(button, 18)
        icon:SetPoint("RIGHT", button.label, "LEFT", -6, 0)
        UI:SetRoleIcon(icon, role)
        button.roleIcon = icon
        roleButtons[key] = button
    end

    local noteEdit = C.Edit(frame, 392, 42, false, false)
    noteEdit:SetPoint("TOPLEFT", 24, -146)
    noteEdit:SetPoint("TOPRIGHT", -24, -146)
    noteEdit:SetPlaceholder(UI:PageText("applyHint"))
    noteEdit.box:SetMaxLetters(90)
    noteEdit.box:SetScript("OnEnterPressed", function() dialog:Confirm() end)

    local autoCheck = C.Checkbox(frame, function(value)
        A:SetSetting("autoApply", value == true)
        if onSaveSettings then onSaveSettings() end
    end, { size = 32, boxSize = 18, radius = 5 })
    autoCheck:SetPoint("BOTTOMLEFT", 20, 22)
    local autoLabel = Text(ctx, frame, UI:T("autoApply"), "font14", "text")
    autoLabel:SetPoint("LEFT", autoCheck, "RIGHT", 4, 0)
    autoCheck:SetHitRectInsets(0, -math.max(60, math.ceil(C.MeasureTextWidth(autoLabel)) + 8), 0, 0)

    local submit = C.Button(frame, UI:T("apply"), 108, function() dialog:Confirm() end,
        { variant = "primary", height = 40, radius = 20 })
    submit:SetPoint("BOTTOMRIGHT", -24, 20)
    local cancel = C.Button(frame, UI:T("cancel"), 88, function() dialog:Close() end,
        { variant = "tonal", height = 40, radius = 20 })
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)

    function dialog:Confirm()
        local chosen = {
            tank = self.avail.tank and self.roles.tank == true or false,
            healer = self.avail.healer and self.roles.healer == true or false,
            dps = self.avail.dps and self.roles.dps == true or false,
        }
        if not (chosen.tank or chosen.healer or chosen.dps) then
            if self.avail.dps then chosen.dps = true
            elseif self.avail.healer then chosen.healer = true
            elseif self.avail.tank then chosen.tank = true end
        end
        local note = noteEdit.box:GetText() or ""
        local target, mode = self.target, self.mode
        self:Close()
        if mode == "settings" then
            if onSaveSettings then onSaveSettings(chosen, note) end
        elseif target then
            onSubmit(target, chosen, note)
        end
    end

    function dialog:Open(result, defaultRoles, mode)
        local canTank, canHealer, canDPS = UI:GetAvailableRoles()
        self.mode = mode or (result and "apply" or "settings")
        self.target = result
        self.avail = { tank = canTank, healer = canHealer, dps = canDPS }
        local base = defaultRoles or { dps = true }
        self.roles = {
            tank = canTank and base.tank == true or false,
            healer = canHealer and base.healer == true or false,
            dps = canDPS and base.dps == true or false,
        }
        if not (self.roles.tank or self.roles.healer or self.roles.dps) then
            if canDPS then self.roles.dps = true
            elseif canHealer then self.roles.healer = true
            elseif canTank then self.roles.tank = true end
        end
        SyncRoleButtons()
        autoCheck:SetValue(A:GetSetting("autoApply") == true)
        if self.mode == "settings" then
            ctx:SetText(title, UI:T("applySettingsTitle"))
            ctx:SetText(subtitle, UI:T("applySettingsHint"))
            ctx:SetText(submit.label, UI:T("save"))
        else
            ctx:SetText(title, UI:PageText("applySubmit"))
            ctx:SetText(subtitle, (result.activityName or UI:T("unknown")) .. " · " .. (result.leaderName or ""))
            ctx:SetText(submit.label, UI:T("apply"))
        end
        noteEdit.box:SetText(A:GetSetting("applyNote") or "")
        overlays:Show("find.apply")
        ctx.Motion:Reveal(frame, "CENTER", parent, "CENTER", 0, 0, 0, 12, theme.windowPageMotionDuration or 0.16)
        noteEdit.box:SetFocus()
    end

    function dialog:Close()
        noteEdit.box:ClearFocus()
        overlays:Close("find.apply", "dismissed")
    end

    overlays:Register("find.apply", scrim, {
        modal = true, escape = true,
        onClose = function()
            ctx.Motion:FinishPlacement(frame)
            noteEdit.box:ClearFocus()
            dialog.target = nil
        end,
    })
    return dialog
end

UI.Pages.find = function(host, container, ctx)
    local C, theme = ctx.C, ctx.Theme
    local page = { rows = {}, ids = {}, categoryButtons = {} }
    local rail = CreateFrame("Frame", nil, container)
    local main = CreateFrame("Frame", nil, container)
    main:SetPoint("TOPRIGHT")
    main:SetPoint("BOTTOMRIGHT")
    local mainSurface = C.Panel(main, "surfaceLow", 24)
    host:Element(main, "find.surface", "find", { root = main, surface = mainSurface })

    local picker, drawer, applyDialog
    local toggle = C.IconButton(rail, nil, 40, function()
        page:SetRailCollapsed(not page.collapsed, true)
        A.Appearance:SaveRailCollapsed(page.collapsed)
    end, { variant = "text", selectionFill = false, radius = 8 })
    toggle.icon:SetTexture(A.UIMedia("sidebar-toggle.tga"))
    toggle:SetPoint("BOTTOMLEFT", 4, 8)
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", 44, 0)

    local refresh = C.IconButton(main, "refresh", 48, function() page:Search() end,
        { iconSize = 22, radius = 24, surfaceColors = { "selected", "refreshHover" } })
    refresh:SetPoint("TOPRIGHT", -24, -24)
    local input = C.Edit(main, 200, 48, false, true)
    input:SetPoint("TOPLEFT", 24, -24)
    input:SetPoint("RIGHT", refresh, "LEFT", -12, 0)
    local searchGlyph = C.Glyph(input, "search", 18)
    searchGlyph:SetPoint("LEFT", input, "LEFT", 16, 0)

    local filterChevron
    local filters = C.Button(input, UI:T("filters"), 84, function()
        if not drawer then
            drawer = UI:NewFilterDrawer(host, ctx, function(changes) page:Apply(changes) end, function(open)
                if filterChevron then filterChevron:SetRotation(open and -math.pi / 2 or 0) end
            end)
        end
        if drawer:IsOpen() then
            drawer:Close()
        else
            drawer:Open(page.category, page.group:GetFilters(), page.visible)
        end
    end, { variant = "text", selectionFill = false, height = 32 })
    filters:SetTextColors("muted", "text", "brand")
    filters.label:ClearAllPoints()
    filters.label:SetPoint("LEFT", filters, "LEFT", 12, 0)
    filterChevron = C.Icon(filters, 12)
    filterChevron:SetTexture(theme.media .. "chevron.tga")
    filterChevron:SetVertexColor(unpack(theme.muted))
    filterChevron:SetPoint("RIGHT", filters, "RIGHT", -10, 0)
    filters:SetPoint("RIGHT", input, "RIGHT", -8, 0)

    local mode = C.Button(input, UI:T("searchModeTitle"), 64, function()
        local current = page.group:GetFilters()
        page:Apply({ searchMode = current.searchMode == "leader" and "activity" or "leader" })
    end, { variant = "text", selectionFill = false, height = 32 })
    mode:SetTextColors("muted", "text", "onSecondaryContainer")
    mode:SetPoint("RIGHT", filters, "LEFT", -2, 0)

    local clear = C.IconButton(input, "close", 24, function()
        input.box:SetText("")
        page:Apply({ keyword = "" })
    end, { variant = "text", selectionFill = false, iconSize = 12 })
    clear:SetPoint("RIGHT", mode, "LEFT", -4, 0)

    input.box:ClearAllPoints()
    input.box:SetPoint("TOPLEFT", input, "TOPLEFT", 42, -4)
    input.box:SetPoint("BOTTOMLEFT", input, "BOTTOMLEFT", 42, 4)
    input.box:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    input.box:HookScript("OnSizeChanged", function(box, width)
        if input.placeholder then input.placeholder:SetWidth(math.max(1, width)) end
    end)
    input.box:HookScript("OnTextChanged", function(box, userInput)
        if page.active and userInput then page:Apply({ keyword = box:GetText() }) end
    end)
    input.box:SetScript("OnEnterPressed", function(box)
        box:ClearFocus()
        page:Search()
    end)

    local appBar = CreateFrame("Frame", nil, main)
    appBar:SetHeight(44)
    appBar:SetPoint("TOPLEFT", 24, -84)
    appBar:SetPoint("TOPRIGHT", -24, -84)
    C.Panel(appBar, "surfaceContainer", 12)
    local appButton = C.Button(appBar, UI:T("applications") .. "  0 / 5", 136, function(button)
        page:OpenApplicationsMenu(button)
    end, { variant = "text", selectionFill = false, height = 32 })
    appButton:SetTextColors("text", "brand", "brand")
    appButton:SetPoint("LEFT", 12, 0)
    local appSummary = Text(ctx, appBar, UI:T("noActiveApplications"), "font13", "dim")
    appSummary:SetPoint("LEFT", appButton, "RIGHT", 6, 0)
    local autoAccept = C.Check(appBar, UI:T("autoAcceptInvite"), function(value)
        A:SetSetting("autoAcceptInvite", value == true)
    end)
    autoAccept:SetHeight(26)
    autoAccept.label:ClearAllPoints()
    autoAccept.track:ClearAllPoints()
    autoAccept.track:SetPoint("RIGHT", autoAccept, "RIGHT", 0, 0)
    autoAccept.label:SetPoint("RIGHT", autoAccept.track, "LEFT", -8, 0)
    autoAccept:SetWidth(math.ceil(C.MeasureTextWidth(autoAccept.label)) + (ctx.Theme.switchWidth or 44) + 10)
    autoAccept:SetPoint("RIGHT", -14, 0)

    local autoApply = C.Check(appBar, "", function(value)
        A:SetSetting("autoApply", value == true)
    end)
    autoApply:SetSize(ctx.Theme.switchWidth or 44, 26)
    autoApply.track:ClearAllPoints()
    autoApply.track:SetPoint("CENTER")
    autoApply:SetPoint("RIGHT", autoAccept, "LEFT", -12, 0)

    local applyRoleButton = C.Button(appBar, UI:T("autoApply"), 96, function()
        page:OpenApplySettings()
    end, { variant = "text", selectionFill = false, height = 28 })
    applyRoleButton:SetTextColors("muted", "text", "brand")
    applyRoleButton.label:ClearAllPoints()
    applyRoleButton.label:SetPoint("RIGHT", applyRoleButton, "RIGHT", -4, 0)
    applyRoleButton.roleIcons = {}
    for index, entry in ipairs(roleSpecs) do
        local icon = C.Icon(applyRoleButton, 15)
        UI:SetRoleIcon(icon, entry[2])
        icon:Hide()
        applyRoleButton.roleIcons[entry[1]] = icon
    end
    applyRoleButton:SetPoint("RIGHT", autoApply, "LEFT", -4, 0)

    local lycheeToggle = C.Button(appBar, UI:T("lycheeOnly"), 112, function()
        local current = page.group:GetFilters()
        page:Apply({ lycheeOnly = not current.lycheeOnly })
    end, { variant = "compact", height = 28, radius = 8, surfaceColors = { "surfaceHigh", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
    lycheeToggle:SetWidth(math.max(96, math.ceil(C.MeasureTextWidth(lycheeToggle.label)) + 24))
    lycheeToggle:SetPoint("RIGHT", applyRoleButton, "LEFT", -10, 0)
    appSummary:SetPoint("RIGHT", lycheeToggle, "LEFT", -10, 0)

    local activity = Text(ctx, main, "", "font24", "text")
    activity:SetPoint("TOPLEFT", 24, -144)
    local count = Text(ctx, main, "", "font16", "dim")
    count:SetPoint("TOPRIGHT", -24, -147)
    activity:SetPoint("RIGHT", count, "LEFT", -16, 0)

    local definitions = {}
    for index, entry in ipairs(columns) do
        definitions[index] = {
            key = entry.key, label = UI:T(entry.labelKey or entry.key), width = entry.width, min = entry.min,
            align = entry.align, sortable = entry.sortable,
        }
    end
    local list
    local header = C.TableHeader(main, definitions, {
        onPreferenceChanged = function(control, changes) A.Appearance:SaveTableState(control, changes) end,
        onSort = function(key, descending)
            if key == "age" then
                page:Apply({ sort = descending and "oldest" or "newest", sortDescending = descending })
            elseif colToSort[key] then
                page:Apply({ sort = colToSort[key], sortDescending = descending })
            end
        end,
        onLayout = function()
            if list then
                for _, row in ipairs(list.rows) do page:LayoutRow(row) end
            end
        end,
    })
    header:SetPoint("TOPLEFT", 24, -184)
    header:SetState(A.Appearance:GetTableState("findResults"))
    list = C.List(main, 640, 1, 53, function(id, button, row) page:Select(id, button, row) end,
        function(row, id) page:Tooltip(row, id) end)
    page.list = list
    list:SetGutter(14)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    list:SetStyle({ singleLine = true, alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local empty = Text(ctx, main, "", "font24", "muted")
    empty:SetPoint("CENTER", list, "CENTER", 0, 32)
    local search = C.Button(main, UI:T("search"), 144, function() page:Search() end,
        { variant = "primary", height = 40 })
    search:SetPoint("TOP", empty, "BOTTOM", 0, -24)

    local actOrdered, actMatched, actOthers, actSeen = {}, {}, {}, {}

    local function CollectRowActivities(result, filters)
        wipe(actOrdered)
        wipe(actMatched)
        wipe(actOthers)
        wipe(actSeen)
        local hasFilter = filters and (next(filters.selectedActivities) ~= nil or next(filters.selectedGroups) ~= nil)
        local F = page.group and page.group.FilterSort
        for _, item in ipairs(result.activities or {}) do
            local label = item.shortName or item.name or ""
            if label ~= "" and not actSeen[label] then
                actSeen[label] = true
                if hasFilter and F and F.ActivitySelected(item, filters) then
                    actMatched[#actMatched + 1] = item
                else
                    actOthers[#actOthers + 1] = item
                end
            end
        end
        for index = 1, #actMatched do actOrdered[#actOrdered + 1] = actMatched[index] end
        for index = 1, #actOthers do actOrdered[#actOrdered + 1] = actOthers[index] end
        return actOrdered, #actMatched, #actOrdered
    end

    local function RenderActivityCell(row, result)
        local cell = header.columns.activities
        local baseX = (cell and cell.x or 0) + 6
        local colWidth = math.max(60, (cell and cell.width or 240) - 12)
        local filters = page.cachedFilters or (page.group and page.group:GetFilters())
        local ordered, matchedCount, total = CollectRowActivities(result, filters)
        local p1, p2, more = row.actPairs[1], row.actPairs[2], row.activityMore
        if total == 0 then
            UI:SetActivityIcon(p1.icon, result)
            p1.icon:ClearAllPoints()
            p1.icon:SetPoint("LEFT", row, "LEFT", baseX, 0)
            p1.icon:Show()
            ctx:SetText(p1.label, result.activityName ~= "" and result.activityName or UI:T("unknown"))
            p1.label:ClearAllPoints()
            p1.label:SetPoint("LEFT", p1.icon, "RIGHT", 6, 0)
            p1.label:SetWidth(math.max(1, colWidth - 26))
            p1.label:Show()
            p2.icon:Hide()
            p2.label:Hide()
            more:Hide()
            return
        end

        local wantSecond = total >= 2 and (matchedCount >= 2 or matchedCount == 0)
        local name1 = ordered[1].shortName or ordered[1].name or ""
        ctx:SetText(p1.label, name1)
        p1.label:SetWidth(0)
        local w1 = math.ceil(p1.label:GetStringWidth())

        local showSecond = false
        local w2 = 0
        if wantSecond then
            local name2 = ordered[2].shortName or ordered[2].name or ""
            ctx:SetText(p2.label, name2)
            p2.label:SetWidth(0)
            w2 = math.ceil(p2.label:GetStringWidth())
            local extra2 = total > 2 and 28 or 0
            if 22 + 5 + w1 + 10 + 22 + 5 + w2 + extra2 <= colWidth then
                showSecond = true
            end
        end

        local shown = showSecond and 2 or 1
        local remain = total - shown
        local moreReserve = remain > 0 and 28 or 0

        UI:SetActivityIcon(p1.icon, ordered[1])
        p1.icon:ClearAllPoints()
        p1.icon:SetPoint("LEFT", row, "LEFT", baseX, 0)
        p1.icon:Show()
        p1.label:ClearAllPoints()
        p1.label:SetPoint("LEFT", p1.icon, "RIGHT", 5, 0)
        if showSecond then
            p1.label:SetWidth(w1 + 2)
            p1.label:Show()
            local x2 = baseX + 22 + 5 + w1 + 10
            UI:SetActivityIcon(p2.icon, ordered[2])
            p2.icon:ClearAllPoints()
            p2.icon:SetPoint("LEFT", row, "LEFT", x2, 0)
            p2.icon:Show()
            p2.label:ClearAllPoints()
            p2.label:SetPoint("LEFT", p2.icon, "RIGHT", 5, 0)
            p2.label:SetWidth(w2 + 2)
            p2.label:Show()
            if remain > 0 then
                more:ClearAllPoints()
                more:SetPoint("LEFT", row, "LEFT", x2 + 22 + 5 + w2 + 6, 0)
                ctx:SetText(more, "+" .. remain)
                more:Show()
            else
                more:Hide()
            end
        else
            local maxW1 = math.max(1, colWidth - 27 - moreReserve)
            local usedW1 = math.min(w1 + 2, maxW1)
            p1.label:SetWidth(usedW1)
            p1.label:Show()
            p2.icon:Hide()
            p2.label:Hide()
            if remain > 0 then
                more:ClearAllPoints()
                more:SetPoint("LEFT", row, "LEFT", baseX + 22 + 5 + usedW1 + 4, 0)
                ctx:SetText(more, "+" .. remain)
                more:Show()
            else
                more:Hide()
            end
        end
    end

    function page:LayoutRow(row)
        for _, entry in ipairs(columns) do
            local cell, label = header.columns[entry.key], row.cells[entry.key]
            if label then
                local inset, reserved = 6, 6
                if entry.key == "title" then inset = 12 end
                if entry.key == "leader" then reserved = 22 end
                label:ClearAllPoints()
                label:SetPoint("LEFT", row, "LEFT", cell.x + inset, 0)
                label:SetWidth(math.max(1, cell.width - inset - reserved))
            end
        end
        if row.actPairs and row.key and self.rows[row.key] then
            RenderActivityCell(row, self.rows[row.key])
        end
        local memberCell = header.columns.members
        row.squad:ClearAllPoints()
        row.squad:SetPoint("LEFT", row, "LEFT", memberCell.x + 6, -3)
        row.squad:SetAvailableWidth(math.max(40, memberCell.width - 10))
    end

    function page:InitRow(row)
        row.title:Hide()
        row.meta:Hide()
        row.cells = {}
        for _, entry in ipairs(columns) do
            if entry.key ~= "activities" then
                local color = entry.key == "age" and "muted" or "text"
                local label = Text(ctx, row, "", "font16", color)
                C.SetLineHeight(label, "line22", true)
                label:SetJustifyH(entry.align or "LEFT")
                row.cells[entry.key] = label
            end
        end
        row.actPairs = {}
        for index = 1, 2 do
            local icon = C.GameIcon(row, 22)
            icon:Hide()
            local label = Text(ctx, row, "", "font14", "text")
            C.SetLineHeight(label, "line20", true)
            label:Hide()
            row.actPairs[index] = { icon = icon, label = label }
        end
        row.activityMore = Text(ctx, row, "", "font12", "muted")
        row.activityMore:Hide()
        row.badge = C.Icon(row, 8)
        row.badge:SetPoint("LEFT", row.cells.leader, "RIGHT", 5, 0)
        row.squad = UI.Members:CreateRoster(row, 23, 4)
        self:LayoutRow(row)
        row:HookScript("OnLeave", function()
            if self.tooltipRow == row then UI:HideTooltip(false) end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:HookScript("OnHide", function()
            if self.tooltipRow == row then self:HideTooltip() end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:SetScript("OnDoubleClick", function(control, button)
            if button ~= "LeftButton" or self.clickRow ~= control or not control._hitVisible then return end
            local result = self.rows[control.key]
            if result and result.id == self.clickID and result.partyGUID == self.clickGUID and result.leaderName == self.clickName then
                if result.isLychee then
                    if A:GetSetting("autoApply") == true then
                        local saved = ReadSavedApplyRoles(self.group)
                        if saved.tank or saved.healer or saved.dps then
                            self:SubmitApply(result, saved, A:GetSetting("applyNote") or "")
                        else
                            self:OpenApply(result)
                        end
                    else
                        self:OpenApply(result)
                    end
                else
                    self:Whisper(result)
                end
            end
            self.clickRow = nil
        end)
    end
    list:SetRowInitializer(function(row) page:InitRow(row) end)

    local function Render(row, id)
        local result = page.rows[id]
        if not result then return end
        row.squad:Update(result.rosterMembers, result.rosterCounts, result.maxNumPlayers, nil, result.leaderKey,
            result.numMembers, result.id)
        SetSafeTitle(ctx, row.cells.title, result)
        RenderActivityCell(row, result)
        ctx:SetText(row.cells.level, result.leaderLevel and tostring(result.leaderLevel) or "—")
        ctx:SetText(row.cells.leader, result.leaderName or UI:T("unknown"))

        local app = page.group:GetApplicationForGUID(result.partyGUID)
        if app and app.status ~= "cancelled" then
            ctx:SetText(row.cells.age, UI:T(app.status))
            ctx:Color(row.cells.age, UI:StatusColor(app.status))
        else
            ctx:SetText(row.cells.age, P.FormatAge(result.age))
            ctx:Color(row.cells.age, theme.muted)
        end

        local leaderColor = result.blocked and relationColors.blocked
            or ClassColorTable(result.leaderClass, theme.text)
        ctx:Color(row.cells.leader, leaderColor)

        local dotColor
        if result.blocked then
            dotColor = relationColors.blocked
        elseif result.noteType and noteColors[result.noteType] then
            dotColor = theme[noteColors[result.noteType]]
        elseif (result.numBNetFriends or 0) > 0 then
            dotColor = relationColors.bnet
        elseif result.isFriend or (result.numCharFriends or 0) > 0 then
            dotColor = relationColors.friend
        elseif result.isGuildMate or (result.numGuildMates or 0) > 0 then
            dotColor = relationColors.guild
        elseif result.isLychee then
            dotColor = theme.brand or theme.accent
        end
        row.badge:SetShown(dotColor ~= nil)
        if dotColor then
            row.badge:SetTexture(theme.media .. "circle.tga")
            row.badge:SetVertexColor(unpack(dotColor))
        end
    end

    function page:EnsureApplyDialog()
        if not applyDialog then
            applyDialog = CreateApplyDialog(host, ctx, function(target, chosen, note)
                SaveApplyPreferences(self.group, chosen, note)
                self:SubmitApply(target, chosen, note)
            end, function(chosen, note)
                if chosen then SaveApplyPreferences(self.group, chosen, note) end
                self:SyncApplications()
            end)
        end
        return applyDialog
    end

    function page:SubmitApply(target, chosen, note)
        local ok, err = self.group:ApplyToResult(target.id, target.partyGUID, target.leaderName, chosen, note)
        if ok then
            UI:ShowNotice(UI:PageText("applySent"))
            self:SyncApplications()
            self:UpdateResults({ [target.id] = true })
        elseif err then
            UI:ShowNotice(err)
        end
    end

    function page:OpenApply(result)
        if not result or not result.isLychee then return end
        local saved = ReadSavedApplyRoles(self.group)
        self:EnsureApplyDialog():Open(result, saved, "apply")
    end

    function page:OpenApplySettings()
        local saved = ReadSavedApplyRoles(self.group)
        self:EnsureApplyDialog():Open(nil, saved, "settings")
    end

    function page:OpenApplicationsMenu(anchor)
        local apps = self.group:GetApplications(self.category)
        if #apps == 0 then
            UI:ShowNotice(UI:T("noActiveApplications"))
            return
        end
        local items = {}
        for _, app in ipairs(apps) do
            local active = app.status == "applied" or app.status == "invited"
            items[#items + 1] = {
                value = app.partyGUID,
                label = (app.activityName ~= "" and app.activityName or UI:T("unknown"))
                    .. " · " .. (app.leaderName or "") .. " (" .. UI:T(app.status) .. ")",
                disabled = not active,
            }
        end
        ctx:OpenMenu(anchor, items, function(guid)
            local ok, err = self.group:CancelApplication(guid)
            if not ok and err then UI:ShowNotice(err) end
            self:SyncApplications()
        end)
    end

    function page:SyncApplications()
        local active = self.group:GetActiveApplicationCount()
        ctx:SetText(appButton.label, UI:T("applications") .. "  " .. active .. " / 5")
        appButton:SetWidth(math.ceil(appButton.label:GetStringWidth()) + 20)
        autoAccept:SetValue(A:GetSetting("autoAcceptInvite") == true)
        autoApply:SetValue(A:GetSetting("autoApply") == true)
        local savedRoles = ReadSavedApplyRoles(self.group)
        local shownRoles = {}
        for _, entry in ipairs(roleSpecs) do
            local key = entry[1]
            local icon = applyRoleButton.roleIcons[key]
            if savedRoles[key] then
                shownRoles[#shownRoles + 1] = icon
                icon:Show()
            else
                icon:Hide()
            end
        end
        local iconSpan = #shownRoles > 0 and (#shownRoles * 17 + 4) or 0
        for index, icon in ipairs(shownRoles) do
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", applyRoleButton, "LEFT", 6 + (index - 1) * 17, 0)
        end
        local labelW = math.ceil(C.MeasureTextWidth(applyRoleButton.label))
        applyRoleButton:SetWidth(iconSpan + labelW + 12)
        local apps = self.group:GetApplications(self.category)
        if #apps == 0 then
            ctx:SetText(appSummary, UI:T("noActiveApplications"))
        else
            local parts = {}
            for index = 1, math.min(#apps, 3) do
                local app = apps[index]
                parts[index] = (app.activityName ~= "" and app.activityName or app.leaderName or "")
                    .. " (" .. UI:T(app.status) .. ")"
            end
            ctx:SetText(appSummary, table.concat(parts, " · "))
        end
    end

    function page:OpenPicker(anchor, category)
        local catInfo = self.group:GetCategory(category)
        local activities = self.group:GetActivities(category)
        if category == 120 or (catInfo and catInfo.autoChooseActivity) or #activities <= 1 then
            if picker and picker:IsOpen() then picker:Close() end
            self:SetCategory(category)
            if self:Apply({ selectedActivities = {}, selectedGroups = {} }) then self:Search(nil, true) end
            return
        end
        if not picker then
            picker = UI:NewActivityPicker(host, ctx, function(selected, ids, selectedActivities, selectedGroups)
                self:SetCategory(selected)
                if self:Apply({ selectedActivities = selectedActivities, selectedGroups = selectedGroups }) then
                    self:Search(ids, true)
                end
            end)
        end
        local current = self.group:GetFilters(category)
        picker:Open(anchor, category, current.selectedActivities, current.selectedGroups)
    end

    function page:LayoutRail(width)
        self.railWidth = width
        local labelAlpha = math.max(0, math.min(1, (width - 52) / 96))
        local toggleInset = 4 + 4 * labelAlpha
        main:SetPoint("TOPLEFT", container, "TOPLEFT", width + 16, 0)
        main:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", width + 16, 0)
        toggle:SetWidth(width - 2 * toggleInset)
        toggle:SetPoint("BOTTOMLEFT", toggleInset, 8)
        toggle.icon:SetPoint("CENTER", toggle, "LEFT", 20, 0)
        ctx:SetText(toggle.label, UI:PageText("collapse"))
        toggle.label:SetShown(labelAlpha > 0)
        toggle.label:SetAlpha(labelAlpha)
        for _, button in ipairs(self.categoryButtons) do
            button:SetWidth(width - 8)
            button.label:SetShown(labelAlpha > 0)
            button.label:SetAlpha(labelAlpha)
            button.label:SetWidth(math.max(1, width - 58))
            button.icon:SetPoint("LEFT", 8 + 4 * labelAlpha, 0)
        end
        if self.width then self:LayoutColumns(self.width) end
        if picker then picker:Reflow() end
    end

    function page:SetRailCollapsed(collapsed, animate)
        self.collapsed = collapsed
        ctx.Motion:Rect(rail, 0, 0, collapsed and 48 or 208, self.height or container:GetHeight(), animate and .18 or 0)
    end

    rail:HookScript("OnSizeChanged", function(_, width)
        if page.railWidth ~= width then page:LayoutRail(width) end
    end)

    function page:RefreshCategories()
        local categories = self.group:GetCategories()
        for index, category in ipairs(categories) do
            local button = self.categoryButtons[index]
            if not button then
                button = C.Navigation(rail, "", 200, function(control) self:OpenPicker(control, control.category) end,
                    "plus", { height = 48, radius = 8 })
                button:SetPoint("TOPLEFT", 4, -(8 + (index - 1) * 48))
                button.icon:SetSize(24, 24)
                self.categoryButtons[index] = button
            end
            button.category = category.id
            local label, icon = UI:PageCategory(category.id)
            ctx:SetText(button.label, label)
            button.icon:SetTexture(icon)
            button:SetActive(category.id == self.category)
            button:Show()
        end
        for index = #categories + 1, #self.categoryButtons do self.categoryButtons[index]:Hide() end
        self:LayoutRail(rail:GetWidth())
    end

    function page:SyncScope(current)
        if self.scopeCategory == self.category and EqualKeys(self.scopeActivities, current.selectedActivities)
            and EqualKeys(self.scopeGroups, current.selectedGroups) then return end
        self.scopeCategory, self.scopeActivities, self.scopeGroups = self.category, current.selectedActivities, current.selectedGroups
        local names = {}
        if next(current.selectedActivities) or next(current.selectedGroups) then
            for _, entry in ipairs(self.group:GetActivityGroups(self.category)) do
                if current.selectedGroups[entry.key] then
                    names[#names + 1] = entry.name
                else
                    for _, area in ipairs(entry.children or {}) do
                        if current.selectedGroups[area.key] then names[#names + 1] = area.name end
                    end
                    for _, item in ipairs(entry.variants) do
                        if current.selectedActivities[item.id] and not current.selectedGroups[item.areaKey] then
                            names[#names + 1] = item.shortName or item.name
                        end
                    end
                end
            end
        end
        ctx:SetText(activity, #names > 0 and table.concat(names, " · ") or UI:PageCategory(self.category))
    end

    local function CountActiveFilters(current, category)
        local n = 0
        for _, key in ipairs({ "lycheeOnly", "recommendedOnly", "tank", "healer", "dps", "sameClass",
            "friendsOnly", "guildOnly", "hideBlocked", "minLevel", "maxLevel" }) do
            if current[key] then n = n + 1 end
        end
        if category == 2 and current.onlySelectedDungeons then n = n + 1 end
        return n
    end

    function page:SyncPreferences()
        local current = self.group:GetFilters()
        self.cachedFilters = current
        local modeText = UI:T(current.searchMode == "leader" and "leader" or "searchModeTitle")
        ctx:SetText(mode.label, modeText)
        mode:SetWidth(math.max(52, math.ceil(C.MeasureTextWidth(mode.label)) + 20))
        local activeFilters = CountActiveFilters(current, self.category)
        local filterText = activeFilters > 0 and (UI:T("filters") .. " " .. activeFilters) or UI:T("filters")
        ctx:SetText(filters.label, filterText)
        filters:SetWidth(math.max(72, math.ceil(C.MeasureTextWidth(filters.label)) + 36))
        filters:SetActive(activeFilters > 0)
        local sortCol = sortToCol[current.sort]
        local sortDesc = current.sort == "oldest" or (current.sort ~= "newest" and current.sortDescending == true)
        if header.state.sortKey ~= sortCol or header.state.descending ~= sortDesc then
            header:SetSort(sortCol, sortDesc, false)
        end
        input:SetPlaceholder(UI:T(current.searchMode == "leader" and "searchByLeader" or "searchByActivity"))
        if not input.box:HasFocus() then input.box:SetText(current.keyword) end
        clear:SetShown(current.keyword ~= "" or input.box:GetText() ~= "")
        local lycheeActive = current.lycheeOnly == true
        lycheeToggle:SetActive(lycheeActive)
        lycheeToggle:SetPrimary(lycheeActive)
        self:SyncScope(current)
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, current, self.visible) end
    end

    function page:Apply(changes)
        local ok, message = self.group:SetFilters(changes)
        if not ok and message then UI:ShowNotice(message) end
        self:SyncPreferences()
        return ok
    end

    function page:SetCategory(category)
        if category ~= self.category then
            self.category = category
            self.group:SetCategory(category)
            self:RefreshCategories()
            self:SyncApplications()
        end
    end

    function page:Search(ids, newSelection)
        input.box:ClearFocus()
        local state, pending = self.group:GetSearchState()
        local ok, message
        if pending and not newSelection and state ~= "searching" then ok, message = self.group:SubmitPendingSearchFromClick()
        else ok, message = self.group:SearchFromClick(self.category, ids) end
        if not ok and message then UI:ShowNotice(message) end
        self:UpdateStatus()
    end

    function page:UpdateStatus()
        local state, pending = self.group:GetSearchState()
        local busy = state == "searching"
        if ctx.Motion and ctx.Motion.Spin then
            ctx.Motion:Spin(refresh.icon, busy, 0.9)
        end
        local message
        if busy then message = UI:T("searching")
        elseif state == "failed" or state == "throttled" then message = self.group:GetSearchError()
        elseif state == "idle" then message = UI:PageText("startSearch")
        elseif (self.visible or 0) == 0 then
            message = (self.total or 0) > 0 and UI:T("noFilteredResults") or UI:PageText("noListings")
        end
        ctx:SetText(empty, message or "")
        empty:SetShown(message ~= nil)
        search:SetShown(state == "idle" or state == "failed" or state == "throttled" or (state == "done" and pending))
        header:SetShown(state == "done" and (self.visible or 0) > 0)
        list:SetShown(state == "done" and (self.visible or 0) > 0)
    end

    function page:UpdateResults(changedKeys, full)
        local view = self.group:GetResultsView()
        local ids = self.ids
        local countRows = #view.rows
        for index = 1, countRows do ids[index] = view.rows[index].id end
        for index = countRows + 1, #ids do ids[index] = nil end
        changedKeys = changedKeys or view.changedKeys
        self.rows, self.visible, self.total = view.byID, countRows, view.total
        if full then list:SetItems(ids, Render) else list:SetItems(ids, Render, changedKeys) end
        ctx:SetText(count, UI:PageText("resultCount", self.visible, self.total or 0))
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, self.group:GetFilters(), self.visible) end
        self:UpdateStatus()
        if self.tooltipRow then
            local row = self.tooltipRow
            if self.tooltipID ~= row.key or not view.byID[row.key] then self:HideTooltip()
            elseif full or changedKeys[row.key] then self:Tooltip(row, row.key) end
        end
    end

    function page:Whisper(result)
        local ok, reason = self.group:WhisperResult(result.id, result.partyGUID, result.leaderName)
        if not ok and reason then UI:ShowNotice(reason) end
    end

    function page:HideTooltip()
        self.tooltipRow, self.tooltipID = nil, nil
        UI:HideTooltip(true)
    end

    function page:Tooltip(row, id)
        if host.overlays:HasModal() or ctx:IsMenuOpen() then return end
        local result = self.rows[id]
        if not result then return end
        local detail = self.group:GetResultDetails(id)
        if UI:ShowTooltip(row, result, { source = "search", details = detail }) then
            self.tooltipRow, self.tooltipID = row, id
        end
    end

    function page:Select(id, button, row)
        local result = self.rows[id]
        if not result then return end
        if button == "LeftButton" then
            self.clickRow, self.clickID, self.clickGUID, self.clickName = row, id, result.partyGUID, result.leaderName
            return
        end
        self.clickRow = nil
        self:HideTooltip()
        local identity = LeaderIdentity(result)
        local canNote = result.leaderKey and A:GetSetting("notesEnabled")
        local app = self.group:GetApplicationForGUID(result.partyGUID)
        local isApplied = app and (app.status == "applied" or app.status == "invited")
        local menu = {}
        if result.isLychee then
            if isApplied then
                menu[#menu + 1] = { value = "cancelApp", label = UI:T("cancelApplication") }
            else
                menu[#menu + 1] = { value = "apply", label = UI:T("apply") }
            end
        end
        menu[#menu + 1] = { value = "whisper", label = UI:PageText("whisperLeader"), disabled = not (result.leaderName and result.partyGUID) }
        menu[#menu + 1] = { value = "edit", label = UI:T("edit") .. " · " .. UI:T("notes"), disabled = not canNote }
        menu[#menu + 1] = { value = "blocked", label = UI:PageText("block"), disabled = not canNote }
        menu[#menu + 1] = { value = "recommended", label = UI:PageText("recommend"), disabled = not canNote }
        menu[#menu + 1] = { value = "copy", label = UI:PageText("copyLeader"), disabled = not result.leaderName }

        ctx:OpenMenu(row, menu, function(action)
            if action == "apply" then
                self:OpenApply(result)
            elseif action == "cancelApp" then
                local ok, err = self.group:CancelApplication(result.partyGUID)
                if not ok and err then UI:ShowNotice(err) end
                self:SyncApplications()
                self:UpdateResults({ [result.id] = true })
            elseif action == "whisper" then
                self:Whisper(result)
            elseif action == "copy" then
                UI:OpenTransferModal({ title = UI:PageText("copyLeader"), text = result.leaderName })
            elseif action == "edit" then
                UI:OpenNoteEditor(identity)
            else
                local savedNotes, unavailable = UI:GetNotes()
                if not savedNotes then savedNotes, unavailable = A:EnsureModule("notes") end
                if savedNotes then
                    local note, err = savedNotes:Save(identity, { rating = action })
                    if not note and err then UI:ShowNotice(err) end
                elseif unavailable then
                    UI:ShowNotice(unavailable)
                end
            end
        end, { cursor = true })
    end

    function page:Enter(params)
        if self.active then return end
        self.active = true
        self.group = UI:GetGroup()
        self.category = tonumber(A.FindPreferences:InitialCategory())
        self:SetRailCollapsed(A.Appearance:GetRailCollapsed(), false)
        self.group:Attach(self, "search")
        self.group:SetCategory(self.category)
        self.group:Subscribe(function(event, changedKeys)
            if event == "results" then
                self:UpdateResults(changedKeys)
            elseif event == "search" then
                self:UpdateStatus()
            elseif event == "applications" then
                self:SyncApplications()
                self:UpdateResults(nil, true)
            elseif event == "activities" then
                self.scopeCategory = nil
                self:RefreshCategories()
                self:SyncPreferences()
            end
        end, self)
        self:RefreshCategories()
        self:SyncPreferences()
        self:SyncApplications()
        self:UpdateResults(nil, true)
    end

    function page:Leave()
        if not self.active then return end
        self.active = nil
        E:OffOwner(self)
        self.group:Detach(self)
        ctx.Motion:FinishRect(rail)
        if ctx.Motion and ctx.Motion.Spin then ctx.Motion:Spin(refresh.icon, false) end
        input.box:ClearFocus()
        if picker then picker:Close() end
        if drawer then drawer:Close() end
        if applyDialog then applyDialog:Close() end
        self:HideTooltip()
        self.clickRow = nil
        self.rows = {}
        self.ids = {}
        list:Clear()
    end

    function page:LayoutColumns(width)
        local mainWidth = math.max(1, width - (self.railWidth or 48) - 16)
        local tableWidth = math.max(1, mainWidth - 48 - 14)
        if self.tableWidth == tableWidth then return end
        self.tableWidth = tableWidth
        header:Layout(tableWidth)
        list:SetWidth(tableWidth + 14)
    end

    function page:Reflow(width, height)
        local heightChanged = self.height ~= height
        local widthChanged = self.width ~= width
        if not heightChanged and not widthChanged then return end
        self.width, self.height = width, height
        if heightChanged then
            self:SetRailCollapsed(self.collapsed, false)
            list:SetViewport(math.max(1, height - 236))
        end
        self:LayoutColumns(width)
        if picker then picker:Reflow() end
        if drawer then drawer:Reflow() end
    end

    function page:OnPreferencesChanged(changes)
        if not self.active then return end
        if changes["settings.font"] or changes["settings.fontScale"] then
            self.tableWidth = nil
            if self.width then self:LayoutColumns(self.width) end
        end
        if changes["settings.autoAcceptInvite"] then
            self:SyncApplications()
        end
        if changes["settings.notesEnabled"] or changes["settings.noteMarks"] or changes["settings.relations"]
            or changes["settings.memberIconShape"] or changes["settings.memberClassBorder"]
            or changes["settings.memberLeaderMark"] or changes["settings.memberIconScale"] then
            if self.width then
                for _, row in ipairs(list.rows) do self:LayoutRow(row) end
            end
            self:UpdateResults(nil, true)
        end
        if changes["settings.rememberFilters"] or changes["settings.defaultSort"]
            or changes["settings.find.categories." .. self.category] then
            self:SyncPreferences()
        end
        if changes["layout.find.railCollapsed"] then
            local collapsed = A.Appearance:GetRailCollapsed()
            if self.collapsed ~= collapsed then self:SetRailCollapsed(collapsed, true) end
        end
    end

    function page:GetMinSize() return 820, 480 end

    return page
end
