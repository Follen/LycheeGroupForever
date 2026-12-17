local A = _G.LycheeGroupForever
local UI = A.UI
local kinds = { "find", "solo", "recAsk", "recFull", "selfReply" }
local tokenTags = { "{活动}", "{职责}", "{等级职业}", "{装等}" }

local function Build(host)
    local ctx = host:GetContext()
    local C, overlays = ctx.C, host.overlays
    local scrim = CreateFrame("Button", nil, host.frame)
    scrim:SetAllPoints(host.frame)
    scrim:Hide()
    C.Fill(scrim, { 0, 0, 0, 0.5 })
    local frame = CreateFrame("Frame", nil, scrim)
    frame:SetSize(680, 536)
    frame:SetPoint("CENTER")
    frame:EnableMouse(true)
    C.Shadow(frame, 24)
    C.Panel(frame, "outlineVariant", 25, -1)
    C.Panel(frame, "surface", 24)
    local function Close() overlays:Close("autoWhisper", "dismissed") end
    local title = C.Text(frame, UI:T("autoWhisper"), "font20", "text")
    title:SetPoint("TOPLEFT", 24, -20)
    local closeBtn = C.IconButton(frame, "close", 32, Close)
    closeBtn:SetPoint("TOPRIGHT", -14, -14)
    local tokenHint = C.Text(frame, UI:T("autoWhisperTokens"), "font12", "dim")
    tokenHint:SetPoint("TOPLEFT", 24, -54)
    local outgoing = C.Text(frame, UI:T("outgoingTpl"), "font14", "text")
    outgoing:SetPoint("TOPLEFT", 24, -84)
    local incoming = C.Text(frame, UI:T("incomingTpl"), "font14", "text")
    incoming:SetPoint("TOPLEFT", 24, -202)
    local fields = {}
    local activeKind = "find"
    local previewCard = CreateFrame("Frame", nil, frame)
    previewCard:SetSize(632, 76)
    previewCard:SetPoint("TOPLEFT", 24, -374)
    C.Panel(previewCard, "surfaceLow", 12)
    local caption = C.Text(previewCard, "", "font12", "dim")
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
        ctx:SetText(caption, UI:T("previewWhisper", UI:T(activeKind .. "Tpl")))
        ctx:SetText(preview, group:PreviewAutoWhisper(activeKind, context))
    end
    local prevToken = tokenHint
    local samples = { UI:T("previewSampleActivity"), UI:T("healer"), UI:T("levelValue", 60) .. " " .. ((_G.LOCALIZED_CLASS_NAMES_MALE or {}).MAGE or "Mage"), "64" }
    local function HideHint() host:HideTooltip(true) end
    for i, tag in ipairs(tokenTags) do
        local btn = C.Button(frame, tag, i == 3 and 96 or 66, function()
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
        btn:HookScript("OnEnter", function() host:ShowHintTooltip(btn, tag, samples[i], { allowModal = true }) end)
        btn:HookScript("OnLeave", HideHint)
        prevToken = btn
    end
    local function StyleField(field, enabled)
        field.edit:SetAlpha(enabled and 1 or 0.52)
        ctx:Color(field.check.label, enabled and ctx.Theme.text or ctx.Theme.muted)
    end
    for i, kind in ipairs(kinds) do
        local key = kind .. "Tpl"
        local check = C.Check(frame, UI:T(key), function(enabled)
            StyleField(fields[kind], enabled)
            Preview(kind)
        end)
        if kind == "find" or kind == "recAsk" then
            check:HookScript("OnEnter", function()
                host:ShowHintTooltip(check, UI:T(key), UI:T(kind == "find" and "ordinaryTip" or "askTip"), { allowModal = true })
            end)
            check:HookScript("OnLeave", HideHint)
        end
        check:SetSize(248, 36)
        check.label:SetWidth(190)
        check.label:SetJustifyH("LEFT")
        check.label:SetWordWrap(false)
        check:SetPoint("TOPLEFT", 24, -108 - (i - 1) * 46 - (i >= 3 and 28 or 0))
        local edit = C.Edit(frame, 372, 38)
        edit:SetPoint("LEFT", check, "RIGHT", 12, 0)
        edit.box:SetMaxBytes(255)
        fields[kind] = { box = edit.box, edit = edit, check = check }
        edit.box:HookScript("OnTextChanged", function(_, user) if user then Preview(kind) end end)
        edit.box:HookScript("OnEditFocusGained", function() Preview(kind) end)
    end
    scrim:SetScript("OnClick", Close)
    local function Load(values)
        for kind, field in pairs(fields) do
            local enabled = values[kind .. "On"]
            field.check:SetValue(enabled)
            StyleField(field, enabled)
            field.box:SetText(values[kind .. "Tpl"])
        end
    end
    local restore = C.Button(frame, UI:T("restoreTpl"), 126, function()
        Load(A.Configuration:GetWhisperDefaults())
        Preview()
    end, { variant = "tonal", height = 38 })
    restore:SetPoint("BOTTOMLEFT", 24, 20)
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
        Load(values)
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
