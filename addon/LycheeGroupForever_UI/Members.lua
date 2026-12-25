local A = _G.LycheeGroupForever
local UI = A.UI
local clean = A.Platform.Compat.CleanValue
local Cmp = UI.Components
local Members = {}
UI.Members = Members

local roles = { "TANK", "HEALER", "DAMAGER" }
local rank = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local capacity = { 1, 1, 3 }
local anonymous = { TANK = { role = "TANK" }, HEALER = { role = "HEALER" }, DAMAGER = { role = "DAMAGER" } }
local none = {}
local markOrder = { "bnet", "friend", "guild", "note", "lychee" }
local markTextures

local function GetMarkTextures()
    if not markTextures then
        markTextures = {
            bnet = A.UIMedia("battlenet-friend.tga"),
            friend = A.Media("friend.tga"),
            guild = A.Media("guild.tga"),
            lychee = A.Media("lychee-logo.tga"),
        }
    end
    return markTextures
end

local function ShowNote(icon)
    local text = icon:GetParent().noteReason
    if text and text ~= "" then UI:ShowHintTooltip(icon, UI:T("noteTag"), text) end
end

local function HideNote(icon)
    if UI.Tooltip:IsOwned(icon) then UI:HideTooltip(true) end
end

function Members:NoteIcon(parent, size)
    local icon = CreateFrame("Frame", nil, parent)
    icon:SetSize(size, size)
    local cover = icon:CreateTexture(nil, "ARTWORK")
    cover:SetColorTexture(1, 0.76, 0.35, 1)
    cover:SetPoint("TOPLEFT", 1, -1)
    cover:SetPoint("BOTTOMRIGHT", -1, 1)
    local spine = icon:CreateTexture(nil, "OVERLAY")
    spine:SetColorTexture(0.43, 0.25, 0.10, 1)
    spine:SetWidth(1)
    spine:SetPoint("TOPLEFT", 4, -1)
    spine:SetPoint("BOTTOMLEFT", 4, 1)
    for i = 1, 2 do
        local line = icon:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(0.43, 0.25, 0.10, 1)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", 6, -2 - i * 3)
        line:SetPoint("TOPRIGHT", -3, -2 - i * 3)
    end
    return icon
end

local function LayoutMarks(frame, bnet, friend, guild, hasNote, lychee)
    if not (bnet or friend or guild or hasNote or lychee) then
        if frame.markWidth > 0 or frame:IsShown() then Members:ClearMarks(frame) end
        return 0
    end
    local context = UI:GetContext()
    local C, theme = context.C, context.Theme
    local textures = GetMarkTextures()
    local size = frame.markSize or theme.memberMarkSize or 16
    local gap = 4
    local x, count = 0, 0
    for index = 1, #markOrder do
        local kind = markOrder[index]
        local active = (kind == "bnet" and bnet)
            or (kind == "friend" and friend)
            or (kind == "guild" and guild)
            or (kind == "note" and hasNote)
            or (kind == "lychee" and lychee)
        local item, itemW
        if active then
            if kind == "note" then
                item = frame.icons.note
                if not item then
                    item = Members:NoteIcon(frame, size)
                    if frame.groupMarks then
                        item:EnableMouseMotion(true)
                        if item.SetPropagateMouseMotion then item:SetPropagateMouseMotion(true) end
                        item:SetScript("OnEnter", ShowNote)
                        item:SetScript("OnLeave", HideNote)
                        if item.SetMouseClickEnabled then item:SetMouseClickEnabled(false) end
                        if item.SetPropagateMouseClicks then item:SetPropagateMouseClicks(true) end
                    end
                    frame.icons.note = item
                end
                itemW = size
            else
                item = frame.icons[kind]
                if not item then
                    item = C.Icon(frame, size)
                    item:SetTexture(textures[kind])
                    frame.icons[kind] = item
                end
                itemW = size
            end
            if item._lgfMarkX ~= x then
                item._lgfMarkX = x
                item:ClearAllPoints()
                item:SetPoint("LEFT", frame, "LEFT", x, 0)
            end
            item:Show()
            x = x + itemW + gap
            count = count + 1
        elseif frame.icons[kind] then
            frame.icons[kind]:Hide()
        end
    end
    local width = count > 0 and (x - gap) or 0
    frame.markWidth = width
    frame:SetSize(math.max(1, width), math.max(18, size))
    frame:SetShown(count > 0)
    return width
