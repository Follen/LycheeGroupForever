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
    if not spec and member.class then
        local names = _G.LOCALIZED_CLASS_NAMES_MALE
        spec = names and names[member.class] or member.class
    end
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
    for _, descriptor in ipairs(UI.sandboxGroup and {} or A.Registry:GetPlayerDecorators()) do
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
    if A:GetSetting("noteMarks") ~= false and (member.noteType or Text(member.noteReason)) then
        Badge("note", UI:T("noteTag"))
    end
    if member.isBNetFriend then Badge("friendBnet", UI:T("friendBnet"))
    elseif member.isCharFriend or member.isFriend then Badge("friendChar", UI:T("friendChar")) end
    if member.isGuildMate then Badge("friendGuild", UI:T("friendGuild")) end
    return #labels > 0 and table.concat(labels, " · ") or nil,
        summary or Text(member.noteReason) or Text(member.note), actions, badges
end

local function PickSoloRole(value, counts, key)
    if value ~= nil then return value end
    return counts and counts[key] == true or nil
end

local function Leader(data)
    if type(data.leader) == "table" then return data.leader end
    if not data.leaderName then return end
    local counts = type(data.rosterCounts) == "table" and data.rosterCounts or nil
    local solo = data.isSolo == true or data.numMembers == 1 and not data.isLychee
    return {
        name = data.leaderName, nameKey = data.leaderKey, class = data.leaderClass,
        specName = data.leaderSpecName, level = data.leaderLevel, factionGroup = data.leaderFactionGroup,
        assignedRole = data.leaderRole,
        isLeader = true, isSolo = solo,
        LEADER_ROLE_TANK = PickSoloRole(data.LEADER_ROLE_TANK, counts, "LEADER_ROLE_TANK"),
        LEADER_ROLE_HEALER = PickSoloRole(data.LEADER_ROLE_HEALER, counts, "LEADER_ROLE_HEALER"),
        LEADER_ROLE_DAMAGER = PickSoloRole(data.LEADER_ROLE_DAMAGER, counts, "LEADER_ROLE_DAMAGER"),
        noteType = data.noteType,
        noteReason = data.noteReason,
        isBNetFriend = data.isBNetFriend == true,
        isCharFriend = data.isCharFriend == true or data.isFriend == true,
        isGuildMate = data.isGuildMate == true,
    }
end

local function SamePlayer(left, right)
    return left.nameKey ~= nil and left.nameKey == right.nameKey or Name(left) == Name(right) and Name(left) ~= nil
end

local function MergeLeader(base, member)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(member) do
        if v ~= nil then out[k] = v end
    end
    out.isLeader = base.isLeader == true
    out.isSolo = base.isSolo == true
    out.LEADER_ROLE_TANK = base.LEADER_ROLE_TANK
    out.LEADER_ROLE_HEALER = base.LEADER_ROLE_HEALER
    out.LEADER_ROLE_DAMAGER = base.LEADER_ROLE_DAMAGER
    out.noteType = member.noteType or base.noteType
    out.noteReason = Text(member.noteReason) or Text(base.noteReason)
    out.isBNetFriend = member.isBNetFriend == true or base.isBNetFriend == true
    out.isCharFriend = member.isCharFriend == true or member.isFriend == true or base.isCharFriend == true
    out.isGuildMate = member.isGuildMate == true or base.isGuildMate == true
    return out
end

local soloRoleOrder = {
    { "LEADER_ROLE_TANK", "TANK" },
    { "LEADER_ROLE_HEALER", "HEALER" },
    { "LEADER_ROLE_DAMAGER", "DAMAGER" },
}
local scratchMemberRoles = {}

local function CollectMemberRoles(member)
    local count = 0
    if member.isSolo then
        for _, entry in ipairs(soloRoleOrder) do
            if member[entry[1]] == true then
                count = count + 1
                scratchMemberRoles[count] = entry[2]
            end
        end
    end
    if count == 0 then
        local single = UI.Components.GetRole(member)
        if single then
            count = 1
            scratchMemberRoles[1] = single
        end
    end
    for index = count + 1, #scratchMemberRoles do scratchMemberRoles[index] = nil end
    return scratchMemberRoles, count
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
    local hoverTarget = self.hoverAnchor or self.anchor
    local overAnchor = hoverTarget and hoverTarget:IsMouseOver()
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

local MIN_OUTER_WIDTH = 280
local SIDE_GAP = 8
local SCREEN_PAD = 8
local CURSOR_GAP_X, CURSOR_GAP_Y = 18, 14

