local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local F = { entries = {}, rows = {}, applicantRows = {}, appRows = {} }
A.Floating = F
local C, T
local classIcons = {
    DRUID = 625999,
    HUNTER = 626000,
    MAGE = 626001,
    PALADIN = 626003,
    PRIEST = 626004,
    ROGUE = 626005,
    SHAMAN = 626006,
    WARLOCK = 626007,
    WARRIOR = 626008,
}
local roleIcons = {
    tank = A.Media("role-tank.tga"),
    healer = A.Media("role-healer.tga"),
    dps = A.Media("role-dps.tga"),
}
local roleOrder = { "tank", "healer", "dps" }

local function IsZH()
    return A:GetLocale() ~= "enUS"
end

local function Label(key, zh, en)
    local value = A:T(key)
    if value and value ~= key then return value end
    return IsZH() and zh or en
end

local function ClassColor(classFile, fallback)
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = classFile and colors and colors[classFile]
    if color then return color.r, color.g, color.b, 1 end
    return unpack(fallback or T.text)
end

local function ClassLabel(classFile)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    return (classFile and names and names[classFile]) or classFile or ""
end

local function ApplyClassIcon(ctx, icon, classFile)
    local tex = classFile and classIcons[classFile] or "Interface\\Icons\\INV_Misc_QuestionMark"
    if icon._lgfTex ~= tex then
        icon._lgfTex = tex
        ctx:SetGameTexture(icon, tex)
    end
    local mask = T.media .. "icon-mask.tga"
    if icon._lgfMask ~= mask then
        icon._lgfMask = mask
        ctx:RoundIcon(icon, mask)
    end
end

local function Element(target, id, slots, key)
    local kind = target:GetObjectType()
    C.Element(target, "floating." .. id, {
        scope = "floating", slots = slots or target, key = key, template = key and "floating." .. id,
        stateOwner = (kind == "Texture" or kind == "FontString") and target:GetParent() or target,
    })
end

local function ActiveGroup()
    return (A.UI and A.UI.guideGroup) or A.Registry:GetService("group")
end

local noApplications = {}
local function ActiveApplications(group)
    return group and group.GetActiveApplicationsView and group:GetActiveApplicationsView() or noApplications
end

