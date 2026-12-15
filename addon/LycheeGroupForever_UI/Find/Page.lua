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
    bnet = { 0, 180 / 255, 1, 1 },
    friend = { 196 / 255, 92 / 255, 1, 1 },
    guild = { 64 / 255, 232 / 255, 96 / 255, 1 },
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
    if A:GetSetting("relations") ~= false then
        if result.isBNetFriend or (result.numBNetFriends or 0) > 0 then return relationColors.bnet end
        if result.isCharFriend or result.isFriend or (result.numCharFriends or 0) > 0 then return relationColors.friend end
        if result.isGuildMate or (result.numGuildMates or 0) > 0 then return relationColors.guild end
    end
end

local function SetSafeTitle(ctx, label, result)
    local relColor = TitleRelationColor(result)
    if result.commentSecret then
        label._text = nil
        label:SetText(result.rawComment)
        ctx:Color(label, relColor or ctx.Theme.text)
        return
    end
    local text, isFallback = P.GroupTitle(result)
    ctx:SetText(label, text)
    ctx:Color(label, relColor or (isFallback and ctx.Theme.muted or ctx.Theme.text))
end

local function ReadSavedApplyRoles(group)
    if UI.ResolveSoloRoles then return UI:ResolveSoloRoles(group) end
    local canTank, canHealer, canDPS = UI:GetAvailableRoles()
    return { tank = false, healer = false, dps = canDPS == true }, canTank, canHealer, canDPS
end

local function SaveApplyPreferences(group, roles, note)
    if UI.SaveSoloRoles then return UI:SaveSoloRoles(group, roles, note) end
    if group and group.SetRoles then group:SetRoles(roles) end
end

local function CreateApplyDialog(host, ctx, onSubmit, onSaveSettings)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local dialog = { roles = { tank = false, healer = false, dps = true }, avail = { tank = true, healer = true, dps = true }, mode = "apply" }
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("DIALOG")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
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
        local group = host:GetGroup()
        if group and group.isGuideSandbox then
            group.sandboxAutoApply = value == true
            if onSaveSettings then onSaveSettings() end
            return
        end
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
    dialog.frame = frame
    dialog.submit = submit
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
        local group = host:GetGroup()
        local isSandbox = group and group.isGuideSandbox == true
        autoCheck:SetValue(isSandbox and (group.sandboxAutoApply == true) or (A:GetSetting("autoApply") == true))
        if self.mode == "settings" then
            ctx:SetText(title, UI:T("applySettingsTitle"))
            ctx:SetText(subtitle, UI:T("applySettingsHint"))
            ctx:SetText(submit.label, UI:T("save"))
        else
            ctx:SetText(title, UI:PageText("applySubmit"))
            ctx:SetText(subtitle, (result.activityName or UI:T("unknown")) .. " · " .. (result.leaderName or ""))
            ctx:SetText(submit.label, UI:T("apply"))
        end
        noteEdit.box:SetText(isSandbox and (group.sandboxApplyNote or "") or (A:GetSetting("applyNote") or ""))
        overlays:Show("find.apply")
        ctx.Motion:Reveal(frame, "CENTER", parent, "CENTER", 0, 0, 0, 12, theme.windowPageMotionDuration or 0.16)
        noteEdit.box:SetFocus()
    end

    function dialog:Close()
        noteEdit.box:ClearFocus()
        overlays:Close("find.apply", "dismissed")
    end

    overlays:Register("find.apply", scrim, {
        modal = true, escape = true, content = frame,
        onClose = function()
            ctx.Motion:FinishPlacement(frame)
            noteEdit.box:ClearFocus()
            dialog.target = nil
        end,
    })
    return dialog
end