end

function Members:CreateMarks(parent)
    local context = UI:GetContext()
    local size = context.Theme.memberMarkSize or 16
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(1, math.max(18, size))
    frame:EnableMouse(false)
    frame.icons = {}
    frame.markSize = size
    frame.markWidth = 0
    frame:Hide()
    return frame
end

function Members:ClearMarks(frame)
    if not frame then return end
    for _, icon in pairs(frame.icons) do icon:Hide() end
    frame.markWidth, frame.noteReason = 0, nil
    frame:Hide()
end

function Members:BindGroupMarks(frame, record)
    if not frame or not record then
        self:ClearMarks(frame)
        return 0
    end
    local showRel = A:GetSetting("relations") ~= false
    local showNote = A:GetSetting("noteMarks") ~= false
    local bnet = showRel and (record.isBNetFriend == true or (record.numBNetFriends or 0) > 0)
    local friend = showRel and ((record.numCharFriends or 0) > 0 or record.isCharFriend == true or (record.isFriend == true and not bnet))
    local guild = showRel and (record.isGuildMate == true or (record.numGuildMates or 0) > 0)
    local hasNote = showNote and (record.noteType ~= nil or (type(record.noteReason) == "string" and record.noteReason ~= ""))
    frame.groupMarks, frame.noteReason = true, record.noteReason
    return LayoutMarks(frame, bnet, friend, guild, hasNote, false)
end

function Members:BindMemberMarks(frame, member)
    if not frame or not member then
        self:ClearMarks(frame)
        return 0
    end
    local showRel = A:GetSetting("relations") ~= false
    local showNote = A:GetSetting("noteMarks") ~= false
    local bnet = showRel and member.isBNetFriend == true
    local friend = showRel and (member.isCharFriend == true or (member.isFriend == true and not bnet))
    local guild = showRel and member.isGuildMate == true
    local hasNote = showNote and (member.noteType ~= nil or (type(member.noteReason) == "string" and member.noteReason ~= ""))
    return LayoutMarks(frame, bnet, friend, guild, hasNote, false)
end

function Members:Identity(member)
    return A.Platform.Identity.CanonicalKey(member.identity or member.nameKey or member.name)
end

function UI:MemberCounts(members)
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for _, member in ipairs(members or none) do
        local role = Cmp.GetRole(member)
        if role then counts[role] = counts[role] + 1 end
    end
    return counts
end

local function UpdateDecoration(slot, member, occupied, leaderKey, theme, wantBorder, wantCrown, isCircle, context)
    local border = slot.border
    local class = occupied and (clean(member.class) or clean(member.classFile))
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = class and colors and colors[class]
    local showBorder = occupied and wantBorder and color ~= nil
    if showBorder and not border then
        border = context.C.Icon(slot.icon:GetParent(), 1)
        slot.border = border
    end
    if border then
        if border._lgfCircle ~= isCircle then
            border._lgfCircle = isCircle
            border:SetTexture(UI:GetMemberBorderPath(context, isCircle))
            border:SetDrawLayer("OVERLAY", 0)
            border:ClearAllPoints()
            border:SetAllPoints(slot.icon)
        end
        if showBorder and border._lgfClass ~= class then
            border._lgfClass = class
            border:SetVertexColor(color.r, color.g, color.b, 1)
        end
        border:SetShown(showBorder == true)
    end
    local leader = occupied and wantCrown
        and (member.isLeader == true or (leaderKey ~= nil and leaderKey == member.nameKey))
    slot.leader:SetShown(leader == true)
end

local function HideSlot(slot)
    slot.icon:Hide()
    slot.role:Hide()
    slot.leader:Hide()
    if slot.border then slot.border:Hide() end
end

