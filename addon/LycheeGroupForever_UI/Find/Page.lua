local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local P = A.Presentation
local E = A.Events
local columns = {
    { key = "activity", width = 268, min = 144 },
    { key = "level", width = 92, min = 72, align = "CENTER" },
    { key = "kind", labelKey = "listingKind", width = 112, min = 88, align = "CENTER" },
    { key = "members", width = 146, min = 146 },
    { key = "leader", width = 176, min = 112 },
    { key = "age", width = 96, min = 76, align = "RIGHT" },
}
local relationColors = {
    blocked = { 1, 105 / 255, 112 / 255, 1 },
    bnet = { 104 / 255, 183 / 255, 1, 1 },
    friend = { 192 / 255, 138 / 255, 1, 1 },
    guild = { 124 / 255, 217 / 255, 155 / 255, 1 },
}
local noteColors = {
    recommended = "good", positive = "good", blocked = "warning", caution = "warning", neutral = "muted",
}

local function Text(ctx, parent, text, size, color)
    local label = ctx.C.Text(parent, text, size, color)
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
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

UI.Pages.find = function(host, container, ctx)
    local C = ctx.C
    local page = { rows = {}, categoryButtons = {} }
    local rail = CreateFrame("Frame", nil, container)
    C.Panel(rail, "surface", 24)
    local main = CreateFrame("Frame", nil, container)
    main:SetPoint("TOPRIGHT")
    main:SetPoint("BOTTOMRIGHT")
    C.Panel(main, "surface", 24)
    local picker, drawer
    local toggle = C.IconButton(rail, nil, 40, function()
        page:SetRailCollapsed(not page.collapsed, true)
        A.Appearance:SaveRailCollapsed(page.collapsed)
    end, { radius = 8 })
    toggle.icon:SetTexture(A.UIMedia("sidebar-toggle.tga"))
    toggle:SetPoint("BOTTOMLEFT", 4, 8)
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", 44, 0)

    local filters = C.Button(main, UI:T("filters"), 96, function()
        if not drawer then drawer = UI:NewFilterDrawer(host, ctx, function(changes) page:Apply(changes) end) end
        drawer:Open(page.category, page.group:GetFilters(), page.visible)
    end, { height = 48, radius = 16 })
    local refresh = C.IconButton(main, "refresh", 48, function() page:Search() end, { radius = 16 })
    refresh:SetPoint("TOPRIGHT", -24, -24)
    filters:SetPoint("RIGHT", refresh, "LEFT", -8, 0)
    local modeItems = {
        { value = "activity", label = UI:T("activity") },
        { value = "leader", label = UI:T("leader") },
    }
    local mode = C.Choice(main, 130, modeItems, function(value)
        page:Apply({ searchMode = value })
    end)
    mode:SetHeight(48)
    mode:SetPoint("RIGHT", filters, "LEFT", -8, 0)
    local input = C.Edit(main, 200, 48, false, true)
    input:SetPoint("TOPLEFT", 24, -24)
    input:SetPoint("RIGHT", mode, "LEFT", -8, 0)
    input.box:SetPoint("BOTTOMRIGHT", input, "BOTTOMRIGHT", -38, 4)
    input.box:HookScript("OnTextChanged", function(box, userInput)
        if page.active and userInput then page:Apply({ keyword = box:GetText() }) end
    end)
    input.box:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    local clear = C.IconButton(input, "close", 28, function()
        input.box:SetText("")
        page:Apply({ keyword = "" })
    end)
    clear:SetPoint("RIGHT", -6, 0)

    local scope = CreateFrame("Frame", nil, main)
    scope:SetHeight(44)
    scope:SetPoint("TOPLEFT", 24, -84)
    scope:SetPoint("TOPRIGHT", -24, -84)
    C.Panel(scope, "surfaceLow", 12)
    local kindOptions = {
        { value = "all", label = UI:T("all") },
        { value = "group", label = UI:T("group") },
        { value = "solo", label = UI:T("solo") },
    }
    local kind = C.Segmented(scope, 248, kindOptions, function(value) page:Apply({ listingKind = value }) end,
        { height = 34, radius = 8, selectionMotion = false })
    kind:SetPoint("LEFT", 8, 0)
    local choose = C.Button(scope, UI:PageText("chooseActivity"), 144, function(button)
        page:OpenPicker(button, page.category)
    end, { height = 34, radius = 8 })
    choose:SetPoint("LEFT", kind, "RIGHT", 8, 0)
    local whisperHint = Text(ctx, scope, UI:PageText("whisperHint"), "font14", "muted")
    whisperHint:SetPoint("LEFT", choose, "RIGHT", 12, 0)
    whisperHint:SetPoint("RIGHT", scope, "RIGHT", -12, 0)
    whisperHint:SetJustifyH("RIGHT")

    local activity = Text(ctx, main, "", "font24", "text")
    activity:SetPoint("TOPLEFT", 24, -148)
    local count = Text(ctx, main, "", "font16", "muted")
    count:SetPoint("TOPRIGHT", -24, -151)
    activity:SetPoint("RIGHT", count, "LEFT", -16, 0)

    local definitions = {}
    for index, entry in ipairs(columns) do
        definitions[index] = {
            key = entry.key, label = UI:T(entry.labelKey or entry.key), width = entry.width, min = entry.min, align = entry.align,
        }
    end
    local list
    local header = C.TableHeader(main, definitions, {
        onPreferenceChanged = function(control, changes) A.Appearance:SaveTableState(control, changes) end,
        onLayout = function()
            if list then
                for _, row in ipairs(list.rows) do page:LayoutRow(row) end
            end
        end,
    })
    header:SetPoint("TOPLEFT", 24, -192)
    header:SetState(A.Appearance:GetTableState("findResults"))
    list = C.List(main, 640, 1, 53, function(id, button, row) page:Select(id, button, row) end,
        function(row, id) page:Tooltip(row, id) end)
    list:SetGutter(14)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    list:SetStyle({ singleLine = true, alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local empty = Text(ctx, main, "", "font24", "muted")
    empty:SetPoint("CENTER", list, "CENTER", 0, 32)
    local search = C.Button(main, UI:T("search"), 144, function() page:Search() end,
        { variant = "filled", height = 40 })
    search:SetPoint("TOP", empty, "BOTTOM", 0, -24)

    function page:LayoutRow(row)
        for _, entry in ipairs(columns) do
            local cell, label = header.columns[entry.key], row.cells[entry.key]
            local inset, reserved = 6, 6
            if entry.key == "activity" then inset = 36 end
            if entry.key == "leader" then reserved = 20 end
            label:SetPoint("LEFT", row, "LEFT", cell.x + inset, 0)
            label:SetWidth(math.max(1, cell.width - inset - reserved))
        end
        local cell = header.columns.members
        row.squad:SetPoint("LEFT", row, "LEFT", cell.x + 6, 0)
    end

    function page:InitRow(row)
        row.title:Hide()
        row.meta:Hide()
        row.cells = {}
        for _, entry in ipairs(columns) do
            local color = (entry.key == "age" or entry.key == "kind") and "muted" or "text"
            local label = Text(ctx, row, "", "font16", color)
            C.SetLineHeight(label, "line22", true)
            label:SetJustifyH(entry.align or "LEFT")
            row.cells[entry.key] = label
        end
        row.icon = C.Icon(row, 24)
        row.icon:SetPoint("LEFT", 6, 0)
        row.badge = C.Icon(row, 8)
        row.badge:SetPoint("LEFT", row.cells.leader, "RIGHT", 5, 0)
        row.squad = UI.Members:CreateRoster(row, 23, 3)
        self:LayoutRow(row)
        row:HookScript("OnLeave", function()
            if self.tooltipRow == row then UI:HideTooltip() end
            if self.clickRow == row then self.clickRow = nil end
        end)
        row:HookScript("OnHide", function()
            if self.tooltipRow == row then self:HideTooltip() end
            if self.clickRow == row then self.clickRow = nil end
            row.resultDetails = nil
        end)
        row:SetScript("OnDoubleClick", function(control, button)
            if button ~= "LeftButton" or self.clickRow ~= control or not control._hitVisible then return end
            local result = self.rows[control.key]
            if result and result.id == self.clickID and result.partyGUID == self.clickGUID and result.leaderName == self.clickName then
                self:Whisper(result)
            end
            self.clickRow = nil
        end)
    end
    list:SetRowInitializer(function(row) page:InitRow(row) end)

    local function Render(row, id)
        local result = page.rows[id]
        local details = page.group:GetResultDetails(id)
        row.resultDetails = details
        row.squad:Update(details and details.members, details and details.counts, result.maxNumPlayers, nil, result.leaderKey)
        row.icon:SetTexture(A.ActivityLabels.CategoryIcon(result.categoryID))
        ctx:SetText(row.cells.activity, result.activityName ~= "" and result.activityName or UI:T("unknown"))
        ctx:SetText(row.cells.level, result.leaderLevel and tostring(result.leaderLevel) or "—")
        ctx:SetText(row.cells.kind, result.listingKind and UI:T(result.listingKind) or "—")
        ctx:SetText(row.cells.leader, result.leaderName or UI:T("unknown"))
        ctx:SetText(row.cells.age, P.FormatAge(result.age))
        local color = result.blocked and relationColors.blocked
            or (result.numBNetFriends or 0) > 0 and relationColors.bnet
            or (result.isFriend or (result.numCharFriends or 0) > 0) and relationColors.friend
            or (result.isGuildMate or (result.numGuildMates or 0) > 0) and relationColors.guild
            or "text"
        local badge
        if result.leaderKey then
            local identity = LeaderIdentity(result)
            for _, decorator in ipairs(page.decorators) do
                local ok, data = pcall(decorator.decorate, identity)
                if ok and type(data) == "table" then
                    if type(data.color) == "table" or type(data.color) == "string" then color = data.color end
                    if type(data.badge) == "table" then badge = data.badge end
                end
            end
        end
        ctx:Color(row.cells.leader, type(color) == "table" and color or ctx.Theme[color] or ctx.Theme.text)
        row.badge:SetShown(badge ~= nil)
        if badge then
            row.badge:SetTexture(ctx.Theme.media .. "circle.tga")
            local badgeColor = badge.color or noteColors[badge.id]
            row.badge:SetVertexColor(unpack(type(badgeColor) == "table" and badgeColor or ctx.Theme[badgeColor] or ctx.Theme.accent))
        end
    end

    function page:OpenPicker(anchor, category)
        if not picker then
            picker = UI:NewActivityPicker(host, ctx, function(selected, ids, activities, groups)
                self:SetCategory(selected)
                if self:Apply({ selectedActivities = activities, selectedGroups = groups }) then self:Search(ids, true) end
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
                if current.selectedGroups[entry.key] then names[#names + 1] = entry.name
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

    function page:SyncPreferences()
        local current = self.group:GetFilters()
        kind:SetValue(current.listingKind)
        mode:SetValue(current.searchMode, UI:T(current.searchMode))
        input:SetPlaceholder(UI:T(current.searchMode == "leader" and "searchByLeader" or "searchByActivity"))
        if not input.box:HasFocus() then input.box:SetText(current.keyword) end
        clear:SetShown(current.keyword ~= "" or input.box:GetText() ~= "")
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
        local message
        if state == "searching" then message = UI:T("searching")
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
        local snapshot = self.group:GetSnapshot()
        local ids, rows = {}, {}
        for index, result in ipairs(snapshot.rows) do ids[index], rows[result.id] = result.id, result end
        changedKeys = changedKeys or snapshot.changedKeys
        self.rows, self.visible, self.total = rows, #ids, snapshot.total
        if full then list:SetItems(ids, Render) else list:SetItems(ids, Render, changedKeys) end
        ctx:SetText(count, UI:PageText("resultCount", self.visible, self.total or 0))
        if drawer and drawer:IsOpen() then drawer:Sync(self.category, self.group:GetFilters(), self.visible) end
        self:UpdateStatus()
        if self.tooltipRow then
            local row = self.tooltipRow
            if self.tooltipID ~= row.key or not rows[row.key] then self:HideTooltip()
            elseif full or changedKeys[row.key] then self:Tooltip(row, row.key) end
        end
    end

    function page:Whisper(result)
        if A:GetSetting("confirmWhisper") == true then
            local pending = self.pendingWhisper
            if not (pending and pending.id == result.id and pending.guid == result.partyGUID) then
                self.pendingWhisper = { id = result.id, guid = result.partyGUID }
                UI:ShowNotice(UI:T("whisperConfirmAgain", result.leaderName or ""))
                return
            end
            self.pendingWhisper = nil
        end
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
        local detail = row.resultDetails or self.group:GetResultDetails(id)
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
        ctx:OpenMenu(row, {
            { value = "whisper", label = UI:PageText("whisperLeader"), disabled = not (result.leaderName and result.partyGUID) },
            { value = "edit", label = UI:T("edit") .. " · " .. UI:T("notes"), disabled = not canNote },
            { value = "blocked", label = UI:PageText("block"), disabled = not canNote },
            { value = "recommended", label = UI:PageText("recommend"), disabled = not canNote },
            { value = "copy", label = UI:PageText("copyLeader"), disabled = not result.leaderName },
        }, function(action)
            if action == "whisper" then self:Whisper(result)
            elseif action == "copy" then UI:OpenTransferModal({ title = UI:PageText("copyLeader"), text = result.leaderName })
            elseif action == "edit" then UI:OpenNoteEditor(identity)
            else
                local savedNotes, unavailable = UI:GetNotes()
                if not savedNotes then savedNotes, unavailable = A:EnsureModule("notes") end
                if savedNotes then
                    local note, err = savedNotes:Save(identity, { rating = action })
                    if not note and err then UI:ShowNotice(err) end
                elseif unavailable then UI:ShowNotice(unavailable)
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
        self.decorators = A.Registry:GetPlayerDecorators()
        self.group:Attach(self, "search")
        self.group:SetCategory(self.category)
        self.group:Subscribe(function(event, changedKeys)
            if event == "results" then self:UpdateResults(changedKeys)
            elseif event == "search" then self:UpdateStatus()
            elseif event == "activities" then
                self.scopeCategory = nil
                self:RefreshCategories()
                self:SyncPreferences()
            end
        end, self)
        E:On("notes:changed", function(keys)
            local changed = {}
            for key in pairs(keys) do
                for id in pairs(self.group:GetIDsForNote(key)) do changed[id] = true end
            end
            for _, row in ipairs(list.rows) do
                if row.key and row.resultDetails then
                    for _, member in ipairs(row.resultDetails.members) do
                        if keys[member.nameKey] then changed[row.key] = true; break end
                    end
                end
            end
            if next(changed) then
                self:UpdateResults(changed)
            end
        end, self)
        E:On(E.CONTRIBUTION_REGISTERED, function(kindName)
            if kindName == "playerDecorator" then
                self.decorators = A.Registry:GetPlayerDecorators()
                self:UpdateResults(nil, true)
            end
        end, self)
        self:RefreshCategories()
        self:SyncPreferences()
        self:UpdateResults(nil, true)
    end

    function page:Leave()
        if not self.active then return end
        self.active = nil
        E:OffOwner(self)
        self.group:Detach(self)
        ctx.Motion:FinishRect(rail)
        input.box:ClearFocus()
        if picker then picker:Close() end
        if drawer then drawer:Close() end
        self:HideTooltip()
        self.clickRow = nil
        self.pendingWhisper = nil
        self.rows = {}
        list:Clear()
    end

    function page:LayoutColumns(width)
        local contentWidth = math.max(1, width - (self.railWidth or 48) - 64)
        if self.tableWidth == contentWidth then return end
        self.tableWidth = contentWidth
        header:Layout(contentWidth)
        list:SetWidth(contentWidth + 14)
        whisperHint:SetShown(contentWidth >= 730)
    end

    function page:Reflow(width, height)
        local heightChanged = self.height ~= height
        local widthChanged = self.width ~= width
        if not heightChanged and not widthChanged then return end
        self.width, self.height = width, height
        if heightChanged then
            self:SetRailCollapsed(self.collapsed, false)
            list:SetViewport(math.max(1, height - 244))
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
        if changes["settings.notesEnabled"] or changes["settings.noteMarks"] or changes["settings.relations"]
            or changes["settings.memberIconShape"] or changes["settings.memberLeaderMark"] then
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

    function page:GetMinSize() return 820, 520 end

    return page
end
