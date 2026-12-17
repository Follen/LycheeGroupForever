local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI

local text = {
    allActivities = { "All %s", "全部%s", "全部%s" },
    chooseActivity = { "Choose activity", "选择活动", "選擇活動" },
    customActivities = { "Custom activities", "自定义活动", "自訂活動" },
    collapse = { "Collapse", "收起", "收合" },
    done = { "Done", "完成", "完成" },
    filterCount = { "%d filters · %d results", "%d 项条件 · %d 条结果", "%d 項條件 · %d 筆結果" },
    resultCount = { "%d of %d results", "%d / %d 条结果", "%d / %d 筆結果" },
    whisperLeader = { "Whisper leader", "密语队长", "密語隊長" },
    copyLeader = { "Copy leader name", "复制队长名称", "複製隊長名稱" },
    startSearch = { "No search yet", "尚未搜索", "尚未搜尋" },
    noListings = { "No listings found", "暂无招募", "暫無招募" },
    noActivities = { "No activities available", "没有可用活动", "沒有可用活動" },
    presets = { "Presets", "预设", "預設" },
    presetName = { "Preset name", "预设名称", "預設名稱" },
    savePreset = { "Save preset", "保存预设", "儲存預設" },
    noPresets = { "No presets yet", "暂无预设", "暫無預設" },
    currentRaid = { "Current raid", "当前团队", "目前團隊" },
    applySubmit = { "Apply to group", "申请加入队伍", "申請加入隊伍" },
    applySent = { "Application sent", "已提交申请", "已送出申請" },
    applyHint = { "Note (optional)", "备注（可选）", "備註（選填）" },
}

function UI:PageText(key, ...)
    local locale = A:GetLocale()
    local value = text[key][locale == "zhCN" and 2 or locale == "zhTW" and 3 or 1]
    if select("#", ...) > 0 then return value:format(...) end
    return value
end

function UI:PageCategory(category)
    local name, icon = A.ActivityLabels.Category(category)
    return category == 120 and self:PageText("customActivities") or name, icon
end

local function CurrentSelection(catalog, activities, groups)
    local acts, keys = {}, {}
    for _, group in ipairs(catalog) do
        if groups and groups[group.key] then keys[group.key] = true end
        for _, activity in ipairs(group.variants) do
            if activities and activities[activity.id] then acts[activity.id] = true end
            local key = activity.areaKey
            if key and groups and groups[key] then keys[key] = true end
        end
    end
    return acts, keys
end

local function IsSelected(activity, activities, groups)
    return activities[activity.id] or groups[activity.groupKey] or groups[activity.areaKey]
end

local function SelectionState(option, activities, groups)
    local count = 0
    for _, activity in ipairs(option.variants) do
        if IsSelected(activity, activities, groups) then count = count + 1 end
    end
    return count == #option.variants, count > 0
end

local function FavoriteSelection(option, multi)
    if multi and option.groupKey then
        return {}, { [option.groupKey] = true }
    end
    local acts = {}
    for _, activity in ipairs(option.variants or {}) do acts[activity.id] = true end
    return acts, {}
end

