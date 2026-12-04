local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI

function UI:NewPresetsDrawer(parent, ctx, getDraft, applyPreset, onToggle)
    local C = ctx.C
    local drawer = { presets = {}, open = false }
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetWidth(48)
    frame:SetPoint("TOPRIGHT")
    frame:SetPoint("BOTTOMRIGHT")
    C.Panel(frame, "surfaceLow", 24)

    local title = C.Text(frame, UI:PageText("presets"), "font24", "text")
    title:SetPoint("TOPLEFT", 20, -20)
    title:Hide()
    local toggle = C.IconButton(frame, "chevron", 36, function() drawer:SetOpen(not drawer.open) end)
    toggle:SetPoint("TOPRIGHT", -6, -12)
    toggle.icon.texture:SetRotation(0)

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 16, -67)
    body:SetPoint("BOTTOMRIGHT", -16, 16)
    body:Hide()
    local name = C.Edit(body, 256, 40)
    name:SetPoint("BOTTOMLEFT", 0, 52)
    name:SetPlaceholder(UI:PageText("presetName"))
    name.box:SetMaxLetters(80)
    local save = C.Button(body, UI:PageText("savePreset"), 256, function() drawer:Save() end,
        { variant = "tonal", height = 40 })
    save:SetPoint("BOTTOMLEFT")
    name.box:SetScript("OnEnterPressed", function() drawer:Save() end)
    local empty = C.Text(body, UI:PageText("noPresets"), "font14", "muted", 248, "line20")
    empty:SetPoint("TOPLEFT", 4, -10)
    local list = C.List(body, 256, 1, 54, function(id, button)
        if button == "LeftButton" then drawer:Apply(id) end
    end)
    list:SetPoint("TOPLEFT")
    list:SetStyle({ selectionFill = false, selectionMark = false, radius = 8 })
    list:SetRowInitializer(function(row)
        row.title:SetWidth(180)
        row.meta:SetWidth(180)
        row.remove = C.IconButton(row, "close", 28, function()
            if not drawer.enabled then return end
            local ok = drawer.group:RemoveCreationPreset(row.key)
            if not ok then drawer:Refresh() end
        end, { radius = 8 })
        row.remove:SetPoint("RIGHT", -4, 0)
        row.remove:SetEnabled(drawer.enabled == true)
    end)
    local function Render(row, id)
        local preset = drawer.presets[id]
        ctx:SetText(row.title, preset.label)
        ctx:SetText(row.meta, (UI:PageCategory(preset.categoryID)))
    end

    function drawer:Save()
        if not self.group or not self.enabled then return end
        local data = getDraft()
        data.label = name.box:GetText()
        local ok, value = self.group:SaveCreationPreset(data)
        if not ok then UI:ShowNotice(value); return end
        name.box:SetText("")
        name.box:ClearFocus()
        list:Select(value, true)
    end

    function drawer:Apply(id)
        local preset = self.presets[id]
        if preset and self.enabled then applyPreset(preset) end
    end

    function drawer:Refresh()
        if not self.group or not self.open then return end
        local ids, presets = {}, {}
        for index, preset in ipairs(self.group:GetCreationPresets()) do
            ids[index], presets[preset.id] = preset.id, preset
        end
        self.presets = presets
        list:SetItems(ids, Render)
        empty:SetShown(#ids == 0)
    end

    function drawer:SetOpen(open)
        if self.open == open then return end
        self.open = open
        frame:SetWidth(open and 288 or 48)
        title:SetShown(open)
        body:SetShown(open)
        toggle.icon.texture:SetRotation(open and math.pi or 0)
        if open then
            if self.height then self:Reflow(self.height) end
            self:Refresh()
        else
            list:Clear()
            self.presets = {}
        end
        onToggle()
    end

    function drawer:GetWidth() return self.open and 288 or 48 end

    function drawer:Reflow(height)
        self.height = height
        if self.open then list:SetViewport(math.max(1, height - 191)) end
    end

    function drawer:SetEnabled(enabled)
        save:SetEnabled(enabled)
        name.box:SetEnabled(enabled)
        list:SetAlpha(enabled and 1 or .5)
        for _, row in ipairs(list.rows) do row.remove:SetEnabled(enabled) end
        self.enabled = enabled
    end

    function drawer:Enter(group)
        self.group = group
        self:Refresh()
    end

    function drawer:Leave()
        name.box:ClearFocus()
        name.box:SetText("")
        list:Clear()
        self.group, self.presets = nil, {}
    end

    return drawer
end