local function SetSlot(slot, member, role, size, badgeSize, leaderKey, theme, wantBorder, wantCrown, isCircle, context)
    local occupied = member ~= nil
    if slot.occupied ~= occupied then
        slot.occupied = occupied
        slot.role:ClearAllPoints()
        if occupied then
            slot.role:SetSize(badgeSize, badgeSize)
            slot.role:SetPoint("BOTTOMRIGHT", slot.icon, "BOTTOMRIGHT", 1, -1)
        else
            slot.role:SetSize(size, size)
            slot.role:SetPoint("CENTER", slot.icon, "CENTER", 0, 0)
        end
        slot.role:SetDesaturated(not occupied)
    end
    local alpha = occupied and 1 or role == "DAMAGER" and .70 or .54
    if slot.roleAlpha ~= alpha then
        slot.roleAlpha = alpha
        slot.role:SetAlpha(alpha)
    end
    if occupied then UI:SetMemberIcon(slot.icon, member) end
    slot.icon:SetShown(occupied)
    local showRole = role and UI:SetRoleIcon(slot.role, role)
    slot.role:SetShown(showRole == true)
    UpdateDecoration(slot, member, occupied, leaderKey, theme, wantBorder, wantCrown, isCircle, context)
end

function Members:CreateRoster(parent, size, gap)
    local context = UI:GetContext()
    local C, theme = context.C, context.Theme
    size = context:ResolveValue(size or "rosterSize")
    gap = context:ResolveValue(gap or "rosterGap")
    local badgeSize = math.max(theme.rosterRoleSize, math.floor(size * 0.46 + 0.5))
    local crownSize = theme.memberCrownSize or 14
    local crownGap = -4
    local frame = CreateFrame("Frame", nil, parent)
    local baseWidth = size * 5 + gap * 4
    frame:SetSize(baseWidth, 52)
    frame.baseWidth = baseWidth
    local content = CreateFrame("Frame", nil, frame)
    content:SetSize(baseWidth, size + crownSize + crownGap + 1)
    content:SetPoint("CENTER", frame, "CENTER", 0, 0)
    frame.content = content
    frame.slots, frame.counts, frame.elementSlots = {}, {}, { root = frame }
    local slots, counts = frame.slots, frame.counts
    for index = 1, 5 do
        local icon = C.GameIcon(content, size)
        icon:SetPoint("BOTTOMLEFT", (index - 1) * (size + gap), 1)
        local role = C.Icon(content, badgeSize)
        role:SetDrawLayer("OVERLAY", 2)
        local leader = C.Icon(content, crownSize)
        leader:SetPoint("BOTTOM", icon, "TOP", 0, crownGap)
        leader:SetDrawLayer("OVERLAY", 1)
        leader:SetTexture(UI.productMedia("leader.tga"))
        leader:Hide()
        slots[index] = { icon = icon, role = role, leader = leader }
        frame.elementSlots["member:" .. index], frame.elementSlots["memberRole:" .. index] = icon, role
    end
    for index, role in ipairs(roles) do
        local icon = C.Icon(content, theme.rosterCountIconSize)
        icon:SetPoint("LEFT", (index - 1) * theme.rosterCountStride, 0)
        UI:SetRoleIcon(icon, role)
        local label = C.Text(content, "", "font14", "text")
        label:SetPoint("LEFT", icon, "RIGHT", theme.rosterCountGap, 0)
        counts[index] = { icon = icon, text = label, role = role }
        frame.elementSlots["countIcon:" .. role], frame.elementSlots["countText:" .. role] = icon, label
    end
    local totalText = C.Text(content, "", "font14", "text", baseWidth)
    totalText:SetJustifyH("CENTER")
    totalText:SetPoint("CENTER", content, "CENTER", 0, 0)
    totalText:Hide()
    local function ApplyRaidDisplay()
        local showTotal = frame.showTotal == true
        for _, item in ipairs(counts) do
            item.icon:SetShown(not showTotal)
            item.text:SetShown(not showTotal)
        end
        totalText:SetShown(showTotal)
    end
    local raidToggle = CreateFrame("Button", nil, content)
    raidToggle:SetAllPoints(content)
    raidToggle:RegisterForClicks("LeftButtonUp")
    raidToggle:SetScript("OnClick", function()
        if frame.isParty then return end
        frame.showTotal = not frame.showTotal
        ApplyRaidDisplay()
    end)
    raidToggle:Hide()
    frame.raidToggle, frame.totalText = raidToggle, totalText

    local function ApplyScale()
        local width = frame._availWidth
        local wantScale = frame.isParty ~= false and ((A:GetSetting("memberIconScale") or 100) / 100) or 1
        local scale = math.min(wantScale, 51 / (size + crownSize + crownGap + 1))
        if width and width > 0 and frame.baseWidth * scale > width then
            scale = math.max(0.6, width / frame.baseWidth)
        end
        if math.abs((frame._scale or 1) - scale) > 0.005 then
            frame._scale = scale
            content:SetScale(scale)
            local scaledCrown = math.min(crownSize, 15 / scale)
            local scaledGap = crownGap
            for _, slot in ipairs(slots) do
                slot.leader:SetSize(scaledCrown, scaledCrown)
                slot.leader:ClearAllPoints()
                slot.leader:SetPoint("BOTTOM", slot.icon, "TOP", 0, scaledGap)
            end
        end
    end

    function frame:SetAvailableWidth(width)
        if width and width > 0 and self._availWidth ~= width then
            self._availWidth = width
            self:SetWidth(width)
        end
        ApplyScale()
    end

    function frame:Update(members, roleCounts, maximum, _, leaderKey, numMembers, toggleKey)
        members = members or none
        local rawMaximum = clean(maximum)
        local knownMax = type(rawMaximum) == "number" and rawMaximum > 0 and rawMaximum or nil
        local countMembers = tonumber(clean(numMembers))
        local party = (knownMax == nil or knownMax <= 5) and #members <= 5 and (countMembers == nil or countMembers <= 5)
        self.isParty = party
        ApplyScale()
        if toggleKey ~= self._toggleKey then
            self._toggleKey = toggleKey
            self.showTotal = false
        end
        if not party then
            roleCounts = roleCounts or (#members > 0 and UI:MemberCounts(members))
            local sum = 0
            for _, item in ipairs(counts) do
                local v = roleCounts and clean(roleCounts[item.role])
                context:SetText(item.text, v or "—")
                if type(v) == "number" then sum = sum + v end
            end
            local total = countMembers or (sum > 0 and sum) or (#members > 0 and #members)
            if self.total ~= total or self.maximum ~= knownMax then
                self.total, self.maximum = total, knownMax
                local label = total and tostring(total) or "—"
                if total and knownMax then label = label .. " / " .. knownMax end
                context:SetText(totalText, label)
            end
            raidToggle:Show()
            ApplyRaidDisplay()
            for _, slot in ipairs(slots) do HideSlot(slot) end
            return
        end
        raidToggle:Hide()
        totalText:Hide()
        for _, item in ipairs(counts) do
            item.icon:Hide()
            item.text:Hide()
        end
        local wantBorder = A:GetSetting("memberClassBorder") == true
        local wantCrown = A:GetSetting("memberLeaderMark") == true
        local isCircle = A:GetSetting("memberIconShape") == "circle"
        local used, present = 0, self.present or {}
        self.present = present
        for bucket = 1, 4 do
            local count, role = 0, roles[bucket]
            for _, member in ipairs(members) do
                if (rank[Cmp.GetRole(member)] or 4) == bucket then
                    count, used = count + 1, used + 1
                    SetSlot(slots[used], member, role, size, badgeSize, leaderKey, theme, wantBorder, wantCrown, isCircle, context)
                end
            end
            present[bucket] = count
        end
        if #members == 0 and roleCounts then
            for index, role in ipairs(roles) do
                local count = math.min(5 - used, tonumber(clean(roleCounts[role])) or 0)
                for _ = 1, count do
                    used = used + 1
                    SetSlot(slots[used], anonymous[role], role, size, badgeSize, leaderKey, theme, wantBorder, wantCrown, isCircle, context)
                end
                present[index] = count
            end
        end
        if rawMaximum == nil or knownMax == 5 then
            for index, role in ipairs(roles) do
                for _ = 1, math.min(5 - used, math.max(0, capacity[index] - present[index])) do
                    used = used + 1
                    SetSlot(slots[used], nil, role, size, badgeSize, nil, theme, wantBorder, wantCrown, isCircle, context)
                end
            end
        end
        for index = used + 1, 5 do HideSlot(slots[index]) end
    end
    frame:Update()
    return frame
end

function UI:CreateRoster(...)
    return Members:CreateRoster(...)
end
