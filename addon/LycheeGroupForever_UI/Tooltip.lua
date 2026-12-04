local A = _G.LycheeGroupForever
local UI = A.UI
local Compat, Identity = A.Platform.Compat, A.Platform.Identity
local clean = Compat.CleanValue
local Tooltip = {}
UI.Tooltip = Tooltip

local function Text(value)
    value = clean(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function Name(member)
    return Text(member.displayName) or Text(member.name) or Text(member.nameKey) or Identity.FormatDisplay(member.identity)
end

local function Metadata(member)
    local level = clean(member.level)
    local spec = Text(UI:SpecName(member)) or Text(member.localizedClass)
    if type(level) == "number" and level > 0 then
        local label = UI:T("levelValue", level)
        return spec and label .. " · " .. spec or label
    end
    return spec
end

local function Decorate(member)
    local labels, actions, badges, summary = {}, {}, {}, nil
    local seenLabels, seenActions = {}, {}
    local function Badge(id, label)
        if seenLabels[id] then return end
        seenLabels[id], labels[#labels + 1] = true, label
        badges[#badges + 1] = { id = id, label = label }
    end
    for _, descriptor in ipairs(A.Registry:GetPlayerDecorators()) do
        local ok, decoration = pcall(descriptor.decorate, member)
        if ok and type(clean(decoration)) == "table" then
            local badge, action = decoration.badge, decoration.action
            if badge and Text(badge.label) then Badge(badge.id or badge.label, badge.label) end
            if action and Text(action.label) and type(action.run) == "function" and not seenActions[action.id or action.label] then
                seenActions[action.id or action.label], actions[#actions + 1] = true, action
            end
            summary = summary or Text(decoration.summary)
        end
    end
    if member.blocked then Badge("blocked", UI:T("blocked")) end
    if member.noteType == "positive" then Badge("recommended", UI:T("recommended")) end
    if member.isBNetFriend then Badge("friendBnet", UI:T("friendBnet"))
    elseif member.isCharFriend then Badge("friendChar", UI:T("friendChar")) end
    if member.isGuildMate then Badge("friendGuild", UI:T("friendGuild")) end
    return #labels > 0 and table.concat(labels, " · ") or nil,
        summary or Text(member.noteReason) or Text(member.note), actions, badges
end

local function Leader(data)
    if type(data.leader) == "table" then return data.leader end
    if not data.leaderName then return end
    return {
        name = data.leaderName, nameKey = data.leaderKey, class = data.leaderClass,
        specName = data.leaderSpecName, level = data.leaderLevel, factionGroup = data.leaderFactionGroup,
        isLeader = true, blocked = data.blocked, noteType = data.noteType,
        noteReason = data.noteReason, isBNetFriend = data.isBNetFriend,
        isCharFriend = data.isCharFriend, isGuildMate = data.isGuildMate,
    }
end

local function SamePlayer(left, right)
    return left.nameKey ~= nil and left.nameKey == right.nameKey or Name(left) == Name(right) and Name(left) ~= nil
end

local function ScreenRect(frame)
    local left, bottom, width, height = frame:GetRect()
    if not left then return end
    local scale = frame:GetEffectiveScale()
    return left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale
end

function Tooltip:InTransit(x, y)
    local startX, startY = self.departureX, self.departureY
    if not startX then return false end
    local left, bottom, right, top = ScreenRect(self.frame)
    if not left then return false end
    local tolerance = 12 * self.frame:GetEffectiveScale()
    local edgeX = math.max(left, math.min(right, startX))
    local edgeY = math.max(bottom, math.min(top, startY))
    local dx, dy = edgeX - startX, edgeY - startY
    if math.abs(dx) >= math.abs(dy) and dx ~= 0 then
        local progress = (x - startX) / dx
        return progress >= 0 and progress <= 1
            and y >= startY + (bottom - startY) * progress - tolerance
            and y <= startY + (top - startY) * progress + tolerance
    elseif dy ~= 0 then
        local progress = (y - startY) / dy
        return progress >= 0 and progress <= 1
            and x >= startX + (left - startX) * progress - tolerance
            and x <= startX + (right - startX) * progress + tolerance
    end
    return false
end

function Tooltip:Track()
    if not self.anchor or not self.anchor:IsVisible() then self:Hide(true); return end
    local x, y = GetCursorPosition()
    local overAnchor = self.anchor:IsMouseOver()
    if overAnchor then self.departureX, self.departureY = x, y end
    if overAnchor or self.frame:IsMouseOver() then
        self.leftAt = nil
        return
    end
    if self.pinned then return end
    local now = GetTime()
    self.leftAt = self.leftAt or now
    local elapsed = now - self.leftAt
    if elapsed >= .11 and (elapsed >= 1 or not self:InTransit(x, y)) then self:Hide(true) end
end

function Tooltip:Pin()
    self.pinned = true
    self.frame:SetScript("OnUpdate", nil)
    self.frame:RegisterEvent("GLOBAL_MOUSE_DOWN")
end

function Tooltip:Place()
    local anchor, frame = self.anchor, self.frame
    local ownerLeft, ownerBottom, ownerRight, ownerTop = ScreenRect(anchor)
    if not ownerLeft then return end
    local screenLeft, screenBottom, screenRight, screenTop = ScreenRect(UIParent)
    if not screenLeft then return end
    local scale = frame:GetEffectiveScale()
    local width, height = frame:GetWidth() * scale, frame:GetHeight() * scale
    local left = ownerRight + 8 * scale
    if left + width > screenRight then left = ownerLeft - width - 8 * scale end
    if left < screenLeft then
        if ownerBottom - screenBottom >= height then ownerTop = ownerBottom - 8 * scale
        else ownerTop = ownerTop + height + 8 * scale end
        left = math.max(screenLeft, math.min(screenRight - width, ownerLeft))
    end
    local top = math.max(screenBottom + height, math.min(screenTop, ownerTop))
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (left - screenLeft) / scale, (top - screenBottom) / scale)
end

function Tooltip:Build(host)
    self.host, self.ctx = host, host:GetContext()
    local C = self.ctx.C
    local frame = CreateFrame("Frame", nil, host.frame)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:Hide()
    C.Shadow(frame, "tooltipPanelRadius")
    C.Panel(frame, "surfaceHigh", "tooltipPanelRadius")
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 16, -16)
    scroll:SetPoint("BOTTOMRIGHT", -16, 16)
    local canvas = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(canvas)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, direction)
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - 36 * direction)))
    end)
    frame:SetScript("OnEvent", function()
        if not frame:IsMouseOver() and not (self.anchor and self.anchor:IsMouseOver()) then self:Hide(true) end
    end)
    self.frame, self.scroll, self.canvas, self.rows, self.controls, self.badges = frame, scroll, canvas, {}, {}, {}
    host.overlays:Register("tooltip", frame, {
        escape = true,
        reflow = function() self:Layout() end,
        onClose = function()
            frame:SetScript("OnUpdate", nil)
            frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            self.ctx.Motion:Stop(frame)
            self.anchor, self.data, self.details, self.options, self.member, self.leader = nil, nil, nil, nil, nil, nil
            self.leftAt, self.departureX, self.departureY, self.pinned = nil, nil, nil, nil
            for _, row in ipairs(self.rows) do row.callback = nil; row:Hide() end
            for _, button in ipairs(self.controls) do button.callback = nil; button:Hide() end
            for _, badge in ipairs(self.badges) do badge:Hide() end
        end,
    })