local function ReadProviders()
    local sg = A.UI and A.UI.guideGroup
    if sg then
        local zh = IsZH()
        local listing = sg:GetListing()
        if listing then
            local apps = sg:GetIncomingView()
            local pending = 0
            for _, key in ipairs(apps.keys) do
                local app = apps.byKey[key]
                if app.status ~= "invited" then pending = pending + 1 end
            end
            local pill = pending > 0 and (zh and ("%d人申请"):format(pending) or ("%d applicants"):format(pending))
                or (zh and "招募中" or "Recruiting")
            return {}, { text = pill, count = pending, attention = pending > 0, recruiting = true, idle = false, page = "create" }
        end
        local active = ActiveApplications(sg)
        if #active > 0 then
            local pill = zh and ("申请%d个"):format(#active) or ("Applied: %d"):format(#active)
            return {}, { text = pill, count = #active, attention = false, recruiting = false, idle = false, page = "find" }
        end
        return {}, { text = A:T("reminder"), count = 0, attention = false, recruiting = false, idle = true, page = "find" }
    end
    local entries, count, attention, recruiting, text, page = {}, 0, false, false
    local fallback
    for _, provider in ipairs(A.Registry:GetFloatingProviders()) do
        local read = provider.getSummary or provider.GetSummary or provider.getStatus or provider.summary
        local state = read
        if type(read) == "function" then
            local ok, result = pcall(read, provider)
            if ok then state = result else geterrorhandler()(result) end
        end
        if type(state) == "table" and state.active ~= false then
            local amount = state.count
            if type(amount) == "number" and amount > 0 and amount < math.huge then count = count + amount end
            attention = attention or state.attention == true
            recruiting = recruiting or state.recruiting == true
            local title = state.title or state.text or provider.label or A:T(provider.labelKey or provider.id)
            if type(title) ~= "string" then title = provider.id end
            local entry = {
                id = provider.id, title = title,
                detail = type(state.detail) == "string" and state.detail or "",
                page = state.page or provider.page,
                recruiting = state.recruiting == true,
                waiting = state.waiting == true,
            }
            if provider.fallback then
                fallback = entry
                fallback.pillText = state.pillText or state.text or title
            else
                entries[#entries + 1] = entry
                if not text then text, page = state.pillText or state.text or title, entry.page end
            end
        end
    end
    if fallback then
        local hasRecruiting
        for _, entry in ipairs(entries) do
            if entry.recruiting then hasRecruiting = true; break end
        end
        if not hasRecruiting then entries[#entries + 1] = fallback end
        if not text then text, page = fallback.pillText, fallback.page end
    end
    if type(text) ~= "string" or text == "" then
        text = A:T("reminder")
    end
    return entries, { text = text, count = count, attention = attention, recruiting = recruiting, idle = #entries == 0, page = page }
end

local function CreateActionIcon(parent, texturePath, size, iconSize, tint, onClick, onHover)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:RegisterForClicks("LeftButtonUp")
    local halo = btn:CreateTexture(nil, "BACKGROUND")
    halo:SetAllPoints()
    halo:SetTexture(T.media .. "icon-mask.tga")
    halo:SetVertexColor(tint[1], tint[2], tint[3], 0)
    local icon = C.Icon(btn, iconSize)
    icon:SetPoint("CENTER")
    icon:SetTexture(texturePath)
    icon:SetVertexColor(tint[1], tint[2], tint[3], 0.92)
    btn.halo, btn.icon = halo, icon
    local function Paint(hovered, pressed)
        local alpha = pressed and 0.28 or hovered and 0.16 or 0
        halo:SetVertexColor(tint[1], tint[2], tint[3], alpha)
        icon:SetVertexColor(tint[1], tint[2], tint[3], (hovered or pressed) and 1 or 0.9)
    end
    btn:SetScript("OnEnter", function()
        btn.hovered = true
        Paint(true, btn.pressed)
        if onHover then onHover(true) end
    end)
    btn:SetScript("OnLeave", function()
        btn.hovered, btn.pressed = nil, nil
        Paint(false, false)
        if onHover then onHover(false) end
    end)
    btn:SetScript("OnMouseDown", function()
        btn.pressed = true
        Paint(btn.hovered, true)
    end)
    btn:SetScript("OnMouseUp", function()
        btn.pressed = nil
        Paint(btn.hovered, false)
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

function F:RefreshSummary()
    self.entries, self.summary = ReadProviders()
    return self.summary
end

function F:GetSummary()
    return self.summary or self:RefreshSummary()
end

function F:Toggle()
    return A:Toggle(self:GetSummary().page)
end

function F:GetAnchor()
    return self.popupAnchor or self.host or self.frame
end

function F:CancelHide()
    if self.hideTask then self.hideTask:Cancel(); self.hideTask = nil end
end

function F:PlayAttention()
    if self.attentionTimer then self.attentionTimer:Cancel(); self.attentionTimer = nil end
    if not self.motion then return end
    self.motion:Play()
    self.attentionTimer = C_Timer.NewTimer(2.4, function()
        F.attentionTimer = nil
        if F.attention then F:PlayAttention() end
    end)
end

function F:SetAttention(enabled)
    local anchor = self:GetAnchor()
    enabled = enabled == true and anchor ~= nil and anchor:IsVisible() and not A:GetSetting("reduceMotion")
    if self.attention == enabled then return end
    self.attention = enabled
    if enabled then
        self:PlayAttention()
    else
        if self.attentionTimer then self.attentionTimer:Cancel(); self.attentionTimer = nil end
        if self.motion then self.motion:Stop() end
    end
end

function F:Dismiss()
    self:CancelHide()
    if self.panel then self.panel:Hide() end
    self.popupOwner, self.popupAnchor = nil, nil
end

function F:ScheduleHide()
    if not self.panel or not self.panel:IsShown() then return end
    self:CancelHide()
    self.hideTask = C_Timer.NewTimer(T.floatingHideDelay, function()
        F.hideTask = nil
        if not F:GetAnchor():IsMouseOver() and not F.panel:IsMouseOver() then F:Fade(false) end
    end)
end

local function Animate(panel, elapsed)
    local fade = F.fade
    fade.elapsed = fade.elapsed + elapsed
    local fraction = F.context:IsReducedMotion() and 1 or math.min(1, fade.elapsed / fade.duration)
    panel:SetAlpha(fade.from + (fade.target - fade.from) * (1 - (1 - fraction)^3))
    if fraction == 1 then
        F.fade = nil
        panel:SetScript("OnUpdate", nil)
        if fade.target == 0 then panel:Hide() end
    end
end

function F:Fade(show)
    local panel = self.panel
    local target = show and 1 or 0
    if self.fade and self.fade.target == target then return end
    if not panel:IsShown() then
        if not show then return end
        panel:SetAlpha(0)
        panel:Show()
    end
    local from = panel:GetAlpha()
    local duration = show and T.floatingEnterDuration or T.floatingFadeOutDuration
    if self.context:IsReducedMotion() or duration == 0 or from == target then
        self.fade = nil
        panel:SetScript("OnUpdate", nil)
        panel:SetAlpha(target)
        if not show then panel:Hide() end
        return
    end
    self.fade = { from = from, target = target, elapsed = 0, duration = duration }
    panel:SetScript("OnUpdate", Animate)
end

function F:ResetPosition(restore)
    if not self.frame or self.host then return end
    local position = restore and A.Appearance:GetFloatingPosition()
    if not restore then A.Appearance:SaveFloatingPosition(false) end
    self.frame:ClearAllPoints()
    if position then
        self.frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        self.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", T.floatingFrameTopleftX, T.floatingFrameTopleftY)
    end
end

function F:StopDrag(save)
    if not self.drag then return end
    self.drag = nil
    self.button:SetScript("OnUpdate", nil)
    if not self.dragging then return end
    self.dragging = nil
    if save then
        self.frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self.frame:GetPoint()
        if point then A.Appearance:SaveFloatingPosition({ point = point, relativePoint = relativePoint, x = x, y = y }) end
    else
        self.frame:StopMovingOrSizing()
        self:ResetPosition(true)
    end
end

local function TrackDrag()
    if not IsMouseButtonDown("LeftButton") then F:StopDrag(true); return end
    if F.dragging then return end
    local x, y = GetCursorPosition()
    if (x - F.drag.x)^2 + (y - F.drag.y)^2 < 16 then return end
    F.dragging, F.dragClick = true, true
    F:Dismiss()
    F.frame:StartMoving()
    F.button:SetScript("OnUpdate", nil)
end

local function FloatingScale()
    local scale = A:GetSetting("floatingScale")
    if type(scale) ~= "number" or scale ~= scale then scale = 100 end
    return math.max(50, math.min(150, scale)) / 100
end

function F:Build()
    if self.frame then return end
    self.context = A.Appearance:CreateContext("floating", {
        ownsText = function(region) return A.Fonts:IsOwned(region, F.frame, nil, F.panel) end,
    })
    C, T = self.context.C, self.context.Theme
    local frame = CreateFrame("Frame", "LycheeGroupForeverFloating", UIParent)
    frame:SetSize(T.floatingEntryWidth, T.floatingEntryHeight)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:Hide()
    self.frame = frame

    local button = CreateFrame("Button", nil, frame)
    button:SetAllPoints()
    button:RegisterForClicks("LeftButtonUp")
    self.button = button
    local anchor = CreateFrame("Frame", nil, button)
    anchor:SetSize(T.floatingLogoSize, T.floatingLogoSize)
    anchor:SetPoint("LEFT", button, "LEFT", T.floatingLogoAnchorLeftX, 0)
    self.logoAnchor = anchor
    local texture = anchor:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(T.productMedia .. "addon-logo.tga")
    self.motion = A:CreateBrandMotion(self.context, texture, anchor, T.floatingLogoSize)
    self.motion:Stop()
    self.count = C.Text(button, "", 16, "text", T.floatingCountMinWidth, 22)
    self.count:SetPoint("LEFT", anchor, "RIGHT", T.floatingCountLeftX, 0)
    self.count:SetWordWrap(false)

    button:SetScript("OnClick", function()
        if F.dragClick then F.dragClick = nil; return end
        F:Toggle()
    end)
    button:SetScript("OnMouseDown", function(_, key)
        if key ~= "LeftButton" then return end
        F.dragClick = nil
        if A:GetSetting("floatingLocked") then return end
        local x, y = GetCursorPosition()
        F.drag = { x = x, y = y }
        button:SetScript("OnUpdate", TrackDrag)
    end)
    button:SetScript("OnMouseUp", function(_, key)
        if key == "LeftButton" then F:StopDrag(true) end
    end)
    button:SetScript("OnEnter", function() F:ShowPanel() end)
    button:SetScript("OnLeave", function() F:ScheduleHide() end)
    frame:SetScript("OnHide", function()
        F:StopDrag(false)
        F.dragClick = nil
        F:SetAttention(false)
        if not F.popupAnchor then F:Dismiss() end
    end)
    Element(frame, "window")
    Element(button, "button")
    Element(anchor, "logoAnchor")
    Element(texture, "logo")
    Element(self.count, "count")
    self:ResetPosition(true)
end

function F:AcquireApplicantRow(index)
    local row = self.applicantRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.body)
    row:RegisterForClicks("LeftButtonUp")
    row.surface = C.Surface(row, { color = "floatingCardSurface", hoverColor = "floatingCardHover", radius = "floatingCardRadius" })
    row:SetScript("OnEnter", function() row.surface:SetHovered(true); F:CancelHide(); F:Fade(true) end)
    row:SetScript("OnLeave", function() row.surface:SetHovered(false); F:ScheduleHide() end)
    row:SetScript("OnClick", function() F:Dismiss(); A:Open("create") end)
    row.icon = C.GameIcon(row, 30)
    row.icon:SetPoint("TOPLEFT", 10, -10)
    row.name = C.Text(row, "", 15, "text", 180, 20)
    row.name:SetWordWrap(false)
    row.roles = {}
    for i = 1, 3 do
        local r = C.Icon(row, 15)
        r:Hide()
        row.roles[i] = r
    end
    row.ilvl = C.Text(row, "", 13, "muted", 76, 18)
    row.ilvl:SetJustifyH("RIGHT")
    row.ilvl:SetWordWrap(false)
    row.meta = C.Text(row, "", 13, "muted", 190, 18)
    row.meta:SetWordWrap(false)
    row.note = C.Text(row, "", 13, "dim", 220, 18)
    row.note:SetWordWrap(true)
    row.invitedLabel = C.Text(row, "", 13, "good", 72, 18)
    row.invitedLabel:SetJustifyH("RIGHT")
    row.invitedLabel:Hide()
    local function HoverChild(inside)
        row.surface:SetHovered(inside or row:IsMouseOver())
        if inside then F:CancelHide(); F:Fade(true) else F:ScheduleHide() end
    end
    row.inviteBtn = CreateActionIcon(row, A.Media("invite.tga"), 28, 15, T.good, function()
        local group = ActiveGroup()
        if group and row.applicantKey then
            local invite = row.fromWhisper and group.InviteWhisper or group.InviteApplicant
            local ok, err = invite(group, row.applicantKey)
            if not ok and err then A:Print(err) end
            F:Update()
        end
    end, HoverChild)
    row.declineBtn = CreateActionIcon(row, T.media .. "decline.tga", 28, 13, T.accent, function()
        local group = ActiveGroup()
        if group and row.applicantKey then
            local decline = row.fromWhisper and group.DismissWhisper or group.DeclineApplicant
            local ok, err = decline(group, row.applicantKey)
            if not ok and err then A:Print(err) end
            F:Update()
        end
    end, HoverChild)
    row:Hide()
    self.applicantRows[index] = row
    return row
end

function F:AcquireApplicationRow(index)
    local row = self.appRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, self.body)
    row:RegisterForClicks("LeftButtonUp")
    row.surface = C.Surface(row, { color = "floatingCardSurface", hoverColor = "floatingCardHover", radius = "floatingCardRadius" })
    row:SetScript("OnEnter", function() row.surface:SetHovered(true); F:CancelHide(); F:Fade(true) end)
    row:SetScript("OnLeave", function() row.surface:SetHovered(false); F:ScheduleHide() end)
    row:SetScript("OnClick", function() F:Dismiss(); A:Open("find") end)
    row.icon = C.GameIcon(row, 28)
    row.icon:SetPoint("TOPLEFT", 10, -10)
    row.activity = C.Text(row, "", 14, "text", 230, 20)
    row.activity:SetWordWrap(false)
    row.comment = C.Text(row, "", 13, "muted", 240, 18)
    row.comment:SetWordWrap(false)
    row.leader = C.Text(row, "", 13, "text", 180, 18)
    row.leader:SetWordWrap(false)
    row.status = C.Text(row, "", 13, "warning", 76, 18)
    row.status:SetJustifyH("RIGHT")
    row.status:SetWordWrap(false)
    local function HoverChild(inside)
        row.surface:SetHovered(inside or row:IsMouseOver())
        if inside then F:CancelHide(); F:Fade(true) else F:ScheduleHide() end
    end
    row.cancelBtn = CreateActionIcon(row, T.media .. "close.tga", 24, 12, T.accent, function()
        local group = ActiveGroup()
        if group and row.partyGUID then
            local ok, err = group:CancelApplication(row.partyGUID)
            if not ok and err then A:Print(err) end
            F:Update()
        end
    end, HoverChild)
    row:Hide()
    self.appRows[index] = row
    return row
end

function F:EnsurePanel()
    if self.panel then return self.panel end
    self:Build()
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:SetSize(T.floatingRowWidth, T.floatingEmptyCardHeight)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel.background = C.Surface(panel, { color = "floatingPanelSurface", radius = "floatingPanelRadius" })
    self.panel = panel

    local headerDot = panel:CreateTexture(nil, "ARTWORK")
    headerDot:SetSize(T.floatingHeaderDotSize, T.floatingHeaderDotSize)
    headerDot:SetTexture(T.productMedia .. "floating-dot.tga", nil, nil, T.floatingIconFilter)
    headerDot:Hide()
    self.headerDot = headerDot

    local heading = C.Text(panel, "", T.floatingProviderTitleFont, "text", 200, T.floatingProviderTitleLine)
    heading:SetWordWrap(false)
    heading:Hide()
    self.heading = heading

    local headerAction = C.Button(panel, "", 88, function()
        local group = ActiveGroup()
        if not group then return end
        if F.panelMode == "recruiting" then
            local ok, err = group:RemoveListing()
            if not ok and err then A:Print(err) end
            F:Update()
        elseif F.panelMode == "applying" then
            local apps = ActiveApplications(group)
            for _, app in ipairs(apps) do
                group:CancelApplication(app.partyGUID)
            end
            F:Update()
        end
    end, { variant = "text", height = 24 })
    headerAction.label:ClearAllPoints()
    headerAction.label:SetPoint("RIGHT")
    headerAction:HookScript("OnEnter", function() F:CancelHide(); F:Fade(true) end)
    headerAction:HookScript("OnLeave", function() F:ScheduleHide() end)
    headerAction:Hide()
    self.headerAction = headerAction

    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:EnableMouseWheel(true)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(T.floatingRowWidth, 1)
    scroll:SetScrollChild(body)
    scroll:SetScript("OnMouseWheel", function(s, delta)
        local range = s:GetVerticalScrollRange()
        if range > 0 then
            s:SetVerticalScroll(math.max(0, math.min(range, s:GetVerticalScroll() - delta * 36)))
        end
    end)
    self.scroll, self.body = scroll, body

    local emptyCard = CreateFrame("Frame", nil, panel)
    emptyCard:Hide()
    self.emptyCard = emptyCard
    local waitIcon = emptyCard:CreateTexture(nil, "ARTWORK")
    waitIcon:SetSize(T.floatingWaitIconSize, T.floatingWaitIconSize)
    waitIcon:SetTexture(T.productMedia .. "floating-waiting.tga", nil, nil, T.floatingIconFilter)
    waitIcon:SetVertexColor(unpack(T.muted))
    waitIcon:Hide()
    self.waitIcon = waitIcon
    self.empty = C.Text(emptyCard, "", 14, "muted", T.floatingEmptyMinWidth, 20)
    self.empty:SetJustifyH("CENTER")
    self.empty:SetWordWrap(false)
    self.empty:SetText(Label("floatingEmpty", "暂无活动", "No activity"))

    panel:SetScript("OnEnter", function() F:CancelHide(); F:Fade(true) end)
    panel:SetScript("OnLeave", function() F:ScheduleHide() end)
    panel:SetScript("OnShow", function() panel:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    panel:SetScript("OnEvent", function()
        if not F:GetAnchor():IsMouseOver() and not panel:IsMouseOver() then F:Dismiss() end
    end)
    panel:SetScript("OnHide", function()
        panel:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        panel:SetScript("OnUpdate", nil)
        F.fade = nil
        F:CancelHide()
        F.popupOwner, F.popupAnchor = nil, nil
    end)
    Element(panel, "panel", { root = panel, background = panel.background, ["background/fill"] = panel.background.fill })
    Element(self.empty, "empty")
    return panel
end

function F:LayoutEntry()
    if not self.frame then return end
    local text = self:GetSummary().text
    if self.host then
        self.count:Hide()
        self.button:Hide()
        if self.hostLabel:GetText() ~= text then self.hostLabel:SetText(text) end
        self.frame:Show()
        return
    end
    if self.count:GetText() ~= text then self.count:SetText(text) end
    local textWidth = math.max(T.floatingCountMinWidth, math.ceil(self.count:GetUnboundedStringWidth()))
    self.count:SetWidth(textWidth)
    self.frame:SetWidth(math.max(T.floatingEntryWidth,
        T.floatingLogoAnchorLeftX + T.floatingLogoSize + T.floatingCountLeftX + textWidth + T.floatingEntryRightInset))
    self.count:Show()
    self.button:Show()
end

function F:SetHost(host, logoSize, label)
    if not self.frame and not host then return end
    self:Build()
    if self.host == host and self.hostLabel == label and self.hostLogoSize == logoSize then
        if host and label:GetText() ~= self:GetSummary().text then label:SetText(self:GetSummary().text) end
        if self.panel and self.panel:IsShown() then self:LayoutPanel() end
        return
    end
    self:StopDrag(false)
    self:Dismiss()
    self:SetAttention(false)
    self.host, self.hostLabel, self.hostLogoSize, self.popupBounds = host, label, logoSize, nil
    self.frame:ClearAllPoints()
    self.frame:SetParent(host or UIParent)
    self.frame:SetClampedToScreen(host == nil)
    self.frame:SetFrameStrata(host and host:GetFrameStrata() or "DIALOG")
    self.frame:SetScale(host and 1 or FloatingScale())
    self.logoAnchor:ClearAllPoints()
    self.logoAnchor:SetParent(host and self.frame or self.button)
    local size = host and logoSize or T.floatingLogoSize
    self.logoAnchor:SetSize(size, size)
    self.motion:SetSize(size)
    if host then
        self.frame:SetAllPoints(host)
        local logoGap = size >= 28 and 2 or T.floatingLogoAnchorRightX
        self.logoAnchor:SetPoint("RIGHT", label, "LEFT", logoGap, 0)
    else
        self.frame:SetSize(T.floatingEntryWidth, T.floatingEntryHeight)
        self.logoAnchor:SetPoint("LEFT", self.button, "LEFT", T.floatingLogoAnchorLeftX, 0)
        self:ResetPosition(true)
    end
    self:LayoutEntry()
    self.frame:SetShown(A:GetSetting("floating") == true)
    self:Update()
end

function F:SetPopupBounds(frames)
    self.popupBounds = frames and { unpack(frames) } or nil
    if self.panel and self.panel:IsShown() then self:LayoutPanel() end
end

local function HideRows(list, from)
    for index = from or 1, #list do list[index]:Hide() end
end

function F:LayoutPanel()
    local panel, anchor = self.panel, self:GetAnchor()
    local left, bottom, top = anchor:GetLeft(), anchor:GetBottom(), anchor:GetTop()
    if not (left and bottom and top and anchor:IsVisible()) then return false end
    panel:SetScale(FloatingScale())
    local panelScale, anchorScale = panel:GetEffectiveScale(), anchor:GetEffectiveScale()
    local ratio = anchorScale / panelScale
    local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale() / panelScale
    local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / panelScale
    local inset = T.floatingPanelPaddingX
    local maxW = math.max(1, screenWidth - 2 * (T.floatingScreenInset + inset))
    local width = math.min(T.floatingRowWidth, maxW)

    local group = ActiveGroup()
    local listing = group and group.GetListing and group:GetListing() or nil
    local activeApps = ActiveApplications(group)
    local mode = listing and "recruiting" or (#activeApps > 0 and "applying") or (#self.entries > 0 and "providers") or "idle"
    self.panelMode = mode

    HideRows(self.rows, 1)
    HideRows(self.applicantRows, 1)
    HideRows(self.appRows, 1)
    self.headerDot:Hide()
    self.heading:Hide()
    self.headerAction:Hide()
    self.emptyCard:Hide()
    self.waitIcon:Hide()

    local headerHeight = T.floatingPanelTopInset
    local bodyHeight = 0
    local zh = IsZH()

    if mode == "recruiting" then
        local title = listing.mode == "self" and A:T("selfListing") or listing.activityName or Label("recruiting", "招募中", "Recruiting")
        local canManage = group.CanManageListing and group:CanManageListing() == true
        self.headerDot:SetVertexColor(unpack(T.good))
        self.headerDot:ClearAllPoints()
        self.headerDot:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + 8, -15)
        self.headerDot:Show()

        local actionW = 0
        if canManage then
            self.headerAction.label:SetText(zh and "取消招募" or "End listing")
            actionW = math.ceil(self.headerAction.label:GetUnboundedStringWidth()) + 12
            self.headerAction:SetWidth(actionW)
            self.headerAction:ClearAllPoints()
            self.headerAction:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -(inset + 4), -7)
            self.headerAction:Show()
        end
        self.heading:SetText(title)
        headerHeight = 36

        local applicants = group:GetIncomingView(nil, false, true)
        if #applicants.keys == 0 then
            self.empty:SetText(zh and "等待玩家申请" or "Waiting for applicants")
            self.waitIcon:Show()
            local emptyTextW = math.ceil(self.empty:GetUnboundedStringWidth()) + 4
            local emptyNeed = emptyTextW + T.floatingWaitIconSize + T.floatingWaitIconGap + 32
            local titleNeed = math.ceil(self.heading:GetUnboundedStringWidth()) + 44 + actionW
            width = math.min(width, math.max(216, math.min(280, math.max(emptyNeed, titleNeed))))
            self.heading:SetWidth(math.max(60, width - 26 - actionW))
            self.heading:ClearAllPoints()
            self.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + 22, -8)
            self.heading:Show()
            self.empty:SetWidth(emptyTextW)
            self.empty:ClearAllPoints()
            self.empty:SetPoint("CENTER", self.emptyCard, "CENTER", (T.floatingWaitIconSize + T.floatingWaitIconGap) * 0.5, 0)
            self.waitIcon:ClearAllPoints()
            self.waitIcon:SetPoint("RIGHT", self.empty, "LEFT", -T.floatingWaitIconGap, 0)
            self.emptyCard:ClearAllPoints()
            self.emptyCard:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -headerHeight)
            self.emptyCard:SetSize(width, T.floatingEmptyCardHeight)
            self.emptyCard:Show()
            bodyHeight = T.floatingEmptyCardHeight
        else
            self.heading:SetWidth(math.max(60, width - 26 - actionW))
            self.heading:ClearAllPoints()
            self.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + 22, -8)
            self.heading:Show()
            local y = 0
            for index, key in ipairs(applicants.keys) do
                local app = applicants.byKey[key]
                local row = self:AcquireApplicantRow(index)
                row.applicantKey, row.fromWhisper = app.key, not app.applicant
                ApplyClassIcon(self.context, row.icon, app.classFile)
                row.name:SetText(app.name or A:T("unknown"))
                row.name:SetTextColor(ClassColor(app.classFile))
                local ilvlText = app.ilvl and app.ilvl > 0 and ((zh and "装等 " or "iLvl ") .. math.floor(app.ilvl)) or ""
                row.ilvl:SetText(ilvlText)
                local ilvlW = ilvlText ~= "" and (math.ceil(row.ilvl:GetUnboundedStringWidth()) + 4) or 0
                row.ilvl:SetWidth(math.max(1, ilvlW))

                local rCount = 0
                for _, rk in ipairs(roleOrder) do
                    if app.roles and app.roles[rk] then
                        rCount = rCount + 1
                        local icon = row.roles[rCount]
                        icon:SetTexture(roleIcons[rk])
                        icon:Show()
                    end
                end
                for i = rCount + 1, 3 do row.roles[i]:Hide() end
                local rolesW = rCount > 0 and (rCount * 17) or 0
                local nameW = math.max(60, width - 52 - 12 - ilvlW - rolesW - (rolesW > 0 and 6 or 0))
                row.name:SetWidth(nameW)
                row.name:ClearAllPoints()
                row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -9)
                local shownNameW = math.min(nameW, math.ceil(row.name:GetUnboundedStringWidth()))
                for i = 1, rCount do
                    row.roles[i]:ClearAllPoints()
                    row.roles[i]:SetPoint("LEFT", row, "TOPLEFT", 48 + shownNameW + 6 + (i - 1) * 17, -19)
                end
                row.ilvl:ClearAllPoints()
                row.ilvl:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -10)
                row.ilvl:SetShown(ilvlText ~= "")

                local lvl = app.level and app.level > 0 and (zh and (app.level .. " 级") or ("Lv " .. app.level)) or ""
                local cls = ClassLabel(app.classFile)
                local metaText = (lvl ~= "" and cls ~= "") and (lvl .. " · " .. cls) or (lvl ~= "" and lvl or cls)
                row.meta:SetText(metaText)
                local rightBtnsW = canManage and 66 or 0
                row.meta:SetWidth(math.max(60, width - 58 - rightBtnsW))
                row.meta:ClearAllPoints()
                row.meta:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -29)

                local noteText = type(app.note) == "string" and app.note or ""
                local noteH = 0
                if noteText ~= "" then
                    row.note:SetText(noteText)
                    row.note:SetWidth(math.max(60, width - 58 - rightBtnsW))
                    row.note:ClearAllPoints()
                    row.note:SetPoint("TOPLEFT", row, "TOPLEFT", 48, -48)
                    row.note:Show()
                    noteH = math.max(18, math.ceil(row.note:GetStringHeight())) + 4
                else
                    row.note:Hide()
                end

                local rowH = math.max(54, 48 + noteH + 8)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -y)
                row:SetSize(width, rowH)

                local invited = app.status == "invited" or app.status == "joined"
                row.invitedLabel:SetText(zh and "已邀请" or "Invited")
                row.invitedLabel:ClearAllPoints()
                row.invitedLabel:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 10)
                row.invitedLabel:SetShown(invited)
                row.inviteBtn:SetShown(canManage and not invited)
                row.declineBtn:SetShown(canManage and not invited)
                if canManage and not invited then
                    row.declineBtn:ClearAllPoints()
                    row.declineBtn:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 6)
                    row.inviteBtn:ClearAllPoints()
                    row.inviteBtn:SetPoint("RIGHT", row.declineBtn, "LEFT", -4, 0)
                end
                row:Show()
                y = y + rowH + T.floatingProviderGap
            end
            bodyHeight = math.max(1, y - T.floatingProviderGap)
        end
    elseif mode == "applying" then
        self.headerDot:SetVertexColor(unpack(T.warning))
        self.headerDot:ClearAllPoints()
        self.headerDot:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + 8, -15)
        self.headerDot:Show()

        self.headerAction.label:SetText(zh and "取消全部" or "Cancel all")
        local actionW = math.ceil(self.headerAction.label:GetUnboundedStringWidth()) + 12
        self.headerAction:SetWidth(actionW)
        self.headerAction:ClearAllPoints()
        self.headerAction:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -(inset + 4), -7)
        self.headerAction:Show()

        local title = (zh and "我的申请 %d/5" or "Applications %d/5"):format(#activeApps)
        self.heading:SetText(title)
        self.heading:SetWidth(math.max(60, width - 26 - actionW))
        self.heading:ClearAllPoints()
        self.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", inset + 22, -8)
        self.heading:Show()
        headerHeight = 36

        local y = 0
        for index, app in ipairs(activeApps) do
            local row = self:AcquireApplicationRow(index)
            row.partyGUID = app.partyGUID
            ApplyClassIcon(self.context, row.icon, app.leaderClass)
            local actText = (app.activityName and app.activityName ~= "") and app.activityName or A:T("applications")
            row.activity:SetText(actText)
            row.activity:SetWidth(math.max(60, width - 48 - 34))
            row.activity:ClearAllPoints()
            row.activity:SetPoint("TOPLEFT", row, "TOPLEFT", 46, -8)

            row.cancelBtn:ClearAllPoints()
            row.cancelBtn:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -6)
            row.cancelBtn:Show()

            local commentText = type(app.comment) == "string" and app.comment or ""
            local leaderY = -28
            if commentText ~= "" then
                row.comment:SetText(commentText)
                row.comment:SetWidth(math.max(60, width - 48 - 14))
                row.comment:ClearAllPoints()
                row.comment:SetPoint("TOPLEFT", row, "TOPLEFT", 46, -28)
                row.comment:Show()
                leaderY = -47
            else
                row.comment:Hide()
            end

            local invited = app.status == "invited"
            local statusText = invited and (zh and "已受邀" or "Invited") or (zh and "等待中" or "Pending")
            row.status:SetText(statusText)
            local statusColor = invited and T.good or T.warning
            row.status:SetTextColor(unpack(statusColor))
            local statusW = math.ceil(row.status:GetUnboundedStringWidth()) + 4
            row.status:SetWidth(statusW)
            row.status:ClearAllPoints()
            row.status:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, leaderY)

            row.leader:SetText(app.leaderName or A:T("unknown"))
            row.leader:SetTextColor(ClassColor(app.leaderClass, T.muted))
            row.leader:SetWidth(math.max(60, width - 48 - statusW - 18))
            row.leader:ClearAllPoints()
            row.leader:SetPoint("TOPLEFT", row, "TOPLEFT", 46, leaderY)

            local rowH = commentText ~= "" and 72 or 54
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -y)
            row:SetSize(width, rowH)
            row:Show()
            y = y + rowH + T.floatingProviderGap
        end
        bodyHeight = math.max(1, y - T.floatingProviderGap)
    elseif mode == "providers" then
        local y = 0
        for index, entry in ipairs(self.entries) do
            local row = self.rows[index]
            if not row then
                row = CreateFrame("Frame", nil, self.body)
                row.surface = C.Surface(row, { color = "floatingCardSurface", hoverColor = "floatingCardHover", radius = "floatingCardRadius" })
                row:EnableMouse(true)
                row:SetScript("OnEnter", function() row.surface:SetHovered(true); F:CancelHide(); F:Fade(true) end)
                row:SetScript("OnLeave", function() row.surface:SetHovered(false); F:ScheduleHide() end)
                row:SetScript("OnMouseUp", function(_, button)
                    if button == "LeftButton" and row.page then
                        F:Dismiss()
                        A:Open(row.page)
                    end
                end)
                row.title = C.Text(row, "", T.floatingProviderTitleFont, "text", width, T.floatingProviderTitleLine)
                row.detail = C.Text(row, "", T.floatingProviderDetailFont, "muted", width, T.floatingProviderDetailLine)
                row.dot = row:CreateTexture(nil, "ARTWORK")
                row.dot:SetSize(T.floatingHeaderDotSize, T.floatingHeaderDotSize)
                row.wait = row:CreateTexture(nil, "ARTWORK")
                row.wait:SetSize(T.floatingWaitIconSize, T.floatingWaitIconSize)
                row.title:SetWordWrap(true)
                row.detail:SetWordWrap(true)
                self.rows[index] = row
            end
            if not row.id then
                Element(row, "provider", {
                    root = row, surface = row.surface.fill, title = row.title, detail = row.detail, dot = row.dot, wait = row.wait,
                }, entry.id)
            elseif row.id ~= entry.id then
                C.RekeyElement(row, entry.id)
            end
            row.id, row.page = entry.id, entry.page
            local padding = T.floatingProviderPadding
            local textWidth = math.max(1, width - 2 * padding)
            local dotWidth = entry.recruiting and T.floatingHeaderGap or 0
            local waitWidth = entry.waiting and (T.floatingWaitIconSize + T.floatingWaitIconGap) or 0
            if entry.recruiting and not row.dotLoaded then
                row.dot:SetTexture(T.productMedia .. "floating-dot.tga", nil, nil, T.floatingIconFilter)
                row.dot:SetVertexColor(unpack(T.good))
                row.dotLoaded = true
            end
            if entry.waiting and not row.waitLoaded then
                row.wait:SetTexture(T.productMedia .. "floating-waiting.tga", nil, nil, T.floatingIconFilter)
                row.wait:SetVertexColor(unpack(T.muted))
                row.waitLoaded = true
            end
            row.dot:SetShown(entry.recruiting)
            row.wait:SetShown(entry.waiting)
            row.title:SetWidth(math.max(1, textWidth - dotWidth))
            row.detail:SetWidth(math.max(1, textWidth - waitWidth))
            row.title:SetText(entry.title)
            row.detail:SetText(entry.detail)
            row.detail:SetShown(entry.detail ~= "")
            local titleLine = self.context:GetLineHeight(T.floatingProviderTitleLine)
            local titleHeight = math.max(row.title:GetStringHeight(), titleLine)
            local detailTextHeight = entry.detail ~= "" and row.detail:GetStringHeight() or 0
            local detailHeight = entry.detail ~= "" and math.max(detailTextHeight, self.context:GetLineHeight(T.floatingProviderDetailLine)) or 0
            if entry.waiting then detailHeight = math.max(detailHeight, T.floatingWaitIconSize) end
            local rowHeight = math.max(T.floatingProviderHeight, titleHeight + detailHeight + padding)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -y)
            row:SetSize(width, rowHeight)
            local topInset = (rowHeight - titleHeight - detailHeight) / 2
            row.title:SetPoint("TOPLEFT", row, "TOPLEFT", padding + dotWidth, -topInset)
            row.dot:SetPoint("TOPLEFT", row, "TOPLEFT", padding,
                -topInset - (titleLine - T.floatingHeaderDotSize) / 2 + T.floatingHeaderDotOffsetY)
            row.detail:SetPoint("TOPLEFT", row, "TOPLEFT", padding + waitWidth,
                -topInset - titleHeight - (detailHeight - detailTextHeight) / 2)
            row.wait:SetPoint("TOPLEFT", row, "TOPLEFT", padding, -topInset - titleHeight - (detailHeight - T.floatingWaitIconSize) / 2)
            row:Show()
            y = y + rowHeight + T.floatingProviderGap
        end
        bodyHeight = math.max(1, y - T.floatingProviderGap)
    else
        self.empty:SetText(Label("floatingEmpty", "暂无活动", "No activity"))
        width = math.min(maxW, math.max(T.floatingEmptyMinWidth, math.ceil(self.empty:GetUnboundedStringWidth()) + 2 * T.floatingEmptyTextInset))
        self.empty:SetWidth(width)
        self.empty:ClearAllPoints()
        self.empty:SetPoint("CENTER", self.emptyCard, "CENTER", 0, 0)
        self.emptyCard:ClearAllPoints()
        self.emptyCard:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -headerHeight)
        self.emptyCard:SetSize(width, T.floatingEmptyCardHeight)
        self.emptyCard:Show()
        bodyHeight = T.floatingEmptyCardHeight
    end

    local upper, lower = top * ratio, bottom * ratio
    local right = left * ratio > screenWidth * .6
    local edge = left * ratio + (right and anchor:GetWidth() * ratio - (width + 2 * inset) or 0)
    if self.popupBounds and not self.popupAnchor then
        for _, frame in ipairs(self.popupBounds) do
            if frame:IsVisible() and frame:GetLeft() and frame:GetTop() then
                local scale = frame:GetEffectiveScale() / panelScale
                local frameLeft = frame:GetLeft() * scale
                if frameLeft < edge + width + 2 * inset and frameLeft + frame:GetWidth() * scale > edge then
                    upper = math.max(upper, frame:GetTop() * scale)
                    lower = math.min(lower, frame:GetBottom() * scale)
                end
            end
        end
    end
    local downRoom = lower - T.floatingScreenInset
    local upRoom = screenHeight - upper - T.floatingScreenInset
    local down = downRoom >= upRoom
    local maxBody = math.max(T.floatingEmptyCardHeight, math.min(340, math.max(downRoom, upRoom) - headerHeight - T.floatingPanelBottomInset - T.floatingAnchorGap))
    local viewHeight = math.min(bodyHeight, maxBody)

    local useScroll = not self.emptyCard:IsShown()
    self.scroll:SetShown(useScroll)
    if useScroll then
        self.body:SetSize(width, math.max(1, bodyHeight))
        self.scroll:ClearAllPoints()
        self.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -headerHeight)
        self.scroll:SetSize(width, viewHeight)
        local maxScroll = math.max(0, bodyHeight - viewHeight)
        self.scroll:SetVerticalScroll(math.min(self.scroll:GetVerticalScroll(), maxScroll))
    end

    panel:SetSize(width + 2 * inset, headerHeight + viewHeight + T.floatingPanelBottomInset)
    local side = right and "RIGHT" or "LEFT"
    panel:ClearAllPoints()
    panel:SetPoint((down and "TOP" or "BOTTOM") .. side, anchor, (down and "BOTTOM" or "TOP") .. side, 0,
        down and lower - bottom * ratio - T.floatingAnchorGap or upper - top * ratio + T.floatingAnchorGap)
    self.context:ApplyElements("floating")
    return true