function Tooltip:SideBounds()
    local frame = self.frame
    local screenLeft, screenBottom, screenRight, screenTop = ScreenRect(UIParent)
    if not screenLeft then return end
    local hostFrame = self.host and self.host.frame
    local boxLeft, boxBottom, boxRight, boxTop
    if hostFrame then boxLeft, boxBottom, boxRight, boxTop = ScreenRect(hostFrame) end
    if not boxLeft and self.anchor then
        boxLeft, boxBottom, boxRight, boxTop = ScreenRect(self.anchor)
    end
    if not boxLeft then return end
    local dock = self.host and self.host.dock
    local scale = frame:GetEffectiveScale()
    if dock and dock:IsVisible() then
        if self.listingID and self.originX then
            local left = (boxLeft - screenLeft) / scale - SIDE_GAP - SCREEN_PAD
            if left >= MIN_OUTER_WIDTH then return "left", left, boxLeft, boxRight end
            local room = (math.min(boxRight, screenRight - SCREEN_PAD * scale) - self.originX) / scale - CURSOR_GAP_X
            return "cursor", room, boxLeft, boxRight
        end
        local dockLeft, _, dockRight = ScreenRect(dock)
        if dockLeft and dockRight then
            boxLeft = math.min(boxLeft, dockLeft)
            boxRight = math.max(boxRight, dockRight)
        end
    end
    local rightAvail = (screenRight - boxRight) / scale - SIDE_GAP - SCREEN_PAD
    local leftAvail = (boxLeft - screenLeft) / scale - SIDE_GAP - SCREEN_PAD
    local side, avail
    if rightAvail >= leftAvail - 24 and rightAvail >= MIN_OUTER_WIDTH then
        side, avail = "right", rightAvail
    elseif leftAvail >= MIN_OUTER_WIDTH then
        side, avail = "left", leftAvail
    else
        side, avail = "overlay", (screenRight - screenLeft) / scale - SCREEN_PAD * 2
    end
    return side, avail, boxLeft, boxRight, screenLeft, screenBottom, screenRight, screenTop, scale
end

function Tooltip:Place()
    local anchor, frame = self.anchor, self.frame
    local ownerLeft, ownerBottom, ownerRight, ownerTop = ScreenRect(anchor)
    if not ownerLeft then return end
    local screenLeft, screenBottom, screenRight, screenTop = ScreenRect(UIParent)
    if not screenLeft then return end
    local scale = frame:GetEffectiveScale()
    local width, height = frame:GetWidth() * scale, frame:GetHeight() * scale
    local pad, gap = SCREEN_PAD * scale, SIDE_GAP * scale
    local left, top
    if self.options and self.options.preferBelow then
        local centerX = (ownerLeft + ownerRight) * 0.5
        left = math.max(screenLeft + pad, math.min(screenRight - width - pad, centerX - width * 0.5))
        if ownerBottom - screenBottom >= height + 12 * scale then
            top = ownerBottom - gap
        else
            top = math.min(screenTop - pad, ownerTop + height + gap)
        end
    else
        local side, _, boxLeft, boxRight = self:SideBounds()
        if side == "cursor" then
            left = self.originX + CURSOR_GAP_X * scale
            local below = self.originY - CURSOR_GAP_Y * scale
            local above = self.originY + CURSOR_GAP_Y * scale + height
            top = below - height < screenBottom + pad and above <= screenTop - pad and above or below
        elseif side == "right" then
            left = boxRight + gap
        elseif side == "left" then
            left = boxLeft - width - gap
        else
            left = math.max(screenLeft + pad, screenRight - width - pad)
        end
        left = math.max(screenLeft + pad, math.min(screenRight - width - pad, left))
        top = math.min(screenTop - pad, math.max(screenBottom + height + pad, top or ownerTop))
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (left - screenLeft) / scale, (top - screenBottom) / scale)
end

