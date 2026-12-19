local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local P = A.Presentation
local E = A.Events
local Compat = A.Platform.Compat
local columns = {
    { key = "title", labelKey = "groupTitle", width = 310, min = 140 },
    { key = "activities", labelKey = "activity", width = 178, min = 126, sortable = true },
    { key = "leader", width = 182, min = 145, sortable = true },
    { key = "members", width = 146, min = 124, align = "CENTER", sortable = true },
    { key = "level", width = 52, min = 44, align = "CENTER", sortable = true },
    { key = "age", labelKey = "statusAge", width = 104, min = 94, align = "RIGHT", sortable = true },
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
    if result.commentSecret and (not result.id or not _G.C_LFGList or not _G.C_LFGList.GetSearchResultInfo or _G.C_LFGList.GetSearchResultInfo(result.id) ~= nil) then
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
    scrim:SetFrameStrata("HIGH")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
    C.Fill(scrim, { 0, 0, 0, 0.5 })
    scrim:SetScript("OnClick", function() dialog:Close() end)
    scrim:Hide()

    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetSize(560, 280)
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
            button.roleIcon:SetAlpha(active and 1 or 0.83)
            button.roleIcon:SetDesaturated(not avail)
        end
    end
    for index, entry in ipairs(roleSpecs) do
        local key, role = entry[1], entry[2]
        local button = C.Button(frame, UI:T(key), 162, function()
            if not dialog.avail[key] then return end
            dialog.roles[key] = not dialog.roles[key]
            SyncRoleButtons()
        end, { variant = "compact", height = 38, radius = 10, surfaceColors = { "surfaceHigh", "surfaceHighest", "secondaryContainer" }, textColor = "muted" })
        button:SetPoint("TOPLEFT", 24 + (index - 1) * 174, -92)
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER", 11, 0)
        local icon = C.Icon(button, 18)
        icon:SetPoint("RIGHT", button.label, "LEFT", -6, 0)
        UI:SetRoleIcon(icon, role)
        button.roleIcon = icon
        button:HookScript("OnEnter", function()
            if not dialog.avail[key] then host:ShowHintTooltip(button, UI:T(key), UI:T("unsupportedRole"), { allowModal = true }) end
        end)
        button:HookScript("OnLeave", function() host:HideTooltip(true) end)
        roleButtons[key] = button
    end

    local noteEdit = C.Edit(frame, 512, 42, false, false)
    noteEdit:SetPoint("TOPLEFT", 24, -146)
    noteEdit:SetPoint("TOPRIGHT", -24, -146)
    noteEdit:SetPlaceholder(UI:PageText("applyHint"))
    noteEdit.box:SetMaxLetters(90)
    noteEdit.box:SetScript("OnEnterPressed", function() dialog:Confirm() end)

    local autoCheck = C.Checkbox(frame, function(value)
        local group = host:GetGroup()
        if group and group.isSandbox then
            group.sandboxAutoApply = value == true
            if onSaveSettings then onSaveSettings() end
            return
        end
        A:SetSetting("autoApply", value == true)
        if onSaveSettings then onSaveSettings() end
    end, { size = 32, boxSize = 18, radius = 5 })
    autoCheck:HookScript("OnEnter", function()
        host:ShowHintTooltip(autoCheck, UI:T("autoSkip"), UI:T("autoSkipHint"), { allowModal = true })
    end)
    autoCheck:HookScript("OnLeave", function() host:HideTooltip(true) end)
    autoCheck:SetPoint("BOTTOMLEFT", 20, 22)
    local autoLabel = Text(ctx, frame, UI:T("autoSkip"), "font14", "text")
    autoLabel:SetPoint("LEFT", autoCheck, "RIGHT", 4, 0)
    autoCheck:SetHitRectInsets(0, -math.max(60, math.ceil(C.MeasureTextWidth(autoLabel)) + 8), 0, 0)

    local submit = C.Button(frame, UI:T("apply"), 108, function() dialog:Confirm() end,
        { variant = "primary", height = 40, radius = 20 })
    submit:SetPoint("BOTTOMRIGHT", -24, 20)
    local cancel = C.Button(frame, UI:T("cancel"), 88, function() dialog:Close() end,
        { variant = "tonal", height = 40, radius = 20 })
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)

    local whisper = C.Button(frame, UI:T("switchWhisper"), 94, function()
        local target = dialog.target
        dialog:Close()
        if target then host:ContactResult(target.id, target.partyGUID, target.leaderName) end
    end, { variant = "tonal", height = 36 })
    whisper:SetPoint("RIGHT", cancel, "LEFT", -8, 0)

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
        whisper:SetShown(result ~= nil)
        self.target = result and { id = result.id, partyGUID = result.partyGUID, leaderName = result.leaderName }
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
        local isSandbox = group and group.isSandbox == true
        autoCheck:SetValue(isSandbox and (group.sandboxAutoApply == true) or (not isSandbox and A:GetSetting("autoApply") == true))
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

