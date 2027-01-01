local A = _G.LycheeGroupForever
local UI = A.UI
local Registry, Loader, Events = A.Registry, A.Loader, A.Events
local Appearance = A.Appearance
local Resize = UI.Resize

local navIcons = { find = "search", create = "plus", notes = "book", settings = "settings" }

function UI:LoadWindowSize()
    self.desiredWidth, self.desiredHeight = Appearance:GetWindowSize()
end

function UI:LayoutPage(force)
    local page = self.current
    if not page or not self.frame:IsShown() or self.hiding then return end
    local theme = self.Theme
    local width = math.max(1, self.frame:GetWidth() - 2 * theme.pageInset)
    local height = math.max(1, self.frame:GetHeight() - theme.headerHeight - theme.pageInset)
    if not force and page.width == width and page.height == height then return end
    page.width, page.height = width, height
    page.container:SetSize(width, height)
    page.controller:Reflow(width, height)
end

function UI:ClampPosition()
    local frame = self.frame
    local left, top = frame:GetLeft(), frame:GetTop()
    if not left or not top then return end
    local screenWidth, screenHeight, ratio = Resize:GetScreenBounds(frame)
    local parentLeft, parentBottom = (UIParent:GetLeft() or 0) * ratio, (UIParent:GetBottom() or 0) * ratio
    left, top = left - parentLeft, top - parentBottom
    local x = math.max(0, math.min(screenWidth - frame:GetWidth() - (self.dockWidth or 0), left))
    local y = math.max(frame:GetHeight(), math.min(screenHeight, top))
    if math.abs(x - left) < .5 and math.abs(y - top) < .5 then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    self:GetMotion():CapturePosition()
end

function UI:SetWindowSize(width, height)
    if self.frame:GetWidth() == width and self.frame:GetHeight() == height then return false end
    self.frame:SetSize(width, height)
    return true
end

function UI:RefreshWindowSize()
    if not self.frame then return end
    if Resize.handle and Resize.handle.drag then return end
    local width, height = Resize:Fit(self, self.desiredWidth, self.desiredHeight)
    local changed = self:SetWindowSize(width, height)
    if self:IsOpen() and not self:IsPresenceMoving() then self:ClampPosition() end
    if not changed and self.overlays then self.overlays:Reflow() end
end

function UI:CloseMenu()
    return self:GetContext():CloseMenu()
end

function UI:OpenMenu(anchor, items, onPick, options)
    self:HideTooltip(true)
    return self:GetContext():OpenMenu(anchor, items, onPick, options)
end

function UI:SetSandboxProviders(groupProvider, notesProvider)
    if self.sandboxGroup == groupProvider and self.sandboxNotes == notesProvider then return end
    if self.whisperEditor then self.overlays:Close("autoWhisper", "provider") end
    local reopen = self.dockWidth
    if groupProvider and not self.sandboxGroup then
        self.restoreContacts = reopen
        reopen = nil
    elseif self.sandboxGroup and not groupProvider then
        reopen, self.restoreContacts = self.restoreContacts, nil
    end
    if self.dockWidth then self:CloseContacts() end
    self.sandboxGroup = groupProvider
    self.sandboxNotes = notesProvider
    if self.contactsButton and not self.hiding then
        self:BindContacts()
        if reopen then self:OpenContacts() end
    end
    local current = self.current
    if current and current.controller and current.controller.active then
        current.controller:Leave()
        if self.hiding then return end
        current.controller:Enter()
        self:LayoutPage(true)
    end
end

function UI:ClearSandboxProviders()
    self:SetSandboxProviders(nil, nil)
end

function UI:GetGroup()
    return self.sandboxGroup or Registry:GetService("group")
end

function UI:GetNotes()
    if self.sandboxNotes then return self.sandboxNotes end
    local notes = Registry:GetService("notes")
    if notes then return notes end
    return Loader:EnsureModule("notes")
end

