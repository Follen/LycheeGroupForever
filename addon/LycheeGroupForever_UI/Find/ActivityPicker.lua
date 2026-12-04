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
    block = { "Block player", "屏蔽玩家", "封鎖玩家" },
    recommend = { "Recommend player", "推荐玩家", "推薦玩家" },
    startSearch = { "Start a search to find listings", "点击搜索，开始找队伍", "點擊搜尋，開始找隊伍" },
    noListings = { "No listings found", "暂无招募", "暫無招募" },
    noActivities = { "No activities available", "没有可用活动", "沒有可用活動" },
    presets = { "Presets", "预设", "預設" },
    presetName = { "Preset name", "预设名称", "預設名稱" },
    savePreset = { "Save preset", "保存预设", "儲存預設" },
    noPresets = { "No presets yet", "暂无预设", "暫無預設" },
    chooseRoles = { "Your listing roles", "招募职责", "招募職責" },
    currentRaid = { "Current raid", "当前团队", "目前團隊" },
    applySubmit = { "Apply to group", "申请加入队伍", "申請加入隊伍" },
    applySent = { "Application sent", "已提交申请", "已送出申請" },
    applyHint = { "Optional note for the leader", "填写给队长的备注（可选）", "填寫給隊長的備註（可選）" },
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

local function CopySet(source)
    local copy = {}
    for key, value in pairs(source or {}) do copy[key] = value end
    return copy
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

local function LevelText(activity)
    if not activity then return "" end
    local minL, maxL = activity.minLevel, activity.maxLevelSuggestion or activity.maxLevel
    if minL and minL > 0 and maxL and maxL >= minL then
        return minL == maxL and tostring(minL) or (minL .. "-" .. maxL)
    end
    if minL and minL > 0 then return tostring(minL) .. "+" end
    return ""
end

