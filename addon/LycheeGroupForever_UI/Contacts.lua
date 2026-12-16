local A = _G.LycheeGroupForever
local UI = A.UI
local width = 344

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
    title:SetPoint("TOPLEFT", 16, -18)
    local close = C.IconButton(frame, "close", 32, function() host:CloseContacts() end)
    close:SetPoint("TOPRIGHT", -10, -10)
    local settings = C.Button(frame, UI:T("autoWhisper"), 110, function() host:OpenAutoWhisper() end, { variant = "text", height = 32 })
    settings:SetPoint("RIGHT", close, "LEFT", -2, 0)
    local tabs = C.Segmented(frame, 316, {
        { "all", UI:T("allContacts") }, { "unread", UI:T("unreadContacts") }, { "applications", UI:T("dockApps") },
    }, function(tab) frame.tab = tab; frame:Refresh() end, { height = 36 })
    tabs:SetPoint("TOPLEFT", 14, -52)
    host.contactsApplications = tabs.buttons[3]
    local detail = CreateFrame("Frame", nil, frame)
    detail:SetPoint("BOTTOMLEFT", 14, 12)
    detail:SetSize(316, 256)
    C.Panel(detail, "surfaceContainer", 12)
    local name = C.Text(detail, "", "font14", "text")
    name:SetPoint("TOPLEFT", 10, -12)
    name:SetWidth(145)
    name:SetJustifyH("LEFT")
    local history = C.List(detail, 296, 126, 25, function() end, function(row, message)
        local thread = frame.group:GetContact(frame.key)
        if thread then host:ShowHintTooltip(row, message.dir == "out" and UI:T("whisperYou") or thread.name, message.text) end
    end)
    history:SetPoint("TOPLEFT", 10, -40)
    local function Init(row)
        row.title:Hide()
        row.meta:Hide()
        row.line = C.Text(row, "", "font13", "text")
        row.line:SetPoint("LEFT", 6, 0)
        row.line:SetPoint("RIGHT", -6, 0)
        row.line:SetJustifyH("LEFT")
        row.line:SetWordWrap(false)
    end
    history:SetRowInitializer(Init)
    local function RenderMessage(row, message)
        ctx:SetText(row.line, message.text)
        ctx:Color(row.line, message.dir == "out" and ctx.Theme.brand or ctx.Theme.text)
        row.line:SetJustifyH(message.dir == "out" and "RIGHT" or "LEFT")
    end
    local input = C.Edit(detail, 224, 34)
    input:SetPoint("BOTTOMLEFT", 8, 8)
    input.box:SetMaxBytes(255)
    local function Send()
        if not frame.key then return end
        local ok, err = frame.group:ReplyContact(frame.key, input.box:GetText())
        if ok then input.box:SetText("") elseif err then host:ShowNotice(err) end
    end
    input.box:SetScript("OnEnterPressed", Send)
    input.box:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    local send = C.Button(detail, UI:T("whisperSend"), 68, Send, { variant = "primary", height = 34 })
    send:SetPoint("BOTTOMRIGHT", -8, 8)
    for i, key in ipairs({ "quickReady", "quickWait", "quickThanks" }) do
        local text = UI:T(key)
        local button = C.Button(detail, text, 98, function() input.box:SetText(text); input.box:SetFocus() end,
            { variant = "tonal", height = 28 })
        button:SetPoint("BOTTOMLEFT", 8 + (i - 1) * 101, 50)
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
    local accept = C.Button(detail, "", 76, Act, { variant = "primary", height = 28 })
    accept:SetPoint("TOPRIGHT", -8, -6)
    local cancel = C.Button(detail, "", 76, function()
        if frame.guid then frame.group:CancelApplication(frame.guid)
        else frame.group:DismissContact(frame.key) end
    end, { variant = "text", height = 28 })
    cancel:SetPoint("RIGHT", accept, "LEFT", -2, 0)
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
    local list = C.List(frame, 316, 160, 42, Select)
    list:SetPoint("TOPLEFT", 14, -96)
    local empty = C.Text(frame, "", "font14", "muted")
    empty:SetPoint("CENTER", list, "CENTER")
    list:SetRowInitializer(function(row)
        Init(row)
        row.line:ClearAllPoints()
        row.line:SetPoint("LEFT", 8, 0)
        row.line:SetWidth(188)
        row.state = C.Text(row, "", "font12", "muted")
        row.state:SetPoint("RIGHT", -8, 0)
        row.state:SetWidth(96)
        row.state:SetWordWrap(false)
        row.state:SetJustifyH("RIGHT")
    end)
    local function Render(row, id)
        local item = frame.view.byKey[id]
        local thread, app = item.thread, item.application
        ctx:SetText(row.line, thread.name)
        ctx:Color(row.line, thread.status == "unread" and ctx.Theme.brand or ctx.Theme.text)
        ctx:SetText(row.state, app and UI:T(app.status) or thread.lastText or thread.activityName or "")
    end
    function frame:SaveDraft()
        local thread = self.key and self.group:GetContact(self.key)
        if thread then thread.draft = input.box:GetText() end
    end
    function frame:Refresh()
        local group = self.group
        self.view = group:GetContactsView(self.tab)
        tabs:SetValue(self.tab)
        ctx:SetText(host.contactsApplications.label, UI:T("dockApps") .. " " .. group:GetActiveApplicationCount() .. "/5")
        local thread = self.key and group:GetContact(self.key)
        if not thread then self.key, self.guid = nil, nil end
        detail:SetShown(thread ~= nil)
        list:SetViewport(math.max(40, self:GetHeight() - (thread and 374 or 112)))
        list:SetItems(self.view.keys, Render)
        empty:SetShown(#self.view.keys == 0)
        if #self.view.keys == 0 then
            ctx:SetText(empty, UI:T(self.tab == "applications" and "noApplications" or self.tab == "unread" and "noUnread" or "noContacts"))
        end
        if not thread then return end
        local app = self.guid and group:GetApplicationForGUID(self.guid)
        if not app or app.status ~= "applied" and app.status ~= "invited" then self.guid = nil end
        ctx:SetText(name, thread.name)
        accept:SetShown(self.guid and group:CanAcceptInvite(self.guid) or not self.guid and thread.isSolo == true)
        ctx:SetText(accept.label, UI:T(self.guid and "acceptInvite" or "invite"))
        ctx:SetText(cancel.label, UI:T(self.guid and "cancelApplication" or "dismissContact"))
        history:SetItems(thread.messages, RenderMessage)
        history:SetPixelOffset(math.max(0, #thread.messages * 25 - 126))
    end
    frame:HookScript("OnSizeChanged", function() if frame.group then frame:Refresh() end end)
    function frame:Open(group, key, tab)
        if self.group then self:SaveDraft() end
        self.group, self.tab = group, tab or "all"
        self:Show()
        self:Refresh()
        if key then Select(key) end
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