local function CreateNav(host, parent, entry, primary)
    local C, theme = host.C, host.Theme
    local page = entry.id
    local icon = entry.icon or navIcons[page]
    if primary then
        local button = CreateFrame("Button", nil, parent)
        button:SetHeight(theme.headerHeight)
        local label = C.Text(button, "", "font14", "muted")
        C.SetLineHeight(label, "line21", true)
        label:SetPoint("LEFT", button, "LEFT", icon and (theme.hostLabelLeftX or 34) or 4, 0)
        button.label = label
        if icon then
            button.icon = C.Glyph(button, icon, theme.hostIconWidth or 22)
            button.icon:SetPoint("LEFT", button, "LEFT", theme.hostIconLeftX or 4, 0)
        end
        button:SetScript("OnEnter", function(self)
            if self.icon then self.icon:SetSelected(self.active == true, true) end
        end)
        button:SetScript("OnLeave", function(self)
            if self.icon then self.icon:SetSelected(self.active == true, false) end
        end)
        button.navigationStyle = C.Style(button, {
            recipe = "navigationText", variant = "icons", slots = { root = button, label = label },
        })
        button.navigationStyle:Bind(button, { hover = true })
        button:SetScript("OnClick", function()
            local ok, err = host:Open(page)
            if not ok and err then host:ShowNotice(err) end
        end)
        function button:SetActive(active)
            self.active = active == true
            if self.navigationStyle then self.navigationStyle:SetState("selected", self.active) end
            if self.icon then self.icon:SetSelected(self.active, self:IsMouseOver()) end
        end
        host:Element(button, "host.navigation.item", "host", {
            root = button, label = label, icon = button.icon,
        }, "host.navigation.item", page)
        return button
    end
    local button = C.Button(parent, "", 40, function()
        local target = page
        if target == "settings" and host.pageID == target then target = host.settingsReturnPage or A:GetDefaultPage() end
        local ok, err = host:Open(target)
        if not ok and err then host:ShowNotice(err) end
    end, { variant = "text", selectionFill = false, height = 40 })
    button:SetTextColors("muted", "text", "onSecondaryContainer")
    if icon then
        button.icon = C.Glyph(button, icon, theme.hostSettingsIconWidth or 20)
        button.icon:SetPoint("LEFT", theme.hostSettingsIconLeftX or 12, 0)
    end
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", icon and (theme.hostSettingsLabelLeftX or 40) or 12, 0)
    return button
end

local function EstimateTextWidth(text, fontSize)
    if type(text) ~= "string" or text == "" then return 0 end
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local total, index, length = 0, 1, #plain
    local size = fontSize or 14
    while index <= length do
        local byte = plain:byte(index)
        if byte < 128 then
            total = total + size * 0.58
            index = index + 1
        elseif byte < 224 then
            total = total + size * 0.7
            index = index + 2
        elseif byte < 240 then
            total = total + size
            index = index + 3
        else
            total = total + size
            index = index + 4
        end
    end
    return math.ceil(total)
end

local function MeasureLabelWidth(label, text, fontSize)
    if not label then return 0, false end
    local width = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or 0
    if not width or width <= 0 then
        width = label.GetStringWidth and label:GetStringWidth() or 0
    end
    width = math.ceil(width or 0)
    if width > 0 then return width, false end
    if type(text) == "string" and text ~= "" then
        return EstimateTextWidth(text, fontSize), true
    end
    return 0, false
end

local function CancelNavMeasure(host)
    if host.navMeasureTimer then
        host.navMeasureTimer:Cancel()
        host.navMeasureTimer = nil
    end
    host.navMeasureRetries = nil
end

function UI:UpdateNavigation(animate)
    local nav = self.navigation
    local target = self.navItems[self.pageID]
    for id, button in pairs(self.navItems) do
        local active = id == self.pageID
        button:SetActive(active)
        if button.icon then button.icon:SetSelected(active, button:IsMouseOver()) end
    end
    local underline, motion = self.underline, self:GetMotion()
    if not target or not target.primary or (target.labelWidth or 0) <= 0 then
        motion:FinishRect(underline)
        underline:Hide()
        return
    end
    local theme = self.Theme
    local duration = animate and underline:IsShown() and theme.windowNavMotionDuration or 0
    underline:Show()
    motion:Rect(underline, target.navX + (target.icon and (theme.hostLabelLeftX or 34) or 4),
        -(nav:GetHeight() + target.label:GetHeight()) / 2 - 5, target.labelWidth, theme.hostUnderlineHeight, duration)
