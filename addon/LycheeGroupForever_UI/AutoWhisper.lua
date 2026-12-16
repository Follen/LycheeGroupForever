local A = _G.LycheeGroupForever
local UI = A.UI
local kinds = { "find", "solo", "recAsk", "recFull", "selfReply" }
local tokenTags = { "{活动}", "{职责}", "{信息}", "{装等}" }

local function Build(host)
    local ctx = host:GetContext()
    local C, overlays = ctx.C, host.overlays
    local scrim = CreateFrame("Button", nil, host.frame)
    scrim:SetAllPoints(host.frame)
    scrim:Hide()
    C.Fill(scrim, "modalScrim")
    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetSize(680, 504)
    frame:SetPoint("CENTER")
    frame:EnableMouse(true)
    C.Shadow(frame, 24)
    C.Panel(frame, "surface", 24)
    local function Close() overlays:Close("autoWhisper", "dismissed") end
    local title = C.Text(frame, UI:T("autoWhisper"), "font20", "text")
    title:SetPoint("TOPLEFT", 24, -20)
    local closeBtn = C.IconButton(frame, "close", 32, Close)
    closeBtn:SetPoint("TOPRIGHT", -14, -14)
    local tokenHint = C.Text(frame, UI:T("autoWhisperTokens"), "font12", "dim")
    tokenHint:SetPoint("TOPLEFT", 24, -54)
    local fields = {}
    local activeKind = "find"
    local previewCard = CreateFrame("Frame", nil, frame)
    previewCard:SetSize(632, 82)
    previewCard:SetPoint("TOPLEFT", 24, -338)
    C.Panel(previewCard, "surfaceLow", 12)
    local caption = C.Text(previewCard, UI:T("previewWhisper"), "font12", "dim")
    caption:SetPoint("TOPLEFT", 14, -10)
    local preview = C.Text(previewCard, "", "font14", "text")
    preview:SetPoint("TOPLEFT", 14, -30)
    preview:SetWidth(604)
    preview:SetHeight(44)
    preview:SetJustifyH("LEFT")
    preview:SetWordWrap(true)
    local function Preview(kind)
        activeKind = kind or activeKind or "find"
        local group = frame.group
        if not group then return end
        local listing = group:GetListing()
        local sample = listing and listing.activityName
        if not sample or sample == "" then sample = UI:T("previewSampleActivity") end
        local context = { template = fields[activeKind].box:GetText(), activityName = sample }
        ctx:SetText(preview, group:PreviewAutoWhisper(activeKind, context))
    end
    local prevToken = tokenHint
    for i, tag in ipairs(tokenTags) do
        local btn = C.Button(frame, tag, 62, function()
            local field = fields[activeKind]
            if not field then return end
            if field.box.Insert then
                field.box:Insert(tag)
            else
                field.box:SetText((field.box:GetText() or "") .. tag)
            end
            field.box:SetFocus()
            Preview(activeKind)
        end, { variant = "tonal", height = 24, radius = 6 })
        btn.label:SetJustifyH("CENTER")
        btn:SetPoint("LEFT", prevToken, "RIGHT", i == 1 and 10 or 6, 0)
        prevToken = btn
    end
    for i, kind in ipairs(kinds) do
        local key = kind .. "Tpl"
        local check = C.Check(frame, UI:T(key), function() Preview(kind) end)
        check:SetSize(248, 36)
        check.label:SetWidth(190)
        check.label:SetJustifyH("LEFT")
        check.label:SetWordWrap(false)
        check:SetPoint("TOPLEFT", 24, -88 - (i - 1) * 48)
        local edit = C.Edit(frame, 372, 38)
        edit:SetPoint("LEFT", check, "RIGHT", 12, 0)
        edit.box:SetMaxBytes(255)
        fields[kind] = { box = edit.box, check = check }
        edit.box:HookScript("OnTextChanged", function(_, user) if user then Preview(kind) end end)
        edit.box:HookScript("OnEditFocusGained", function() Preview(kind) end)
    end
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