function Tooltip:Build(host)
    self.host, self.ctx = host, host:GetContext()
    local C = self.ctx.C
    local frame = CreateFrame("Frame", nil, host.frame)
    frame:SetFrameStrata("TOOLTIP")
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
        local hoverTarget = self.hoverAnchor or self.anchor
        if not frame:IsMouseOver() and not (hoverTarget and hoverTarget:IsMouseOver()) then self:Hide(true) end
    end)
    local summaryBar = CreateFrame("Frame", nil, canvas)
    summaryBar:SetHeight(32)
    C.Panel(summaryBar, "surfaceLow", 8)
    summaryBar.count = C.Text(summaryBar, "", "font14", "text")
    summaryBar.count:SetWordWrap(false)
    summaryBar.count:SetPoint("LEFT", summaryBar, "LEFT", 12, 0)
    summaryBar.divider = summaryBar:CreateTexture(nil, "ARTWORK")
    summaryBar.divider:SetSize(1, 14)
    local dc = self.ctx.Theme.dim
    summaryBar.divider:SetColorTexture(dc[1], dc[2], dc[3], 0.45)
    summaryBar.roles = {}
    summaryBar.values = { 0, 0, 0 }
    for index, roleKey in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local icon = C.Icon(summaryBar, 16)
        UI:SetRoleIcon(icon, roleKey)
        local label = C.Text(summaryBar, "0", "font14", "text")
        label:SetWordWrap(false)
        summaryBar.roles[index] = { icon = icon, label = label, role = roleKey }
    end
    summaryBar:Hide()
    self.summaryBar = summaryBar
    self.frame, self.scroll, self.canvas, self.rows, self.controls, self.badges = frame, scroll, canvas, {}, {}, {}
    host.overlays:Register("tooltip", frame, {
        escape = true,
        reflow = function() self:Layout() end,
        onClose = function()
            frame:SetScript("OnUpdate", nil)
            frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            self.ctx.Motion:Stop(frame)
            self.anchor, self.hoverAnchor, self.data, self.details, self.options, self.member, self.leader = nil, nil, nil, nil, nil, nil, nil
            self.listingID, self.partyGUID, self.dataRev = nil, nil, nil
            self.leftAt, self.departureX, self.departureY, self.pinned = nil, nil, nil, nil
            self.originX, self.originY = nil, nil
            for _, row in ipairs(self.rows) do
                row.callback = nil
                row.memberData = nil
                if row.marks then UI.Members:ClearMarks(row.marks) end
                row:Hide()
            end
            if self.roster then
                for i = #self.roster, 1, -1 do self.roster[i] = nil end
            end
            for _, button in ipairs(self.controls) do button.callback = nil; button:Hide() end
            for _, badge in ipairs(self.badges) do badge:Hide() end
            if self.summaryBar then self.summaryBar:Hide() end
        end,
    })
end

function Tooltip:AcquireRow()
    local C = self.ctx.C
    self.rowCount = self.rowCount + 1
    local row = self.rows[self.rowCount]
    if not row then
        row = CreateFrame("Button", nil, self.canvas)
        row.highlight = C.Panel(row, "rowHover", 8)
        row.highlight:Hide()
        row.text = C.Text(row, "", "font14", "text")
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.text:SetWordWrap(true)
        row.meta = C.Text(row, "", "font13", "muted")
        row.meta:SetJustifyH("LEFT")
        row.meta:SetJustifyV("TOP")
        row.meta:SetWordWrap(true)
        row.meta:Hide()
        row.sub = C.Text(row, "", "font12", "dim")
        row.sub:SetJustifyH("LEFT")
        row.sub:SetJustifyV("TOP")
        row.sub:SetWordWrap(true)
        row.sub:Hide()
        row.icon = C.GameIcon(row, 32)
        row.leaderIcon = C.Icon(row, 14)
        row.leaderIcon:SetDrawLayer("OVERLAY", 2)
        row.leaderIcon:SetTexture(UI.productMedia("leader.tga"))
        row.leaderIcon:SetPoint("BOTTOM", row.icon, "TOP", 0, 1)
        row.leaderIcon:Hide()
        row.role = C.Icon(row, 18)
        row.role:SetDrawLayer("OVERLAY", 2)
        row.role:Hide()
        row.roles = { row.role }
        for index = 2, 3 do
            local extra = C.Icon(row, 18)
            extra:SetDrawLayer("OVERLAY", 2)
            extra:Hide()
            row.roles[index] = extra
        end
        row.faction = C.Icon(row, 16)
        row.faction:SetDrawLayer("OVERLAY", 2)
        row.faction:Hide()
        row.marks = UI.Members:CreateMarks(row)
        row:SetScript("OnEnter", function() if row.callback or row.memberData then row.highlight:Show() end end)
        row:SetScript("OnLeave", function() row.highlight:Hide() end)
        row:SetScript("OnClick", function()
            if row.callback then
                row.callback()
            elseif row.memberData then
                self.member = row.memberData
                self:Pin()
                self:Layout(true)
            end
        end)
        self.rows[self.rowCount] = row
    end
    if row.noteTint then row.noteTint:Hide() end
    if row.rule then row.rule:Hide() end
    return row
