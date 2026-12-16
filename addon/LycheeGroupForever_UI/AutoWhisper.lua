local A = _G.LycheeGroupForever
local UI = A.UI
local kinds = { "find", "solo", "recAsk", "recFull", "selfReply" }

local function Build(host)
    local ctx = host:GetContext()
    local C, overlays = ctx.C, host.overlays
    local scrim = CreateFrame("Button", nil, host.frame)
    scrim:SetAllPoints(host.frame)
    scrim:Hide()
    C.Fill(scrim, "modalScrim")
    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetSize(640, 452)
    frame:SetPoint("CENTER")
    frame:EnableMouse(true)
    C.Shadow(frame, 24)
    C.Panel(frame, "surface", 24)
    local title = C.Text(frame, UI:T("autoWhisper"), "font20", "text")
    title:SetPoint("TOPLEFT", 24, -20)
    local help = C.Text(frame, "{活动}   {职责}   {信息}   {装等}", "font13", "muted")
    help:SetPoint("TOPRIGHT", -24, -26)
    local caption = C.Text(frame, UI:T("previewWhisper"), "font14", "muted")
    caption:SetPoint("TOPLEFT", 24, -306)
    local preview = C.Text(frame, "", "font14", "text")
    preview:SetPoint("TOPLEFT", 24, -330)
    preview:SetWidth(592)
    preview:SetHeight(52)
    preview:SetJustifyH("LEFT")
    preview:SetWordWrap(true)
    local fields = {}
    local function Preview(kind)
        local group = frame.group
        if not group then return end
        local listing = group:GetListing()
        local context = { template = fields[kind].box:GetText(), activityName = listing and listing.activityName or UI:T("activity") }
        ctx:SetText(preview, group:PreviewAutoWhisper(kind, context))
    end
    for i, kind in ipairs(kinds) do
        local key = kind .. "Tpl"
        local check = C.Check(frame, UI:T(key), function() Preview(kind) end)
        check:SetSize(195, 36)
        check:SetPoint("TOPLEFT", 24, -60 - (i - 1) * 48)
        local edit = C.Edit(frame, 390, 38)
        edit:SetPoint("LEFT", check, "RIGHT", 6, 0)
        edit.box:SetMaxBytes(255)
        fields[kind] = { box = edit.box, check = check }
        edit.box:HookScript("OnTextChanged", function(_, user) if user then Preview(kind) end end)
        edit.box:HookScript("OnEditFocusGained", function() Preview(kind) end)
    end
    local function Close() overlays:Close("autoWhisper", "dismissed") end
    scrim:SetScript("OnClick", Close)
    local save = C.Button(frame, UI:T("save"), 104, function()
        local values = {}
        for kind, field in pairs(fields) do
            values[kind .. "On"] = field.check.value
            values[kind .. "Tpl"] = field.box:GetText()
        end
        local ok, err = frame.group:SetAutoWhisperSettings(values)
        if ok then Close() else host:ShowNotice(err or UI:T("invalidSetting", UI:T("autoWhisper"))) end
    end, { variant = "primary", height = 38 })
    save:SetPoint("BOTTOMRIGHT", -24, 20)
    local cancel = C.Button(frame, UI:T("cancel"), 90, Close, { variant = "tonal", height = 38 })
    cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
    overlays:Register("autoWhisper", scrim, {
        modal = true, escape = true, content = frame,
        onClose = function()
            for _, field in pairs(fields) do field.box:ClearFocus() end
            frame.group = nil
        end,
    })
    function frame:Open(group, selected)
        local values = group:GetAutoWhisperSettings()
        self.group = group
        for kind, field in pairs(fields) do
            field.check:SetValue(values[kind .. "On"])
            field.box:SetText(values[kind .. "Tpl"])
        end
        overlays:Show("autoWhisper")
        Preview(selected)
        fields[selected].box:SetFocus()
    end
    frame.fields, frame.save = fields, save
    return frame
end

function UI:OpenAutoWhisper(kind)
    local group = self:GetGroup() or A:EnsureModule("group")
    if not group then return end
    self.whisperEditor = self.whisperEditor or Build(self)
    self.whisperEditor:Open(group, kind or "find")
end