end

function F:ShowPanel(owner, anchor)
    if self.dragging or anchor and not anchor:IsVisible() then return false end
    if not self.frame and not anchor then return false end
    self:EnsurePanel()
    if owner ~= self.popupOwner or anchor ~= self.popupAnchor then self:Dismiss() end
    self.popupOwner, self.popupAnchor = owner, anchor
    self:RefreshSummary()
    if not self:LayoutPanel() then self:Dismiss(); return false end
    self:CancelHide()
    self:Fade(true)
    return true
end

function F:ApplyFont(path, scale)
    if not self.context then return end
    self.context:SetFont(path, scale)
    if self.frame:IsShown() then self:LayoutEntry() end
    if self.panel and self.panel:IsShown() then self:LayoutPanel() end
end

function F:Update()
    local previous = self.summary
    local summary = self:RefreshSummary()
    if self:CanShowEntry() and self.frame and self.frame:IsShown() then
        if not previous or summary.text ~= previous.text then self:LayoutEntry() end
        self:SetAttention(summary.attention == true)
    else
        self:SetAttention(false)
    end
    if self.panel and self.panel:IsShown() and not self:LayoutPanel() then self:Dismiss() end
    if self.PublishStatus then self:PublishStatus() end
end

function F:CanShowEntry()
    return A:GetSetting("floating") == true