local function CreateFavoritesPicker(host, ctx, onPick, onRemove)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local overlayKey = "find.favoritesPicker"
    local fp = { byKey = {} }
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("DIALOG")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
    C.Fill(scrim, "modalScrim")
    scrim:SetScript("OnClick", function() fp:Close() end)
    scrim:Hide()
    local frame = CreateFrame("Frame", nil, scrim)
    fp.frame = frame
    frame:SetPoint("CENTER", parent, "CENTER")
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:EnableMouse(true)
    C.Shadow(frame, 28)
    C.Panel(frame, "surface", 28)
    frame.title = C.Text(frame, UI:T("favorites"), "font24", "text")
    frame.title:SetPoint("TOPLEFT", 20, -20)
    frame.title:SetWordWrap(false)
    local close = C.IconButton(frame, "close", 36, function() fp:Close() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", 20, -64)
    panel:SetPoint("BOTTOMRIGHT", -20, 20)
    C.Panel(panel, "surfaceLow", 12)
    local list = C.List(panel, 316, 340, 44, function(key, button)
        local fav = fp.byKey[key]
        if not fav then return end
        if button == "RightButton" then
            onRemove(fav.key)
            return
        end
        fp:Close()
        onPick(fav)
    end)
    list:SetPoint("TOPLEFT", 4, -4)
    list:SetStyle({ singleLine = true, selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    local emptyText = C.Text(panel, UI:T("favoritesEmpty"), "font14", "muted")
    emptyText:SetPoint("CENTER", panel, "CENTER", 0, 0)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetWordWrap(true)

    local function LayoutRow(row)
        row.title:SetPoint("LEFT", 44, 0)
        row.title:SetWidth(math.max(1, row:GetWidth() - 44 - 110))
    end

    list:SetRowInitializer(function(row)
        row.art = C.GameIcon(row, 24)
        row.art:SetPoint("LEFT", 12, 0)
        row.catText = C.Text(row, "", "font12", "dim")
        row.catText:SetJustifyH("RIGHT")
        row.catText:SetWidth(64)
        row.star = C.IconButton(row, nil, 26, function()
            local fav = fp.byKey[row.key]
            if fav then onRemove(fav.key) end
        end, { variant = "text", selectionFill = false, iconSize = 16, radius = 13 })
        row.star.icon:SetTexture(A.UIMedia("favorite-on.tga"))
        row.star:SetPoint("RIGHT", -6, 0)
        row.catText:SetPoint("RIGHT", row.star, "LEFT", -6, 0)
        row:HookScript("OnSizeChanged", LayoutRow)
    end)

    local function Render(row, key)
        local fav = fp.byKey[key]
        if not fav then return end
        local group = UI:GetGroup()
        local sample = fav.activityID and group and group:GetActivity(fav.activityID)
        if sample then
            UI:SetActivityIcon(row.art, sample)
        else
            local _, catIcon = UI:PageCategory(fav.category)
            row.art:SetTexture(catIcon)
            row.art:SetTexCoord(0, 1, 0, 1)
        end
        ctx:SetText(row.title, fav.label)
        ctx:SetText(row.catText, UI:PageCategory(fav.category))
        LayoutRow(row)
    end

    function fp:Refresh()
        local items = A.FindPreferences:GetFavorites()
        local keys, byKey = {}, {}
        for index, fav in ipairs(items) do
            keys[index], byKey[fav.key] = fav.key, fav
        end
        self.byKey = byKey
        list:SetItems(keys, Render)
        emptyText:SetShown(#keys == 0)
    end

    function fp:Reflow(animate)
        if not self:IsOpen() then return end
        local width = math.min(364, math.max(240, parent:GetWidth() - 24))
        local height = math.min(464, math.max(220, parent:GetHeight() - 16))
        if self.width ~= width or self.height ~= height then
            self.width, self.height = width, height
            frame:SetSize(width, height)
            frame.title:SetWidth(width - 80)
            emptyText:SetWidth(width - 72)
            list:SetWidth(width - 48)
            list:SetViewport(math.max(48, height - 92))
        end
        local x, y
        if self.anchor and parent:GetTop() and parent:GetLeft() and self.anchor:GetTop() and self.anchor:GetLeft() then
            y = math.min(math.max(parent:GetTop() - self.anchor:GetTop(), 12), math.max(12, parent:GetHeight() - height - 12))
            x = math.min(math.max(self.anchor:GetRight() - parent:GetLeft() + 8, 12), math.max(12, parent:GetWidth() - width - 12))
        else
            x = math.floor((parent:GetWidth() - width) * 0.5)
            y = math.floor((parent:GetHeight() - height) * 0.5)
        end
        if animate then
            self.x, self.y = x, y
            local offset = theme.findPickerMotionOffset or 8
            local duration = theme.findPickerMotionDuration or 0.16
            ctx.Motion:Reveal(frame, "TOPLEFT", parent, "TOPLEFT", x, -y, -offset, 0, duration)
        elseif x ~= self.x or y ~= self.y then
            self.x, self.y = x, y
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        end
    end

    function fp:Open(anchor)
        self.anchor = anchor
        ctx:SetText(frame.title, UI:T("favorites"))
        ctx:SetText(emptyText, UI:T("favoritesEmpty"))
        self:Refresh()
        list:SetPixelOffset(0, false)
        overlays:Show(overlayKey)
        self:Reflow(true)
    end

    function fp:Close()
        overlays:Close(overlayKey, "dismissed")
    end

    function fp:IsOpen() return scrim:IsShown() end

    overlays:Register(overlayKey, scrim, {
        modal = true,
        escape = true,
        content = frame,
        reflow = function() fp:Reflow(false) end,
        onClose = function()
            ctx.Motion:FinishPlacement(frame)
            list:Clear()
            fp.anchor = nil
        end,
    })

    return fp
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

    local picker, favPicker, drawer, applyDialog
    local toggle = C.IconButton(rail, nil, 40, function()
        page:SetRailCollapsed(not page.collapsed, true)
        if not (page.group and page.group.isGuideSandbox) then
            A.Appearance:SaveRailCollapsed(page.collapsed)
        end
    end, { variant = "text", selectionFill = false, radius = 8 })
    toggle.icon:SetTexture(A.UIMedia("sidebar-toggle.tga"))
    toggle:SetPoint("BOTTOMLEFT", 4, 8)
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", 44, 0)

    local favNav = C.Navigation(rail, UI:T("favorites"), 200, function(control)
        page:OpenFavorites(control)
    end, "plus", { height = 48, radius = 8 })
    favNav.icon:SetSize(22, 22)
    favNav.icon:SetTexture(A.UIMedia("favorite-on.tga"))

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

    local appColumns = {
        { key = "title", labelKey = "groupTitle", width = 220, min = 120 },
        { key = "activity", labelKey = "activity", width = 160, min = 100 },
        { key = "leader", width = 120, min = 90 },
        { key = "status", labelKey = "status", width = 84, min = 72, align = "CENTER" },
        { key = "actions", labelKey = "actions", width = 80, min = 76, align = "RIGHT" },
    }
    local appBar = CreateFrame("Frame", nil, main)
    appBar:SetHeight(44)
    appBar:SetPoint("TOPLEFT", 24, -84)
    appBar:SetPoint("TOPRIGHT", -24, -84)
    C.Panel(appBar, "surfaceContainer", 12)
    local appHeaderBar = CreateFrame("Frame", nil, appBar)
    appHeaderBar:SetHeight(44)
    appHeaderBar:SetPoint("TOPLEFT", 0, 0)
    appHeaderBar:SetPoint("TOPRIGHT", 0, 0)
    local appsTitle = Text(ctx, appHeaderBar, UI:T("applications"), "font14", "text")
    appsTitle:SetPoint("LEFT", 16, 0)
    local appsBadge = CreateFrame("Frame", nil, appHeaderBar)
    appsBadge:SetSize(46, 22)
    appsBadge:SetPoint("LEFT", appsTitle, "RIGHT", 8, 0)
    C.Panel(appsBadge, "surfaceHigh", 11)
    local appsCount = Text(ctx, appsBadge, "0 / 5", "font12", "text")
    appsCount:SetPoint("CENTER")
    local appSummary = Text(ctx, appHeaderBar, UI:T("noActiveApplications"), "font13", "dim")
    appSummary:SetPoint("LEFT", appsBadge, "RIGHT", 10, 0)

    local autoAccept = C.Check(appHeaderBar, UI:T("autoAcceptInvite"), function(value)
        if page.group and page.group.isGuideSandbox then
            page.group.sandboxAutoAccept = value == true
            return
        end
        A:SetSetting("autoAcceptInvite", value == true)
    end)
    autoAccept:SetHeight(26)
    autoAccept.label:ClearAllPoints()
    autoAccept.track:ClearAllPoints()
    autoAccept.track:SetPoint("RIGHT", autoAccept, "RIGHT", 0, 0)
    autoAccept.label:SetPoint("RIGHT", autoAccept.track, "LEFT", -8, 0)
    autoAccept:SetWidth(math.ceil(C.MeasureTextWidth(autoAccept.label)) + (ctx.Theme.switchWidth or 44) + 10)
    autoAccept:SetPoint("RIGHT", -14, 0)

    local autoApply = C.Check(appHeaderBar, "", function(value)
        if page.group and page.group.isGuideSandbox then
            page.group.sandboxAutoApply = value == true
            return
        end
        A:SetSetting("autoApply", value == true)
    end)
    autoApply:SetSize(ctx.Theme.switchWidth or 44, 26)
    autoApply.track:ClearAllPoints()
    autoApply.track:SetPoint("CENTER")
    autoApply:SetPoint("RIGHT", autoAccept, "LEFT", -12, 0)

    local applyRoleButton = C.Button(appHeaderBar, UI:T("autoApply"), 96, function()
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
    appSummary:SetPoint("RIGHT", applyRoleButton, "LEFT", -10, 0)

    local appDefs = {}
    for index, entry in ipairs(appColumns) do
        local labelText = entry.key == "status" and (A:GetLocale() == "enUS" and "Status" or "状态")
            or entry.key == "actions" and (A:GetLocale() == "enUS" and "Action" or "操作")
            or UI:T(entry.labelKey or entry.key)
        appDefs[index] = {
            key = entry.key, label = labelText, width = entry.width, min = entry.min, align = entry.align,
        }
    end
    local appList
    local appHeader = C.TableHeader(appBar, appDefs, {
        onLayout = function()
            if appList then
                for _, row in ipairs(appList.rows) do page:LayoutAppRow(row) end
            end
        end,
    })
    appHeader:SetPoint("TOPLEFT", 12, -44)
    appHeader:Hide()
    appList = C.List(appBar, 600, 1, 44, function() end)
    appList:SetGutter(10)
    appList:SetPoint("TOPLEFT", appHeader, "BOTTOMLEFT", 0, -2)
    appList:SetStyle({ singleLine = true, alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    appList:Hide()
    page.appByGUID, page.appIDs, page.appsHeight = {}, {}, 0

    function page:LayoutAppRow(row)
        if not row.titleCell then return end
        local cols = appHeader.columns
        if not cols or not cols.title then return end
        row.titleCell:ClearAllPoints()
        row.titleCell:SetPoint("LEFT", row, "LEFT", cols.title.x + 8, 0)
        row.titleCell:SetWidth(math.max(1, cols.title.width - 14))
        row.actIcon:ClearAllPoints()
        row.actIcon:SetPoint("LEFT", row, "LEFT", cols.activity.x + 4, 0)
        row.actLabel:ClearAllPoints()
        row.actLabel:SetPoint("LEFT", row.actIcon, "RIGHT", 6, 0)
        row.actLabel:SetWidth(math.max(1, cols.activity.width - 32))
        row.leaderCell:ClearAllPoints()
        row.leaderCell:SetPoint("LEFT", row, "LEFT", cols.leader.x + 6, 0)
        row.leaderCell:SetWidth(math.max(1, cols.leader.width - 12))
        row.statusCell:ClearAllPoints()
        row.statusCell:SetPoint("LEFT", row, "LEFT", cols.status.x + 2, 0)
        row.statusCell:SetWidth(math.max(1, cols.status.width - 4))
        row.cancelBtn:ClearAllPoints()
        row.cancelBtn:SetPoint("RIGHT", row, "LEFT", cols.actions.x + cols.actions.width - 4, 0)
    end

    appList:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.titleCell = Text(ctx, row, "", "font14", "text")
        row.actIcon = C.GameIcon(row, 20)
        row.actLabel = Text(ctx, row, "", "font14", "muted")
        row.leaderCell = Text(ctx, row, "", "font14", "text")
        row.statusCell = Text(ctx, row, "", "font13", "muted")
        row.statusCell:SetJustifyH("CENTER")
        row.cancelBtn = C.Button(row, UI:T("cancel"), 64, function(btn)
            if not btn.partyGUID then return end
            local ok, err = page.group:CancelApplication(btn.partyGUID)
            if not ok and err then UI:ShowNotice(err) end
            page:SyncApplications()
        end, { variant = "tonal", height = 28, radius = 14 })
        page:LayoutAppRow(row)
    end)

    local function RenderAppRow(row, guid)
        local app = page.appByGUID[guid]
        if not app then return end
        local titleText = P.GroupTitle(app)
        ctx:SetText(row.titleCell, titleText)
        UI:SetActivityIcon(row.actIcon, app)
        ctx:SetText(row.actLabel, (app.activityName and app.activityName ~= "") and app.activityName or UI:T("unknown"))
        ctx:SetText(row.leaderCell, app.leaderName or UI:T("unknown"))
        ctx:Color(row.leaderCell, ClassColorTable(app.leaderClass, theme.text))
        ctx:SetText(row.statusCell, UI:T(app.status))
        ctx:Color(row.statusCell, UI:StatusColor(app.status))
        row.cancelBtn.partyGUID = guid
        local canCancel = app.status == "applied" or app.status == "invited"
        row.cancelBtn:SetShown(canCancel)
    end

    local activity = Text(ctx, main, "", "font24", "text")
    activity:SetPoint("TOPLEFT", 24, -144)
    local count = Text(ctx, main, "", "font16", "dim")
    count:SetPoint("TOPRIGHT", -24, -148)

    local lycheeToggle, soloToggle, favButton
    local lycheeActiveRest = { 0.34, 0.16, 0.19, 1 }
    local lycheeActiveHover = { 0.40, 0.19, 0.23, 1 }
    local lycheeActivePress = { 0.45, 0.22, 0.26, 1 }
    local function SoloFilterMode(f)
        if not f then return "all" end
        if f.maxMembers == 1 and (not f.minMembers or f.minMembers == 1) then return "solo" end
        if f.minMembers == 2 and not f.maxMembers then return "group" end
        return "all"
    end
    local soloModeLabels = { all = "soloFilterAll", solo = "soloFilterOnly", group = "soloFilterHide" }
    local soloModeStatus = { all = "soloFilterStatusAll", solo = "soloFilterStatusOnly", group = "soloFilterStatusHide" }
    local function ShowLycheeTooltip(btn)
        local on = page.cachedFilters and page.cachedFilters.lycheeOnly == true
        UI:ShowHintTooltip(btn, UI:T("lycheeOnlyTitle"), UI:T("lycheeOnlyDesc"), {
            width = 272,
            status = UI:T(on and "lycheeOnlyOn" or "lycheeOnlyOff"),
            statusColor = on and theme.good or theme.dim,
            rev = on and "on" or "off",
        })
    end
    local function ShowSoloTooltip(btn)
        local modeKey = SoloFilterMode(page.cachedFilters)
        UI:ShowHintTooltip(btn, UI:T("soloOnlyTitle"), UI:T("soloOnlyDesc"), {
            width = 272,
            status = UI:T(soloModeStatus[modeKey]),
            statusColor = modeKey ~= "all" and theme.good or theme.dim,
            rev = modeKey,
        })
    end
    lycheeToggle = C.Button(main, UI:T("lycheeOnly"), 120, function(btn)
        local current = page.group:GetFilters()
        page:Apply({ lycheeOnly = not current.lycheeOnly })
        if btn:IsMouseOver() then ShowLycheeTooltip(btn) end
    end, { variant = "compact", height = 28, radius = 14, surfaceColors = { "surfaceContainer", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
    local lycheeIcon = C.Icon(lycheeToggle, 16)
    lycheeIcon:SetTexture(A.Media("lychee-logo.tga"))
    lycheeToggle.lycheeIcon = lycheeIcon
    local function LayoutLycheeToggle()
        local textW = math.ceil(C.MeasureTextWidth(lycheeToggle.label))
        local iconSize, gap, padX = 16, 5, 12
        local contentW = iconSize + gap + textW
        local btnW = math.max(96, contentW + padX * 2)
        local startX = math.floor((btnW - contentW) / 2 + 0.5)
        lycheeToggle:SetWidth(btnW)
        lycheeIcon:ClearAllPoints()
        lycheeIcon:SetPoint("LEFT", lycheeToggle, "LEFT", startX, 0)
        lycheeToggle.label:ClearAllPoints()
        lycheeToggle.label:SetPoint("LEFT", lycheeIcon, "RIGHT", gap, 0)
    end
    LayoutLycheeToggle()
    lycheeToggle:SetPoint("RIGHT", count, "LEFT", -12, 0)
    lycheeToggle:HookScript("OnEnter", ShowLycheeTooltip)
    lycheeToggle:HookScript("OnLeave", function(btn)
        if UI.Tooltip and UI.Tooltip:IsOwned(btn) then UI:HideTooltip(true) end
    end)

    soloToggle = C.Button(main, UI:T("soloFilterAll"), 96, function(btn)
        local modeKey = SoloFilterMode(page.group:GetFilters())
        if modeKey == "all" then
            page:Apply({ minMembers = 1, maxMembers = 1 })
        elseif modeKey == "solo" then
            page:Apply({ minMembers = 2, maxMembers = false })
        else
            page:Apply({ minMembers = false, maxMembers = false })
        end
        if btn:IsMouseOver() then ShowSoloTooltip(btn) end
    end, { variant = "compact", height = 28, radius = 14, surfaceColors = { "surfaceContainer", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
    local function LayoutSoloToggle()
        local textW = math.ceil(C.MeasureTextWidth(soloToggle.label))
        soloToggle:SetWidth(math.max(84, textW + 24))
    end
    LayoutSoloToggle()
    soloToggle:SetPoint("RIGHT", lycheeToggle, "LEFT", -8, 0)
    soloToggle:HookScript("OnEnter", ShowSoloTooltip)
    soloToggle:HookScript("OnLeave", function(btn)
        if UI.Tooltip and UI.Tooltip:IsOwned(btn) then UI:HideTooltip(true) end
    end)

    favButton = C.IconButton(main, nil, 28, function()
        if page.group and page.group.isGuideSandbox then return end
        local current = page.group:GetFilters()
        local label = activity:GetText()
        if not label or label == "" then label = UI:PageCategory(page.category) end
        A.FindPreferences:ToggleFavorite({
            category = page.category,
            label = label,
            activityID = page.scopeSampleID,
            selectedActivities = current.selectedActivities,
            selectedGroups = current.selectedGroups,
        })
        page:RefreshFavorites()
    end, { variant = "text", selectionFill = false, iconSize = 18, radius = 14 })
    favButton.icon:SetTexture(A.UIMedia("favorite-off.tga"))
    favButton:HookScript("OnEnter", function(btn)
        if not page.currentFavorite then btn.icon:SetAlpha(0.95) end
    end)
    favButton:HookScript("OnLeave", function(btn)
        if not page.currentFavorite then btn.icon:SetAlpha(0.55) end
    end)
    activity:SetPoint("RIGHT", soloToggle, "LEFT", -42, 0)
    page.favNav, page.favButton, page.lycheeToggle, page.soloToggle = favNav, favButton, lycheeToggle, soloToggle

    local function MemberColumnMin()
        local scale = (A:GetSetting("memberIconScale") or 100) / 100
        return math.max(124, math.ceil(131 * scale) + 16)
    end
    local definitions, membersDef = {}, nil
    for index, entry in ipairs(columns) do
        local def = {
            key = entry.key, label = UI:T(entry.labelKey or entry.key), width = entry.width, min = entry.min,
            align = entry.align, sortable = entry.sortable,
        }
        if entry.key == "members" then
            def.min = MemberColumnMin()
            membersDef = def
        end
        definitions[index] = def
    end
    local function SyncMemberColumnMin()
        if not membersDef then return false end
        local target = MemberColumnMin()
        if membersDef.min ~= target then
            membersDef.min = target
            page.tableWidth = nil
            return true
        end
        return false
    end
    local list
    local header = C.TableHeader(main, definitions, {
        onPreferenceChanged = function(control, changes)
            if page.group and page.group.isGuideSandbox then return end
            A.Appearance:SaveTableState(control, changes)
        end,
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
    list = C.List(main, 640, 1, 53, function(id, button, row) page:Select(id, button, row) end)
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
        local colWidth = math.max(60, (cell and cell.width or 240) - 18)
        local filters = page.cachedFilters or (page.group and page.group:GetFilters())
        local ordered, _, total = CollectRowActivities(result, filters)
        local p1, p2, more = row.actPairs[1], row.actPairs[2], row.activityMore
        p2.icon:Hide()
        p2.label:Hide()
        if total == 0 then
            UI:SetActivityIcon(p1.icon, result)
            p1.icon:ClearAllPoints()
            p1.icon:SetPoint("LEFT", row, "LEFT", baseX, 0)
            p1.icon:Show()
            ctx:SetText(p1.label, result.activityName ~= "" and result.activityName or UI:T("unknown"))
            p1.label:ClearAllPoints()
            p1.label:SetPoint("LEFT", p1.icon, "RIGHT", 6, 0)
            p1.label:SetWidth(math.max(1, colWidth - 28))
            p1.label:Show()
            more:Hide()
            return
        end

        local name1 = ordered[1].shortName or ordered[1].name or ""
        ctx:SetText(p1.label, name1)
        p1.label:SetWidth(0)
        local w1 = math.ceil(p1.label:GetStringWidth())

        local remain = total - 1
        local moreReserve = 0
        if remain > 0 then
            ctx:SetText(more, "+" .. remain)
            more:SetWidth(0)
            local moreW = math.max(24, math.ceil(more:GetStringWidth()) + 4)
            moreReserve = moreW + 6
        end

        UI:SetActivityIcon(p1.icon, ordered[1])
        p1.icon:ClearAllPoints()
        p1.icon:SetPoint("LEFT", row, "LEFT", baseX, 0)
        p1.icon:Show()
        p1.label:ClearAllPoints()
        p1.label:SetPoint("LEFT", p1.icon, "RIGHT", 6, 0)
        local maxW1 = math.max(1, colWidth - 28 - moreReserve)
        local usedW1 = math.min(w1 + 2, maxW1)
        p1.label:SetWidth(usedW1)
        p1.label:Show()
        if remain > 0 then
            more:ClearAllPoints()
            more:SetPoint("LEFT", row, "LEFT", baseX + 28 + usedW1 + 4, 0)
            more:Show()
        else
            more:Hide()
        end
    end

    local function LayoutLeaderAndMarks(row)
        local leaderCell = header.columns.leader
        local label = row.cells and row.cells.leader
        if not leaderCell or not label then return end
        local inset = 6
        local avail = math.max(1, leaderCell.width - inset - 6)
        local marks = row.marks
        local marksW = marks and marks:IsShown() and (marks.markWidth or 0) or 0
        if marksW > 0 then
            local naturalW = math.ceil((label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()) or 0) + 2
            local maxLabelW = math.max(24, avail - marksW - 5)
            local labelW = math.min(naturalW, maxLabelW)
            label:SetWidth(labelW)
            marks:ClearAllPoints()
            marks:SetPoint("LEFT", row, "LEFT", leaderCell.x + inset + labelW + 5, 0)
        else
            label:SetWidth(avail)
        end
    end

    function page:LayoutRow(row)
        for _, entry in ipairs(columns) do
            local cell, label = header.columns[entry.key], row.cells[entry.key]
            if label then
                local inset, reserved = 6, 6
                if entry.key == "title" then inset = 12 end
                label:ClearAllPoints()
                label:SetPoint("LEFT", row, "LEFT", cell.x + inset, 0)
                if entry.key ~= "leader" then
                    label:SetWidth(math.max(1, cell.width - inset - reserved))
                end
            end
        end
        local titleCell = header.columns.title
        if row.titleHit and titleCell then
            row.titleHit:ClearAllPoints()
            row.titleHit:SetPoint("TOPLEFT", row, "TOPLEFT", titleCell.x, 0)
            row.titleHit:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", titleCell.x, 0)
            row.titleHit:SetWidth(math.max(1, titleCell.width))
        end
        LayoutLeaderAndMarks(row)
        if row.actPairs and row.key and self.rows[row.key] then
            RenderActivityCell(row, self.rows[row.key])
        end
        local memberCell = header.columns.members
        local mScale = (A:GetSetting("memberIconScale") or 100) / 100
        local squadY = A:GetSetting("memberLeaderMark") ~= false and -math.min(7, math.max(3, math.floor(3 + (mScale - 1) * 6 + 0.5))) or 0
        row.squad:ClearAllPoints()
        row.squad:SetPoint("LEFT", row, "LEFT", memberCell.x + 5, squadY)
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
        local titleHit = CreateFrame("Frame", nil, row)
        if titleHit.EnableMouseMotion then titleHit:EnableMouseMotion(true) end
        if titleHit.SetPropagateMouseMotion then titleHit:SetPropagateMouseMotion(true) end
        titleHit:SetScript("OnEnter", function()
            if not row:IsEnabled() or not row.key or not row._hitVisible or not list:IsMouseOver() then return end
            self:Tooltip(row, row.key)
        end)
        titleHit:SetScript("OnLeave", function()
            if self.tooltipRow == row then UI:HideTooltip(false) end
        end)
        row.titleHit = titleHit
        row.marks = UI.Members:CreateMarks(row)
        row.squad = UI.Members:CreateRoster(row, 23, 4)
        self:LayoutRow(row)
        row:HookScript("OnLeave", function()
            if self.tooltipRow == row then UI:HideTooltip(false) end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:HookScript("OnHide", function()
            UI.Members:ClearMarks(row.marks)
            if self.tooltipRow == row then self:HideTooltip() end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:SetScript("OnDoubleClick", function(control, button)
            if button ~= "LeftButton" or self.clickRow ~= control or not control._hitVisible then return end
            local result = self.rows[control.key]
            if result and not result.isDelisted and result.id == self.clickID and result.partyGUID == self.clickGUID and result.leaderName == self.clickName then
                if result.isLychee then
                    if A:GetSetting("autoApply") == true and not (self.group and self.group.isGuideSandbox) then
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
                    local autoNote = A:GetSetting("autoApply") == true
                        and not (self.group and self.group.isGuideSandbox)
                        and (A:GetSetting("applyNote") or "") or nil
                    self:Whisper(result, autoNote)
                end
            end
            self.clickRow = nil
        end)
    end
    list:SetRowInitializer(function(row) page:InitRow(row) end)

    local function Render(row, id)
        local result = page.rows[id]
        if not result then return end
        local delisted = result.isDelisted == true
        local mismatch = not delisted and result.filterMismatch == true
        if row.SetAlpha then row:SetAlpha(delisted and 0.45 or (mismatch and 0.65 or 1)) end
        row.squad:Update(result.rosterMembers, result.rosterCounts, result.maxNumPlayers, nil, result.leaderKey,
            result.numMembers, result.id, result)
        SetSafeTitle(ctx, row.cells.title, result)
        RenderActivityCell(row, result)
        ctx:SetText(row.cells.level, result.leaderLevel and tostring(result.leaderLevel) or "—")
        ctx:SetText(row.cells.leader, result.leaderName or UI:T("unknown"))

        local app = page.group:GetApplicationForGUID(result.partyGUID)
        if app and app.status ~= "cancelled" then
            ctx:SetText(row.cells.age, UI:T(app.status))
            ctx:Color(row.cells.age, UI:StatusColor(app.status))
        elseif delisted then
            ctx:SetText(row.cells.age, UI:T("delisted"))
            ctx:Color(row.cells.age, theme.dim)
        else
            ctx:SetText(row.cells.age, P.FormatAge(result.age))
            ctx:Color(row.cells.age, theme.muted)
        end

        local leaderColor = ClassColorTable(result.leaderClass, theme.text)
        ctx:Color(row.cells.leader, leaderColor)

        UI.Members:BindGroupMarks(row.marks, result)
        local titleCell = header.columns.title
        if row.titleHit and titleCell then
            row.titleHit:ClearAllPoints()
            row.titleHit:SetPoint("TOPLEFT", row, "TOPLEFT", titleCell.x, 0)
            row.titleHit:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", titleCell.x, 0)
            row.titleHit:SetWidth(math.max(1, titleCell.width))
        end
        LayoutLeaderAndMarks(row)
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

    function page:PositionFavButton()
        local isSandbox = self.group and self.group.isGuideSandbox == true
        favButton:SetShown(not isSandbox)
        if isSandbox then return end
        local maxW = (soloToggle:GetLeft() and activity:GetLeft())
            and math.max(40, soloToggle:GetLeft() - activity:GetLeft() - 40)
            or 260
        local textW = math.min(maxW, math.ceil(C.MeasureTextWidth(activity)))
        favButton:ClearAllPoints()
        favButton:SetPoint("LEFT", activity, "LEFT", textW + 6, 0)
    end

    function page:LayoutResultsArea()
        local appsH = self.appsHeight or 0
        appBar:SetHeight(44 + appsH)
        activity:ClearAllPoints()
        activity:SetPoint("TOPLEFT", 24, -(144 + appsH))
        count:ClearAllPoints()
        count:SetPoint("TOPRIGHT", -24, -(148 + appsH))
        lycheeToggle:ClearAllPoints()
        lycheeToggle:SetPoint("RIGHT", count, "LEFT", -12, 0)
        soloToggle:ClearAllPoints()
        soloToggle:SetPoint("RIGHT", lycheeToggle, "LEFT", -8, 0)
        activity:SetPoint("RIGHT", soloToggle, "LEFT", -42, 0)
        self:PositionFavButton()
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", 24, -(184 + appsH))
        if self.height then
            list:SetViewport(math.max(1, self.height - 236 - appsH))
        end
    end

    function page:SyncApplications()
        local active = self.group:GetActiveApplicationCount()
        ctx:SetText(appsCount, active .. " / 5")
        ctx:Color(appsCount, active >= 5 and theme.warning or theme.text)
        local isSandbox = self.group and self.group.isGuideSandbox == true
        autoAccept:SetValue(isSandbox and (self.group.sandboxAutoAccept == true) or (A:GetSetting("autoAcceptInvite") == true))
        autoApply:SetValue(isSandbox and (self.group.sandboxAutoApply == true) or (A:GetSetting("autoApply") == true))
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
        local ids, byGUID = self.appIDs, self.appByGUID
        wipe(byGUID)
        local n = 0
        for _, app in ipairs(apps) do
            if app.status == "applied" or app.status == "invited" then
                n = n + 1
                ids[n] = app.partyGUID
                byGUID[app.partyGUID] = app
            end
        end
        for index = n + 1, #ids do ids[index] = nil end

        local showList = n > 0
        appSummary:SetShown(not showList)
        appHeader:SetShown(showList)
        appList:SetShown(showList)
        local visibleRows = math.min(3, n)
        local listH = visibleRows * 44
        appList:SetViewport(math.max(1, listH))
        appList:SetItems(ids, RenderAppRow)
        local nextH = showList and (28 + listH + 10) or 0
        if self.appsHeight ~= nextH then
            self.appsHeight = nextH
            self:LayoutResultsArea()
        end
    end

    function page:OpenPicker(anchor, category)
        if favPicker and favPicker:IsOpen() then favPicker:Close() end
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

    local function CopyKeySet(source)
        local copy = {}
        for k, v in pairs(source or {}) do if v == true then copy[k] = true end end
        return copy
    end

    function page:ApplyFavorite(fav)
        if not fav then return end
        if picker and picker:IsOpen() then picker:Close() end
        local cat = fav.category
        local acts = CopyKeySet(fav.selectedActivities)
        local grps = CopyKeySet(fav.selectedGroups)
        self:SetCategory(cat)
        local ids
        if next(acts) or next(grps) then
            ids = {}
            for _, entry in ipairs(self.group:GetActivityGroups(cat)) do
                for _, item in ipairs(entry.variants) do
                    if acts[item.id] or grps[item.groupKey] or (item.areaKey and grps[item.areaKey]) then
                        ids[#ids + 1] = item.id
                    end
                end
            end
            if #ids == 0 then ids = nil end
        end
        if self:Apply({ selectedActivities = acts, selectedGroups = grps }) then
            self:Search(ids, true)
        end
    end

    function page:OpenFavorites(anchor)
        if self.group and self.group.isGuideSandbox then return end
        if picker and picker:IsOpen() then picker:Close() end
        if not favPicker then
            favPicker = CreateFavoritesPicker(host, ctx, function(fav)
                self:ApplyFavorite(fav)
            end, function(key)
                A.FindPreferences:RemoveFavorite(key)
                self:RefreshFavorites()
            end)
        end
        favPicker:Open(anchor)
    end

    function page:SyncFavoriteState()
        local isSandbox = self.group and self.group.isGuideSandbox == true
        local current = self.group:GetFilters()
        local isFav = not isSandbox and A.FindPreferences:IsFavorite(self.category, current.selectedActivities, current.selectedGroups)
        self.currentFavorite = isFav == true
        favButton.icon:SetTexture(A.UIMedia(self.currentFavorite and "favorite-on.tga" or "favorite-off.tga"))
        favButton.icon:SetAlpha(self.currentFavorite and 1 or (favButton:IsMouseOver() and 0.95 or 0.55))
        favNav:SetShown(not isSandbox)
    end

    function page:LayoutFavorites(width)
        local labelAlpha = math.max(0, math.min(1, (width - 52) / 96))
        local catCount = 0
        for _, btn in ipairs(self.categoryButtons) do
            if btn:IsShown() then catCount = catCount + 1 end
        end
        favNav:ClearAllPoints()
        favNav:SetPoint("TOPLEFT", 4, -(8 + catCount * 48))
        favNav:SetWidth(width - 8)
        favNav.label:SetShown(labelAlpha > 0)
        favNav.label:SetAlpha(labelAlpha)
        favNav.label:SetWidth(math.max(1, width - 58))
        favNav.icon:SetPoint("LEFT", 9 + 4 * labelAlpha, 0)
    end

    function page:RefreshFavorites()
        ctx:SetText(favNav.label, UI:T("favorites"))
        self:SyncFavoriteState()
        self:LayoutFavorites(self.railWidth or rail:GetWidth())
        if favPicker and favPicker:IsOpen() then favPicker:Refresh() end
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
        self:LayoutFavorites(width)
        if self.width then self:LayoutColumns(self.width) end
        self:PositionFavButton()
        if picker then picker:Reflow() end
        if favPicker then favPicker:Reflow() end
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
        local names, sampleID = {}, nil
        if next(current.selectedActivities) or next(current.selectedGroups) then
            for _, entry in ipairs(self.group:GetActivityGroups(self.category)) do
                if current.selectedGroups[entry.key] then
                    names[#names + 1] = entry.name
                    sampleID = sampleID or (entry.activity and entry.activity.id)
                else
                    for _, area in ipairs(entry.children or {}) do
                        if current.selectedGroups[area.key] then
                            names[#names + 1] = area.name
                            sampleID = sampleID or (area.activity and area.activity.id)
                        end
                    end
                    for _, item in ipairs(entry.variants) do
                        if current.selectedActivities[item.id] and not current.selectedGroups[item.areaKey] then
                            names[#names + 1] = item.shortName or item.name
                            sampleID = sampleID or item.id
                        end
                    end
                end
            end
        end
        self.scopeSampleID = sampleID
        ctx:SetText(activity, #names > 0 and table.concat(names, " · ") or UI:PageCategory(self.category))
        self:PositionFavButton()
        self:SyncFavoriteState()
    end

    local function CountActiveFilters(current, category)
        local n = 0
        for _, key in ipairs({ "lycheeOnly", "tank", "healer", "dps", "sameClass",
            "sameClassRole", "friendsOnly", "guildOnly", "minLevel", "maxLevel", "minMembers", "maxMembers" }) do
            if current[key] then n = n + 1 end
        end
        if category == 2 and current.onlySelectedDungeons then n = n + 1 end
        if current.includedClasses and next(current.includedClasses) then n = n + 1 end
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
        if lycheeToggle._lycheeActive ~= lycheeActive then
            lycheeToggle._lycheeActive = lycheeActive
            if lycheeActive then
                lycheeToggle:SetSurfaceColors(lycheeActiveRest, lycheeActiveHover, lycheeActivePress)
                lycheeToggle:SetTextColors("onPrimaryContainer", "onPrimaryContainer", "onPrimaryContainer")
            else
                lycheeToggle:SetSurfaceColors("surfaceContainer", "surfaceHighest", "secondaryContainer")
                lycheeToggle:SetTextColors("muted", "text", "onPrimaryContainer")
            end
        end
        if lycheeToggle.lycheeIcon then lycheeToggle.lycheeIcon:SetAlpha(lycheeActive and 1 or 0.78) end
        local soloMode = SoloFilterMode(current)
        if soloToggle._soloMode ~= soloMode then
            soloToggle._soloMode = soloMode
            ctx:SetText(soloToggle.label, UI:T(soloModeLabels[soloMode]))
            LayoutSoloToggle()
            if soloMode ~= "all" then
                soloToggle:SetSurfaceColors(lycheeActiveRest, lycheeActiveHover, lycheeActivePress)
                soloToggle:SetTextColors("onPrimaryContainer", "onPrimaryContainer", "onPrimaryContainer")
            else
                soloToggle:SetSurfaceColors("surfaceContainer", "surfaceHighest", "secondaryContainer")
                soloToggle:SetTextColors("muted", "text", "onPrimaryContainer")
            end
        end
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
        local syncing = state == "done" and (self.visible or 0) == 0
            and self.group.IsResultsSyncing and self.group:IsResultsSyncing() == true
        local busy = state == "searching" or syncing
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
        search:SetShown(state == "idle" or state == "failed" or state == "throttled" or (state == "done" and not syncing and pending))
        header:SetShown(state == "done" and not syncing and (self.visible or 0) > 0)
        list:SetShown(state == "done" and not syncing and (self.visible or 0) > 0)
    end

    function page:UpdateResults(changedKeys, full)
        local view = self.group:GetResultsView()
        local ids = self.ids
        local countRows = #view.rows
        for index = 1, countRows do ids[index] = view.rows[index].id end
        for index = countRows + 1, #ids do ids[index] = nil end
        changedKeys = changedKeys or view.changedKeys
        self.rows, self.visible, self.total = view.byID, countRows, view.total
        self:UpdateStatus()
        if full then list:SetItems(ids, Render) else list:SetItems(ids, Render, changedKeys) end
        ctx:SetText(count, UI:PageText("resultCount", self.visible, self.total or 0))
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, self.group:GetFilters(), self.visible) end
        if self.tooltipRow then
            local row = self.tooltipRow
            if not (UI.Tooltip and UI.Tooltip:IsOwned(row)) then
                self.tooltipRow, self.tooltipID = nil, nil
            elseif self.tooltipID ~= row.key or not view.byID[row.key] then self:HideTooltip()
            elseif full or changedKeys[row.key] then self:Tooltip(row, row.key) end
        end
    end

    function page:Whisper(result, message)
        local trimmed = type(message) == "string" and message:match("^%s*(.-)%s*$") or ""
        local direct = trimmed ~= ""
        local ok, reason = self.group:WhisperResult(result.id, result.partyGUID, result.leaderName, direct and trimmed or nil)
        if ok and direct then
            UI:ShowNotice(UI:T("whisperSent", result.leaderName or UI:T("unknown")))
        elseif not ok and reason then
            UI:ShowNotice(reason)
        end
    end

    function page:HideTooltip()
        self.tooltipRow, self.tooltipID = nil, nil
        UI:HideTooltip(true)
    end

    function page:Tooltip(row, id)
        if host.overlays:HasModal() or ctx:IsMenuOpen() then return end
        local result = self.rows[id]
        if not result then return end
        if UI:ShowTooltip(row, result, { source = "search", hoverAnchor = row.titleHit }) then
            self.tooltipRow, self.tooltipID = row, id
        end
    end

    function page:Select(id, button, row)
        local result = self.rows[id]
        if not result then return end
        if button == "LeftButton" then
            if result.isDelisted then
                self.clickRow = nil
                return
            end
            self.clickRow, self.clickID, self.clickGUID, self.clickName = row, id, result.partyGUID, result.leaderName
            return
        end
        self.clickRow = nil
        self:HideTooltip()
        local delisted = result.isDelisted == true
        local identity = LeaderIdentity(result)
        local isSandbox = self.group and self.group.isGuideSandbox == true
        local canNote = result.leaderKey and (isSandbox or A:GetSetting("notesEnabled"))
        local app = self.group:GetApplicationForGUID(result.partyGUID)
        local isApplied = app and (app.status == "applied" or app.status == "invited")
        local menu = {}
        if result.isLychee and not delisted then
            if isApplied then
                menu[#menu + 1] = { value = "cancelApp", label = UI:T("cancelApplication") }
            else
                menu[#menu + 1] = { value = "apply", label = UI:T("apply") }
            end
        end
        if not delisted and not isSandbox and (result.numMembers or 0) == 1 and not result.hasSelf
            and result.leaderName and result.leaderName ~= "" then
            local canInvite = self.group and self.group.CanInviteResult and self.group:CanInviteResult(result) == true
            menu[#menu + 1] = { value = "invite", label = UI:T("invitePlayer"), disabled = not canInvite }
        end
        menu[#menu + 1] = { value = "whisper", label = UI:PageText("whisperLeader"), disabled = delisted or not (result.leaderName and result.partyGUID) }
        menu[#menu + 1] = { value = "edit", label = UI:T("edit") .. " · " .. UI:T("notes"), disabled = not canNote }
        local canBlock = not isSandbox and not result.hasSelf and result.leaderKey ~= nil and A.BlockedLeaders ~= nil
        menu[#menu + 1] = { value = "blockLeader", label = UI:T("blockLeader"), disabled = not canBlock }
        menu[#menu + 1] = { value = "copy", label = UI:PageText("copyLeader"), disabled = not result.leaderName }

        ctx:OpenMenu(row, menu, function(action)
            if action == "apply" then
                self:OpenApply(result)
            elseif action == "cancelApp" then
                local ok, err = self.group:CancelApplication(result.partyGUID)
                if not ok and err then UI:ShowNotice(err) end
                self:SyncApplications()
                self:UpdateResults({ [result.id] = true })
            elseif action == "invite" then
                local ok, err = self.group:InviteResult(result.id, result.partyGUID, result.leaderName)
                if not ok and err then UI:ShowNotice(err) end
            elseif action == "whisper" then
                self:Whisper(result)
            elseif action == "copy" then
                UI:OpenTransferModal({ title = UI:PageText("copyLeader"), text = result.leaderName })
            elseif action == "edit" then
                UI:OpenNoteEditor(identity)
            elseif action == "blockLeader" then
                if A.BlockedLeaders then
                    local entry, added = A.BlockedLeaders:Add(identity, { classFile = result.leaderClass })
                    if not entry then
                        if added then UI:ShowNotice(added) end
                    elseif added then
                        UI:ShowNotice(UI:T("leaderBlockedNotice", entry.name or result.leaderName or result.leaderKey))
                    else
                        UI:ShowNotice(UI:T("leaderAlreadyBlocked", entry.name or result.leaderName or result.leaderKey))
                    end
                end
            end
        end, { cursor = true })
    end

    function page:Enter(params)
        if self.active then return end
        self.active = true
        self.group = UI:GetGroup()
        self.category = (self.group and self.group.isGuideSandbox) and 2 or tonumber(A.FindPreferences:InitialCategory())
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
            elseif event == "roles" then
                self:SyncApplications()
            elseif event == "activities" then
                self.scopeCategory = nil
                self:RefreshCategories()
                if picker and picker:IsOpen() then picker:Refresh() end
                self:SyncPreferences()
            end
        end, self)
        self:RefreshCategories()
        self:RefreshFavorites()
        self:SyncPreferences()
        self:SyncApplications()
        if SyncMemberColumnMin() or self.visualPrefsDirty then
            self.visualPrefsDirty = nil
            if self.width then
                self:LayoutColumns(self.width)
                for _, row in ipairs(list.rows) do self:LayoutRow(row) end
            end
        end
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
        if favPicker then favPicker:Close() end
        if drawer then drawer:Close() end
        if applyDialog then applyDialog:Close() end
        self:HideTooltip()
        self.clickRow = nil
        self.rows = {}
        self.ids = {}
        wipe(self.appByGUID)
        wipe(self.appIDs)
        appList:Clear()
        list:Clear()
    end

    function page:LayoutColumns(width)
        local mainWidth = math.max(1, width - (self.railWidth or 48) - 16)
        local tableWidth = math.max(1, mainWidth - 48 - 14)
        if self.tableWidth == tableWidth then return end
        self.tableWidth = tableWidth
        header:Layout(tableWidth)
        list:SetWidth(tableWidth + 14)
        local appTableW = math.max(1, mainWidth - 48 - 24 - 10)
        appHeader:Layout(appTableW)
        appList:SetWidth(appTableW + 10)
        self:PositionFavButton()
    end

    function page:Reflow(width, height)
        local heightChanged = self.height ~= height
        local widthChanged = self.width ~= width
        if not heightChanged and not widthChanged then return end
        self.width, self.height = width, height
        if heightChanged then
            self:SetRailCollapsed(self.collapsed, false)
            self:LayoutResultsArea()
        end
        self:LayoutColumns(width)
        if picker then picker:Reflow() end
        if favPicker then favPicker:Reflow() end
        if drawer then drawer:Reflow() end
    end

    function page:OnPreferencesChanged(changes)
        local visualChanged = changes["settings.font"] or changes["settings.fontScale"]
            or changes["settings.notesEnabled"] or changes["settings.noteMarks"] or changes["settings.relations"]
            or changes["settings.memberIconShape"] or changes["settings.memberClassBorder"]
            or changes["settings.memberLeaderMark"] or changes["settings.memberIconScale"]
        if changes["settings.memberIconScale"] then SyncMemberColumnMin() end
        if not self.active then
            if visualChanged then self.visualPrefsDirty = true end
            return
        end
        if changes["settings.font"] or changes["settings.fontScale"] then
            LayoutLycheeToggle()
            LayoutSoloToggle()
            self.tableWidth = nil
            if self.width then self:LayoutColumns(self.width) end
            self:PositionFavButton()
        end
        if changes["settings.find.favorites"] then
            self:RefreshFavorites()
        end
        if changes["settings.autoAcceptInvite"] then
            self:SyncApplications()
        end
        if changes["settings.notesEnabled"] or changes["settings.noteMarks"] or changes["settings.relations"]
            or changes["settings.memberIconShape"] or changes["settings.memberClassBorder"]
            or changes["settings.memberLeaderMark"] or changes["settings.memberIconScale"] then
            if self.width then
                if changes["settings.memberIconScale"] then self:LayoutColumns(self.width) end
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

    function page:CloseFilterDrawer()
        if drawer and drawer:IsOpen() then drawer:Close() end
    end

    function page:FinishGuideMotion()
        ctx.Motion:FinishRect(rail)
        if picker and picker.frame then ctx.Motion:FinishPlacement(picker.frame) end
        if drawer and drawer.frame then ctx.Motion:FinishPlacement(drawer.frame) end
        if applyDialog and applyDialog.frame then ctx.Motion:FinishPlacement(applyDialog.frame) end
    end

    function page:GetGuideTarget(key)
        if key == "category" then return self.categoryButtons[1] end
        if key == "railToggle" then return toggle end
        if key == "searchBar" then return input end
        if key == "filterBtn" then return filters end
        if key == "filterDrawer" then return drawer and drawer:IsOpen() and drawer.frame or nil end
        if key == "filterHealer" then return drawer and drawer:IsOpen() and drawer.healerBtn or nil end
        if key == "lycheeToggle" then return lycheeToggle end
        if key == "appBar" then return appBar end
        if key == "resultsList" then return list end
        if key == "applyRoleBtn" then return applyRoleButton end
        if key == "applyDialog" then return applyDialog and applyDialog.frame and applyDialog.frame:IsVisible() and applyDialog.frame or nil end
        if key == "applySubmit" then return applyDialog and applyDialog.frame and applyDialog.frame:IsVisible() and applyDialog.submit or nil end
        if key == "picker" then return picker and picker:IsOpen() and picker.frame or nil end
        if key == "pickerConfirm" then return picker and picker:IsOpen() and picker.confirm or nil end
        if key == "pickerFirstRow" then
            if picker and picker:IsOpen() and picker.list and picker.list.rows then
                for _, row in ipairs(picker.list.rows) do
                    if row:IsVisible() and row.key then return row end
                end
            end
            return nil
        end
        if key == "header" then return header end
        if key == "firstRow" or key == "lycheeRow" or key == "raidRow" then
            for _, row in ipairs(list.rows) do
                if row:IsVisible() and row.key and self.rows[row.key] then
                    local rec = self.rows[row.key]
                    if key == "firstRow"
                        or (key == "lycheeRow" and rec.isLychee == true)
                        or (key == "raidRow" and (rec.maxNumPlayers or 5) > 5) then
                        return row
                    end
                end
            end
        end
    end

    function page:GetMinSize() return 820, 480 end

    return page
end