end

function UI:LayoutHeader()
    local frame, nav = self.frame, self.navigation
    if not nav or not self.primaryPages then return end
    self.headerDirty = nil
    local theme = self.Theme
    local width, gap = frame:GetWidth(), theme.navGap
    local baseX = theme.pageInset + theme.sidebarWidth + theme.contentGap + theme.mainInset
    local right = width - theme.pageInset - 40 - 8
    local previous = self.closeButton
    for index = #self.utilityPages, 1, -1 do
        local button = self.utilityPages[index]
        button:ClearAllPoints()
        button:SetPoint("RIGHT", previous, "LEFT", -8, 0)
        right, previous = right - button:GetWidth() - 8, button
    end
    if self.contactsButton then
        self.contactsButton:ClearAllPoints()
        self.contactsButton:SetPoint("RIGHT", previous, "LEFT", -8, 0)
        right, previous = right - self.contactsButton:GetWidth() - 8, self.contactsButton
    end
    local brandRight = theme.pageInset + 8 + theme.logoSize + 6 + self.brandWidth
    local first = math.min(baseX, right - self.primaryWidth - math.max(0, #self.primaryPages - 1) * gap)
    if first < brandRight + 12 then
        gap = 8
        first = math.min(baseX, right - self.primaryWidth - math.max(0, #self.primaryPages - 1) * gap)
    end
    local brandVisible = not self.compactBrand and first >= brandRight + 8
    self.brandTitle:SetShown(brandVisible)
    first = math.max(brandVisible and brandRight + 8 or (theme.pageInset + theme.logoSize + 12), first)
    nav:ClearAllPoints()
    nav:SetPoint("TOPLEFT", frame, "TOPLEFT", first, 0)
    local x = 0
    for _, button in ipairs(self.primaryPages) do
        button.navX = x
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", nav, "TOPLEFT", x, 0)
        x = x + button:GetWidth() + gap
    end
    nav:SetWidth(math.max(1, x - gap))
    self:UpdateNavigation(false)
end

function UI:RefreshNavigation()
    local ctx, theme = self:GetContext(), self.Theme
    local navSize = ctx.GetFontSize and ctx:GetFontSize("font14") or 14
    local brandSize = ctx.GetFontSize and ctx:GetFontSize("font20") or 20
    local unmeasured = false
    self.primaryPages, self.utilityPages, self.primaryWidth = {}, {}, 0
    for _, kind in ipairs({ "primary", "utility" }) do
        local primary = kind == "primary"
        local entries = primary and self.primaryPages or self.utilityPages
        for _, entry in ipairs(Registry:GetPages(kind)) do
            if entry.kind == kind then
                local button = self.navItems[entry.id]
                if not button then
                    button = CreateNav(self, primary and self.navigation or self.frame, entry, primary)
                    self.navItems[entry.id] = button
                end
                local text = self:T(entry.labelKey or entry.id)
                ctx:SetText(button.label, text)
                local width, missing = MeasureLabelWidth(button.label, text, navSize)
                button.labelWidth = width
                if missing then unmeasured = true end
                local reserve = primary and (theme.hostNavTextReserve or 38) or (theme.hostSettingsTextReserve or 52)
                button:SetWidth(button.labelWidth + (button.icon and reserve or 12))
                button.primary = primary
                entries[#entries + 1] = button
                if primary then self.primaryWidth = self.primaryWidth + button:GetWidth() end
            end
        end
    end
    if self.contactsButton then
        local contactText = self:T("contacts")
        ctx:SetText(self.contactsButton.label, contactText)
        local contactWidth, missing = MeasureLabelWidth(self.contactsButton.label, contactText, navSize)
        if missing then unmeasured = true end
        local reserve = theme.hostSettingsTextReserve or 52
        self.contactsButton:SetWidth(contactWidth + reserve)
    end
    local brand = ctx:Hex(theme.brand) .. self:T("brandName") .. "|r" .. self:T("brandSuffix")
    ctx:SetText(self.brandTitle, brand)
    local brandWidth, missing = MeasureLabelWidth(self.brandTitle, brand, brandSize)
    if missing then unmeasured = true end
    self.brandWidth = brandWidth
    if not self.frame or not self.frame:IsShown() then
        self.navDirty = true
        CancelNavMeasure(self)
    elseif unmeasured then
        self.navDirty = true
        if self:IsOpen() and not self.navMeasureTimer and (self.navMeasureRetries or 0) < 6 then
            self.navMeasureRetries = (self.navMeasureRetries or 0) + 1
            self.navMeasureTimer = C_Timer.NewTimer(0.05, function()
                self.navMeasureTimer = nil
                if self:IsOpen() then self:RefreshNavigation() end
            end)
        end
    else
        self.navDirty = nil
        CancelNavMeasure(self)
    end
    self:LayoutHeader()
end

local function ClosePage(host)
    local page = host.current
    if not page then return end
    host.current = nil
    page.controller:Leave()
    host:GetMotion():FinishPlacement(page.container)
    page.container:Hide()
end

function UI:FinishHide()
    if not self.hiding and not self.current then return end
    self.hiding = true
    CancelNavMeasure(self)
    if self.contactsButton then self:CloseContacts(); self:UnbindContacts() end
    self.overlays:CloseAll("hide")
    ClosePage(self)
    self.Native:ReleaseComment("hide")
    self.drag:Stop()
    Resize:Stop(self, false)
    self.brandMotion:Stop()
    self:GetContext():Hide()
    self:GetMotion():SetPresence(0)
    self.blocker:Hide()
    self.frame:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    if self.frame:IsShown() then self.frame:Hide() end
    self.hiding = nil
end

function UI:HandleEscape()
    if self.hiding then return end
    if self.overlays:HasModal() and self.overlays:CloseTop("escape") then return end
    local controller = self.current and self.current.controller
    if controller and controller.CancelBindingCapture and controller:CancelBindingCapture() then return end
    if self:GetContext():IsMenuOpen() then self:CloseMenu(); return end
    if self.overlays:CloseTop("escape") then return end
    if self.dockWidth and self.overlays:CloseDock(self) then return end
    if controller and controller.OnEscape and controller:OnEscape() then return end
    self:Hide()
end

function UI:ApplyWindowStrata()
    local frame = self.frame
    if not frame then return end
    local strata = A:GetSetting("windowStrata")
    local appliedStrata, appliedLevel = "HIGH", 500
    if strata == "LOW" then
        appliedStrata, appliedLevel = "LOW", 1
        frame:SetToplevel(false)
        frame:SetFrameStrata("LOW")
        frame:SetFrameLevel(1)
    elseif strata == "MEDIUM" then
        appliedStrata, appliedLevel = "MEDIUM", 20
        frame:SetFrameStrata("MEDIUM")
        frame:SetFrameLevel(20)
        frame:SetToplevel(true)
    else
        frame:SetFrameStrata("HIGH")
        frame:SetFrameLevel(500)
        frame:SetToplevel(true)
    end
    if Resize and Resize.handle then
        Resize.handle:SetFrameStrata(appliedStrata)
        Resize.handle:SetFrameLevel(appliedLevel + 20)
    end
    if self.blocker then
        self.blocker:SetFrameStrata(appliedStrata)
        self.blocker:SetFrameLevel(appliedLevel + 100)
    end
    if self.overlays then self.overlays:SyncLayers() end
    if self.Native and self.Native.lease then self.Native:SyncCommentLayer() end
end

function UI:Build()
    if self.frame then return end
    self:LoadWindowSize()
    local ctx = self:GetContext()
    local C, theme = ctx.C, ctx.Theme
    local frame = CreateFrame("Frame", nil, UIParent)
    self.frame, self.navItems, self.controllers = frame, {}, {}
    frame:Hide()
    self:ApplyWindowStrata()
    frame:SetScale(Appearance:GetUIScale())
    frame:SetSize(Resize:Fit(self, self.desiredWidth, self.desiredHeight))
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    ctx:SetWindow(frame)
    ctx.Motion:SetPresence(0)
    local shadow = C.Shadow(frame, "windowRadius")
    local panel = C.Panel(frame, "surface", "windowRadius")
    self:Element(frame, "host.window", "host", { root = frame, surface = panel })
    self.shadow = shadow
    self.overlays = self.OverlayHost:New(frame, ctx)

    local logo = CreateFrame("Button", nil, frame)
    logo:SetSize(theme.logoSize, theme.logoSize)
    logo:SetPoint("TOPLEFT", theme.pageInset + (48 - theme.logoSize) / 2, -(theme.headerHeight - theme.logoSize) / 2)
    local texture = C.Icon(logo, theme.logoSize)
    texture:SetTexture(self.productMedia("brand-logo.tga"), nil, nil, "TRILINEAR")
    texture:SetPoint("CENTER")
    self.brandMotion = A:CreateBrandMotion(ctx, texture, logo, theme.logoSize)
    logo:SetScript("OnEnter", function() self.brandMotion:Play() end)
    self:Element(logo, "host.logoButton", "host")
    self:Element(texture, "host.logo", "host")
    local title = C.Text(frame, "", "font20", "text")
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    self.brandTitle = title
    self:Element(title, "host.brandTitle", "host")

    local close = C.IconButton(frame, "close", 40, function() self:Hide() end,
        { hoverColor = "primaryContainer", pressedColor = "primaryContainer" })
    close:SetPoint("TOPRIGHT", -theme.pageInset, -(theme.headerHeight - 40) / 2)
    self.closeButton = close
    self:Element(close, "host.closeButton", "host")

    self.contactsButton = C.Button(frame, self:T("contacts"), 126, function() self:ToggleContacts() end,
        { variant = "tonal", height = 36 })
    self.contactsDot = C.Text(self.contactsButton, "●", "font14", "brand")
    self.contactsDot:SetPoint("RIGHT", -8, 0)
    self.contactsDot:Hide()

    local nav = CreateFrame("Frame", nil, frame)
    nav:SetHeight(theme.headerHeight)
    local underline = nav:CreateTexture(nil, "OVERLAY")
    underline:SetColorTexture(unpack(theme.accent))
    underline:SetHeight(3)
    underline:Hide()
    self.navigation, self.underline = nav, underline
    self:Element(nav, "host.navigation", "host")
    self:Element(underline, "host.underline", "host")

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", theme.pageInset, -theme.headerHeight)
    content:SetPoint("BOTTOMRIGHT", -theme.pageInset, theme.pageInset)
    self.content = content
    self:Element(content, "host.content", "host")
    self.drag = C.Draggable(frame, {
        onStart = function()
            if self.hiding or self.overlays:HasModal() or self:IsPresenceMoving() then return false end
            Resize:Stop(self, true)
            self:CloseMenu()
            self:HideTooltip(true)
        end,
        onStop = function() self:ClampPosition() end,
    })
    self.drag:AddHandle(logo)
    self.drag:AddHandle(content)
    Resize:Create(self)
    local blocker = CreateFrame("Button", nil, frame)
    blocker:SetAllPoints(frame)
    blocker:SetFrameLevel(frame:GetFrameLevel() + 100)
    blocker:EnableMouse(true)
    blocker:EnableMouseWheel(true)
    blocker:SetScript("OnMouseWheel", function() end)
    blocker:Hide()
    self.blocker = blocker
    self:Element(blocker, "host.blocker", "host")

    frame:SetScript("OnSizeChanged", function()
        if frame:IsShown() then
            self:LayoutHeader()
            self:LayoutPage()
            self.overlays:Reflow()
        else
            self.headerDirty = true
        end
    end)
    frame:SetScript("OnEvent", function()
        Resize:Stop(self, false)
        self:RefreshWindowSize()
        self:LayoutPage()
    end)
    frame:SetScript("OnHide", function() self:FinishHide() end)
    self:RefreshNavigation()
    _G.LycheeGroupForeverEscapeHandler = {
        IsShown = function() return frame:IsShown() end,
        Hide = function() self:HandleEscape() end,
    }
    table.insert(UISpecialFrames, "LycheeGroupForeverEscapeHandler")
end

function UI:IsOpen()
    return self.frame ~= nil and self.frame:IsShown() and not self.hiding
end

function UI:Open(pageId, params)
    pageId = pageId or A:GetDefaultPage()
    if params == nil and self.current and self.pageID == pageId and self:IsOpen() then
        if self.frame.Raise and self.frame:GetFrameStrata() ~= "LOW" then self.frame:Raise() end
        return true
    end
    local descriptor = Registry:GetPage(pageId)
    if not descriptor then return false, A:T("unknownPage", pageId) end
    local factory = self.Pages[pageId]
    if type(factory) ~= "function" then return false, self:T("pageUnavailable", self:T(descriptor.labelKey or pageId)) end
    if descriptor.module and not self.sandboxGroup then
        local modules, err = Loader:EnsureModules({ descriptor.module })
        if not modules then return false, A:T("openFailed", err) end
    end
    self:Build()
    if self.contactsButton then self:BindContacts() end
    local frame, ctx = self.frame, self:GetContext()
    local shown, reopening = frame:IsShown(), self.hiding ~= nil
    if not shown or reopening then
        self.hiding = nil
        self.blocker:Hide()
        ctx:Resume()
        frame:Show()
        frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    end
    if frame.Raise and frame:GetFrameStrata() ~= "LOW" then frame:Raise() end
    if self.navDirty then
        self:RefreshNavigation()
    elseif self.headerDirty then
        self.headerDirty = nil
        self:LayoutHeader()
    end
    local previous = self.current
    local page = self.controllers[pageId]
    if previous ~= page or not page then
        Resize:Stop(self, true)
        self:CloseMenu()
        self.overlays:CloseAll("navigate")
        ClosePage(self)
        if pageId == "settings" and previous then self.settingsReturnPage = self.pageID end
        if not page then
            local container = CreateFrame("Frame", nil, self.content)
            container:SetPoint("TOPLEFT")
            container:SetSize(self.content:GetWidth(), self.content:GetHeight())
            page = { container = container, controller = factory(self, container, ctx), order = descriptor.order or 0 }
            self.controllers[pageId] = page
        end
        page.container:Show()
        self.current, self.pageID = page, pageId
        if pageId ~= "find" and self.compactBrand then
            self.compactBrand = nil
            self:LayoutHeader()
        end
        self:UpdateNavigation(previous ~= nil)
    end
    page.controller:Enter(params)
    self:RefreshWindowSize()
    self:LayoutPage(previous ~= page)
    if previous ~= page then
        self:RevealPage(page.container, self.content, previous and previous.order, page.order)
        Events:Emit("ui:pageChanged", pageId)
    end
    if not shown or reopening then
        ctx.Motion:Presence(true, function() self:ClampPosition() end)
        self.brandMotion:Play()
    end
    if A.Floating and A.Floating.Dismiss then A.Floating:Dismiss() end
    return true
end

function UI:Hide()
    local frame = self.frame
    if not self:IsOpen() then return false end
    self.drag:Stop()
    Resize:Stop(self, true)
    self.overlays:CloseAll("hide")
    self:CloseMenu()
    self:GetContext():ClearFocus()
    self.Native:ClearFocus()
    self.hiding = true
    if self.onSandboxHide then self:onSandboxHide() end
    self.blocker:SetFrameLevel(frame:GetFrameLevel() + 100)
    self.blocker:Show()
    self:GetMotion():Presence(false, function() frame:Hide() end)
    return true
end

function UI:Toggle(pageId, params)
    if self:IsOpen() then return self:Hide() end
    return self:Open(pageId, params)
end

function UI:ShowTooltip(anchor, data, opts)
    return self.Tooltip:Show(self, anchor, data, opts)
end

function UI:ShowHintTooltip(anchor, title, body, opts)
    return self.Tooltip:Show(self, anchor, {
        kind = "hint", title = title, body = body,
        status = opts and opts.status, statusColor = opts and opts.statusColor, rev = opts and opts.rev,
    }, {
        width = opts and opts.width or 268,
        preferBelow = not opts or opts.preferBelow ~= false,
        allowModal = opts and opts.allowModal == true,
    })
end

function UI:HideTooltip(immediate)
    return self.Tooltip:Hide(immediate)
end

function UI:OpenTransferModal(opts)
    return self.Transfer:Open(self, opts)
end

function UI:OpenNoteEditor(identity)
    local clean = A.Platform.Compat.CleanValue
    local data = type(clean(identity)) == "table" and identity
    local key = A.Platform.Identity.CanonicalKey(data
        and (clean(data.identity) or clean(data.nameKey) or clean(data.key) or clean(data.name) or data)
        or identity)
    if not key then return false, self:T("badIdentity") end
    return self:Open("notes", {
        playerKey = key, mode = "edit",
        guid = data and clean(data.guid), classFile = data and (clean(data.classFile) or clean(data.class)),
        specID = data and clean(data.specID), unit = data and clean(data.unit),
    })
end

function UI:ShowNotice(message, duration)
    if not self:IsOpen() or type(message) ~= "string" or message == "" then return false end
    if not self.notice then
        local notice = self.C.Notice(self.frame, 440, function() self.overlays:Close("notice", "dismissed") end)
        notice:SetPoint("BOTTOM", self.frame, "BOTTOM", 0, 24)
        notice:SetFrameLevel(self.frame:GetFrameLevel() + 80)
        self.overlays:Register("notice", notice, {
            reflow = function()
                notice:SetWidth(math.min(440, self.frame:GetWidth() - 48))
                notice:SetMessage(self.noticeMessage)
            end,
            onClose = function()
                if self.noticeTimer then self.noticeTimer:Cancel(); self.noticeTimer = nil end
                self.noticeMessage = nil
            end,
        })
        self.notice = notice
    end
    if self.noticeTimer then self.noticeTimer:Cancel() end
    self.noticeMessage = message
    self.overlays:Show("notice")
    self.noticeTimer = C_Timer.NewTimer(duration or 3, function() self.overlays:Close("notice", "timeout") end)
    return true
end

function UI:ApplyFont(path, scale)
    if not self.context or not self.context:SetFont(path, scale) then return end
    self.Native:SyncFont()
    if not self.frame then return end
    Resize:Stop(self, false)
    self:RefreshNavigation()
    self:RefreshWindowSize()
    self:LayoutPage(true)
end

local function OnConfigurationChanged(changes)
    if not UI.frame then return end
    if changes["settings.windowStrata"] then UI:ApplyWindowStrata() end
    if changes["settings.language"] then
        UI:ApplyFont(A.Fonts:GetPath(), A.Fonts:GetScale())
        UI:RefreshNavigation()
    end
    if changes["settings.reduceMotion"] and A:GetSetting("reduceMotion") then
        local motion = UI:GetMotion()
        motion:StopAll()
        if UI.frame:IsShown() then motion:SetPresence(UI.hiding and 0 or 1) end
        if UI.hiding then UI.frame:Hide() end
    end
    local page = UI.current
    if page and UI:IsOpen() and page.controller.OnPreferencesChanged then
        page.controller:OnPreferencesChanged(changes)
    end
end

Events:On(Events.CONFIGURATION_CHANGED, OnConfigurationChanged, UI)
Events:On(Events.CONTRIBUTION_REGISTERED, function(kind)
    if kind == "page" and UI.frame then UI:RefreshNavigation() end
end, UI)
assert(Registry:RegisterService("ui", UI))
assert(Loader:MarkReady("ui", UI))
