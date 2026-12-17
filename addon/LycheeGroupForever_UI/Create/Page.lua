local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local E, Roster = A.Events, A.Platform.Roster
local roles = { { "tank", "TANK" }, { "healer", "HEALER" }, { "dps", "DAMAGER" } }
local RAIL_WIDTH = 288
local RAIL_GAP = 16
local ROLE_CARD_HEIGHT = 94

local function CopyArray(source)
    local copy = {}
    for index, value in ipairs(source or {}) do copy[index] = value end
    return copy
end

local function RoleTokenToTable(token)
    return {
        tank = token == "TANK",
        healer = token == "HEALER",
        dps = token == "DAMAGER",
    }
end

local function PickSingleRole(source, canTank, canHealer, canDPS)
    if type(source) == "table" then
        if canTank and source.tank == true then return "TANK" end
        if canHealer and source.healer == true then return "HEALER" end
        if canDPS and source.dps == true then return "DAMAGER" end
    end
    if canDPS then return "DAMAGER" end
    if canHealer then return "HEALER" end
    if canTank then return "TANK" end
    return "DAMAGER"
end

local function Label(ctx, parent, text, size, color)
    local label = ctx.C.Text(parent, text, size, color)
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
end

UI.Pages.create = function(host, container, ctx)
    local C, theme = ctx.C, ctx.Theme
    local page = { rosterByKey = {} }

    local main = CreateFrame("Frame", nil, container)
    main:SetPoint("TOPLEFT")
    main:SetPoint("BOTTOMRIGHT", -(RAIL_WIDTH + RAIL_GAP), 0)
    C.Panel(main, "surfaceLow", 24)

    local rail = CreateFrame("Frame", nil, container)
    rail:SetWidth(RAIL_WIDTH)
    rail:SetPoint("TOPRIGHT")
    rail:SetPoint("BOTTOMRIGHT")

    local picker
    local presets = UI:NewPresetsDrawer(rail, ctx, function() return page:Payload() end,
        function(preset) page:ApplyPreset(preset) end, function() page:LayoutRail() end)

    local roleSection = CreateFrame("Frame", nil, rail)
    roleSection:SetPoint("TOPLEFT", presets.frame, "BOTTOMLEFT", 0, -RAIL_GAP)
    roleSection:SetPoint("TOPRIGHT", presets.frame, "BOTTOMRIGHT", 0, -RAIL_GAP)
    roleSection:SetHeight(ROLE_CARD_HEIGHT)
    C.Panel(roleSection, "surfaceLow", 24)
    local roleLabel = Label(ctx, roleSection, UI:T("yourRole"), "font16", "text")
    roleLabel:SetPoint("TOPLEFT", 20, -14)
    local roleTrack = CreateFrame("Frame", nil, roleSection)
    roleTrack:SetPoint("TOPLEFT", 16, -42)
    roleTrack:SetSize(RAIL_WIDTH - 32, 36)
    C.Panel(roleTrack, "surfaceContainer", 10)
    local roleButtons = {}
    for index, def in ipairs(roles) do
        local key, roleToken = def[1], def[2]
        local button = C.Button(roleTrack, UI:T(key), 80, function()
            page:ToggleRole(key, roleToken)
        end, { variant = "compact", height = 28, radius = 7 })
        button:SetPoint("LEFT", 4 + (index - 1) * 84, 0)
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER", 10, 0)
        local icon = C.Icon(button, 16)
        icon:SetPoint("RIGHT", button.label, "LEFT", -5, 0)
        UI:SetRoleIcon(icon, roleToken)
        button.roleIcon = icon
        roleButtons[key] = button
    end
    page.roleSection = roleSection
    page.roleButtons = roleButtons

    local rosterCard = CreateFrame("Frame", nil, rail)
    rosterCard:SetPoint("TOPLEFT", roleSection, "BOTTOMLEFT", 0, -RAIL_GAP)
    rosterCard:SetPoint("BOTTOMRIGHT")
    C.Panel(rosterCard, "surfaceLow", 24)
    local rosterTitle = Label(ctx, rosterCard, UI:T("yourGroup"), "font18", "text")
    rosterTitle:SetPoint("TOPLEFT", 20, -20)
    local rosterCount = Label(ctx, rosterCard, "", "font14", "muted")
    rosterCount:SetPoint("LEFT", rosterTitle, "RIGHT", 10, 0)
    local rolePollBtn = C.Button(rosterCard, UI:T("rolePoll"), 84, function()
        if page.group.isSandbox then return end
        if A.Platform.Compat.InitiateRolePoll then A.Platform.Compat.InitiateRolePoll() end
    end, { variant = "tonal", height = 28, radius = 8, fontSize = "font12" })
    rolePollBtn:SetPoint("TOPRIGHT", -16, -16)
    rolePollBtn:Hide()
    page.rolePollButton = rolePollBtn
    local warnBox = CreateFrame("Frame", nil, rosterCard)
    warnBox:SetPoint("TOPLEFT", 12, -50)
    warnBox:SetPoint("TOPRIGHT", -12, -50)
    warnBox:SetHeight(32)
    C.Panel(warnBox, { 0.94, 0.65, 0.24, 0.10 }, 8)
    local rosterRoleWarn = Label(ctx, warnBox, "", "font12", "warning")
    rosterRoleWarn:SetPoint("LEFT", 8, 0)
    rosterRoleWarn:SetPoint("RIGHT", -8, 0)
    rosterRoleWarn:Hide()
    page.rosterRoleWarn = rosterRoleWarn
    local raidStrip = UI.Members:CreateRoster(rosterCard, 22, 5)
    raidStrip:SetHeight(34)
    raidStrip:SetPoint("TOPLEFT", 20, -52)
    raidStrip:Hide()
    local rosterList = C.List(rosterCard, RAIL_WIDTH - 24, 240, 56, function() end)
    rosterList:SetPoint("TOPLEFT", 12, -52)
    rosterList:SetGutter(10)
    rosterList:SetStyle({ selectionFill = false, selectionMark = false, alternateRows = false, radius = 8 })
    rosterList:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.avatar = C.GameIcon(row, 28)
        row.avatar:SetPoint("LEFT", 10, 0)
        row.crown = C.Icon(row, 14)
        row.crown:SetTexture(A.Media("leader.tga"))
        row.crown:SetPoint("BOTTOM", row.avatar, "TOP", 0, -3)
        row.crown:Hide()
        row.nameText = Label(ctx, row, "", "font14", "text")
        row.nameText:SetPoint("TOPLEFT", 48, -10)
        row.subText = Label(ctx, row, "", "font12", "muted")
        row.subText:SetPoint("BOTTOMLEFT", 48, 10)
        row.roleBtn = CreateFrame("Button", nil, row)
        row.roleBtn:SetSize(32, 30)
        row.roleBtn:SetPoint("RIGHT", -10, 0)
        row.roleBtn:RegisterForClicks("LeftButtonUp")
        row.roleBtn:SetScript("OnClick", function(button)
            page:OpenMemberRoleMenu(button, row.key)
        end)
        row.roleIcon = C.Icon(row.roleBtn, 18)
        row.roleIcon:SetPoint("CENTER")
        row.roleIcon:Hide()
        row.unsetText = Label(ctx, row.roleBtn, UI:T("roleUnset"), "font12", "warning")
        row.unsetBg = C.Panel(row.roleBtn, { 0.94, 0.65, 0.24, 0.14 }, 8)
        row.unsetText:SetPoint("CENTER")
        row.unsetText:Hide()
    end)

    local function RenderRosterMember(row, key)
        local member = page.rosterByKey[key]
        if not member then return end
        UI:SetMemberIcon(row.avatar, member)
        row.crown:SetShown(member.isLeader == true and A:GetSetting("memberLeaderMark") == true)
        ctx:SetText(row.nameText, member.name or key)
        local r, g, b = UI:ClassColor(member.class)
        row.nameText:SetTextColor(r, g, b, 1)
        local spec = UI:SpecName(member)
        local sub = spec or (member.level and member.level > 0 and UI:T("levelValue", member.level)) or ""
        if member.isLeader and page.rosterIsGrouped then
            sub = sub ~= "" and (UI:T("leaderTag") .. " · " .. sub) or UI:T("leaderTag")
        end
        ctx:SetText(row.subText, sub)
        local role
        if member.isSelf and not page.rosterIsGrouped then
            role = page.soloRole or page:GetSoloRole()
        else
            local assigned = member.role or member.assignedRole
            if assigned == "TANK" or assigned == "HEALER" or assigned == "DAMAGER" then
                role = assigned
            end
        end
        local showUnset = page.rosterIsGrouped and not role
        row.unsetBg:SetShown(showUnset)
        row.unsetText:SetShown(showUnset)
        row.roleToken = role
        row.roleIcon:SetShown(role ~= nil)
        if role then UI:SetRoleIcon(row.roleIcon, role) end
        if showUnset then ctx:SetText(row.unsetText, UI:T("roleUnset")) end
        local roleWidth = showUnset and math.ceil(row.unsetText:GetStringWidth()) + 20 or 32
        if row.roleWidth ~= roleWidth then
            row.roleWidth = roleWidth
            row.roleBtn:SetWidth(roleWidth)
        end
        local edge = role and row.roleIcon or row.roleBtn
        if row.roleEdge ~= edge then
            row.roleEdge = edge
            row.nameText:SetPoint("RIGHT", edge, "LEFT", -10, 0)
            row.subText:SetPoint("RIGHT", edge, "LEFT", -10, 0)
        end
        local sandbox = page.group and page.group.isSandbox == true
        local editable = not sandbox and (member.isSelf or (page.rosterIsGrouped and page.canManageRoles == true))
        row.roleBtn:EnableMouse(editable)
    end
    page.rosterList = rosterList

    local form = CreateFrame("Frame", nil, main)
    form:SetAllPoints()

    local formTitle = Label(ctx, form, UI:T("create"), "font24", "text")
    formTitle:SetPoint("TOPLEFT", 24, -24)

    local banner = CreateFrame("Frame", nil, form)
    banner:SetPoint("TOPLEFT", 24, -68)
    banner:SetPoint("TOPRIGHT", -24, -68)
    banner:SetHeight(36)
    C.Panel(banner, { 0.94, 0.65, 0.24, 0.12 }, 10)
    local leaderStatus = Label(ctx, banner, "", "font13", "muted")
    leaderStatus:SetPoint("LEFT", 10, 0)
    leaderStatus:SetPoint("RIGHT", -10, 0)
    banner:Hide()
    local mode = C.Segmented(form, 240, {
        { "recruit", UI:T("listTeam") }, { "self", UI:T("listSelf") },
    }, function(value)
        if not page.editing and not page.group:IsListingPending() then
            if value == "self" and not page.rosterIsGrouped then page.draft.mode = "self"
            elseif value == "recruit" and page.rosterIsGrouped then page.draft.mode = "recruit" end
        end
        page:SyncSubmitLabel()
    end, { height = 38 })
    local uiMedia = A.UIMedia or A.Media
    local modeIcons = { uiMedia and uiMedia("intent-team.tga"), uiMedia and uiMedia("intent-solo.tga") }
    for index, button in ipairs(mode.buttons or {}) do
        if button.label then
            button.label:ClearAllPoints()
            button.label:SetPoint("CENTER", 10, 0)
            button.label:SetWidth(0)
            if button.label.SetJustifyH then button.label:SetJustifyH("CENTER") end
            local icon = C.Icon(button, 16)
            if modeIcons[index] then icon:SetTexture(modeIcons[index]) end
            icon:SetPoint("RIGHT", button.label, "LEFT", -5, 0)
            button.icon = icon
        end
    end
    mode:SetPoint("TOPRIGHT", -24, -16)
    page.mode = mode

    local fields = CreateFrame("Frame", nil, form)
    fields:SetPoint("TOPLEFT", 24, -76)
    fields:SetPoint("BOTTOMRIGHT", -24, 76)

    local activityLabel = Label(ctx, fields, UI:T("activity"), "font14", "muted")
    activityLabel:SetPoint("TOPLEFT", 0, 0)
    local activity = C.ChoiceTrigger(fields, 340, function(button)
        if not picker then
            picker = UI:NewActivityPicker(host, ctx, function(category, ids)
                page.draft.categoryID, page.draft.activityIDs = category, ids
                page.message = nil
                page:AcquireComment()
                page:SyncForm()
            end, true)
        end
        local selected = {}
        for _, id in ipairs(page.draft.activityIDs) do selected[id] = true end
        picker:Open(button, page.draft.categoryID, selected)
    end)
    activity:SetHeight(52)
    activity:SetRadius(8)
    activity:SetSurfaceColors("field", "surfaceHighest", "secondaryContainer")
    activity.label:Hide()
    activity:SetPoint("TOPLEFT", 0, -24)
    activity:SetPoint("TOPRIGHT", 0, -24)
    local pickerIcon = C.GameIcon(activity, 32)
    pickerIcon:SetPoint("LEFT", 12, 0)
    local pickerName = Label(ctx, activity, UI:PageText("chooseActivity"), "font14", "text")
    pickerName:SetPoint("TOPLEFT", 54, -8)
    pickerName:SetPoint("RIGHT", -36, 0)
    local pickerMeta = Label(ctx, activity, "", "font12", "muted")
    pickerMeta:SetPoint("BOTTOMLEFT", 54, 8)
    pickerMeta:SetPoint("RIGHT", -36, 0)

    local descriptionLabel = Label(ctx, fields, UI:T("titleAndComment"), "font14", "muted")
    descriptionLabel:SetPoint("TOPLEFT", 0, -92)
    local description = C.Field(fields, 340, 104)
    description:SetPoint("TOPLEFT", 0, -116)
    description:SetPoint("TOPRIGHT", 0, -116)
    description:EnableMouse(true)
    description:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not page.active or page.readOnly then return end
        if page.group and page.group.isSandbox then return end
        if not page.comment then page:AcquireComment() end
        if page.comment and not UI.Native:IsAuthenticated(page.draft.categoryID) then UI.Native:ShowAuthenticatorPopup() end
    end)
    local unavailable = Label(ctx, description, "", "font14", "muted")
    unavailable:SetPoint("TOPLEFT", 12, -12)
    unavailable:SetPoint("TOPRIGHT", -12, -12)
    unavailable:SetWordWrap(true)
    unavailable:SetMaxLines(3)
    local count = Label(ctx, fields, "", "font12", "muted")
    count:SetPoint("TOPRIGHT", 0, -230)
    mode.buttons[1]:HookScript("OnEnter", function(button)
        if not page.rosterIsGrouped then UI:ShowHintTooltip(button, UI:T("listTeam"), UI:T("soloOnly")) end
    end)
    mode.buttons[1]:HookScript("OnLeave", function() UI:HideTooltip(true) end)
    mode.buttons[2]:HookScript("OnEnter", function(button)
        if page.rosterIsGrouped then UI:ShowHintTooltip(button, UI:T("listSelf"), UI:T("partyOnly")) end
    end)
    mode.buttons[2]:HookScript("OnLeave", function() UI:HideTooltip(true) end)
    unavailable:Hide()

    local submit = C.Button(form, UI:T("publishSolo"), 146, function() page:Submit() end,
        { variant = "tonal", height = 40 })
    submit:SetPoint("BOTTOMRIGHT", -24, 24)
    page.submitButton = submit
    local cancel = C.Button(form, UI:T("cancel"), 96, function() page:CancelEdit() end,
        { variant = "tonal", height = 40 })
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)
    local notice = Label(ctx, form, "", "font14", "muted")
    notice:SetPoint("LEFT", form, "BOTTOMLEFT", 24, 44)
    notice:SetPoint("RIGHT", cancel, "LEFT", -12, 0)

    local summary = CreateFrame("Frame", nil, main)
    summary:SetAllPoints()
    local listingIcon = C.GameIcon(summary, 44)
    listingIcon:SetPoint("TOPLEFT", 24, -24)
    local statusBadge = CreateFrame("Frame", nil, summary)
    statusBadge:SetHeight(24)
    statusBadge:SetPoint("TOPLEFT", 80, -20)
    C.Panel(statusBadge, { 0.19, 0.76, 0.45, 0.16 }, 8)
    local statusLabel = Label(ctx, statusBadge, "", "font14", "good")
    statusLabel:SetPoint("CENTER")
    local listingMeta = Label(ctx, summary, "", "font14", "muted")
    listingMeta:SetPoint("LEFT", statusBadge, "RIGHT", 10, 0)
    local listingTitle = Label(ctx, summary, "", "font18", "text")
    listingTitle:SetPoint("TOPLEFT", 80, -48)
    local unlist = C.Button(summary, UI:T("delist"), 116, function() page:Unlist() end,
        { variant = "tonal", height = 40 })
    unlist:SetSurfaceColors({ 0.6, 0.15, 0.2, 0.26 }, "secondaryContainer")
    unlist:SetPoint("TOPRIGHT", -24, -24)
    local edit = C.Button(summary, UI:T("edit"), 88, function() page:Edit() end,
        { variant = "tonal", height = 40 })
    edit:SetPoint("RIGHT", unlist, "LEFT", -8, 0)
    listingMeta:SetPoint("RIGHT", edit, "LEFT", -12, 0)
    listingTitle:SetPoint("RIGHT", edit, "LEFT", -12, 0)

    local incomingTitle = Label(ctx, summary, UI:T("incoming"), "font16", "text")
    incomingTitle:SetPoint("TOPLEFT", 24, -84)
    page.roleFilter = {}
    local roleFilter = CreateFrame("Frame", nil, summary)
    roleFilter:SetSize(224, 36)
    C.Panel(roleFilter, "surfaceContainer", 8)
    roleFilter.buttons = {}
    local filterRoleEntries = {
        { false, UI:T("allRoles") },
        { "TANK", nil },
        { "HEALER", nil },
        { "DAMAGER", nil },
    }
    local function SyncRoleFilter()
        local anySelected = type(page.roleFilter) == "table" and next(page.roleFilter) ~= nil
        for _, button in ipairs(roleFilter.buttons) do
            if button.value then
                button:SetActive(anySelected and page.roleFilter[button.value] == true)
            else
                button:SetActive(not anySelected)
            end
        end
    end
    for index, entry in ipairs(filterRoleEntries) do
        local token, label = entry[1], entry[2]
        local button = C.Button(roleFilter, label or "", token and 47 or 63, function()
            if not token then
                page.roleFilter = {}
            else
                if type(page.roleFilter) ~= "table" then page.roleFilter = {} end
                page.roleFilter[token] = not page.roleFilter[token] or nil
            end
            SyncRoleFilter()
            page:SyncWhispers()
        end, { variant = "compact", height = 28, radius = 6, selectionFill = true })
        button.value = token
        button:SetPoint("LEFT", token and 20 + (index - 1) * 51 or 4, 0)
        if token then
            if button.label then button.label:Hide() end
            local icon = C.Icon(button, 18)
            UI:SetRoleIcon(icon, token)
            icon:SetPoint("CENTER")
            button.icon = icon
        elseif button.label then
            button.label:SetWidth(60)
            if button.label.SetJustifyH then button.label:SetJustifyH("CENTER") end
        end
        roleFilter.buttons[index] = button
    end
    roleFilter:SetPoint("TOPRIGHT", -24, -76)
    SyncRoleFilter()
    local whispersView

    local summaryNotice = Label(ctx, summary, "", "font14", "muted")
    summaryNotice:SetPoint("BOTTOMLEFT", 24, 16)
    summaryNotice:SetPoint("BOTTOMRIGHT", -24, 16)
    summary:Hide()

    function page:LayoutRail()
        if not self.height then return end
        local rosterHeight = math.max(96, self.height - presets:GetHeight() - ROLE_CARD_HEIGHT - RAIL_GAP * 2)
        local warnOffset = rosterRoleWarn:IsShown() and 36 or 0
        raidStrip:ClearAllPoints()
        raidStrip:SetPoint("TOPLEFT", 20, -(52 + warnOffset))
        local listTop = (raidStrip:IsShown() and 86 or 52) + warnOffset
        rosterList:ClearAllPoints()
        rosterList:SetPoint("TOPLEFT", 12, -listTop)
        rosterList:SetViewport(math.max(56, rosterHeight - listTop - 16))
    end

    function page:GetSoloRole()
        local soloRoles, canTank, canHealer, canDPS
        if UI.ResolveSoloRoles then
            soloRoles, canTank, canHealer, canDPS = UI:ResolveSoloRoles(self.group)
        else
            local native = self.group and self.group.GetRoles and self.group:GetRoles() or nil
            soloRoles, canTank, canHealer, canDPS = native, true, true, true
        end
        return PickSingleRole(soloRoles, canTank, canHealer, canDPS), canTank, canHealer, canDPS
    end

    function page:GetSelfGroupRole()
        for _, member in ipairs(self.roster:Get() or {}) do
            if member.isSelf then
                local role = member.role or member.assignedRole
                if role == "TANK" or role == "HEALER" or role == "DAMAGER" then return role end
                return nil
            end
        end
        local role = type(UnitGroupRolesAssigned) == "function"
            and A.Platform.Compat.CleanValue(UnitGroupRolesAssigned("player")) or nil
        if role == "TANK" or role == "HEALER" or role == "DAMAGER" then return role end
    end

    function page:SyncRoles()
        local grouped = self.rosterIsGrouped == true
        local soloRole, canTank, canHealer, canDPS = self:GetSoloRole()
        self.soloRole = soloRole
        local avail = { tank = canTank, healer = canHealer, dps = canDPS }
        local activeRole = soloRole
        if grouped then activeRole = self:GetSelfGroupRole() end
        local pending = self.group and self.group:IsListingPending() == true
        local sandbox = self.group and self.group.isSandbox == true
        for _, def in ipairs(roles) do
            local key, roleToken = def[1], def[2]
            local button = roleButtons[key]
            local can = avail[key] == true
            local active = can and activeRole == roleToken
            button:SetEnabled(can and not pending and (not grouped or not sandbox))
            button:SetActive(active)
            button:SetPrimary(active)
            button:SetAlpha(can and 1 or 0.35)
            button.roleIcon:SetAlpha(active and 1 or 0.85)
            if button.roleIcon.SetBlendMode then button.roleIcon:SetBlendMode(active and "ADD" or "BLEND") end
            if button.roleIcon.SetDesaturated then button.roleIcon:SetDesaturated(not can) end
        end
    end

    function page:ToggleRole(key, roleToken)
        if self.group and self.group:IsListingPending() then return end
        local soloRole, canTank, canHealer, canDPS = self:GetSoloRole()
        local avail = { tank = canTank, healer = canHealer, dps = canDPS }
        if not avail[key] then return end
        if self.rosterIsGrouped then
            if self.group and self.group.isSandbox then return end
            if A.Platform.Compat.SetPlayerRole then A.Platform.Compat.SetPlayerRole(roleToken) end
            self:SyncRoles()
            return
        end
        if soloRole == roleToken then
            if self.soloRole ~= roleToken then
                self:SyncRoles()
                self:SyncRoster()
            end
            return
        end
        local nextRoles = RoleTokenToTable(roleToken)
        if UI.SaveSoloRoles then
            UI:SaveSoloRoles(self.group, nextRoles)
        elseif self.group and self.group.SetRoles then
            self.group:SetRoles(nextRoles)
        end
        self:SyncRoles()
        self:SyncRoster()
    end

    function page:SyncSubmitLabel()
        local locked = self.readOnly or self.editing or self.group:IsListingPending()
        if not locked then
            self.draft.mode = self.rosterIsGrouped and "recruit" or "self"
        end
        mode:SetValue(self.draft.mode)
        mode.buttons[1]:SetEnabled(not locked and self.rosterIsGrouped == true)
        mode.buttons[2]:SetEnabled(not locked and not self.rosterIsGrouped)
        local key = self.editing and "update" or (self.draft.mode == "self" and "publishSolo" or "publish")
        mode.buttons[1]:SetAlpha(self.rosterIsGrouped and 1 or 0.35)
        mode.buttons[2]:SetAlpha(self.rosterIsGrouped and 0.35 or 1)
        ctx:SetText(submit.label, UI:T(self.readOnly and "leaderOnly" or key))
    end

    function page:OpenMemberRoleMenu(anchor, key)
        if not ctx.OpenMenu then return end
        local member = self.rosterByKey and self.rosterByKey[key]
        if not member then return end
        if self.group and self.group.isSandbox then return end
        if not member.isSelf and not (self.rosterIsGrouped and self.canManageRoles) then return end
        local menu = {}
        if member.isSelf then
            local _, canTank, canHealer, canDPS = self:GetSoloRole()
            local avail = { tank = canTank, healer = canHealer, dps = canDPS }
            for _, def in ipairs(roles) do
                menu[#menu + 1] = { value = def[2], label = UI:T(def[1]), disabled = not avail[def[1]] }
            end
            ctx:OpenMenu(anchor, menu, function(roleToken)
                for _, def in ipairs(roles) do
                    if def[2] == roleToken then
                        self:ToggleRole(def[1], def[2])
                        return
                    end
                end
            end)
            return
        end
        if not member.unit then return end
        for _, def in ipairs(roles) do
            menu[#menu + 1] = { value = def[2], label = UI:T(def[1]) }
        end
        ctx:OpenMenu(anchor, menu, function(roleToken)
            if not self.rosterIsGrouped or not self.canManageRoles then return end
            if member.guid then
                if A.Platform.Compat.CleanValue(UnitGUID(member.unit)) ~= member.guid then return end
            else
                local identity = A.Platform.Identity
                if not member.nameKey or identity.CanonicalKey(identity.FromUnit(member.unit)) ~= member.nameKey then return end
            end
            A.Platform.Compat.SetUnitRole(member.unit, roleToken)
            self:SyncRoles()
        end)
    end

    function page:Payload()
        local data = self.draft
        return {
            categoryID = data.categoryID, activityIDs = CopyArray(data.activityIDs),
            roles = not self.rosterIsGrouped and RoleTokenToTable(self:GetSoloRole()) or nil,
            mode = data.mode, lycheeBeacon = data.mode == "recruit",
        }
    end

    function page:ResetDraft()
        local categories = self.group:GetCategories()
        local defaultActs = self.group.isSandbox and self.group.GetSandboxActivities
            and CopyArray(self.group:GetSandboxActivities()) or {}
        self.draft = {
            mode = self.rosterIsGrouped and "recruit" or "self", categoryID = categories[1] and categories[1].id or 2, activityIDs = defaultActs,
        }
        self.resetComment = true
    end

    function page:AcquireComment()
        if self.group and self.group.isSandbox then
            self.comment = nil
            self.commentRequired = false
            ctx:SetText(unavailable, self.group:GetSandboxComment() or "")
            ctx:Color(unavailable, theme.text)
            unavailable:Show()
            self:Validate()
            return
        end
        ctx:Color(unavailable, theme.muted)
        local native = UI.Native
        local category = self.group:GetCategory(self.draft.categoryID)
        self.commentRequired = category and category.autoChooseActivity == true
        local box, reason = native:AcquireComment(description, self.draft.categoryID, {
            context = ctx, owner = self,
            onTextChanged = function() self:Validate() end,
            onLost = function()
                self.comment = nil
                if self.active and fields:IsShown() then
                    ctx:SetText(unavailable, UI:T("nativeUnavailable"))
                    unavailable:Show()
                    self:Validate()
                end
            end,
        })
        self.comment = box
        unavailable:SetShown(box == nil)
        if box then
            if self.copyComment then
                self.copyComment = nil
                native:CopyActiveEntryToFields()
            elseif self.resetComment then
                native:ClearText()
            end
            self.resetComment = nil
        else
            ctx:SetText(unavailable, reason or UI:T("nativeUnavailable"))
        end
        self:Validate()
    end

    function page:SetNotice(message)
        self.message = message
        self:Validate()
    end

    function page:Validate()
        local pending = self.group:IsListingPending()
        local allowed, reason = self.group:CanManageListing()
        local enabled = allowed and not pending
        self.readOnly = self.rosterIsGrouped and not allowed
        if banner:IsShown() ~= self.readOnly then
            banner:SetShown(self.readOnly)
            fields:SetPoint("TOPLEFT", 24, self.readOnly and -120 or -76)
        end
        if self.readOnly then ctx:SetText(leaderStatus, UI:T("leaderHint", self.leaderName or UI:T("unknown"))) end
        fields:SetAlpha(self.readOnly and 0.48 or 1)
        mode:SetAlpha(self.readOnly and 0.48 or 1)
        if self.readOnly and picker then picker:Close() end
        if activity.arrows then
            for _, arrow in ipairs(activity.arrows) do arrow:SetShown(not self.readOnly) end
        end
        if self.comment and self.comment.SetEnabled then
            self.comment:SetEnabled(not self.readOnly and UI.Native:IsAuthenticated(self.draft.categoryID))
            if self.readOnly then self.comment:ClearFocus() end
        end
        local letters = self.comment and self.comment.GetNumLetters and A.Platform.Compat.CleanValue(self.comment:GetNumLetters())
        if self.group.isSandbox then
            local _, length = (self.group:GetSandboxComment() or ""):gsub("[^\128-\191]", "")
            letters = length
        end
        local limit = self.comment and self.comment.GetMaxLetters and A.Platform.Compat.CleanValue(self.comment:GetMaxLetters())
        ctx:SetText(count, letters and (limit and limit > 0 and ("%d / %d"):format(letters, limit) or tostring(letters)) or "")
        local message = self.message or (pending and self.group:T("listingPending")) or (not allowed and reason) or ""
        ctx:SetText(notice, self.readOnly and "" or message)
        ctx:SetText(summaryNotice, message)
        local draft = self.draft
        local sandbox = self.group and self.group.isSandbox == true
        local commentValid = sandbox or (self.comment ~= nil and (not self.commentRequired
            or A.Platform.Compat.CleanValue(self.comment:HasText()) == true))
        local ready = enabled and commentValid and #draft.activityIDs > 0
        submit:SetEnabled(ready)
        submit:SetPrimary(not self.readOnly)
        submit:SetAlpha(ready and 1 or 0.45)
        cancel:SetEnabled(not pending)
        edit:SetEnabled(enabled and self.listing ~= nil and self.listing.activityID ~= nil)
        unlist:SetEnabled(enabled)
        activity:SetEnabled(enabled and not self.editing)
        presets:SetEnabled(enabled and not self.listing)
        self:SyncSubmitLabel()
        self:SyncRoles()
    end

    function page:SyncForm()
        local data = self.draft
        local names, firstEntry = {}, nil
        for _, id in ipairs(data.activityIDs) do
            local entry = self.group:GetActivity(id)
            if entry and entry.name then
                firstEntry = firstEntry or entry
                names[#names + 1] = entry.name
            end
        end
        local catName = UI:PageCategory(data.categoryID)
        UI:SetActivityIcon(pickerIcon, firstEntry or { categoryID = data.categoryID })
        ctx:SetText(pickerName, #names > 0 and table.concat(names, " · ") or UI:PageText("chooseActivity"))
        ctx:SetText(pickerMeta, catName or "")
        self:Validate()
    end

    function page:SyncWhispers()
        if not summary:IsShown() or not self.listing then return end
        if not whispersView then
            whispersView = UI:NewWhispersView(summary, self, ctx)
        end
        whispersView:Resize(math.max(320, (self.width or 820) - RAIL_WIDTH - RAIL_GAP) - 48, self.height or 500)
        whispersView.frame:Show()
        whispersView:Sync()
    end

    function page:SyncRoster()
        local members = self.roster:Get()
        local authority = self.roster:GetAuthority()
        self.rosterIsGrouped = authority and authority.isGrouped == true
        self.canManageRoles = authority and (authority.canManageRoles == true or (authority.isGrouped == true and authority.isLeader == true)) or false
        self.soloRole = self:GetSoloRole()
        self:SyncSubmitLabel()
        ctx:SetText(rosterTitle, authority.isRaid and UI:PageText("currentRaid") or UI:T("yourGroup"))
        ctx:SetText(rosterCount, UI:T("rosterCount", #members))
        rolePollBtn:SetShown(self.rosterIsGrouped and self.canManageRoles)
        local unsetCount = 0
        self.leaderName = nil
        if self.rosterIsGrouped then
            for _, member in ipairs(members) do
                if member.isLeader then self.leaderName = member.name end
                local assigned = member.role or member.assignedRole
                if assigned ~= "TANK" and assigned ~= "HEALER" and assigned ~= "DAMAGER" then
                    unsetCount = unsetCount + 1
                end
            end
        end
        warnBox:SetShown(unsetCount > 0)
        if unsetCount > 0 then
            ctx:SetText(rosterRoleWarn, UI:T("unassignedRolesNotice", unsetCount))
            rosterRoleWarn:Show()
        else
            rosterRoleWarn:Hide()
        end
        raidStrip:SetShown(authority.isRaid == true)
        if authority.isRaid then
            raidStrip:Update(members, UI:MemberCounts(members), 40)
        end
        local keys, byKey = {}, {}
        for index, member in ipairs(members) do
            local key = member.guid or member.nameKey or member.name or tostring(index)
            keys[index], byKey[key] = key, member
        end
        self.rosterByKey = byKey
        rosterList:SetItems(keys, RenderRosterMember)
        self:LayoutRail()
        self:Validate()
    end

    function page:SyncListing()
        local previous, listing = self.listing, self.group:GetListing()
        self.listing = listing
        local outcome = self.group:ConsumeListingResult()
        if outcome then
            self.message = outcome.error
            if outcome.kind == "update" and not outcome.error then self.editing = nil end
        end
        if not listing and (previous or self.editing or self.draftFromListing) then
            self.editing = nil
            self.draftFromListing = nil
            self:ResetDraft()
        end
        if listing then self.draftFromListing = true end
        if listing and not self.editing then
            if picker then picker:Close() end
            UI.Native:ReleaseComment()
            self.comment = nil
            local wasHidden = not summary:IsShown()
            form:Hide()
            summary:Show()
            if wasHidden then ctx.Motion:Alpha(summary, 1, 0.14, 0.25) end
            local act = listing.activityID and self.group:GetActivity(listing.activityID)
            UI:SetActivityIcon(listingIcon, act or { categoryID = listing.categoryID })
            local status = listing.mode == "self" and "seeking" or "recruiting"
            ctx:SetText(statusLabel, self.group:T(status))
            statusBadge:SetWidth(math.ceil(statusLabel:GetStringWidth()) + 20)
            ctx:SetText(listingMeta, listing.activityName or "")
            ctx:SetText(listingTitle, (listing.comment and listing.comment ~= "") and listing.comment or listing.activityName or UI:T("unknown"))
            self:SyncWhispers()
        else
            local wasHidden = not form:IsShown()
            if whispersView then whispersView:Hide() end
            summary:Hide()
            form:Show()
            if wasHidden then ctx.Motion:Alpha(form, 1, 0.14, 0.25) end
            if not self.comment then self:AcquireComment() end
        end
        cancel:SetShown(self.editing == true)
        ctx:SetText(formTitle, UI:T(self.editing and "edit" or "create"))
        self:SyncSubmitLabel()
        self:SyncForm()
    end

    function page:ApplyPreset(preset)
        if self.listing or self.group:IsListingPending() then return end
        local available = {}
        for _, item in ipairs(self.group:GetActivities(preset.categoryID)) do available[item.id] = true end
        for _, id in ipairs(preset.activityIDs) do
            if not available[id] then self:SetNotice(self.group:T("invalidActivity")); return end
        end
        if picker then picker:Close() end
        self.draft = {
            mode = self.rosterIsGrouped and "recruit" or "self",
            categoryID = preset.categoryID, activityIDs = CopyArray(preset.activityIDs),
        }
        if not self.rosterIsGrouped and type(preset.roles) == "table"
            and (preset.roles.tank or preset.roles.healer or preset.roles.dps) then
            local _, canTank, canHealer, canDPS = self:GetSoloRole()
            local single = RoleTokenToTable(PickSingleRole(preset.roles, canTank, canHealer, canDPS))
            if UI.SaveSoloRoles then
                UI:SaveSoloRoles(self.group, single)
            elseif self.group and self.group.SetRoles then
                self.group:SetRoles(single)
            end
            self:SyncRoster()
        end
        self.message = nil
        self:AcquireComment()
        self:SyncForm()
    end

    function page:Edit()
        local listing = self.group:GetListing()
        if not listing or not listing.activityID then return end
        self.editing, self.copyComment, self.message = true, true, nil
        self.draft = {
            mode = listing.mode or "native", categoryID = listing.categoryID, activityIDs = CopyArray(listing.activityIDs),
        }
        self:SyncListing()
    end

    function page:CancelEdit()
        self.editing, self.copyComment, self.message = nil, nil, nil
        self:SyncListing()
    end

    function page:Submit()
        if self.readOnly then return end
        if not self.comment and not (self.group and self.group.isSandbox) then return end
        self.message = nil
        local data = self:Payload()
        local ok, errorText
        if self.editing then ok, errorText = self.group:Update(data)
        else ok, errorText = self.group:Publish(data) end
        if not ok then self:SetNotice(errorText) end
    end

    function page:Unlist()
        self.message = nil
        local ok, errorText = self.group:RemoveListing()
        if not ok then self:SetNotice(errorText) end
    end

    function page:Enter(params)
        if self.active then return end
        self.active = true
        self.group = UI:GetGroup()
        local isSandbox = self.group and self.group.isSandbox == true
        if isSandbox or not self.draft or self.draftSandbox ~= isSandbox then
            self:ResetDraft()
            self.draftSandbox = isSandbox
        end
        self.group:Attach(self, "create")
        self.unsubscribe = self.group:Subscribe(function(event)
            if event == "listing" then self:SyncListing()
            elseif event == "applicants" then self:SyncWhispers()
            elseif event == "whispers" then self:SyncWhispers()
            elseif event == "presets" then presets:Refresh()
            elseif event == "roles" then
                self:SyncRoles()
                self:SyncRoster()
            elseif event == "permissions" then self:Validate()
            elseif event == "activities" then self:SyncForm() end
        end, self)
        E:On("notes:changed", function() self:SyncWhispers() end, self)
        E:On(E.ROSTER_CHANGED, function() self:SyncRoster() end, self)
        self.roster = isSandbox and self.group.roster or Roster
        self.roster:Acquire(self)
        if isSandbox and self.group.roster then
            self.roleFilter = {}
            SyncRoleFilter()
            if whispersView then whispersView.filter = "all" end
            presets:SetOpen(self.group.showPresets)
        end
        presets:Enter(self.group)
        self:SyncListing()
        self:SyncRoster()
    end

    function page:Leave()
        if not self.active then return end
        self.active = nil
        ctx.Motion:Stop(form)
        ctx.Motion:Stop(summary)
        form:SetAlpha(1)
        summary:SetAlpha(1)
        if self.unsubscribe then self.unsubscribe(); self.unsubscribe = nil end
        E:OffOwner(self)
        if picker then picker:Close() end
        ctx:CloseMenu()
        UI.Native:ReleaseComment()
        presets:Leave()
        self.roster:Release(self)
        self.group:Detach(self)
        if whispersView then whispersView:Hide() end
        rosterList:Clear()
        self.rosterByKey = {}
        self.soloRole, self.rosterIsGrouped, self.canManageRoles = nil, nil, nil
        self.comment, self.editing, self.copyComment, self.listing, self.message = nil, nil, nil, nil, nil
    end

    function page:Reflow(width, height)
        self.width, self.height = width, height
        if self.layoutWidth == width and self.layoutHeight == height then return end
        local mainWidth = math.max(320, width - RAIL_WIDTH - RAIL_GAP)
        if self.layoutHeight ~= height then
            presets:Reflow(height)
            self:LayoutRail()
        end
        if whispersView then whispersView:Resize(mainWidth - 48, height) end
        self.layoutWidth, self.layoutHeight = width, height
        if picker then picker:Reflow() end
    end

    function page:OnPreferencesChanged(changes)
        if not self.active then return end
        local fontChanged = changes["settings.font"] or changes["settings.fontScale"]
        if fontChanged then
            UI.Native:SyncFont()
            if summary:IsShown() then statusBadge:SetWidth(math.ceil(statusLabel:GetStringWidth()) + 20) end
        end
        if fontChanged or changes["settings.memberIconShape"] or changes["settings.memberClassBorder"]
            or changes["settings.memberLeaderMark"] then
            self:SyncRoster()
        end
        if whispersView then self:SyncWhispers() end
    end

    function page:GetMinSize() return 820, 500 end

    return page
end