function UI:NewActivityPicker(host, ctx, onConfirm, creating)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local overlayKey = creating and "create.activityPicker" or "find.activityPicker"
    local picker = { reversedByCategory = {} }
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("HIGH")
    scrim:SetFrameLevel(parent:GetFrameLevel() + 60)
    C.Fill(scrim, { 0, 0, 0, 0.5 })
    scrim:SetScript("OnClick", function() picker:Close() end)
    scrim:Hide()
    local frame = CreateFrame("Frame", nil, scrim)
    picker.frame = frame
    frame:SetPoint("CENTER", parent, "CENTER")
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:EnableMouse(true)
    C.Shadow(frame, 28)
    C.Panel(frame, "outlineVariant", 29, -1)
    local surface = C.Panel(frame, "surface", 28)
    C.Element(frame, creating and "create.picker" or "find.picker", {
        scope = creating and "create" or "find", slots = { root = frame, surface = surface },
    })
    local titleBtn = CreateFrame("Button", nil, frame)
    picker.titleBtn = titleBtn
    titleBtn:SetPoint("TOPLEFT", 20, -16)
    titleBtn:SetHeight(36)
    C.Panel(titleBtn, "surfaceHigh", 9)
    titleBtn:RegisterForClicks("LeftButtonUp")
    frame.title = C.Text(titleBtn, "", "font24", "text")
    frame.title:SetPoint("LEFT", 8, 0)
    frame.title:SetWordWrap(false)
    local sortIcon = C.Icon(titleBtn, 12)
    sortIcon:SetTexture(theme.media .. "chevron.tga")
    sortIcon:SetVertexColor(unpack(theme.muted))
    sortIcon:SetRotation(-math.pi / 2)
    sortIcon:SetPoint("LEFT", frame.title, "RIGHT", 8, -1)
    local allLevelsCheck, allLevelsLabel
    local function SyncTitleSort()
        local reserve = 96
        if allLevelsCheck and allLevelsCheck:IsShown() and allLevelsLabel then
            reserve = reserve + math.ceil(C.MeasureTextWidth(allLevelsLabel)) + 38
        end
        local maxW = math.max(48, (picker.width or 364) - reserve)
        local w = math.min(maxW, math.ceil(C.MeasureTextWidth(frame.title)))
        frame.title:SetWidth(math.max(1, w))
        titleBtn:SetWidth(math.max(48, w + 34))
        sortIcon:SetRotation(picker.reversed and (math.pi / 2) or (-math.pi / 2))
        local c = (picker.reversed or titleBtn:IsMouseOver()) and theme.text or theme.muted
        sortIcon:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
    titleBtn:SetScript("OnEnter", function()
        sortIcon:SetVertexColor(theme.text[1], theme.text[2], theme.text[3], 1)
    end)
    titleBtn:SetScript("OnLeave", SyncTitleSort)
    titleBtn:SetScript("OnClick", function()
        picker.reversed = not picker.reversed
        picker.reversedByCategory[picker.category] = picker.reversed
        SyncTitleSort()
        picker:Refresh()
        if picker.list then picker.list:SetPixelOffset(0, false) end
    end)
    local close = C.IconButton(frame, "close", 36, function() picker:Close() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    local function ReadAllLevels()
        if A.GetSetting then return A:GetSetting("searchAllLevels") == true end
        return A.Configuration and A.Configuration:GetSetting("searchAllLevels") == true or false
    end
    local function WriteAllLevels(value)
        if A.SetSetting then A:SetSetting("searchAllLevels", value)
        elseif A.Configuration then A.Configuration:SetSetting("searchAllLevels", value) end
    end
    local function ShowAllLevelsTooltip(btn)
        if not UI.ShowHintTooltip then return end
        local on = ReadAllLevels()
        UI:ShowHintTooltip(btn, UI:T("allLevelsTitle"), UI:T("allLevelsDesc"), {
            width = 256,
            status = UI:T(on and "allLevelsOn" or "allLevelsOff"),
            statusColor = on and theme.good or theme.dim,
            rev = on and "on" or "off",
        })
    end
    if not creating then
        allLevelsLabel = C.Text(frame, UI:T("allLevels"), "font13", "muted")
        allLevelsLabel:SetWordWrap(false)
        allLevelsLabel:SetPoint("RIGHT", close, "LEFT", -8, 0)
        allLevelsCheck = C.Checkbox(frame, function(value)
            WriteAllLevels(value == true)
            ctx:Color(allLevelsLabel, value and theme.text or theme.muted)
            if allLevelsCheck:IsMouseOver() then ShowAllLevelsTooltip(allLevelsCheck) end
        end, { size = 28, boxSize = 16, radius = 5 })
        allLevelsCheck:SetPoint("RIGHT", allLevelsLabel, "LEFT", -2, 0)
        allLevelsCheck:HookScript("OnEnter", ShowAllLevelsTooltip)
        allLevelsCheck:HookScript("OnLeave", function(btn)
            if UI.Tooltip and UI.Tooltip:IsOwned(btn) then UI:HideTooltip(true) end
        end)
        allLevelsCheck:Hide()
        allLevelsLabel:Hide()
        picker.allLevelsCheck = allLevelsCheck
        picker.allLevelsLabel = allLevelsLabel
    end
    local function SyncAllLevelsToggle()
        if not allLevelsCheck then return end
        local group = UI:GetGroup()
        local show = (picker.category == 2 or picker.category == 116)
            and not (group and group.isSandbox == true)
        allLevelsCheck:SetShown(show)
        allLevelsLabel:SetShown(show)
        if show then
            local on = ReadAllLevels()
            ctx:SetText(allLevelsLabel, UI:T("allLevels"))
            local labelW = math.ceil(C.MeasureTextWidth(allLevelsLabel))
            allLevelsLabel:SetWidth(math.max(1, labelW + 2))
            ctx:Color(allLevelsLabel, on and theme.text or theme.muted)
            allLevelsCheck:SetValue(on)
            allLevelsCheck:SetHitRectInsets(0, -(labelW + 10), 0, 0)
        end
    end
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 20, -64)
    body:SetPoint("BOTTOMRIGHT", -20, 20)
    local listLeft = creating and 188 or 0
    local panel = CreateFrame("Frame", nil, body)
    panel:SetPoint("TOPLEFT", listLeft, 0)
    panel:SetPoint("BOTTOMRIGHT", 0, 50)
    C.Panel(panel, "surfaceLow", 12)
    local list = C.List(panel, creating and 408 or 316, 340, 44, function(key, button)
        if button == "LeftButton" then picker:Choose(key) end
    end)
    list:SetPoint("TOPLEFT", 4, -4)
    list:SetStyle({ singleLine = true, selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    local message = C.Text(body, "", "font14", "muted")
    message:SetPoint("TOPLEFT", listLeft + 12, -12)
    local all = not creating and C.Button(body, UI:T("pickerReset"), 132, function()
        if not picker.multi then picker:Commit(true); return end
        picker.activities, picker.groups = {}, {}
        picker:Refresh()
    end,
        { variant = "tonal", height = 40 })
    if all then all:SetPoint("BOTTOMLEFT", 0, 0) end
    local clearBtn = creating and C.Button(body, UI:T("clear"), 88, function()
        picker.activities, picker.groups = {}, {}
        picker:Refresh()
    end, { variant = "tonal", height = 40 })
    if clearBtn then clearBtn:SetPoint("BOTTOMLEFT", listLeft, 0) end
    local confirm = C.Button(body, creating and UI:PageText("done") or UI:T("pickerAll"), 156, function() picker:Commit() end,
        { variant = "primary", height = 40 })
    confirm:SetPoint("BOTTOMRIGHT")
    picker.confirm = confirm
    picker.all = all
    picker.clearBtn = clearBtn
    picker.list = list
    local categoryButtons = {}

    local function LayoutRow(row)
        local left = 44
        local starW = (not creating and not (UI:GetGroup() and UI:GetGroup().isSandbox)) and 30 or 0
        local right = (picker.multi and 44 or 12) + starW
        row.title:SetPoint("LEFT", left, 0)
        row.title:SetWidth(math.max(1, row:GetWidth() - left - right))
    end

    local function UpdateStarVisual(row, fav)
        if not row.star then return end
        row.star.icon:SetTexture(A.UIMedia(fav and "favorite-on.tga" or "favorite-off.tga"))
        row.star.icon:SetAlpha(fav and 1 or (row.star:IsMouseOver() and 0.9 or 0.45))
    end

    list:SetRowInitializer(function(row)
        row.art = C.GameIcon(row, 24)
        row.art:SetPoint("LEFT", 12, 0)
        row.check = C.Checkbox(row, function() picker:Choose(row.key) end, { size = 32, boxSize = 18, radius = 5 })
        row.check:SetPoint("RIGHT", -6, 0)
        local outline = C.Panel(row.check, "outlineVariant", 6, 6)
        if outline and outline.regions then
            for _, region in ipairs(outline.regions) do region:SetDrawLayer("BACKGROUND", -8) end
        end
        if not creating then
            row.star = C.IconButton(row, nil, 26, function()
                local option = picker.options[row.key]
                if not option or (UI:GetGroup() and UI:GetGroup().isSandbox) then return end
                local acts, grps = FavoriteSelection(option, picker.multi)
                local added = A.FindPreferences:ToggleFavorite({
                    category = picker.category,
                    label = option.name,
                    activityID = option.sampleActivity and option.sampleActivity.id or nil,
                    selectedActivities = acts,
                    selectedGroups = grps,
                })
                UpdateStarVisual(row, added == true)
            end, { variant = "text", selectionFill = false, iconSize = 16, radius = 13 })
            row.star:HookScript("OnEnter", function()
                local option = picker.options[row.key]
                if not option then return end
                local acts, grps = FavoriteSelection(option, picker.multi)
                UpdateStarVisual(row, A.FindPreferences:IsFavorite(picker.category, acts, grps))
            end)
            row.star:HookScript("OnLeave", function()
                local option = picker.options[row.key]
                if option then
                    local acts, grps = FavoriteSelection(option, picker.multi)
                    UpdateStarVisual(row, A.FindPreferences:IsFavorite(picker.category, acts, grps))
                end
            end)
        end
        row.partial = C.Text(row, "−", "font14", "onPrimary")
        row.partial:SetPoint("CENTER", row.check, "CENTER")
        row.partial:SetDrawLayer("OVERLAY", 6)
        row:HookScript("OnSizeChanged", LayoutRow)
    end)

    local function Render(row, key)
        local option = picker.options[key]
        local checked, partial = SelectionState(option, picker.activities, picker.groups)
        UI:SetActivityIcon(row.art, option.sampleActivity)
        ctx:SetText(row.title, option.displayName)
        LayoutRow(row)
        if row.star then
            local showStar = not (UI:GetGroup() and UI:GetGroup().isSandbox)
            row.star:SetShown(showStar)
            if showStar then
                row.star:ClearAllPoints()
                if picker.multi then
                    row.star:SetPoint("RIGHT", row.check, "LEFT", -4, 0)
                else
                    row.star:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                end
                local acts, grps = FavoriteSelection(option, picker.multi)
                UpdateStarVisual(row, A.FindPreferences:IsFavorite(picker.category, acts, grps))
            end
        end
        row.check:SetShown(picker.multi)
        row.check:SetValue(checked or partial)
        row.check.mark:SetShown(picker.multi and checked)
        row.partial:SetShown(picker.multi and partial and not checked)
    end

    function picker:Refresh()
        local catalog = UI:GetGroup():GetActivityGroups(self.category)
        if catalog ~= self.catalog then
            self.catalog = catalog
            self.activities, self.groups = CurrentSelection(catalog, self.activities, self.groups)
        end
        local ids, options = {}, {}
        local function Add(key, name, variants, groupKey)
            local sample = variants and variants[1]
            local low, high = sample and sample.minLevel, sample and sample.maxLevel
            local range = low and low > 0 and (high and high > low and (low .. "–" .. high) or tostring(low))
            ids[#ids + 1] = key
            options[key] = {
                displayName = range and (name .. "  |cffaaaab4" .. range .. "|r") or name,
                name = name, variants = variants, groupKey = groupKey, sampleActivity = sample,
            }
        end
        for _, group in ipairs(self.catalog) do
            local children = group.children
            if children and #children > 0 then
                for _, area in ipairs(children) do
                    if self.multi and not creating then
                        Add(-area.activity.id, area.name, area.variants, area.key)
                    else
                        Add(area.activity.id, area.name, { area.activity }, nil)
                    end
                end
            elseif self.multi and not creating then
                Add(group.key, group.name, group.variants, group.key)
            else
                for _, activity in ipairs(group.variants) do
                    Add(activity.id, activity.shortName or activity.name or group.name, { activity }, nil)
                end
            end
        end
        if self.reversed then
            local left, right = 1, #ids
            while left < right do
                ids[left], ids[right] = ids[right], ids[left]
                left, right = left + 1, right - 1
            end
        end
        self.rowCount = #ids
        self.options = options
        list:SetItems(ids, Render)
        message:SetShown(#ids == 0)
        if all then all:SetEnabled(#ids > 0) end
        confirm:SetShown(self.multi)
        if clearBtn then clearBtn:SetShown(self.multi) end
        if creating then
            local selectedCount = 0
            for _ in pairs(self.activities) do selectedCount = selectedCount + 1 end
            confirm:SetEnabled(selectedCount > 0 or next(self.groups) ~= nil)
            if clearBtn then clearBtn:SetEnabled(selectedCount > 0) end
            ctx:SetText(confirm.label, selectedCount > 0 and ("%s (%d)"):format(UI:PageText("done"), selectedCount) or UI:PageText("done"))
        else
            local n = 0
            for _, key in ipairs(ids) do
                local checked, partial = SelectionState(options[key], self.activities, self.groups)
                if checked or partial then n = n + 1 end
            end
            ctx:SetText(confirm.label, n > 0 and UI:T("pickerApply", n) or UI:T("pickerAll"))
            confirm:SetEnabled(#ids > 0)
        end
        A.Events:Emit("picker:changed")
    end

    function picker:Commit(everything)
        local ids = {}
        local activities, groups
        if not everything then
            local catalog = UI:GetGroup():GetActivityGroups(self.category)
            activities, groups = CurrentSelection(catalog, self.activities, self.groups)
            for _, group in ipairs(catalog) do
                for _, activity in ipairs(group.variants) do
                    if IsSelected(activity, activities, groups) then ids[#ids + 1] = activity.id end
                end
            end
            if #ids == 0 and creating then self:Refresh(); return end
        end
        if #ids == 0 then ids, activities, groups = nil, {}, {} end
        self:Close()
        onConfirm(self.category, ids, activities, groups)
    end

    function picker:Choose(key)
        local option = self.options[key]
        if not option then return end
        if not self.multi then
            self.activities, self.groups = { [option.variants[1].id] = true }, {}
            self:Commit()
            return
        end

        if creating then
            local actID = option.variants[1] and option.variants[1].id
            if not actID then return end
            if self.activities[actID] then
                self.activities[actID] = nil
            else
                local selectedCount = 0
                for _ in pairs(self.activities) do selectedCount = selectedCount + 1 end
                local maxCap = Constants and Constants.LFGConstsExposed and Constants.LFGConstsExposed.GROUP_FINDER_MAX_ACTIVITY_CAPACITY or 16
                if selectedCount >= maxCap then
                    local group = UI:GetGroup()
                    if UI.ShowNotice and group and group.T then UI:ShowNotice(group:T("listingCapacity")) end
                    return
                end
                self.activities[actID] = true
            end
            self:Refresh()
            return
        end

        local checked = SelectionState(option, self.activities, self.groups)
        if not checked then
            self.groups[option.groupKey] = true
        else
            local parentKey = option.variants[1].groupKey
            if parentKey ~= option.groupKey and self.groups[parentKey] then
                self.groups[parentKey] = nil
                for _, group in ipairs(self.catalog) do
                    if group.key == parentKey then
                        for _, activity in ipairs(group.variants) do self.activities[activity.id] = true end
                        break
                    end
                end
            end
            self.groups[option.groupKey] = nil
            for _, activity in ipairs(option.variants) do
                if activity.areaKey then self.groups[activity.areaKey] = nil end
                self.activities[activity.id] = nil
            end
        end
        self:Refresh()
    end

    function picker:SetCategory(category, activities, groups)
        self.category = category
        local group = UI:GetGroup()
        self.catalog = nil
        if creating then
            local catInfo = group.GetCategory and group:GetCategory(category)
            self.multi = category ~= 120 and not (catInfo and catInfo.autoChooseActivity == true)
        else
            self.multi = category == 2 or category == 114 or category == 116 or category == 118
        end
        self.activities, self.groups = activities, groups
        self.reversed = self.reversedByCategory[category] == true
        local name = UI:PageCategory(category)
        ctx:SetText(frame.title, name)
        SyncAllLevelsToggle()
        SyncTitleSort()
        ctx:SetText(message, UI:PageText("noActivities"))
        if all then ctx:SetText(all.label, UI:T("pickerReset")) end
        for _, button in ipairs(categoryButtons) do button:SetActive(button.category == category) end
        self:Refresh()
        list:SetPixelOffset(0, false)
    end

    function picker:Reflow(animate)
        if not self:IsOpen() then return end
        local width = math.min(creating and 640 or 414, math.max(220, parent:GetWidth() - 24))
        local height = math.min(creating and 464 or math.min(544, 142 + math.max(2, self.rowCount or 0) * 44), math.max(220, parent:GetHeight() - 16))
        if self.width ~= width or self.height ~= height then
            self.width, self.height = width, height
            frame:SetSize(width, height)
            SyncTitleSort()
            list:SetWidth(width - 40 - listLeft - 8)
            list:SetViewport(math.max(48, height - 84 - 58))
        end
        local x, y
        if self.anchor and parent:GetTop() and parent:GetLeft() and self.anchor:GetTop() and self.anchor:GetLeft() then
            if creating then
                x = math.min(math.max(self.anchor:GetLeft() - parent:GetLeft(), 12), math.max(12, parent:GetWidth() - width - 12))
                y = math.min(math.max(parent:GetTop() - self.anchor:GetBottom() + 8, 12), math.max(12, parent:GetHeight() - height - 12))
            else
                y = math.min(math.max(parent:GetTop() - self.anchor:GetTop(), 12), math.max(12, parent:GetHeight() - height - 12))
                x = math.min(math.max(self.anchor:GetRight() - parent:GetLeft() + 8, 12), math.max(12, parent:GetWidth() - width - 12))
            end
        else
            x = math.floor((parent:GetWidth() - width) * 0.5)
            y = math.floor((parent:GetHeight() - height) * 0.5)
        end
        if animate then
            self.x, self.y = x, y
            local offset = creating and (theme.createPickerMotionOffset or 8) or (theme.findPickerMotionOffset or 8)
            local duration = creating and (theme.createPickerMotionDuration or 0.16) or (theme.findPickerMotionDuration or 0.16)
            ctx.Motion:Reveal(frame, "TOPLEFT", parent, "TOPLEFT", x, -y, creating and 0 or -offset, creating and offset or 0, duration)
        elseif x ~= self.x or y ~= self.y then
            self.x, self.y = x, y
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        end
    end

    function picker:Open(anchor, category, activities, groups)
        self.anchor = anchor
        self:SetCategory(category, activities, groups)
        if creating then
            local categories = UI:GetGroup():GetCategories()
            for index, entry in ipairs(categories) do
                local button = categoryButtons[index]
                if not button then
                    button = C.Navigation(body, "", 176, function(control)
                        local catID = control.category
                        local group = UI:GetGroup()
                        local catInfo = group:GetCategory(catID)
                        local acts = group:GetActivities(catID)
                        if catID == 120 or (catInfo and catInfo.autoChooseActivity) or #acts == 1 then
                            self:SetCategory(catID)
                            if acts[1] then
                                self.activities, self.groups = { [acts[1].id] = true }, {}
                                self:Commit()
                            end
                            return
                        end
                        self:SetCategory(catID)
                    end)
                    button:SetPoint("TOPLEFT", 0, -(index - 1) * 48)
                    categoryButtons[index] = button
                end
                button.category = entry.id
                ctx:SetText(button.label, (UI:PageCategory(entry.id)))
                button:SetActive(entry.id == category)
                button:Show()
            end
            for index = #categories + 1, #categoryButtons do categoryButtons[index]:Hide() end
        end
        overlays:Show(overlayKey)
        self:Reflow(true)
    end

    function picker:Close()
        overlays:Close(overlayKey, "dismissed")
    end

    function picker:IsOpen() return scrim:IsShown() end

    overlays:Register(overlayKey, scrim, {
        modal = true,
        escape = true,
        content = frame,
        reflow = function() picker:Reflow(false) end,
        onClose = function()
            ctx.Motion:FinishPlacement(frame)
            if allLevelsCheck and UI.Tooltip and UI.Tooltip:IsOwned(allLevelsCheck) then UI:HideTooltip(true) end
            list:Clear()
            picker.anchor, picker.catalog, picker.options = nil, nil, nil
            picker.activities, picker.groups = nil, nil
        end,
    })

    return picker
end