end

function Tooltip:Row(text, options)
    local C, ctx = self.ctx.C, self.ctx
    self.rowCount = self.rowCount + 1
    local row = self.rows[self.rowCount]
    if not row then
        row = CreateFrame("Button", nil, self.canvas)
        row.text = C.Text(row, "", "font14", "text")
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.text:SetWordWrap(true)
        row.icon = C.GameIcon(row, 28)
        row.icon:SetPoint("TOPLEFT", 0, -2)
        row.faction = C.Icon(row, 14)
        row.faction:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -2)
        row.highlight = C.Panel(row, "rowHover", 8)
        row.highlight:Hide()
        row:SetScript("OnEnter", function() if row.callback then row.highlight:Show() end end)
        row:SetScript("OnLeave", function() row.highlight:Hide() end)
        row:SetScript("OnClick", function() if row.callback then row.callback() end end)
        self.rows[self.rowCount] = row
    end
    local member = options and options.member
    local callback = options and options.callback
    local font = options and options.title and "font18" or "font14"
    C.SetFont(row.text, font)
    ctx:SetText(row.text, text)
    local r, g, b, a
    if member then r, g, b, a = UI:ClassColor(member.class or member.classFile)
    else r, g, b, a = unpack(options and options.muted and ctx.Theme.muted or ctx.Theme.text) end
    row.text:SetTextColor(r, g, b, a or 1)
    local inset = member and 38 or 0
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", inset, -2)
    row.text:SetWidth(self.width - inset)
    local minHeight = member and 32 or ctx:GetLineHeight("line20")
    local height = math.max(minHeight, row.text:GetStringHeight() + 4)
    row:SetSize(self.width, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -self.offset)
    row.callback = callback
    row:EnableMouse(callback ~= nil)
    row.highlight:SetShown(callback ~= nil and row:IsMouseOver())
    row.icon:SetShown(member ~= nil)
    if member then
        UI:SetMemberIcon(row.icon, member)
        UI:SetFactionIcon(row.faction, member)
    else
        row.faction:Hide()
    end
    row:Show()
    self.offset = self.offset + height + 4