local function CreateFavoritesPicker(host, ctx, onPick, onRemove, onToggle)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local overlayKey = "find.favoritesPicker"
    local fp = { byKey = {} }
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("HIGH")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
    C.Fill(scrim, { 0, 0, 0, 0.5 })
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
    local rowHeight = UI.Components.savedActivityRowHeight
    local listInsets = 64 + 20 + 8
    local list = C.List(panel, 376, 2 * rowHeight, rowHeight, function(key, button)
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
    list:SetStyle({ selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    local emptyText = C.Text(panel, UI:T("favoritesEmpty"), "font14", "muted")
    emptyText:SetPoint("CENTER", panel, "CENTER", 0, 0)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetWordWrap(true)

    list:SetRowInitializer(function(row)
        row.art = C.GameIcon(row, 24)
        row.art:SetPoint("LEFT", 12, 0)
        row.star = C.IconButton(row, nil, 26, function()
            local fav = fp.byKey[row.key]
            if fav then onRemove(fav.key) end
        end, { variant = "text", selectionFill = false, iconSize = 16, radius = 13 })
        row.star.icon:SetTexture(A.UIMedia("favorite-on.tga"))
        row.star:SetPoint("RIGHT", -6, 0)
        UI.Components.LayoutSavedActivity(C, row, 46, row.star)
        row.star:HookScript("OnEnter", function(button) host:ShowHintTooltip(button, UI:T("favoriteRemove"), "", { allowModal = true }) end)
        row.star:HookScript("OnLeave", function() host:HideTooltip(true) end)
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
        ctx:SetText(row.meta, UI:PageCategory(fav.category))
    end

    function fp:Refresh()
        local items = (host.sandboxGroup or A.FindPreferences):GetFavorites()
        local keys, byKey = {}, {}
        for index, fav in ipairs(items) do
            keys[index], byKey[fav.key] = fav.key, fav
        end
        self.byKey, self.itemCount = byKey, #keys
        self:Reflow()
        list:SetItems(keys, Render)
        emptyText:SetShown(#keys == 0)
    end

    function fp:Reflow(animate)
        if not self:IsOpen() then return end
        local width = math.min(424, math.max(240, parent:GetWidth() - 24))
        local rows = math.max(2, math.min(7, self.itemCount))
        local height = math.min(listInsets + rows * rowHeight, math.max(listInsets + rowHeight, parent:GetHeight() - 16))
        if self.width ~= width or self.height ~= height then
            self.width, self.height = width, height
            frame:SetSize(width, height)
            frame.title:SetWidth(width - 80)
            emptyText:SetWidth(width - 72)
            list:SetWidth(width - 48)
            list:SetViewport(height - listInsets)
        end
        local x, y
        if self.anchor and parent:GetTop() and parent:GetLeft() and self.anchor:GetTop() and self.anchor:GetLeft() then
            y = math.min(math.max(theme.headerHeight or 60, 12), math.max(12, parent:GetHeight() - height - 12))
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
        onToggle(true)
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
            onToggle(false)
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
        if not (page.group and page.group.isSandbox) then
            A.Appearance:SaveRailCollapsed(page.collapsed)
        end
    end, { variant = "text", selectionFill = false, radius = 8 })
    local sidebarIcon, expandIcon = A.UIMedia("sidebar-toggle.tga"), theme.media .. "chevron.tga"
    toggle.icon:SetTexture(sidebarIcon)
    toggle.icon:SetSize(22, 22)
    toggle:SetPoint("BOTTOMLEFT", 4, 8)
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", 44, 0)

    local favNav = C.Navigation(rail, UI:T("favorites"), 200, function(control)
        page:OpenFavorites(control)
    end, "plus", { height = 48, radius = 8 })
    favNav.icon:SetSize(22, 22)
    favNav.icon:SetTexture(A.UIMedia("favorite-on.tga"))

    local refresh = C.IconButton(main, nil, 48, function() page:Search() end,
        { iconSize = 30, radius = 24, surfaceColors = { "selected", "refreshHover" } })
    refresh:SetPoint("TOPRIGHT", -24, -24)
    refresh.icon:SetTexture(theme.media .. "refresh.tga")
    local progressTime = 0
    local function AdvanceProgress(dt)
        progressTime = (progressTime + dt) % 0.9
        refresh.icon:SetRotation(-2 * math.pi * progressTime / 0.9)
    end
    local function ResetProgress()
        progressTime = 0
        refresh.icon:SetRotation(0)
    end
    local function StopProgress()
        ctx.Motion:Stop(refresh.icon)
    end
    refresh:HookScript("OnHide", StopProgress)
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
            drawer:Open(page.category, page.group:GetFilters(), page.matched)
        end
    end, { variant = "text", selectionFill = false, height = 32 })
    page.filterBtn = filters
    filters:SetTextColors("muted", "text", "brand")
    filters.label:ClearAllPoints()
    filters.label:SetPoint("LEFT", filters, "LEFT", 0, 0)
    filterChevron = C.Icon(filters, 12)
    filterChevron:SetTexture(theme.media .. "chevron.tga")
    filterChevron:SetVertexColor(unpack(theme.muted))
    filterChevron:SetPoint("RIGHT", filters, "RIGHT", -10, 0)
    filters:SetPoint("RIGHT", input, "RIGHT", -8, 0)

    local mode = C.Button(input, UI:T("searchModeTitle"), 64, function()
        local current = page.group:GetFilters()
        page:Apply({ searchMode = current.searchMode == "leader" and "activity" or "leader" })
    end, { variant = "tonal", selectionFill = false, height = 28 })
    mode:SetTextColors("text", "text", "onSecondaryContainer")
    local separator = input:CreateTexture(nil, "ARTWORK")
    separator:SetSize(1, 16)
    separator:SetColorTexture(1, 1, 1, 0.16)
    separator:SetPoint("RIGHT", filters, "LEFT", -10, 0)
    mode:SetPoint("RIGHT", separator, "LEFT", -10, 0)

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

    local intentBar = CreateFrame("Frame", nil, main)
    intentBar:SetHeight(44)
    intentBar:SetPoint("TOPLEFT", 24, -84)
    intentBar:SetPoint("TOPRIGHT", -24, -84)
    C.Panel(intentBar, "surfaceContainer", 12)
    local lycheeTitle = UI:T("findLychee")
    local intent = C.Segmented(intentBar, 336, {
        { "team", UI:T("findTeam") }, { "solo", UI:T("findSolo") }, { "lychee", lycheeTitle },
    }, function(value) page:Apply({ intent = value }) end, { height = 36 })
    if type(intent.fill) == "table" and intent.fill.SetColor and theme.surfaceLow then
        intent.fill:SetColor(theme.surfaceLow)
    end
    local uiMedia = A.UIMedia or A.Media
    local intentIcons = {
        uiMedia and uiMedia("intent-team.tga"),
        uiMedia and uiMedia("intent-solo.tga"),
        A.Media and A.Media("lychee-logo.tga"),
    }
    for index, button in ipairs(intent.buttons or {}) do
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
    intent:SetPoint("LEFT", 4, 0)
    page.intentBar, page.intentTeam, page.intentSolo, page.intentLychee = intentBar, unpack(intent.buttons)
    local template = C.Button(intentBar, UI:T("whisperTemplate"), 96, function()
        local isSolo = page.cachedFilters and page.cachedFilters.intent == "solo"
        host:OpenAutoWhisper(isSolo and "solo" or "find")
    end, { variant = "tonal", height = 32 })
    template:SetPoint("RIGHT", -10, 0)
    local function HideBarTip()
        if host.HideTooltip then host:HideTooltip(true) end
    end
    local soloRole = CreateFrame("Frame", nil, intentBar)
    soloRole:SetSize(208, 36)
    C.Panel(soloRole, "surfaceLow", 8)
    soloRole.buttons = {}
    local soloRoleEntries = {
        { false, UI:T("anyRole") },
        { "TANK", nil },
        { "HEALER", nil },
        { "DAMAGER", nil },
    }
    for index, entry in ipairs(soloRoleEntries) do
        local token, label = entry[1], entry[2]
        local button = C.Button(soloRole, label or "", 47, function()
            local current = page.group:GetFilters()
            local nextSet = {}
            if token then
                local existing = current.soloRole
                if type(existing) == "table" then
                    for k, v in pairs(existing) do if v then nextSet[k] = true end end
                elseif type(existing) == "string" then
                    nextSet[existing] = true
                end
                nextSet[token] = not nextSet[token] or nil
            end
            page:Apply({ soloRole = nextSet })
        end, { variant = "compact", height = 28, radius = 6, selectionFill = true })
        button.value = token
        button:SetPoint("LEFT", 4 + (index - 1) * 51, 0)
        if token then
            if button.label then button.label:Hide() end
            local icon = C.Icon(button, 18)
            UI:SetRoleIcon(icon, token)
            icon:SetPoint("CENTER")
            button.icon = icon
        elseif button.label then
            button.label:SetWidth(42)
            if button.label.SetJustifyH then button.label:SetJustifyH("CENTER") end
        end
        button:HookScript("OnEnter", function()
            if host.ShowHintTooltip then
                host:ShowHintTooltip(soloRole, UI:T("soloRoleTipTitle"), UI:T("soloRoleTipDesc"))
            end
        end)
        button:HookScript("OnLeave", HideBarTip)
        soloRole.buttons[index] = button
    end
    function soloRole:Sync(current)
        local src = current and current.soloRole
        local active = type(src) == "table" and src or (type(src) == "string" and { [src] = true } or nil)
        local anySelected = active and next(active) ~= nil
        for _, button in ipairs(self.buttons) do
            if button.SetActive then
                if button.value then
                    button:SetActive(anySelected and active[button.value] == true)
                    button.icon:SetAlpha(anySelected and active[button.value] and 1 or 0.56)
                else
                    button:SetActive(not anySelected)
                end
            end
        end
    end
    soloRole:SetPoint("RIGHT", template, "LEFT", -12, 0)
    local soloPrefix = Text(ctx, intentBar, UI:T("roleFilterLabel"), "font13", "muted")
    soloPrefix:SetPoint("RIGHT", soloRole, "LEFT", -8, 0)

    local myRoles = CreateFrame("Frame", nil, intentBar)
    myRoles:SetSize(156, 36)
    C.Panel(myRoles, "surfaceLow", 8)
    myRoles.buttons = {}
    for index, entry in ipairs(roleSpecs) do
        local key, token = entry[1], entry[2]
        local button = C.Button(myRoles, "", 46, function()
            local saved, canTank, canHealer, canDPS = ReadSavedApplyRoles(page.group)
            local avail = { tank = canTank, healer = canHealer, dps = canDPS }
            if not avail[key] then return end
            local chosen = {
                tank = avail.tank and saved.tank == true or false,
                healer = avail.healer and saved.healer == true or false,
                dps = avail.dps and saved.dps == true or false,
            }
            chosen[key] = not chosen[key]
            if not (chosen.tank or chosen.healer or chosen.dps) then return end
            SaveApplyPreferences(page.group, chosen)
            page:SyncApplications()
        end, { variant = "compact", height = 28, radius = 6, selectionFill = true })
        button.roleKey, button.roleToken = key, token
        button:SetPoint("LEFT", 4 + (index - 1) * 51, 0)
        if button.label then button.label:Hide() end
        local icon = C.Icon(button, 18)
        UI:SetRoleIcon(icon, token)
        icon:SetPoint("CENTER")
        button.icon = icon
        button:HookScript("OnEnter", function()
            if host.ShowHintTooltip then
                host:ShowHintTooltip(myRoles, UI:T("teamRoleTipTitle"), UI:T("teamRoleTipDesc"))
            end
        end)
        button:HookScript("OnLeave", HideBarTip)
        myRoles.buttons[index] = button
    end
    function myRoles:Sync(saved, canTank, canHealer, canDPS)
        local avail = { tank = canTank == true, healer = canHealer == true, dps = canDPS == true }
        for _, button in ipairs(self.buttons) do
            local key = button.roleKey
            local ok = avail[key] == true
            local active = ok and saved and saved[key] == true
            if button.SetEnabled then button:SetEnabled(ok) end
            if button.SetActive then button:SetActive(active) end
            if button.icon then
                if button.icon.SetDesaturated then button.icon:SetDesaturated(not ok) end
                if button.icon.SetAlpha then button.icon:SetAlpha(not ok and 0.28 or (active and 1 or 0.65)) end
            end
        end
    end
    myRoles:SetPoint("RIGHT", template, "LEFT", -12, 0)
    local myPrefix = Text(ctx, intentBar, UI:T("yourRole"), "font13", "muted")
    myPrefix:SetPoint("RIGHT", myRoles, "LEFT", -8, 0)

    local autoAccept = C.Check(intentBar, UI:T("autoAcceptInvite"), function(value)
        if page.group and page.group.isSandbox then
            page.group.sandboxAutoAccept = value == true
            return
        end
        A:SetSetting("autoAcceptInvite", value == true)
    end)
    autoAccept:HookScript("OnEnter", function(button) host:ShowHintTooltip(button, UI:T("autoAcceptInvite"), UI:T("acceptScope")) end)
    autoAccept:HookScript("OnLeave", HideBarTip)
    C.SetFont(autoAccept.label, "font13")
    autoAccept:SetHeight(26)
    autoAccept.label:ClearAllPoints()
    autoAccept.track:ClearAllPoints()
    autoAccept.track:SetPoint("RIGHT", autoAccept, "RIGHT", 0, 0)
    autoAccept.label:SetPoint("RIGHT", autoAccept.track, "LEFT", -8, 0)
    autoAccept:SetPoint("RIGHT", -14, 0)

    local autoApply = C.Check(intentBar, "", function(value)
        if page.group and page.group.isSandbox then
            page.group.sandboxAutoApply = value == true
            return
        end
        A:SetSetting("autoApply", value == true)
        if value == true and not A:GetSetting("applyRoleTank") and not A:GetSetting("applyRoleHealer")
            and not A:GetSetting("applyRoleDps") and (A:GetSetting("applyNote") or "") == "" then
            page:OpenApplySettings()
        end
    end)
    autoApply.label:Hide()
    autoApply:SetSize(ctx.Theme.switchWidth or 44, 26)
    autoApply.track:ClearAllPoints()
    autoApply.track:SetPoint("CENTER")
    autoApply:SetPoint("RIGHT", autoAccept, "LEFT", -12, 0)

    local applyRoleButton = C.Button(intentBar, UI:T("autoApply"), 96, function()
        page:OpenApplySettings()
    end, { variant = "tonal", selectionFill = false, height = 28 })
    applyRoleButton:SetTextColors("muted", "text", "brand")
    C.SetFont(applyRoleButton.label, "font13")
    applyRoleButton.label:ClearAllPoints()
    applyRoleButton.label:SetPoint("RIGHT", applyRoleButton, "RIGHT", -4, 0)
    applyRoleButton:HookScript("OnEnter", function(btn)
        if host.ShowHintTooltip then
            host:ShowHintTooltip(btn, UI:T("autoApplyTipTitle"), UI:T("autoApplyTipDesc"))
        end
    end)
    applyRoleButton:HookScript("OnLeave", HideBarTip)
    applyRoleButton.roleIcons = {}
    for index, entry in ipairs(roleSpecs) do
        local icon = C.Icon(applyRoleButton, 15)
        UI:SetRoleIcon(icon, entry[2])
        icon:Hide()
        applyRoleButton.roleIcons[entry[1]] = icon
    end
    applyRoleButton:SetPoint("RIGHT", autoApply, "LEFT", -4, 0)
    local activity = Text(ctx, main, "", "font24", "text")
    activity:SetPoint("TOPLEFT", 24, -144)
    local count = Text(ctx, main, "", "font16", "dim")
    count:SetPoint("TOPRIGHT", -24, -148)

    local favButton
    favButton = C.IconButton(main, nil, 28, function()
        if page.group and page.group.isSandbox then return end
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
    activity:SetPoint("RIGHT", count, "LEFT", -42, 0)
    page.favNav, page.favButton = favNav, favButton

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
            if page.group and page.group.isSandbox then return end
            A.Appearance:SaveTableState(control, changes)
        end,
        onSort = function(key, descending)
            if key == "age" then
                page:Apply({ sort = descending and "oldest" or "newest", sortDescending = descending })
            elseif colToSort[key] then
                page:Apply({ sort = colToSort[key], sortDescending = descending })
            end
        end,
        onLayout = function(control)
            if control and type(control.buttons) == "table" then
                local edge = (theme.tableHandleWidth or 10) / 2
                for index, def in ipairs(control.definitions) do
                    local button, cell = control.buttons[index], control.columns[def.key]
                    local left = index == 1 and 0 or edge
                    local right = index == #control.definitions and 0 or edge
                    button:SetPoint("TOPLEFT", cell.x + left, 0)
                    button:SetWidth(math.max(1, cell.width - left - right))
                    button.label:SetPoint("LEFT", (theme.tablePadding or 6) - left, 0)
                end
            end
            if list then
                for _, row in ipairs(list.rows) do page:LayoutRow(row) end
            end
        end,
    })
    header:SetPoint("TOPLEFT", 24, -184)
    if type(header.buttons) == "table" then
        for index, button in ipairs(header.buttons) do
            if not columns[index].sortable then button:EnableMouse(false) end
        end
    end
    header:SetState(A.Appearance:GetTableState("findResults"))
    list = C.List(main, 640, 1, 53, function(id, button, row) page:Select(id, button, row) end)
    page.list = list
    list:SetGutter(14)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    list:SetStyle({ singleLine = true, alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local empty = Text(ctx, main, "", "font24", "muted")
    empty:SetPoint("CENTER", list, "CENTER", 0, 30)
    local search = C.Button(main, UI:T("search"), 144, function() page:Search() end,
        { variant = "primary", height = 40 })
    local sideWidth, actionGap = 120, 10
    local searchOffset
    local create = C.Button(main, UI:T("create"), sideWidth, function() host:Open("create") end, { variant = "tonal", height = 40 })
    create:SetPoint("LEFT", search, "RIGHT", actionGap, 0)
    local reset = C.Button(main, UI:T("resetFind"), sideWidth, function()
        input.box:ClearFocus()
        page:Apply({ keyword = "", minLevel = false, maxLevel = false, minMembers = false, maxMembers = false,
            tank = false, healer = false, dps = false, soloRole = {}, includedClasses = {}, onlySelectedDungeons = false,
            friendsOnly = false, guildOnly = false, sameClass = false, sameClassRole = false, sameClassRoleTarget = false,
            rolesMode = "any", selectedActivities = {}, selectedGroups = {} })
        page:Search(nil, true)
    end, { variant = "tonal", height = 40 })
    reset:SetPoint("RIGHT", search, "LEFT", -actionGap, 0)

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
        local filters = page.cachedFilters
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

    local function LayoutTitle(row, isLychee)
        local titleCell = header.columns.title
        local label = row.cells and row.cells.title
        if not titleCell or not label then return end
        local show = isLychee == true
        if row._titleX == titleCell.x and row._titleW == titleCell.width and row._titleLychee == show then return end
        row._titleX, row._titleW, row._titleLychee = titleCell.x, titleCell.width, show
        local inset = 10
        if row.lycheeBadge then
            if show then
                row.lycheeBadge:ClearAllPoints()
                row.lycheeBadge:SetPoint("LEFT", row, "LEFT", titleCell.x + titleCell.width - 32, 0)
                row.lycheeBadge:Show()
            else
                row.lycheeBadge:Hide()
            end
        end
        label:ClearAllPoints()
        label:SetPoint("LEFT", row, "LEFT", titleCell.x + inset, 0)
        label:SetWidth(math.max(1, titleCell.width - inset - (show and 36 or 6)))
    end

    function page:LayoutRow(row)
        for _, entry in ipairs(columns) do
            local cell, label = header.columns[entry.key], row.cells[entry.key]
            if label and entry.key ~= "title" then
                local inset, reserved = 6, 6
                label:ClearAllPoints()
                if entry.key == "age" then
                    row.action:SetPoint("LEFT", row, "LEFT", cell.x + inset, 0)
                    row.action:SetWidth(math.max(1, cell.width - inset - reserved))
                    label:SetPoint("CENTER", row.action)
                else
                    label:SetPoint("LEFT", row, "LEFT", cell.x + inset, 0)
                end
                if entry.key ~= "leader" then
                    label:SetWidth(math.max(1, cell.width - inset - reserved))
                end
            end
        end
        local current = row.key and self.rows[row.key]
        LayoutTitle(row, current and current.isLychee == true)
        local titleCell = header.columns.title
        if row.titleHit and titleCell then
            row.titleHit:ClearAllPoints()
            row.titleHit:SetPoint("TOPLEFT", row, "TOPLEFT", titleCell.x, 0)
            row.titleHit:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", titleCell.x, 0)
            row.titleHit:SetWidth(math.max(1, titleCell.width))
        end
        LayoutLeaderAndMarks(row)
        if row.actPairs and current then
            RenderActivityCell(row, current)
        end
        local memberCell = header.columns.members
        row.squad:ClearAllPoints()
        row.squad:SetPoint("LEFT", row, "LEFT", memberCell.x + 5, 0)
        row.squad:SetAvailableWidth(math.max(40, memberCell.width - 10))
    end

    local function ActionFor(result, app)
        if result.isDelisted or result.hasSelf or not result.leaderName or not result.partyGUID then return end
        if app and (app.status == "applied" or app.status == "invited") then return "dockApps" end
        if result.isLychee then return "apply" end
        local contact = result.leaderKey and page.group:GetContact(result.leaderKey)
        if contact and contact.lastDir then return "whisperReply" end
        if result.isSolo and page.group:CanInviteResult(result) then return "invite" end
        return "whisper"
    end

    local function RenderAge(row, result)
        local app = page.group:GetApplicationForGUID(result.partyGUID)
        local contact = result.leaderKey and page.group:GetContact(result.leaderKey)
        local action = row.actionHover and ActionFor(result, app)
        if action then
            ctx:SetText(row.cells.age, UI:T(action))
            ctx:Color(row.cells.age, theme.brand or theme.text)
        elseif app and app.status ~= "cancelled" then
            ctx:SetText(row.cells.age, UI:T(app.status))
            ctx:Color(row.cells.age, UI:StatusColor(app.status))
        elseif result.isDelisted then
            ctx:SetText(row.cells.age, UI:T("delisted"))
            ctx:Color(row.cells.age, theme.dim)
        elseif contact and contact.status == "unread" then
            ctx:SetText(row.cells.age, UI:T("unreadContacts"))
            ctx:Color(row.cells.age, theme.brand)
        else
            ctx:SetText(row.cells.age, P.FormatAge(result.age))
            ctx:Color(row.cells.age, theme.muted)
        end
    end

    function page:InitRow(row)
        row.title:Hide()
        row.meta:Hide()
        local action = CreateFrame("Button", nil, row)
        row.action = action
        row.cells = {}
        for _, entry in ipairs(columns) do
            if entry.key ~= "activities" then
                local color = entry.key == "age" and "muted" or "text"
                local label = Text(ctx, entry.key == "age" and action or row, "", entry.key == "leader" and "font14" or "font16", color)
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
        if titleHit.SetMouseClickEnabled then titleHit:SetMouseClickEnabled(false) end
        if titleHit.SetPropagateMouseClicks then titleHit:SetPropagateMouseClicks(true) end
        row.titleHit = titleHit
        action:SetHeight(36)
        action:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        action:SetScript("OnEnter", function()
            if not row._hitVisible or not row:IsEnabled() then return end
            row.actionHover = true
            if self.rows[row.key] then RenderAge(row, self.rows[row.key]) end
        end)
        action:SetScript("OnLeave", function()
            row.actionHover = nil
            if self.rows[row.key] then RenderAge(row, self.rows[row.key]) end
        end)
        action:SetScript("OnMouseDown", function()
            local result = row._hitVisible and self.rows[row.key]
            action.id = result and result.id
            if not result then return end
            action.guid, action.leader = result.partyGUID, result.leaderName
            action.kind = ActionFor(result, self.group:GetApplicationForGUID(result.partyGUID))
        end)
        action:SetScript("OnClick", function(_, button)
            local result = row._hitVisible and self.rows[row.key]
            if not result or not row:IsEnabled() or result.id ~= action.id or result.partyGUID ~= action.guid
                or result.leaderName ~= action.leader then return end
            if button == "RightButton" then return self:Select(row.key, button, row) end
            local kind = ActionFor(result, self.group:GetApplicationForGUID(result.partyGUID))
            if not kind or kind ~= action.kind then return end
            if kind == "dockApps" then host:OpenContacts(nil, "applications")
            elseif kind == "apply" then self:TriggerApply(result)
            elseif kind == "invite" then
                local ok, err = self.group:InviteResult(result.id, result.partyGUID, result.leaderName)
                if not ok and err then UI:ShowNotice(err) end
            else self:Whisper(result) end
        end)
        row.lycheeBadge = C.Icon(row, 26)
        row.lycheeBadge:SetTexture(A.Media("lychee-logo.tga"))
        row.lycheeBadge:Hide()
        row.marks = UI.Members:CreateMarks(row)
        row.squad = UI.Members:CreateRoster(row, 23, 4)
        self:LayoutRow(row)
        row:HookScript("OnLeave", function()
            if self.tooltipRow == row then UI:HideTooltip(false) end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:HookScript("OnHide", function()
            row.actionHover, action.id = nil, nil
            row._titleLychee = nil
            if row.lycheeBadge then row.lycheeBadge:Hide() end
            UI.Members:ClearMarks(row.marks)
            if self.tooltipRow == row then self:HideTooltip() end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:SetScript("OnDoubleClick", function(control, button)
            if button ~= "LeftButton" or self.clickRow ~= control or not control._hitVisible then return end
            local result = self.rows[control.key]
            if result and not result.isDelisted and result.id == self.clickID and result.partyGUID == self.clickGUID and result.leaderName == self.clickName then
                if result.isLychee then
                    self:TriggerApply(result)
                else
                    self:Whisper(result, true)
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
        LayoutTitle(row, result.isLychee == true)
        SetSafeTitle(ctx, row.cells.title, result)
        RenderActivityCell(row, result)
        ctx:SetText(row.cells.level, result.leaderLevel and tostring(result.leaderLevel) or "—")
        ctx:SetText(row.cells.leader, result.leaderName or UI:T("unknown"))

        RenderAge(row, result)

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
            if self.group.isSandbox then host:OpenContacts(nil, "applications") end
            self:SyncApplications()
            self:UpdateResults({ [target.id] = true })
        elseif err then
            UI:ShowNotice(err)
        end
    end

    function page:TriggerApply(result)
        if not result or not result.isLychee then return end
        local isSandbox = self.group and self.group.isSandbox == true
        local enabled = isSandbox and (self.group.sandboxAutoApply == true) or (not isSandbox and A:GetSetting("autoApply") == true)
        if enabled then
            local saved = ReadSavedApplyRoles(self.group)
            if saved.tank or saved.healer or saved.dps then
                local note = isSandbox and (self.group.sandboxApplyNote or "") or (A:GetSetting("applyNote") or "")
                self:SubmitApply(result, saved, note)
                return
            end
        end
        self:OpenApply(result)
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
        local isSandbox = self.group and self.group.isSandbox == true
        favButton:SetShown(not isSandbox)
        if isSandbox then return end
        local maxW = (count:GetLeft() and activity:GetLeft())
            and math.max(40, count:GetLeft() - activity:GetLeft() - 40)
            or 260
        local textW = math.min(maxW, math.ceil(C.MeasureTextWidth(activity)))
        favButton:ClearAllPoints()
        favButton:SetPoint("LEFT", activity, "LEFT", textW + 6, 0)
    end

    function page:LayoutResultsArea()
        activity:ClearAllPoints()
        activity:SetPoint("TOPLEFT", 24, -144)
        activity:SetPoint("RIGHT", count, "LEFT", -42, 0)
        self:PositionFavButton()
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", 24, -184)
        if self.height then
            list:SetViewport(math.max(1, self.height - 236))
        end
    end

    local function FitIntent(available)
        if not available then return end
        local intentVal = page.cachedFilters and page.cachedFilters.intent or "team"
        local width
        local scale = math.max(1, ctx.fontScale or 1)
        if intentVal == "solo" then
            local prefixWidth = math.ceil(C.MeasureTextWidth(soloPrefix))
            local rightWidth = prefixWidth + 8 + 12 + template:GetWidth() + 10
            local space = available - 4 - 8 - rightWidth
            local firstIconX = soloRole.buttons[1]:GetWidth() + 8
            local step = math.max(28, math.min(51, (space - 212 * scale - firstIconX) / 3))
            local roleWidth = firstIconX + step * 3
            if page.soloRoleStep ~= step then
                page.soloRoleStep = step
                soloRole:SetWidth(roleWidth)
                for index = 2, #soloRole.buttons do
                    local button = soloRole.buttons[index]
                    button:SetWidth(step - 4)
                    button:SetPoint("LEFT", firstIconX + (index - 2) * step, 0)
                end
            end
            width = math.max(1, space - roleWidth)
        else
            local reserve = intentVal == "lychee" and (page.applyWidth or 340) or (available >= 640 and 358 or 284)
            width = math.max(212, available - reserve)
        end
        myPrefix:SetShown(intentVal == "team" and available >= 640)
        width = math.min(math.ceil(336 * scale), width)
        local icons = width >= math.floor(302 * scale)
        if page.intentIcons ~= icons then
            page.intentIcons = icons
            for _, button in ipairs(intent.buttons) do
                if button.icon then
                    button.icon:SetShown(icons)
                    button.label:SetPoint("CENTER", icons and 10 or 0, 0)
                    C.SetFont(button.label, icons and "font14" or "font12")
                end
            end
        end
        if page.intentWidth ~= width then
            page.intentWidth = width
            intent:SetWidth(width)
        end
        if A:GetLocale() == "enUS" then
            local tab = page.intentLychee
            local fits = C.MeasureTextWidth(tab.label, lycheeTitle) <= tab:GetWidth() - (icons and 22 or 0)
            ctx:SetText(tab.label, fits and lycheeTitle or UI:T("brandName"))
        end
    end

    function page:SyncApplications()
        local isSandbox = self.group and self.group.isSandbox == true
        autoAccept:SetValue(isSandbox and (self.group.sandboxAutoAccept == true) or (not isSandbox and A:GetSetting("autoAcceptInvite") == true))
        autoApply:SetValue(isSandbox and (self.group.sandboxAutoApply == true) or (not isSandbox and A:GetSetting("autoApply") == true))
        local savedRoles, canTank, canHealer, canDPS = ReadSavedApplyRoles(self.group)
        myRoles:Sync(savedRoles, canTank, canHealer, canDPS)
        local shown = 0
        for _, entry in ipairs(roleSpecs) do
            local key = entry[1]
            local icon = applyRoleButton.roleIcons[key]
            if savedRoles[key] then
                icon:ClearAllPoints()
                icon:SetPoint("LEFT", applyRoleButton, "LEFT", 6 + shown * 17, 0)
                shown = shown + 1
                icon:Show()
            else
                icon:Hide()
            end
        end
        local iconSpan = shown > 0 and (shown * 17 + 4) or 0
        local labelW = math.ceil(C.MeasureTextWidth(applyRoleButton.label))
        applyRoleButton:SetWidth(iconSpan + labelW + 12)
        local switchWidth = ctx.Theme.switchWidth or 44
        local acceptWidth = math.ceil(C.MeasureTextWidth(autoAccept.label)) + switchWidth + 10
        autoAccept:SetWidth(acceptWidth)
        self.applyWidth = acceptWidth + switchWidth + iconSpan + labelW + 54
        FitIntent(self.intentAvailable)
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
        if picker and picker:IsOpen() then picker:Close() end
        if not favPicker then
            favPicker = CreateFavoritesPicker(host, ctx, function(fav)
                self:ApplyFavorite(fav)
            end, function(key)
                (host.sandboxGroup or A.FindPreferences):RemoveFavorite(key)
                self:RefreshFavorites()
            end, function(open)
                favNav:SetActive(open)
                for _, button in ipairs(self.categoryButtons) do
                    button:SetActive(not open and button.category == self.category)
                end
            end)
        end
        favPicker:Open(anchor)
    end

    function page:SyncFavoriteState()
        local isSandbox = self.group and self.group.isSandbox == true
        local current = self.group:GetFilters()
        local isFav = not isSandbox and A.FindPreferences:IsFavorite(self.category, current.selectedActivities, current.selectedGroups)
        self.currentFavorite = isFav == true
        favButton.icon:SetTexture(A.UIMedia(self.currentFavorite and "favorite-on.tga" or "favorite-off.tga"))
        favButton.icon:SetAlpha(self.currentFavorite and 1 or (favButton:IsMouseOver() and 0.95 or 0.55))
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
        if host.dockWidth and self.width and self.width < 970 then collapsed = true end
        if self.compactRail ~= collapsed then
            self.compactRail = collapsed
            toggle.icon:SetTexture(collapsed and expandIcon or sidebarIcon)
            toggle.icon:SetSize(collapsed and 16 or 22, collapsed and 16 or 22)
        end
        if host.brandTitle and host.compactBrand ~= collapsed then
            host.compactBrand = collapsed
            host:LayoutHeader()
        end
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
        local isSolo = current.intent == "solo"
        for _, key in ipairs({ "sameClass", "sameClassRole", "friendsOnly", "guildOnly", "minLevel", "maxLevel" }) do
            if current[key] then n = n + 1 end
        end
        if isSolo then
            local sr = current.soloRole
            if type(sr) == "table" then
                for _, enabled in pairs(sr) do if enabled then n = n + 1 end end
            elseif type(sr) == "string" then
                n = n + 1
            end
        else
            for _, key in ipairs({ "tank", "healer", "dps", "minMembers", "maxMembers" }) do
                if current[key] then n = n + 1 end
            end
        end
        if category == 2 and current.onlySelectedDungeons then n = n + 1 end
        if current.includedClasses and next(current.includedClasses) then n = n + 1 end
        return n
    end

    function page:SyncCount()
        if not self.visible then return end
        ctx:SetText(count, self.filtered and UI:T("matchCount", self.matched, self.total)
            or UI:T(self.cachedFilters.intent == "solo" and "soloCount" or "teamCount", self.matched))
    end

    function page:SyncPreferences()
        local current = self.group:GetFilters()
        self.cachedFilters = current
        local modeText = UI:T(current.searchMode == "leader" and "leader" or "searchModeTitle")
        ctx:SetText(mode.label, modeText)
        mode:SetWidth(math.max(64, math.ceil(C.MeasureTextWidth(mode.label)) + 28))
        local activeFilters = CountActiveFilters(current, self.category)
        local filterText = activeFilters > 0 and (UI:T("filters") .. " " .. activeFilters) or UI:T("filters")
        ctx:SetText(filters.label, filterText)
        filters:SetWidth(math.max(64, math.ceil(C.MeasureTextWidth(filters.label)) + 30))
        filters:SetActive(activeFilters > 0)
        local sortCol = sortToCol[current.sort]
        local sortDesc = current.sort == "oldest" or (current.sort ~= "newest" and current.sortDescending == true)
        if header.state.sortKey ~= sortCol or header.state.descending ~= sortDesc then
            header:SetSort(sortCol, sortDesc, false)
        end
        local soloMode = current.intent == "solo"
        if header.labels then
            ctx:SetText(header.labels.title, UI:T(soloMode and "soloTitle" or "groupTitle"))
            ctx:SetText(header.labels.leader, UI:T(soloMode and "playerNameShort" or "leader"))
        end
        self.filtered = activeFilters > 0 or (current.keyword or "") ~= "" or next(current.selectedActivities) ~= nil or next(current.selectedGroups) ~= nil
        input:SetPlaceholder(UI:T(current.searchMode == "leader" and "searchByLeader" or soloMode and "soloQuery" or "searchByActivity"))
        if not input.box:HasFocus() then input.box:SetText(current.keyword) end
        clear:SetShown(current.keyword ~= "" or input.box:GetText() ~= "")
        local intentVal = current.intent or "team"
        local solo = intentVal == "solo"
        local lychee = intentVal == "lychee"
        intent:SetValue(intentVal)
        soloRole:Sync(current)
        local savedRoles, canTank, canHealer, canDPS = ReadSavedApplyRoles(self.group)
        myRoles:Sync(savedRoles, canTank, canHealer, canDPS)
        ctx:SetText(template.label, UI:T("whisperTemplate"))
        FitIntent(self.intentAvailable)
        soloRole:SetShown(solo)
        soloPrefix:SetShown(solo)
        myRoles:SetShown(not solo and not lychee)
        template:SetShown(not lychee)
        applyRoleButton:SetShown(lychee)
        autoAccept:SetShown(lychee)
        autoApply:SetShown(lychee)
        self:SyncScope(current)
        self:SyncCount()
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, current, self.matched) end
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
            self.cachedFilters = self.group:GetFilters()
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
        local syncing = state == "done"
            and self.group.IsResultsSyncing and self.group:IsResultsSyncing() == true
        local busy = state == "searching" or syncing
        if busy then
            if not ctx.Motion:IsRunning(refresh.icon) then
                ctx.Motion:Start(refresh.icon, AdvanceProgress, ResetProgress)
            end
        else
            StopProgress()
        end
        local message
        local showRows = (state == "done" or busy) and (self.visible or 0) > 0
        if busy and not showRows then message = UI:T("searching")
        elseif state == "failed" or state == "throttled" then message = self.group:GetSearchError()
        elseif state == "idle" then message = UI:PageText("startSearch")
        elseif (self.visible or 0) == 0 then
            message = self.filtered and (self.total or 0) > 0 and UI:T("noFilteredResults")
                or self.cachedFilters and self.cachedFilters.intent == "solo" and UI:T("noSolo") or UI:PageText("noListings")
        end
        ctx:SetText(empty, message or "")
        empty:SetShown(message ~= nil)
        local noRows = state == "done" and not busy and (self.visible or 0) == 0
        local offset = noRows and not self.filtered and -(sideWidth + actionGap) / 2 or 0
        if searchOffset ~= offset then
            searchOffset = offset
            search:SetPoint("TOP", empty, "BOTTOM", offset, -18)
        end
        create:SetShown(noRows)
        reset:SetShown(noRows and self.filtered == true)
        ctx:SetText(search.label, UI:T(noRows and "refresh" or "search"))
        search:SetShown(noRows or state == "idle" or state == "failed" or state == "throttled" or (state == "done" and not syncing and pending))
        header:SetShown(showRows)
        list:SetShown(showRows)
    end

    function page:UpdateResults(changedKeys, full)
        local view = self.group:GetResultsView()
        if not self.cachedFilters then self.cachedFilters = self.group:GetFilters() end
        local ids = self.ids
        local countRows = #view.rows
        local matched = 0
        for index = 1, countRows do
            local result = view.rows[index]
            ids[index] = result.id
            if not result.filterMismatch then matched = matched + 1 end
        end
        self.matched = matched
        for index = countRows + 1, #ids do ids[index] = nil end
        changedKeys = changedKeys or view.changedKeys
        self.rows, self.visible, self.total = view.byID, countRows, view.modeTotal or countRows
        self:UpdateStatus()
        if full then list:SetItems(ids, Render) else list:SetItems(ids, Render, changedKeys) end
        self:SyncCount()
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, self.cachedFilters, self.matched) end
        if self.tooltipRow then
            local row = self.tooltipRow
            if not (UI.Tooltip and UI.Tooltip:IsOwned(row)) then
                self.tooltipRow, self.tooltipID = nil, nil
            elseif self.tooltipID ~= row.key or not view.byID[row.key] then self:HideTooltip()
            elseif full or changedKeys[row.key] then self:Tooltip(row, row.key) end
        end
    end

    function page:Whisper(result, automatic)
        host:ContactResult(result.id, result.partyGUID, result.leaderName, automatic)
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
        local isSandbox = self.group and self.group.isSandbox == true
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
        if not delisted and not result.isLychee and (not isSandbox or result.isSolo) and (result.numMembers or 0) == 1 and not result.hasSelf
            and result.leaderName and result.leaderName ~= "" then
            local canInvite = self.group and self.group.CanInviteResult and self.group:CanInviteResult(result) == true
            menu[#menu + 1] = { value = "invite", label = UI:T("invitePlayer"), disabled = not canInvite }
        end
        menu[#menu + 1] = { value = "whisper", label = UI:PageText("whisperLeader"), disabled = delisted or not (result.leaderName and result.partyGUID) }
        menu[#menu + 1] = { value = "edit", label = UI:T("edit") .. " · " .. UI:T("notes"), disabled = not canNote }
        local canBlock = not isSandbox and not result.hasSelf and result.leaderKey ~= nil and A.BlockedLeaders ~= nil
        menu[#menu + 1] = { value = "blockLeader", label = UI:T("blockLeader"), disabled = not canBlock }
        menu[#menu + 1] = { value = "copy", label = UI:PageText("copyLeader"), disabled = not result.leaderName }

        local guid, leader = result.partyGUID, result.leaderName
        if not isSandbox then
            menu[#menu + 1] = { value = "advertisement", label = UI:T("reportAd"), disabled = delisted }
            menu[#menu + 1] = { value = "listing", label = UI:T("reportListing"), disabled = delisted }
        end
        ctx:OpenMenu(row, menu, function(action)
            local result = self.rows[id]
            if not result or result.partyGUID ~= guid or result.leaderName ~= leader then return end
            if action == "advertisement" or action == "listing" then
                local ok, reason = self.group:ReportResult(id, guid, leader, action)
                if not ok and reason then UI:ShowNotice(reason) end
                return
            end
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
            elseif action == "blockLeader" and canBlock then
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
        self.category = (self.group and self.group.isSandbox) and 2 or tonumber(A.FindPreferences:InitialCategory())
        self:SetRailCollapsed(A.Appearance:GetRailCollapsed(), false)
        self.group:Attach(self, "search")
        self.group:SetCategory(self.category)
        self.unsubscribe = self.group:Subscribe(function(event, changedKeys)
            if event == "results" then
                self:UpdateResults(changedKeys)
            elseif event == "search" then
                self:UpdateStatus()
            elseif event == "whispers" then
                for _, row in ipairs(list.rows) do
                    local result = self.rows and self.rows[row.key]
                    if result and row._hitVisible then RenderAge(row, result) end
                end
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
        if self.unsubscribe then self.unsubscribe(); self.unsubscribe = nil end
        E:OffOwner(self)
        self.group:Detach(self)
        ctx.Motion:FinishRect(rail)
        StopProgress()
        input.box:ClearFocus()
        if picker then picker:Close() end
        if favPicker then favPicker:Close() end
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
        self.intentAvailable = mainWidth - 48
        FitIntent(self.intentAvailable)
        header:Layout(tableWidth)
        list:SetWidth(tableWidth + 14)
        self:PositionFavButton()
    end

    function page:Reflow(width, height)
        local heightChanged = self.height ~= height
        local widthChanged = self.width ~= width
        if not heightChanged and not widthChanged then return end
        self.width, self.height = width, height
        if heightChanged or widthChanged then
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
            self.tableWidth = nil
            if self.width then self:LayoutColumns(self.width) end
            self:PositionFavButton()
        end
        if changes["settings.reduceMotion"] then self:UpdateStatus() end
        if changes["settings.find.favorites"] then
            self:RefreshFavorites()
        end
        if changes["settings.autoAcceptInvite"] or changes["settings.autoApply"] or changes["settings.font"] or changes["settings.fontScale"] then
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

    function page:GetMinSize() return 820, 480 end

    return page
end
