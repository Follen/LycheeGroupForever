local A = _G.LycheeGroupForever
local UI = A.UI
local width = 344
local contactHeight = 64
local messageHeight = 52
local historyHeight = messageHeight * 3
local detailHeight = 72 + historyHeight + 92

local function Build(host)
    local ctx = host:GetContext()
    local C = ctx.C
    local frame = CreateFrame("Frame", nil, host.frame)
    frame:Hide()
    frame:SetPoint("TOPLEFT", host.frame, "TOPRIGHT", 8, 0)
    frame:SetPoint("BOTTOMLEFT", host.frame, "BOTTOMRIGHT", 8, 0)
    frame:SetWidth(width)
    frame:EnableMouse(true)
    C.Shadow(frame, 18)
    C.Panel(frame, "surface", 18)
    local title = C.Text(frame, UI:T("contacts"), "font16", "text")
    title:SetPoint("LEFT", frame, "TOPLEFT", 16, -28)
    local close = C.IconButton(frame, "close", 32, function() host:CloseContacts() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    local settings = C.Button(frame, UI:T("whisperTemplate"), 112, function() host:OpenAutoWhisper() end,
        { variant = "text", height = 32, fontSize = "font13", textColor = "muted", hoverTextColor = "text" })
    settings:SetPoint("RIGHT", close, "LEFT", -6, 0)
    local tabs = C.Segmented(frame, 316, {
        { "all", UI:T("allContacts") }, { "unread", UI:T("unreadContacts") }, { "applications", UI:T("dockApps") },
    }, function(tab) frame.tab = tab; frame:Refresh() end, { height = 36 })
    tabs:SetPoint("TOPLEFT", 14, -52)
    for _, button in ipairs(tabs.buttons) do button.label:SetJustifyH("CENTER") end
    host.contactsApplications = tabs.buttons[3]
    local markHeight = 24
    local markAll = C.Button(frame, UI:T("markAll"), 88, function() frame.group:MarkAllContactsRead() end,
        { variant = "text", height = markHeight, fontSize = "font12", lineHeight = "line16", hoverTextColor = "text" })
    markAll:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", 0, -4)
    markAll.label:ClearAllPoints()
    markAll.label:SetPoint("RIGHT", -6, 0)
    local detail = CreateFrame("Frame", nil, frame)
    detail:SetPoint("BOTTOMLEFT", 14, 12)
    detail:SetSize(316, detailHeight)
    C.Panel(detail, "surfaceContainer", 12)
    local name = C.Text(detail, "", "font14", "text")
    name:SetPoint("TOPLEFT", 14, -12)
    name:SetWordWrap(false)
    local activity = C.Text(detail, "", "font12", "muted")
    activity:SetPoint("TOPLEFT", 14, -39)
    activity:SetPoint("TOPRIGHT", -14, -39)
    activity:SetWordWrap(false)
    local rule = detail:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 14, -66)
    rule:SetPoint("TOPRIGHT", -14, -66)
    rule:SetHeight(1)
    rule:SetColorTexture(1, 1, 1, 0.12)
    name:SetJustifyH("LEFT")
    local historyWidth, historyGutter = 292, 10
    local history = C.List(detail, historyWidth, historyHeight, messageHeight, function() end, function(row, message)
        local thread = frame.group:GetContact(frame.key)
        if thread then host:ShowHintTooltip(row, message.dir == "out" and UI:T("whisperYou") or thread.name, message.text) end
    end)
    history:SetPoint("TOPLEFT", 12, -72)
    history:SetGutter(historyGutter)
    history:SetStyle({ selectionFill = false, selectionMark = false, alternateRows = false })
    local incoming, outgoing = { 0.15, 0.155, 0.17, 1 }, { 0.39, 0.14, 0.20, 1 }
    history:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.bubble = CreateFrame("Frame", nil, row)
        row.bubble:SetSize(220, messageHeight - 8)
        row.fill = C.Panel(row.bubble, incoming, 10)
        row.line = C.Text(row.bubble, "", "font13", "text")
        row.line:SetPoint("LEFT", 12, 0)
        row.line:SetPoint("RIGHT", -12, 0)
        row.line:SetWordWrap(true)
        row.line:SetMaxLines(2)
        row.stamp = C.Text(row, "", "font12", "muted")
    end)
    local function RenderMessage(row, message)
        local sent = message.dir == "out"
        ctx:SetText(row.line, message.text)
        ctx:SetText(row.stamp, message.at and A.Presentation.FormatAge(GetTime() - message.at) or "")
        if row.sent ~= sent then
            row.sent = sent
            row.bubble:ClearAllPoints()
            row.bubble:SetPoint(sent and "RIGHT" or "LEFT", sent and -2 or 2, 0)
            row.fill:SetColor(sent and outgoing or incoming)
            row.stamp:ClearAllPoints()
            row.stamp:SetPoint(sent and "RIGHT" or "LEFT", row.bubble, sent and "LEFT" or "RIGHT", sent and -8 or 8, 0)
        end
        local available = historyWidth - historyGutter - 12 - math.ceil(row.stamp:GetStringWidth())
        local bubbleWidth = math.max(54, math.min(available, math.ceil(row.line:GetUnboundedStringWidth()) + 24))
        if row.bubbleWidth ~= bubbleWidth then
            row.bubbleWidth = bubbleWidth
            row.bubble:SetWidth(bubbleWidth)
        end
    end
    local input = C.Edit(detail, 216, 34)
    input:SetPoint("BOTTOMLEFT", 12, 12)
    input.box:SetMaxBytes(255)
    local function Send()
        if not frame.key then return end
        local ok, err = frame.group:ReplyContact(frame.key, input.box:GetText())
        if ok then input.box:SetText("") elseif err then host:ShowNotice(err) end
    end
    input.box:SetScript("OnEnterPressed", Send)
    input.box:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    local send = C.Button(detail, UI:T("whisperSend"), 68, Send, { variant = "primary", height = 34 })
    send:SetPoint("BOTTOMRIGHT", -12, 12)
    for i, key in ipairs({ "quickReady", "quickWait", "quickThanks" }) do
        local text = UI:T(key)
        local button = C.Button(detail, text, i == 3 and 80 or 98, function() input.box:SetText(text); input.box:SetFocus() end,
            { variant = "tonal", height = 30, fontSize = "font13" })
        button:SetPoint("BOTTOMLEFT", input, "TOPLEFT", (i - 1) * 106, 8)
    end
    local function Act()
        local group = frame.group
        local thread = group:GetContact(frame.key)
        if not thread then return end
        local ok, reason
        if frame.guid then ok, reason = group:AcceptApplicationInvite(frame.guid)
        else ok, reason = group:InviteResult(thread.resultID, thread.partyGUID, thread.name) end
        if not ok and reason then host:ShowNotice(reason) end
    end
    local accept = C.Button(detail, "", 92, Act, { variant = "primary", height = 30 })
    accept:SetPoint("TOPRIGHT", -12, -10)
    local cancel = C.Button(detail, "", 92, function()
        if frame.decline then frame.group:DeclineApplicationInvite(frame.guid)
        elseif frame.guid then frame.group:CancelApplication(frame.guid)
        else frame.group:DismissContact(frame.key) end
    end, { variant = "tonal", height = 30 })
    name:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
    local function Select(id)
        local item = frame.view.byKey[id]
        if not item then return end
        frame:SaveDraft()
        frame.key, frame.guid = item.thread.key, item.application and item.application.partyGUID
        input.box:SetText(item.thread.draft or "")
        frame.group:MarkContactRead(frame.key)
        frame:Refresh()
        input.box:SetFocus()
    end
    local list = C.List(frame, 316, 160, contactHeight, Select)
    list:SetStyle({ selectionFill = false, selectionMark = false, radius = 10 })
    local empty = C.Text(frame, "", "font14", "muted")
    empty:SetPoint("CENTER", list, "CENTER")
    local promptRule = frame:CreateTexture(nil, "ARTWORK")
    promptRule:SetPoint("TOP", detail, "TOP")
    promptRule:SetSize(296, 1)
    promptRule:SetColorTexture(1, 1, 1, 0.12)
    local prompt = C.Text(frame, UI:T("chooseChat"), "font13", "muted")
    prompt:SetPoint("CENTER", detail, "CENTER")
    prompt:SetWidth(296)
    prompt:SetJustifyH("CENTER")
    local green, gold, red = { 0.18, 0.64, 0.4, 0.20 }, { 0.9, 0.65, 0.2, 0.17 }, { 0.78, 0.32, 0.35, 0.18 }
    list:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.alternate:SetInset(3)
        row.hover:SetInset(3)
        local card = CreateFrame("Frame", nil, row)
        card:SetPoint("TOPLEFT", 2, -3)
        card:SetPoint("BOTTOMRIGHT", -2, 3)
        row.tint = C.Panel(card, "secondaryContainer", 10)
        row.accent = card:CreateTexture(nil, "ARTWORK")
        row.accent:SetPoint("TOPLEFT", row, "TOPLEFT", 7, -12)
        row.accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 7, 12)
        row.accent:SetWidth(3)
        row.accent:SetColorTexture(unpack(ctx.Theme.brand))
        row.dot = C.Text(card, "●", "font12", "brand")
        row.dot:SetPoint("CENTER", row, "TOPLEFT", 19, -21)
        row.line = C.Text(card, "", "font14", "text")
        row.line:SetWordWrap(false)
        row.pill = CreateFrame("Frame", nil, card)
        row.pill:SetSize(56, 22)
        row.pill:SetPoint("TOPRIGHT", row, "TOPRIGHT", -14, -10)
        row.fill = C.Panel(row.pill, gold, 8)
        row.state = C.Text(row.pill, "", "font12", "muted")
        row.state:SetPoint("CENTER")
        row.snippet = C.Text(card, "", "font13", "muted")
        row.snippet:SetPoint("TOPLEFT", row, "TOPLEFT", 20, -35)
        row.snippet:SetPoint("TOPRIGHT", row, "TOPRIGHT", -14, -35)
        row.snippet:SetWordWrap(false)
    end)
    local function SetContactName(label, thread, app)
        ctx:SetText(label, thread.name)
        label:SetTextColor(UI:ClassColor(thread.classFile or app and app.leaderClass))
    end
    local function Render(row, id)
        local item = frame.view.byKey[id]
        local thread, app = item.thread, item.application
        local selected = thread.key == frame.key and (frame.tab ~= "applications" or app and app.partyGUID == frame.guid)
        row.tint:SetShown(selected == true)
        row.accent:SetShown(selected == true)
        local unread = thread.status == "unread"
        if row.unread ~= unread then
            row.unread = unread
            row.dot:SetShown(unread)
            row.line:SetPoint("LEFT", row, "TOPLEFT", unread and 30 or 20, -21)
        end
        SetContactName(row.line, thread, app)
        local hasApplication = app ~= nil
        if row.hasApplication ~= hasApplication then
            row.hasApplication = hasApplication
            row.pill:SetShown(hasApplication)
            if app then row.line:SetPoint("RIGHT", row.pill, "LEFT", -10, 0)
            else row.line:SetPoint("RIGHT", row, "TOPRIGHT", -14, -21) end
        end
        if app then
            ctx:SetText(row.state, UI:T(app.status))
            local pillWidth = math.max(56, math.ceil(row.state:GetStringWidth()) + 20)
            if row.pillWidth ~= pillWidth then
                row.pillWidth = pillWidth
                row.pill:SetWidth(pillWidth)
            end
            row.fill:SetColor(app.status == "invited" and green or app.status == "applied" and gold or red)
            ctx:Color(row.state, app.status == "invited" and ctx.Theme.good or app.status == "applied" and ctx.Theme.warning or ctx.Theme.brand)
        end
        ctx:SetText(row.snippet, frame.tab == "applications" and app and app.activityName or thread.lastText or thread.activityName or "")
    end
    function frame:SaveDraft()
        local thread = self.key and self.group:GetContact(self.key)
        if thread then thread.draft = input.box:GetText() end
    end
    function frame:Refresh()
        local group = self.group
        self.view = group:GetContactsView(self.tab)
        tabs:SetValue(self.tab)
        local _, unread = group:GetContactCounts()
        local showMarkAll = self.tab == "unread" and unread > 0
        local listTop = 96 + (showMarkAll and markHeight or 0)
        if self.listTop ~= listTop then
            self.listTop = listTop
            markAll:SetShown(showMarkAll)
            list:SetPoint("TOPLEFT", 14, -listTop)
        end
        if self.lastUnread ~= unread then
            self.lastUnread = unread
            ctx:SetText(tabs.buttons[2].label, unread > 0 and UI:T("unreadContacts") .. " " .. unread or UI:T("unreadContacts"))
        end
        local applications = group:GetActiveApplicationCount()
        if self.lastApplications ~= applications then
            self.lastApplications = applications
            ctx:SetText(host.contactsApplications.label, UI:T("dockApps") .. " " .. applications .. "/5")
        end
        local thread = self.key and group:GetContact(self.key)
        if not thread then self.key, self.guid = nil, nil end
        detail:SetShown(thread ~= nil)
        local hasItems = #self.view.keys > 0
        prompt:SetShown(hasItems and not thread)
        promptRule:SetShown(hasItems and not thread)
        list:SetItems(self.view.keys, Render)
        list:SetViewport(math.max(contactHeight, self:GetHeight() - listTop - ((thread or hasItems) and detailHeight + 22 or 16)))
        empty:SetShown(not hasItems)
        if not hasItems then
            ctx:SetText(empty, UI:T(self.tab == "applications" and "noApplications" or self.tab == "unread" and "noUnread" or "noContacts"))
        end
        if not thread then return end
        local app = self.guid and group:GetApplicationForGUID(self.guid)
        if not app or app.status ~= "applied" and app.status ~= "invited" then self.guid = nil end
        SetContactName(name, thread, app)
        self.decline = self.guid and group:CanAcceptInvite(self.guid)
        local actionable = self.decline or not self.guid and thread.isSolo == true
        accept:SetShown(actionable)
        cancel:ClearAllPoints()
        if actionable then cancel:SetPoint("RIGHT", accept, "LEFT", -8, 0)
        else cancel:SetPoint("TOPRIGHT", -12, -10) end
        ctx:SetText(activity, app and app.activityName or thread.activityName or "")
        if self.replyName ~= thread.name then
            self.replyName = thread.name
            input:SetPlaceholder(UI:T("replyTo", thread.name))
            local available = math.max(1, input:GetWidth() - 24)
            input.placeholder:SetWidth(available)
            if input.placeholder:GetUnboundedStringWidth() > available then
                input:SetPlaceholder(UI:T("whisperReply"))
            end
        end
        ctx:SetText(accept.label, UI:T(self.guid and "acceptInvite" or "invite"))
        ctx:SetText(cancel.label, UI:T(self.decline and "declineInvite" or self.guid and "cancelApplication" or "dismissContact"))
        cancel:SetWidth(actionable and 92 or math.max(92, math.ceil(cancel.label:GetStringWidth()) + 24))
        history:SetItems(thread.messages, RenderMessage)
        history:SetPixelOffset(math.max(0, #thread.messages * messageHeight - historyHeight))
    end
    function frame:LayoutFonts()
        self.replyName = nil
        if self.group then self:Refresh() end
    end
    ctx.fontLayouts[frame] = true
    frame:HookScript("OnSizeChanged", function() if frame.group then frame:Refresh() end end)
    function frame:Open(group, key, tab)
        if self.group then self:SaveDraft() end
        self.group, self.tab = group, tab or "all"
        self:Show()
        self:Refresh()
        if key and self.view.byKey[key] then Select(key)
        elseif key then
            for _, id in ipairs(self.view.keys) do
                if self.view.byKey[id].thread.key == key then Select(id); break end
            end
        end
    end
    function frame:Close()
        self:SaveDraft()
        input.box:ClearFocus()
        input.box:SetText("")
        self.key, self.guid, self.group, self.view = nil, nil, nil, nil
        list:Clear()
        history:Clear()
        self:Hide()
    end
    return frame
end

function UI:UnbindContacts()
    if self.contactsOff then self.contactsOff(); self.contactsOff = nil end
    self.contactProvider = nil
end

function UI:BindContacts()
    local group = self:GetGroup()
    if group == self.contactProvider then return end
    self:UnbindContacts()
    self.contactProvider = group
    if not group then self.contactsDot:Hide(); return end
    local function Update(kind)
        if kind ~= "whispers" and kind ~= "applications" then return end
        local _, unread = group:GetContactCounts()
        self.contactsDot:SetShown(unread > 0)
        if self.dockWidth then self.dock:Refresh() end
    end
    self.contactsOff = group:Subscribe(Update, self.contactsButton)
    Update("whispers")
end

function UI:ContactResult(id, guid, leader, automatic)
    local group = self:GetGroup()
    local thread, err = group:TrackContact(id, guid, leader)
    if not thread then if err then self:ShowNotice(err) end; return false end
    self:OpenContacts(thread.key)
    if automatic and group.AutoWhisper then group.AutoWhisper:Find(thread) end
    return true
end

function UI:OpenContacts(key, tab)
    local group = self:GetGroup() or A:EnsureModule("group")
    if not group then return end
    self:BindContacts()
    self.dock = self.dock or Build(self)
    group:Attach(self.dock, "contacts")
    self.dockWidth = width + 8
    self:RefreshWindowSize()
    self.dock:Open(group, key, tab)
end

function UI:CloseContacts()
    if not self.dockWidth then return end
    self.dockWidth = nil
    self.contactProvider:Detach(self.dock)
    self.dock:Close()
    if not self.hiding then self:RefreshWindowSize() end
end

function UI:ToggleContacts()
    if self.dockWidth then self:CloseContacts() else self:OpenContacts() end
end