end

function F:UpdateSettings()
    local enabled = self:CanShowEntry()
    if enabled then self:Build() end
    if self.frame then
        if enabled then
            self.frame:SetScale(self.host and 1 or FloatingScale())
            self:LayoutEntry()
        else
            self:Dismiss()
            self:SetAttention(false)
            self.context.Motion:StopAll()
        end
        self.frame:SetShown(enabled)
    end
    self:Update()
end

function F:Initialize()
    if self.initialized then return end
    self.initialized = true
    self:UpdateSettings()
end

local function ListingSummary()
    if not A.Platform.Compat.HasActiveListing() then return end
    local count = GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
    return {
        recruiting = true, waiting = true, page = "create", pillText = A:T("recruiting"), title = A:T("yourGroup"),
        detail = count > 0 and A:T("rosterCount", count) or A:T("solo"),
    }
end

A.Registry:RegisterFloatingProvider("core.listing", {
    order = 1000, fallback = true, getSummary = ListingSummary,
})

local E = A.Events
E:On(E.CONFIGURATION_CHANGED, function(changes)
    if type(changes) == "string" then changes = { [changes] = true } end
    if type(changes) ~= "table" or not F.initialized then return end
    for path in pairs(changes) do
        path = path:gsub("^settings%.", "")
        if path == "reduceMotion" and F.context and F.context:IsReducedMotion() then
            F:SetAttention(false)
            if F.fade and F.panel then Animate(F.panel, 0) end
        end
        if path == "layout.floating.position" then F:ResetPosition(true) end
        if path:match("^floating") and path ~= "floatingLocked" then F:UpdateSettings() end
    end
end, F)
E:On(E.CONTRIBUTION_REGISTERED, function(kind)
    if kind == "floatingProvider" and F.initialized then F:Update() end
end, F)
E:On("floating.changed", function() if F.initialized then F:Update() end end, F)
E:On(E.ROSTER_CHANGED, function() if F.initialized then F:Update() end end, F)