end

function Tooltip:Row(text, options)
    local C, ctx = self.ctx.C, self.ctx
    local row = self:AcquireRow()
    local member = options and options.member
    local callback = options and options.callback
    local font = options and options.font or (options and options.title and "font18" or "font14")
    C.SetFont(row.text, font)
    row.text:SetWordWrap(true)
    row.text:SetMaxLines(0)
    row.text:SetJustifyV("TOP")
    row.text:SetHeight(0)
    ctx:SetText(row.text, text)
    if member then
        local r, g, b, a = UI:ClassColor(member.class or member.classFile)
        row.text:SetTextColor(r, g, b, a or 1)
        row.icon:SetSize(32, 32)
        row.leaderIcon:SetSize(14, 14)
        row.leaderIcon:ClearAllPoints()
        row.leaderIcon:SetPoint("BOTTOM", row.icon, "TOP", 0, 1)
        row.role:SetSize(18, 18)
        row.faction:SetSize(16, 16)
        local inset = 6
        local padY = 6
        local isLeader = options.isLeader == true or member.isLeader == true
        local crownSpace = isLeader and 12 or 0
        local memberRoles, roleCount = CollectMemberRoles(member)
        local shownRoles = 0
        for index = 1, 3 do
            local icon = row.roles[index]
            icon:SetSize(18, 18)
            local rKey = index <= roleCount and memberRoles[index] or nil
            if rKey and UI:SetRoleIcon(icon, rKey) then
                shownRoles = shownRoles + 1
                icon:Show()
            else
                icon:Hide()
            end
        end
        local showFaction = UI:SetFactionIcon(row.faction, member)
        local marksW = 0
        if options.title then UI.Members:ClearMarks(row.marks)
        else marksW = UI.Members:BindMemberMarks(row.marks, member) end

        local rightW = 0
        if shownRoles > 0 then rightW = rightW + shownRoles * 18 + (shownRoles - 1) * 3 end
        if showFaction then rightW = rightW + (rightW > 0 and 4 or 0) + 16 end
        if marksW > 0 then rightW = rightW + (rightW > 0 and 4 or 0) + marksW end

        local textX = inset + 32 + 10
        local textW = math.max(60, self.width - textX - inset - (rightW > 0 and rightW + 8 or 0))
        row.text:ClearAllPoints()
        row.text:SetWidth(textW)
        local topY = padY + crownSpace
        row.text:SetPoint("TOPLEFT", textX, -topY)
        local y = topY + math.max(18, math.ceil(row.text:GetStringHeight()))

        local metaText = options.meta
        if metaText and metaText ~= "" then
            ctx:SetText(row.meta, metaText)
            row.meta:ClearAllPoints()
            row.meta:SetWidth(self.width - textX - inset)
            row.meta:SetPoint("TOPLEFT", textX, -(y + 2))
            row.meta:Show()
            y = y + 2 + math.max(16, math.ceil(row.meta:GetStringHeight()))
        else
            row.meta:Hide()
        end

        local subText = options.sub
        if subText and subText ~= "" then
            ctx:SetText(row.sub, subText)
            ctx:Color(row.sub, ctx.Theme.text)
            row.sub:ClearAllPoints()
            row.sub:SetWidth(self.width - 2 * inset - 16)
            y = math.max(y, topY + 32) + 10
            row.sub:SetPoint("TOPLEFT", inset + 8, -y)
            if not row.noteTint then
                row.noteTint = row:CreateTexture(nil, "BACKGROUND")
                row.noteTint:SetColorTexture(0.94, 0.70, 0.29, 0.09)
                row.noteTint:SetPoint("TOPLEFT", row.sub, "TOPLEFT", -8, 4)
                row.noteTint:SetPoint("BOTTOMRIGHT", row.sub, "BOTTOMRIGHT", 8, -4)
            end
            row.noteTint:Show()
            row.sub:Show()
            y = y + 5 + math.max(15, math.ceil(row.sub:GetStringHeight()))
        else
            row.sub:Hide()
        end

        local bodyH = math.max(32, y - topY)
        local height = math.max(44, topY + bodyH + padY)
        row:SetSize(self.width, height)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -self.offset)

        local centerY = -(topY + 10)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", inset, -topY)
        UI:SetMemberIcon(row.icon, member)
        row.icon:Show()
        row.leaderIcon:SetShown(isLeader)

        local rightX = -inset
        if shownRoles > 0 then
            for index = shownRoles, 1, -1 do
                local icon = row.roles[index]
                icon:ClearAllPoints()
                icon:SetPoint("RIGHT", row, "TOPRIGHT", rightX, centerY)
                rightX = rightX - 18 - (index > 1 and 3 or 4)
            end
        end
        if showFaction then
            row.faction:ClearAllPoints()
            row.faction:SetPoint("RIGHT", row, "TOPRIGHT", rightX, centerY)
            rightX = rightX - 16 - 4
        end
        if marksW > 0 then
            row.marks:ClearAllPoints()
            row.marks:SetPoint("RIGHT", row, "TOPRIGHT", rightX, centerY)
        end

        row.callback = callback
        row.memberData = options and options.memberData or nil
        row:EnableMouse(callback ~= nil or row.memberData ~= nil)
        row.highlight:SetShown((callback ~= nil or row.memberData ~= nil) and row:IsMouseOver())
        row:Show()
        self.offset = self.offset + height + 2
        return
    end

    local color = options and options.color or (options and options.muted and ctx.Theme.muted or ctx.Theme.text)
    local r, g, b, a = unpack(color)
    row.text:SetTextColor(r, g, b, a or 1)
    row.meta:Hide()
    row.sub:Hide()
    row.icon:Hide()
    row.leaderIcon:Hide()
    for index = 1, #row.roles do row.roles[index]:Hide() end
    row.faction:Hide()
    UI.Members:ClearMarks(row.marks)
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", 0, -2)
    row.text:SetWidth(self.width)
    local minHeight = ctx:GetLineHeight("line20")
    local height = math.max(minHeight, math.ceil(row.text:GetStringHeight()) + 4)
    row:SetSize(self.width, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -self.offset)
    row.callback = callback
    row.memberData = nil
    row:EnableMouse(callback ~= nil)
    row.highlight:SetShown(callback ~= nil and row:IsMouseOver())
    row:Show()
    self.offset = self.offset + height + (options and options.gap or 4)