function UI:NewActivityPicker(host, ctx, onConfirm, creating)
    local C, theme = ctx.C, ctx.Theme
    local parent, overlays = host.frame, host.overlays
    local overlayKey = creating and "create.activityPicker" or "find.activityPicker"
    local picker = {}
    local scrim = CreateFrame("Button", nil, parent)
    scrim:SetAllPoints(parent)
    scrim:SetFrameStrata("DIALOG")
    C.Fill(scrim, "modalScrim")
    scrim:SetScript("OnClick", function() picker:Close() end)
    scrim:Hide()
    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetPoint("CENTER", parent, "CENTER")
    frame:SetFrameLevel(scrim:GetFrameLevel() + 1)
    frame:EnableMouse(true)
    C.Shadow(frame, 28)
    local surface = C.Panel(frame, "surface", 28)
    C.Element(frame, creating and "create.picker" or "find.picker", {
        scope = creating and "create" or "find", slots = { root = frame, surface = surface },
    })
    frame.title = C.Text(frame, "", "font24", "text")
    frame.title:SetPoint("TOPLEFT", 20, -20)
    frame.title:SetWordWrap(false)
    local close = C.IconButton(frame, "close", 36, function() picker:Close() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 20, -64)
    body:SetPoint("BOTTOMRIGHT", -20, 20)
    local listLeft = creating and 188 or 0
    local panel = CreateFrame("Frame", nil, body)
    panel:SetPoint("TOPLEFT", listLeft, 0)
    panel:SetPoint("BOTTOMRIGHT", 0, creating and 0 or 50)
    C.Panel(panel, "surfaceLow", 12)
    local list = C.List(panel, creating and 408 or 316, 340, 44, function(key, button)
        if button == "LeftButton" then picker:Choose(key) end
    end)
    list:SetPoint("TOPLEFT", 4, -4)
    list:SetStyle({ singleLine = true, selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    local message = C.Text(body, "", "font14", "muted")
    message:SetPoint("TOPLEFT", listLeft + 12, -12)
    local all = not creating and C.Button(body, UI:T("all"), 148, function() picker:Commit(true) end,
        { variant = "tonal", height = 40 })
    if all then all:SetPoint("BOTTOMLEFT", 0, 0) end
    local confirm = C.Button(body, UI:T(creating and "save" or "search"), 136, function() picker:Commit() end,
        { variant = "primary", height = 40 })
    confirm:SetPoint("BOTTOMRIGHT")
    local categoryButtons = {}

    local function LayoutRow(row)
        local left = (row.indent or 12) + 32
        local right = picker.hasExpandable and (picker.multi and 118 or 84) or (picker.multi and 94 or 58)
        row.title:SetPoint("LEFT", left, 0)
        row.title:SetWidth(math.max(1, row:GetWidth() - left - right))
    end

    list:SetRowInitializer(function(row)
        row.toggle = C.IconButton(row, "chevron", 24, function()
            local option = picker.options[row.key]
            if option and option.children then
                picker.expanded[row.key] = not picker.expanded[row.key]
                picker:Refresh()
            end
        end, { variant = "text", selectionFill = false, iconSize = 12 })
        row.toggle:SetPoint("RIGHT", -4, 0)
        row.art = C.GameIcon(row, 24)
        row.art:SetPoint("LEFT", 12, 0)
        row.levelText = C.Text(row, "", "font12", "muted")
        row.levelText:SetJustifyH("RIGHT")
        row.levelText:SetWidth(48)
        row.check = C.Checkbox(row, function() picker:Choose(row.key) end, { size = 32, boxSize = 18, radius = 5 })
        row.check:SetPoint("RIGHT", -6, 0)
        row.levelText:SetPoint("RIGHT", row.check, "LEFT", -4, 0)
        row.partial = C.Text(row, "−", "font14", "onPrimary")
        row.partial:SetPoint("CENTER", row.check, "CENTER")
        row.partial:SetDrawLayer("OVERLAY", 6)
        row:HookScript("OnSizeChanged", LayoutRow)
    end)

    local function Render(row, key)
        local option = picker.options[key]
        local checked, partial = SelectionState(option, picker.activities, picker.groups)
        local indent = option.indent
        if row.indent ~= indent then
            row.indent = indent
            row.art:SetPoint("LEFT", indent, 0)
            LayoutRow(row)
        end
        UI:SetActivityIcon(row.art, option.sampleActivity)
        ctx:SetText(row.title, option.name)
        ctx:SetText(row.levelText, option.levelText or "")
        local checkRight = picker.hasExpandable and -30 or -6
        row.check:ClearAllPoints()
        row.check:SetPoint("RIGHT", row, "RIGHT", checkRight, 0)
        row.levelText:ClearAllPoints()
        if picker.multi then
            row.levelText:SetPoint("RIGHT", row.check, "LEFT", -6, 0)
        elseif picker.hasExpandable then
            row.levelText:SetPoint("RIGHT", row.toggle, "LEFT", -6, 0)
        else
            row.levelText:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        end
        row.check:SetShown(picker.multi)
        row.check:SetValue(checked or partial)
        row.check.mark:SetShown(picker.multi and checked)
        row.partial:SetShown(picker.multi and partial and not checked)
        row.toggle:SetShown(option.children ~= nil)
        if option.children then row.toggle.icon.texture:SetRotation(picker.expanded[key] and -math.pi / 2 or 0) end
    end

    function picker:Refresh()
        local ids, options = {}, {}
        local flattenSingle = #self.catalog == 1 and self.catalog[1].children ~= nil
        self.hasExpandable = false
        local function Add(key, name, variants, children, groupKey, indent)
            local sample = variants and variants[1]
            if children ~= nil then self.hasExpandable = true end
            ids[#ids + 1] = key
            options[key] = {
                name = name, variants = variants, children = children, groupKey = groupKey, indent = indent,
                sampleActivity = sample, levelText = LevelText(sample),
            }
        end
        for _, group in ipairs(self.catalog) do
            local children = group.children
            if flattenSingle then
                for _, area in ipairs(children) do
                    if self.multi then
                        Add(-area.activity.id, area.name, area.variants, nil, area.key, 12)
                    else
                        Add(-area.activity.id, area.name, { area.activity }, nil, nil, 12)
                    end
                end
            elseif self.multi then
                Add(group.key, group.name, group.variants, children, group.key, 12)
                if children and self.expanded[group.key] then
                    for _, area in ipairs(children) do
                        Add(-area.activity.id, area.name, area.variants, nil, area.key, 28)
                    end
                end
            elseif children then
                Add(group.key, group.name, group.variants, children, nil, 12)
                if self.expanded[group.key] then
                    for _, area in ipairs(children) do
                        Add(-area.activity.id, area.name, { area.activity }, nil, nil, 28)
                    end
                end
            else
                if #group.variants > 1 then
                    Add(-group.key, group.name, group.variants, group.variants, nil, 12)
                end
                if #group.variants == 1 or self.expanded[-group.key] then
                    for _, activity in ipairs(group.variants) do
                        Add(activity.id, activity.name or group.name, { activity }, nil, nil, #group.variants == 1 and 12 or 28)
                    end
                end
            end
        end
        self.options = options
        list:SetItems(ids, Render)
        message:SetShown(#ids == 0)
        if all then all:SetEnabled(#ids > 0) end
        confirm:SetShown(self.multi)
        confirm:SetEnabled(next(self.activities) ~= nil or next(self.groups) ~= nil)
    end

    function picker:Commit(everything)
        local ids, activities, groups = {}, {}, {}
        if not everything then
            activities, groups = self.activities, self.groups
            for _, group in ipairs(self.catalog) do
                for _, activity in ipairs(group.variants) do
                    if IsSelected(activity, activities, groups) then ids[#ids + 1] = activity.id end
                end
            end
            if #ids == 0 then return end
        end
        self:Close()
        if everything then ids = nil end
        onConfirm(self.category, ids, activities, groups)
    end

    function picker:Choose(key)
        local option = self.options[key]
        if not option then return end
        if not self.multi then
            if option.children then
                self.expanded[key] = not self.expanded[key]
                self:Refresh()
                return
            end
            self.activities, self.groups = { [option.variants[1].id] = true }, {}
            self:Commit()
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
        self.catalog = UI:GetGroup():GetActivityGroups(category)
        self.multi = not creating and (category == 2 or category == 116 or category == 118)
        self.activities, self.groups = CopySet(activities), CopySet(groups)
        self.expanded = {}
        local singleGroup = #self.catalog == 1
        for _, group in ipairs(self.catalog) do
            if group.children then
                local checked, partial = SelectionState(group, self.activities, self.groups)
                self.expanded[group.key] = singleGroup or (partial and (not self.multi or not checked))
            elseif not self.multi and #group.variants > 1 then
                local _, partial = SelectionState(group, self.activities, self.groups)
                self.expanded[-group.key] = singleGroup or partial
            end
        end
        local name = UI:PageCategory(category)
        ctx:SetText(frame.title, name)
        ctx:SetText(message, UI:PageText("noActivities"))
        if all then ctx:SetText(all.label, UI:PageText("allActivities", name)) end
        for _, button in ipairs(categoryButtons) do button:SetActive(button.category == category) end
        self:Refresh()
        list:SetPixelOffset(0, false)
    end

    function picker:Reflow(animate)
        if not self:IsOpen() then return end
        local width = math.min(creating and 640 or 364, math.max(220, parent:GetWidth() - 24))
        local height = math.min(creating and 464 or 544, math.max(220, parent:GetHeight() - 16))
        if self.width ~= width or self.height ~= height then
            self.width, self.height = width, height
            frame:SetSize(width, height)
            frame.title:SetWidth(width - 80)
            list:SetWidth(width - 40 - listLeft - 8)
            list:SetViewport(math.max(48, height - 84 - (creating and 8 or 58)))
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
        reflow = function() picker:Reflow(false) end,
        onClose = function()
            ctx.Motion:FinishPlacement(frame)
            list:Clear()
            picker.anchor, picker.catalog, picker.options = nil, nil, nil
            picker.activities, picker.groups = nil, nil
        end,
    })

    return picker
end
