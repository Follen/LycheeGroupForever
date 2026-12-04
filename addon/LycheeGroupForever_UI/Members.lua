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
            local inset = isCircle and 0 or (theme.memberSquareBorderWidth or 0.5)
            border:SetDrawLayer(isCircle and "OVERLAY" or "ARTWORK", isCircle and 0 or -1)
            border:ClearAllPoints()
            if inset == 0 then
                border:SetAllPoints(slot.icon)
            else
                border:SetPoint("TOPLEFT", slot.icon, "TOPLEFT", -inset, inset)
                border:SetPoint("BOTTOMRIGHT", slot.icon, "BOTTOMRIGHT", inset, -inset)
            end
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
        slot.role:SetAlpha(occupied and 1 or .34)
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
    local crownGap = theme.memberCrownGap or 1
    local frame = CreateFrame("Frame", nil, parent)
    local baseWidth = size * 5 + gap * 4
    frame:SetSize(baseWidth, size + 1)
    frame.baseWidth = baseWidth
    frame.slots, frame.counts, frame.elementSlots = {}, {}, { root = frame }
    local slots, counts = frame.slots, frame.counts
    for index = 1, 5 do
        local icon = C.GameIcon(frame, size)
        icon:SetPoint("TOPLEFT", (index - 1) * (size + gap), 0)
        local role = C.Icon(frame, badgeSize)
        role:SetDrawLayer("OVERLAY", 2)
        local leader = C.Icon(frame, crownSize)
        leader:SetPoint("BOTTOM", icon, "TOP", 0, crownGap)
        leader:SetDrawLayer("OVERLAY", 1)
        leader:SetTexture(UI.productMedia("leader.tga"))
        leader:Hide()
        slots[index] = { icon = icon, role = role, leader = leader }
        frame.elementSlots["member:" .. index], frame.elementSlots["memberRole:" .. index] = icon, role
    end
    for index, role in ipairs(roles) do
        local icon = C.Icon(frame, theme.rosterCountIconSize)
        icon:SetPoint("LEFT", (index - 1) * theme.rosterCountStride, 0)
        UI:SetRoleIcon(icon, role)
        local label = C.Text(frame, "", "font14", "text")
        label:SetPoint("LEFT", icon, "RIGHT", theme.rosterCountGap, 0)
        counts[index] = { icon = icon, text = label, role = role }
        frame.elementSlots["countIcon:" .. role], frame.elementSlots["countText:" .. role] = icon, label
    end
    local totalText = C.Text(frame, "", "font14", "text", baseWidth)
    totalText:SetJustifyH("CENTER")
    totalText:SetPoint("CENTER", frame, "CENTER", 0, 0)
    totalText:Hide()
    local function ApplyRaidDisplay()
        local showTotal = frame.showTotal == true
        for _, item in ipairs(counts) do
            item.icon:SetShown(not showTotal)
            item.text:SetShown(not showTotal)
        end
        totalText:SetShown(showTotal)
    end
    local raidToggle = CreateFrame("Button", nil, frame)
    raidToggle:SetAllPoints(frame)
    raidToggle:RegisterForClicks("LeftButtonUp")
    raidToggle:SetScript("OnClick", function()
        if frame.isParty then return end
        frame.showTotal = not frame.showTotal
        ApplyRaidDisplay()
    end)
    raidToggle:Hide()
    frame.raidToggle, frame.totalText = raidToggle, totalText

    function frame:SetAvailableWidth(width)
        local prefScale = (A:GetSetting("memberIconScale") or 100) / 100
        local scale = prefScale
        if width and width > 0 and self.baseWidth * scale > width then
            scale = math.max(0.6, width / self.baseWidth)
        end
        if math.abs((self._scale or 1) - scale) > 0.005 then
            self._scale = scale
            self:SetScale(scale)
        end
    end

    function frame:Update(members, roleCounts, maximum, _, leaderKey, numMembers, toggleKey)
        members = members or none
        maximum = clean(maximum) or 5
        local party = maximum <= 5 and #members <= 5
        self.isParty = party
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
            local total = tonumber(clean(numMembers)) or (sum > 0 and sum) or (#members > 0 and #members)
            context:SetText(totalText, total and (tostring(total) .. " / " .. tostring(maximum)) or "—")
            raidToggle:Show()
            ApplyRaidDisplay()
            for _, slot in ipairs(slots) do
                slot.icon:Hide()
                slot.role:Hide()
                slot.leader:Hide()
                if slot.border then slot.border:Hide() end
            end
            return
        end
        raidToggle:Hide()
        totalText:Hide()
        for _, item in ipairs(counts) do
            item.icon:Hide()
            item.text:Hide()
        end
        local used, present = 0, self.present or {}
        self.present = present
        local wantBorder = A:GetSetting("memberClassBorder") == true
        local wantCrown = A:GetSetting("memberLeaderMark") == true
        local isCircle = A:GetSetting("memberIconShape") == "circle"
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
        for index, role in ipairs(roles) do
            for _ = 1, math.min(5 - used, math.max(0, capacity[index] - present[index])) do
                used = used + 1
                SetSlot(slots[used], nil, role, size, badgeSize, nil, theme, wantBorder, wantCrown, isCircle, context)
            end
        end
    end
    frame:Update()
    return frame
end

function UI:CreateRoster(...)
    return Members:CreateRoster(...)
end