end

function Tooltip:Action(label, callback)
    local ctx, C = self.ctx, self.ctx.C
    self.controlCount = self.controlCount + 1
    local button = self.controls[self.controlCount]
    if not button then
        button = C.Button(self.canvas, "", 180, function(control) control.callback() end, { variant = "tonal" })
        self.controls[self.controlCount] = button
    end
    ctx:SetText(button.label, label)
    local width = math.min(self.width, math.ceil(button.label:GetStringWidth()) + 24)
    local height = math.max(32, ctx:GetLineHeight("line20") + 8)
    if self.actionX + width > self.width then
        self.actionX, self.offset = 0, self.offset + height + 6
    end
    button:SetSize(width, height)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", self.actionX, -self.offset)
    button.callback = callback
    button:Show()
    self.actionX, self.actionHeight = self.actionX + width + 6, height
end

function Tooltip:Badges(badges)
    local x, height = 0, 0
    for index, badge in ipairs(badges) do
        local chip = self.badges[index]
        if not chip then
            chip = UI.Components.CreateBadge(self.canvas, badge.id, badge.label)
            self.badges[index] = chip
        else
            chip:SetLabel(badge.label)
            self.ctx:Color(chip.label, self.ctx.Theme[UI.Components.BadgeColor(badge.id)])
        end
        if x > 0 and x + chip:GetWidth() > self.width then
            self.offset, x = self.offset + height + 4, 0
        end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", x, -self.offset)
        chip:Show()
        x, height = x + chip:GetWidth() + 6, chip:GetHeight()
    end
    if height > 0 then self.offset = self.offset + height + 6 end
    self.badgeCount = #badges
end

function Tooltip:Whisper(member)
    local group, data = self.host:GetGroup(), self.data
    local ok, reason
    if self.leader and SamePlayer(member, self.leader) and data.id and group then
        ok, reason = group:WhisperResult(data.id, data.partyGUID, data.leaderName)
    else
        local target = Identity.BuildWhisperTarget(member.identity or member.nameKey or member.name)
        ok, reason = Compat.SendTell(target)
    end
    self:Hide(true)
    if not ok and reason then self.host:ShowNotice(reason) end
end

function Tooltip:Player(member)
    self:Row(Name(member) or UI:T("unknown"), { title = true, member = member })
    local meta = Metadata(member)
    if meta then self:Row(meta, { muted = true }) end
    local _, summary, actions, badges = Decorate(member)
    self:Badges(badges)
    if summary then self:Row(summary) end
    if self.member then
        self:Action(UI:T("back"), function()
            self.member = nil
            self:Layout(true)
        end)
    end
    local identity = member.identity or member.nameKey or member.name
    if not member.isSelf and (Identity.BuildWhisperTarget(identity) or self.leader and SamePlayer(member, self.leader) and self.data.id) then
        self:Action(UI:T("whisper"), function() self:Whisper(member) end)
    end
    if not member.isSelf and #actions == 0 and Identity.CanonicalKey(identity) and A:GetSetting("notesEnabled") then
        self:Action(UI:T("recordPlayer"), function() self.host:OpenNoteEditor(member); self:Hide(true) end)
    end
    for _, action in ipairs(actions) do
        self:Action(action.label, function()
            local ok, reason = action.run()
            self:Hide(true)
            if ok == false and reason then self.host:ShowNotice(reason) end
        end)
    end
end

