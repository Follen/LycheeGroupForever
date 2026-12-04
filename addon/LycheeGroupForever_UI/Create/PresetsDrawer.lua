local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI

function UI:NewPresetsDrawer(parent, ctx, getDraft, applyPreset, onToggle)
    local C, theme = ctx.C, ctx.Theme
    local drawer = { presets = {}, open = false, collapsedHeight = 56, expandedHeight = 276 }
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT")
    frame:SetPoint("TOPRIGHT")
    frame:SetHeight(drawer.collapsedHeight)
    C.Panel(frame, "surfaceLow", 24)
    drawer.frame = frame

    local toggle = C.Button(frame, UI:PageText("presets"), 272, function()
        drawer:SetOpen(not drawer.open)
    end, { variant = "text", selectionFill = false, height = 40, radius = 12 })
    toggle:SetPoint("TOPLEFT", 8, -8)
    toggle:SetPoint("TOPRIGHT", -8, -8)
    C.SetFont(toggle.label, "font16")
    C.SetLineHeight(toggle.label, "line22", true)
    toggle:SetTextColors("text", "text", "text")
    toggle.label:ClearAllPoints()
    toggle.label:SetPoint("LEFT", 12, 0)
    local chevron = C.Icon(toggle, 12)
    chevron:SetTexture(theme.media .. "chevron.tga")
    chevron:SetVertexColor(unpack(theme.muted))
    chevron:SetPoint("RIGHT", -12, 0)
    chevron:SetRotation(0)

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 16, -56)
    body:SetPoint("BOTTOMRIGHT", -16, 16)
    body:Hide()

    local name = C.Edit(body, 176, 36)
    name:SetPoint("BOTTOMLEFT", 0, 0)
    name:SetPlaceholder(UI:PageText("presetName"))
    name.box:SetMaxLetters(80)
    local save = C.Button(body, UI:T("save"), 72, function() drawer:Save() end,
        { variant = "tonal", height = 36, radius = 12 })
    save:SetPoint("BOTTOMRIGHT", 0, 0)
    name:SetPoint("RIGHT", save, "LEFT", -8, 0)
    name.box:SetScript("OnEnterPressed", function() drawer:Save() end)

    local empty = C.Text(body, UI:PageText("noPresets"), "font13", "dim", 248, "line20")
    empty:SetPoint("TOPLEFT", 4, -6)
    local list = C.List(body, 256, 152, 52, function(id, button)
        if button == "LeftButton" then drawer:Apply(id) end
    end)
    list:SetPoint("TOPLEFT", 0, 0)
    list:SetStyle({ selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    list:SetRowInitializer(function(row)
        row.title:SetWidth(180)
        row.meta:SetWidth(180)
        row.remove = C.IconButton(row, "close", 28, function()
            if not drawer.enabled then return end
            local ok = drawer.group:RemoveCreationPreset(row.key)
            if not ok then drawer:Refresh() end
        end, { variant = "text", selectionFill = false, iconSize = 12, radius = 8 })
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

    function drawer:GetHeight()
        return self.open and self.expandedHeight or self.collapsedHeight
    end

    function drawer:SetOpen(open)
        if self.open == open then return end
        self.open = open
        frame:SetHeight(self:GetHeight())
        body:SetShown(open)
        chevron:SetRotation(open and -math.pi / 2 or 0)
        if open then
            if self.height then self:Reflow(self.height) end
            self:Refresh()
            ctx.Motion:Alpha(body, 1, 0.14, 0)
        else
            ctx.Motion:Stop(body)
            body:SetAlpha(1)
            list:Clear()
            self.presets = {}
        end
        if onToggle then onToggle() end
    end

    function drawer:Reflow(totalHeight)
        self.height = totalHeight
        self.expandedHeight = math.max(200, math.min(288, math.floor((totalHeight or 600) * 0.44)))
        frame:SetHeight(self:GetHeight())
        if self.open then
            list:SetViewport(math.max(52, self.expandedHeight - 120))
        end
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
        ctx.Motion:Stop(body)
        body:SetAlpha(1)
        name.box:ClearFocus()
        name.box:SetText("")
        list:Clear()
        self.group, self.presets = nil, {}
    end

    return drawer
end