end

function Tooltip:Hint(data)
    local theme = self.ctx.Theme
    if Text(data.title) then
        self:Row(data.title, { font = "font16", color = theme.text, gap = Text(data.body) and 4 or (Text(data.status) and 6 or 0) })
    end
    if Text(data.body) then
        self:Row(data.body, { font = "font13", color = theme.muted, gap = Text(data.status) and 8 or 0 })
    end
    if Text(data.status) then
        self:Row(data.status, { font = "font12", color = data.statusColor or theme.dim, gap = 0 })
    end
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
        elseif chip.SetBadge then
            chip:SetBadge(badge.id, badge.label)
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
        ok, reason = self.host:ContactResult(data.id, data.partyGUID, data.leaderName)
    else
        if group and group.isSandbox then return self:Hide(true) end
        local target = Identity.BuildWhisperTarget(member.identity or member.nameKey or member.name)
        ok, reason = Compat.SendTell(target)
    end
    self:Hide(true)
    if not ok and reason then self.host:ShowNotice(reason) end
end

function Tooltip:Player(member)
    local meta = Metadata(member)
    self:Row(Name(member) or UI:T("unknown"), { title = true, member = member, isLeader = member.isLeader == true, meta = meta })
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

function Tooltip:CollectRoster()
    local data, details, leader = self.data, self.details, self.leader
    local members = details and details.members or data and (data.members or data.raidMembers or data.rosterMembers) or {}
    local roster = self.roster
    if not roster then
        roster = {}
        self.roster = roster
    else
        for index = #roster, 1, -1 do roster[index] = nil end
    end
    local mergedLeader = leader
    if leader then
        for _, member in ipairs(members) do
            if SamePlayer(leader, member) then
                mergedLeader = MergeLeader(leader, member)
                break
            end
        end
    end
    if mergedLeader then roster[#roster + 1] = mergedLeader end
    for _, member in ipairs(members) do
        if not mergedLeader or not SamePlayer(mergedLeader, member) then
            roster[#roster + 1] = member
        end
    end
    return roster
end

function Tooltip:CompactMemberCell(member, isLeader, x, y, cellW, cellH)
    local C, ctx = self.ctx.C, self.ctx
    local row = self:AcquireRow()
    local name = Name(member) or UI:T("unknown")
    local level = clean(member.level)
    if type(level) == "number" and level > 0 and level < 60 then
        name = ("%s (%d)"):format(name, level)
    end
    C.SetFont(row.text, "font13")
    row.text:SetWordWrap(false)
    row.text:SetMaxLines(1)
    row.text:SetJustifyV("MIDDLE")
    row.text:SetHeight(cellH)
    ctx:SetText(row.text, name)
    local r, g, b, a = UI:ClassColor(member.class or member.classFile)
    row.text:SetTextColor(r, g, b, a or 1)
    row.meta:Hide()
    row.sub:Hide()

    local inset = 6
    local iconSize = 22
    row.icon:SetSize(iconSize, iconSize)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", row, "LEFT", inset, 0)
    UI:SetMemberIcon(row.icon, member)
    row.icon:Show()

    row.leaderIcon:SetSize(11, 11)
    row.leaderIcon:ClearAllPoints()
    row.leaderIcon:SetPoint("BOTTOM", row.icon, "TOP", 0, -3)
    row.leaderIcon:SetShown(isLeader == true)

    row.role:SetSize(15, 15)
    local showRole = UI:SetRoleIcon(row.role, UI.Components.GetRole(member))
    row.role:SetShown(showRole == true)
    for index = 2, #row.roles do row.roles[index]:Hide() end
    row.faction:SetSize(14, 14)
    local showFaction = UI:SetFactionIcon(row.faction, member)
    local marksW = UI.Members:BindMemberMarks(row.marks, member)

    local rightW = 0
    if showRole then rightW = rightW + 15 end
    if showFaction then rightW = rightW + (rightW > 0 and 3 or 0) + 14 end
    if marksW > 0 then rightW = rightW + (rightW > 0 and 3 or 0) + marksW end

    local textX = inset + iconSize + 7
    local textW = math.max(36, cellW - textX - inset - (rightW > 0 and rightW + 6 or 0))
    row.text:ClearAllPoints()
    row.text:SetWidth(textW)
    row.text:SetPoint("LEFT", row, "LEFT", textX, 0)

    local rightX = -inset
    if showRole then
        row.role:ClearAllPoints()
        row.role:SetPoint("RIGHT", row, "RIGHT", rightX, 0)
        rightX = rightX - 15 - 3
    end
    if showFaction then
        row.faction:ClearAllPoints()
        row.faction:SetPoint("RIGHT", row, "RIGHT", rightX, 0)
        rightX = rightX - 14 - 3
    end
    if marksW > 0 then
        row.marks:ClearAllPoints()
        row.marks:SetPoint("RIGHT", row, "RIGHT", rightX, 0)
    end

    row:SetSize(cellW, cellH)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", x, -y)
    row.callback = nil
    row.memberData = member
    row:EnableMouse(true)
    row.highlight:SetShown(row:IsMouseOver())
    row:Show()
end

function Tooltip:ShowSummaryBar(total, maxPlayers, tanks, healers, damagers)
    local bar, ctx = self.summaryBar, self.ctx
    if not bar then return end
    local countText = (maxPlayers and maxPlayers > 0)
        and UI:T("raidCountCapacity", total, maxPlayers)
        or UI:T("raidCountPlain", total)
    local compactBar = self.width < 300
    local padX = compactBar and 8 or 12
    local divGap = compactBar and 8 or 12
    local roleGap = compactBar and 10 or 18
    ctx:SetText(bar.count, countText)
    local countW = math.max(36, math.ceil(bar.count:GetStringWidth()))
    bar.count:ClearAllPoints()
    bar.count:SetPoint("LEFT", bar, "LEFT", padX, 0)
    bar.count:SetWidth(countW + 2)
    local x = padX + countW + divGap
    bar.divider:ClearAllPoints()
    bar.divider:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + 1 + divGap
    bar.values[1], bar.values[2], bar.values[3] = tanks, healers, damagers
    for index = 1, 3 do
        local item, value = bar.roles[index], bar.values[index]
        item.icon:ClearAllPoints()
        item.icon:SetPoint("LEFT", bar, "LEFT", x, 0)
        item.icon:SetAlpha(value > 0 and 1 or 0.35)
        ctx:SetText(item.label, tostring(value))
        ctx:Color(item.label, value > 0 and ctx.Theme.text or ctx.Theme.dim)
        local lw = math.max(12, math.ceil(item.label:GetStringWidth()))
        item.label:SetWidth(lw + 2)
        item.label:ClearAllPoints()
        item.label:SetPoint("LEFT", item.icon, "RIGHT", compactBar and 4 or 6, 0)
        x = x + 16 + (compactBar and 4 or 6) + lw + roleGap
    end
    bar:SetSize(self.width, 32)
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", 0, -(self.offset + 2))
    bar:Show()
    self.offset = self.offset + 32 + 10
end

function Tooltip:Listing(roster, compact, cols)
    local data = self.data
    local fullActivity = Text(data.fullActivityName) or Text(data.activityName)
    local description
    if A.Presentation and A.Presentation.LiveComment then
        description = Text(A.Presentation.LiveComment(data))
    else
        description = Text(data.comment)
    end
    local name = A.Presentation and A.Presentation.LiveName and Text(A.Presentation.LiveName(data))
    local title = name or Text(data.title) or description or fullActivity or UI:T("members")
    self:Row(title, { title = true })
    if fullActivity and fullActivity ~= title then
        self:Row(UI:T("activity") .. "：" .. fullActivity:gsub(" / ", "、"), { muted = true })
    end
    if data.isLychee then
        self:Badges({ { id = "lychee", label = UI:T("lycheePremade") } })
    end
    if description and description ~= title then self:Row(description) end

    if compact and #roster > 0 then
        local tanks, healers, damagers = 0, 0, 0
        for _, member in ipairs(roster) do
            local role = UI.Components.GetRole(member)
            if role == "TANK" then tanks = tanks + 1
            elseif role == "HEALER" then healers = healers + 1
            elseif role == "DAMAGER" then damagers = damagers + 1 end
        end
        local totalMembers = math.max(#roster, tonumber(data.numMembers) or 0)
        if totalMembers > #roster then
            local counts = type(data.rosterCounts) == "table" and data.rosterCounts or self.details and self.details.counts
            if type(counts) == "table" then
                tanks, healers, damagers = counts.TANK or tanks, counts.HEALER or healers, counts.DAMAGER or damagers
            end
        end
        self:ShowSummaryBar(totalMembers, tonumber(data.maxNumPlayers), tanks, healers, damagers)
        local colGap, rowGap, cellH = 8, 4, 30
        local gridCols = math.max(1, cols or 1)
        local cellW = math.floor((self.width - colGap * (gridCols - 1)) / gridCols)
        local startY = self.offset
        for index, member in ipairs(roster) do
            local col = (index - 1) % gridCols
            local line = math.floor((index - 1) / gridCols)
            local x = col * (cellW + colGap)
            local y = startY + line * (cellH + rowGap)
            self:CompactMemberCell(member, index == 1 and (self.leader ~= nil or member.isLeader == true) or member.isLeader == true, x, y, cellW, cellH)
        end
        local lines = math.ceil(#roster / gridCols)
        self.offset = startY + lines * (cellH + rowGap)
        return
    end

    local totalMembers = tonumber(data.numMembers) or 0
    if #roster <= 1 and totalMembers > 1 and data.rosterCounts then
        self:ShowSummaryBar(totalMembers, tonumber(data.maxNumPlayers),
            data.rosterCounts.TANK or 0, data.rosterCounts.HEALER or 0, data.rosterCounts.DAMAGER or 0)
    end
    if #roster > 1 then
        self.offset = self.offset + 6
        local maximum = data.maxNumPlayers or data.activity and data.activity.maxNumPlayers or math.max(5, #roster)
        local title = maximum > 0 and UI:T("groupMembers", #roster, maximum) or UI:T("raidCountPlain", #roster)
        self:Row(title, { muted = true })
        local heading = self.rows[self.rowCount]
        if not heading.rule then
            heading.rule = heading:CreateTexture(nil, "BACKGROUND")
            heading.rule:SetHeight(1)
            heading.rule:SetPoint("TOPLEFT", 0, 4)
            heading.rule:SetPoint("TOPRIGHT", 0, 4)
            heading.rule:SetColorTexture(1, 1, 1, 0.15)
        end
        heading.rule:Show()
    end
    for index, member in ipairs(roster) do
        local isLeader = (index == 1 and self.leader ~= nil) or member.isLeader == true
        local name = Name(member) or UI:T("unknown")
        local meta = Metadata(member)
        local labels, summary = Decorate(member)
        local sub = summary or labels
        if labels and summary and summary ~= labels then
            sub = labels .. " · " .. summary
        end
        if not sub and A:GetSetting("noteMarks") ~= false then
            sub = Text(member.noteReason) or Text(member.note)
        end
        self:Row(name, {
            member = member,
            memberData = member,
            isLeader = isLeader == true,
            meta = meta,
            sub = sub,
        })
    end
end

function Tooltip:Layout(reset, refreshedRoster)
    local data = self.data
    if not data then return end
    local frame, theme = self.frame, self.ctx.Theme
    local plain = type(data) == "string"
    local hint = not plain and data.kind == "hint"
    local player = not plain and not hint and (self.member or data.member or (self.options.kind == "player" or data.kind == "player") and data)
    local raid = not plain and not hint and tonumber(data.categoryID) == 114
    local roster = (not plain and not hint and not player) and (refreshedRoster or self:CollectRoster()) or nil
    local rosterCount = roster and #roster or 0
    local compact = roster ~= nil and ((raid and rosterCount > 1) or rosterCount > 5)
    local scale = frame:GetEffectiveScale()
    local ratio = UIParent:GetEffectiveScale() / scale
    local preferred = self.options.width or (plain and 300 or hint and 268 or player and 440
        or (compact and (rosterCount > 20 and (theme.tooltipRaidExpandedWidth or 880) or (theme.tooltipRaidWidth or 624)))
        or theme.tooltipGroupWidth + 40)
    local screenMax = math.max(120, UIParent:GetWidth() * ratio - 16)
    local maxWidth = screenMax
    if not (self.options and self.options.preferBelow) then
        local side, avail = self:SideBounds()
        if (side == "right" or side == "left" or side == "cursor") and avail then
            maxWidth = math.min(screenMax, math.max(MIN_OUTER_WIDTH, math.floor(avail)))
        elseif side == "overlay" then
            maxWidth = math.min(screenMax, math.max(MIN_OUTER_WIDTH, math.floor(screenMax * 0.55)))
        end
    end
    local width = math.min(preferred, maxWidth)
    local maximumHeight = math.min(theme.tooltipMaxHeight, math.max(80, UIParent:GetHeight() * ratio - 16))
    local offset = reset and 0 or self.scroll:GetVerticalScroll()
    self.width, self.offset, self.rowCount, self.controlCount, self.badgeCount = width - 32, 0, 0, 0, 0
    self.actionX, self.actionHeight = 0, 0
    if self.summaryBar then self.summaryBar:Hide() end
    self.canvas:SetWidth(self.width)
    local cols = 1
    if compact then
        if rosterCount > 20 and self.width >= 680 then cols = 3
        elseif self.width >= 360 then cols = 2 end
    end
    if plain then self:Row(data)
    elseif hint then self:Hint(data)
    elseif player then self:Player(player)
    else self:Listing(roster, compact, cols) end
    for index = self.rowCount + 1, #self.rows do
        self.rows[index].callback = nil
        self.rows[index].memberData = nil
        if self.rows[index].marks then UI.Members:ClearMarks(self.rows[index].marks) end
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

local function ListingDetails(host, data, opts)
    if opts and opts.details then return opts.details end
    if data.id and not data.isDelisted and (data.leaderName or opts and opts.source == "search") then
        local group = host:GetGroup()
        if group then return group:GetResultDetails(data.id) end
    end
end

function Tooltip:Show(host, anchor, data, opts)
    if not host:IsOpen() or not anchor or not anchor:IsVisible()
        or (host.overlays:HasModal() and not (opts and opts.allowModal)) then return false end
    data = clean(data)
    if type(data) ~= "table" and type(data) ~= "string" then return false end
    if not self.frame then self:Build(host) end
    if self.pinned and self.anchor ~= anchor then return false end
    local rev = type(data) == "table" and data.rev or nil
    local searchID = opts and opts.source == "search" and type(data) == "table" and data.id
    if self.anchor == anchor then
        if searchID and self.listingID == searchID and self.partyGUID == data.partyGUID then
            if self.dataRev == rev then return true end
            self.data, self.dataRev, self.hoverAnchor = data, rev, opts.hoverAnchor
            self.leader = Leader(data)
            local details = not data.isDelisted and ListingDetails(host, data, opts)
            self.details = details or self.details
            local roster
            if self.member and details then
                roster = self:CollectRoster()
                local previous = self.member
                self.member = nil
                for _, member in ipairs(roster) do
                    if SamePlayer(previous, member) then
                        self.member = member
                        break
                    end
                end
            end
            self:Layout(false, roster)
            return true
        elseif not searchID and not self.listingID and self.data == data and self.dataRev == rev then
            return true
        end
    end
    self:Hide(true)
    self.anchor, self.data, self.dataRev, self.options = anchor, data, rev, opts or {}
    self.hoverAnchor = self.options.hoverAnchor
    if searchID then self.listingID, self.partyGUID = searchID, data.partyGUID end
    if type(data) == "table" then
        self.leader = Leader(data)
        self.details = ListingDetails(host, data, opts) or {}
    end
    self.departureX, self.departureY = GetCursorPosition()
    self.originX, self.originY = self.departureX, self.departureY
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