function Tooltip:Listing()
    local data, details, leader = self.data, self.details, self.leader
    local fullActivity = Text(data.fullActivityName) or Text(data.activityName)
    local description = Text(data.comment)
    local title = Text(data.name) or Text(data.title) or description or fullActivity or UI:T("members")
    self:Row(title, { title = true })
    if fullActivity and fullActivity ~= title then
        self:Row(UI:T("activity") .. "：" .. fullActivity, { muted = true })
    end
    if data.isLychee then
        self:Badges({ { id = "positive", label = UI:T("lycheePremade") } })
    end
    if description and description ~= title then self:Row(description) end
    local function AddMember(member, isLeader)
        local name = Name(member) or UI:T("unknown")
        if isLeader then name = UI:T("leader") .. " · " .. name end
        local meta = Metadata(member)
        if meta then name = name .. "\n" .. meta end
        local labels = Decorate(member)
        if labels then name = name .. "\n" .. labels end
        self:Row(name, { member = member, callback = function()
            self.member = member
            self:Pin()
            self:Layout(true)
        end })
    end
    if leader then AddMember(leader, true) end
    for _, member in ipairs(details.members or data.members or {}) do
        if not leader or not SamePlayer(leader, member) then AddMember(member, member.isLeader) end
    end
    if tonumber(data.categoryID) == 114 then
        local encounters = details.encounters or data.encounters
        if not encounters then self:Row(UI:T("unknownEncounters"), { muted = true })
        elseif #encounters == 0 then self:Row(UI:T("noDefeatedEncounters"), { muted = true })
        else
            self:Row(UI:T("defeatedEncounters", #encounters), { title = true })
            for _, encounter in ipairs(encounters) do
                if Text(encounter) then self:Row(encounter) end
            end
        end
    end
end

function Tooltip:Layout(reset)
    local data = self.data
    if not data then return end
    local frame, theme = self.frame, self.ctx.Theme
    local plain = type(data) == "string"
    local player = not plain and (self.member or data.member or (self.options.kind == "player" or data.kind == "player") and data)
    local raid = not plain and tonumber(data.categoryID) == 114
    local scale = frame:GetEffectiveScale()
    local ratio = UIParent:GetEffectiveScale() / scale
    local preferred = self.options.width or (plain and 300 or player and 440 or raid and theme.tooltipRaidWidth or theme.tooltipGroupWidth)
    local width = math.min(preferred, math.max(120, UIParent:GetWidth() * ratio - 16))
    local maximumHeight = math.min(theme.tooltipMaxHeight, math.max(80, UIParent:GetHeight() * ratio - 16))
    local offset = reset and 0 or self.scroll:GetVerticalScroll()
    self.width, self.offset, self.rowCount, self.controlCount, self.badgeCount = width - 32, 0, 0, 0, 0
    self.actionX, self.actionHeight = 0, 0
    self.canvas:SetWidth(self.width)
    if plain then self:Row(data)
    elseif player then self:Player(player)
    else self:Listing() end
    for index = self.rowCount + 1, #self.rows do
        self.rows[index].callback = nil
        self.rows[index]:Hide()
    end
    for index = self.controlCount + 1, #self.controls do
        self.controls[index].callback = nil
        self.controls[index]:Hide()
    end
    for index = self.badgeCount + 1, #self.badges do self.badges[index]:Hide() end
    local contentHeight = math.max(1, self.offset + self.actionHeight)
    self.canvas:SetHeight(contentHeight)
    frame:SetSize(width, math.min(maximumHeight, contentHeight + 32))
    self.scroll:SetVerticalScroll(math.min(offset, self.scroll:GetVerticalScrollRange()))
    self:Place()
end

function Tooltip:Show(host, anchor, data, opts)
    if not host:IsOpen() or not anchor or not anchor:IsVisible() or host.overlays:HasModal() then return false end
    data = clean(data)
    if type(data) ~= "table" and type(data) ~= "string" then return false end
    if not self.frame then self:Build(host) end
    if self.pinned and self.anchor ~= anchor then return false end
    local rev = type(data) == "table" and data.rev or nil
    if self.anchor == anchor and self.data == data and self.dataRev == rev then return true end
    self:Hide(true)
    self.anchor, self.data, self.dataRev, self.options = anchor, data, rev, opts or {}
    self.details = self.options.details or {}
    if type(data) == "table" then
        self.leader = Leader(data)
        if not self.options.details and data.id and data.leaderName then
            local group = host:GetGroup()
            if group then self.details = group:GetResultDetails(data.id) or self.details end
        end
    end
    self.departureX, self.departureY = GetCursorPosition()
    if self.options.pinned then self:Pin() end
    host.overlays:Show("tooltip")
    self.scroll:SetVerticalScroll(0)
    if not self.pinned then
        self.frame:SetScript("OnUpdate", function() self:Track() end)
    end
    self.ctx.Motion:Alpha(self.frame, 1, .12, 0)
    return true
end

function Tooltip:IsOwned(anchor)
    return self.anchor ~= nil and self.anchor == anchor
end

function Tooltip:Hide(immediate)
    if not self.anchor then return false end
    if immediate then return self.host.overlays:Close("tooltip", "hide") end
    if not self.pinned then self.leftAt = self.leftAt or GetTime() end
    return true
end
