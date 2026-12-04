local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local F = { entries = {}, rows = {} }
A.Floating = F
local C, T

local function Label(key, zh, en)
    local value = A:T(key)
    if value and value ~= key then return value end
    return GetLocale() == "zhCN" and zh or en
end

local function Element(target, id, slots, key)
    local kind = target:GetObjectType()
    C.Element(target, "floating." .. id, {
        scope = "floating", slots = slots or target, key = key, template = key and "floating." .. id,
        stateOwner = (kind == "Texture" or kind == "FontString") and target:GetParent() or target,
    })
end

local function ReadProviders()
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
    texture:SetTexture(T.productMedia .. "lychee-logo.tga")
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
        F.motion:Stop()
        if not F.popupAnchor then F:Dismiss() end
    end)
    Element(frame, "window")
    Element(button, "button")
    Element(anchor, "logoAnchor")
    Element(texture, "logo")
    Element(self.count, "count")
    self:ResetPosition(true)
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
    self.empty = C.Text(panel, "", 14, "muted", T.floatingEmptyMinWidth, 20)
    self.empty:SetPoint("CENTER")
    self.empty:SetJustifyH("CENTER")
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
        self.logoAnchor:SetPoint("RIGHT", label, "LEFT", T.floatingLogoAnchorRightX, 0)
    else
        self.frame:SetSize(T.floatingEntryWidth, T.floatingEntryHeight)
        self.logoAnchor:SetPoint("LEFT", self.button, "LEFT", T.floatingLogoAnchorLeftX, 0)
        self:ResetPosition(true)
    end
    self:LayoutEntry()
    self.frame:SetShown(A:GetSetting("floating") == true)
end

function F:SetPopupBounds(frames)
    self.popupBounds = frames and { unpack(frames) } or nil
    if self.panel and self.panel:IsShown() then self:LayoutPanel() end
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
    local width = T.floatingEmptyMinWidth
    if #self.entries > 0 then width = T.floatingRowWidth
    else width = math.max(width, self.empty:GetUnboundedStringWidth() + 2 * T.floatingEmptyTextInset) end
    local inset = T.floatingPanelPaddingX
    width = math.min(width, math.max(1, screenWidth - 2 * (T.floatingScreenInset + inset)))
    local height = T.floatingPanelTopInset
    self.empty:SetShown(#self.entries == 0)
    self.empty:SetWidth(width)
    if #self.entries == 0 then height = height + T.floatingEmptyCardHeight end
    for index, entry in ipairs(self.entries) do
        local row = self.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, panel)
            row.surface = C.Surface(row, { color = "floatingCardSurface", hoverColor = "floatingCardHover", radius = "floatingCardRadius" })
            row:EnableMouse(true)
            row:SetScript("OnEnter", function() row.surface:SetHovered(true); F:CancelHide(); F:Fade(true) end)
            row:SetScript("OnLeave", function() row.surface:SetHovered(false); F:ScheduleHide() end)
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
        row.id = entry.id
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
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -height)
        row:SetSize(width, rowHeight)
        local topInset = (rowHeight - titleHeight - detailHeight) / 2
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", padding + dotWidth, -topInset)
        row.dot:SetPoint("TOPLEFT", row, "TOPLEFT", padding,
            -topInset - (titleLine - T.floatingHeaderDotSize) / 2 + T.floatingHeaderDotOffsetY)
        row.detail:SetPoint("TOPLEFT", row, "TOPLEFT", padding + waitWidth,
            -topInset - titleHeight - (detailHeight - detailTextHeight) / 2)
        row.wait:SetPoint("TOPLEFT", row, "TOPLEFT", padding, -topInset - titleHeight - (detailHeight - T.floatingWaitIconSize) / 2)
        row:Show()
        height = height + rowHeight + T.floatingProviderGap
    end
    for index = #self.entries + 1, #self.rows do self.rows[index]:Hide() end
    if #self.entries > 0 then height = height - T.floatingProviderGap end
    panel:SetSize(width + 2 * inset, height + T.floatingPanelBottomInset)
    local upper, lower = top * ratio, bottom * ratio
    local right = left * ratio > screenWidth * .6
    local edge = left * ratio + (right and anchor:GetWidth() * ratio - panel:GetWidth() or 0)
    if self.popupBounds and not self.popupAnchor then
        for _, frame in ipairs(self.popupBounds) do
            if frame:IsVisible() and frame:GetLeft() and frame:GetTop() then
                local scale = frame:GetEffectiveScale() / panelScale
                local frameLeft = frame:GetLeft() * scale
                if frameLeft < edge + panel:GetWidth() and frameLeft + frame:GetWidth() * scale > edge then
                    upper = math.max(upper, frame:GetTop() * scale)
                    lower = math.min(lower, frame:GetBottom() * scale)
                end
            end
        end
    end
    local down = lower > screenHeight - upper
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
        if summary.attention and (not previous or not previous.attention) then self.motion:Play() end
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
            F.motion:Stop()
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
