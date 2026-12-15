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

local function S(en, cn)
    return A:GetLocale() == "enUS" and en or cn
end

local applicantColumns = {
    { key = "name", labelEn = "Applicant", labelCn = "申请者", width = 148, min = 112 },
    { key = "role", labelEn = "Role", labelCn = "职责", width = 68, min = 56, align = "CENTER" },
    { key = "level", labelEn = "Lv", labelCn = "等级", width = 46, min = 38, align = "CENTER" },
    { key = "ilvl", labelEn = "iLvl", labelCn = "装等", width = 48, min = 40, align = "CENTER" },
    { key = "note", labelEn = "Note", labelCn = "备注", width = 128, min = 72 },
    { key = "actions", labelEn = "Actions", labelCn = "操作", width = 84, min = 80, align = "CENTER" },
}

UI.Pages.create = function(host, container, ctx)
    local C, theme = ctx.C, ctx.Theme
    local page = { applicantByKey = {}, rosterByKey = {} }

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
    local rolePollBtn = C.Button(rosterCard, UI:T("rolePoll"), 74, function()
        if A.Platform.Compat.InitiateRolePoll then A.Platform.Compat.InitiateRolePoll() end
    end, { variant = "tonal", height = 24, radius = 6 })
    rolePollBtn:SetPoint("TOPRIGHT", -16, -18)
    rolePollBtn:Hide()
    page.rolePollButton = rolePollBtn
    local rosterRoleWarn = Label(ctx, rosterCard, "", "font12", "warning")
    rosterRoleWarn:SetPoint("TOPLEFT", 20, -48)
    rosterRoleWarn:SetPoint("TOPRIGHT", -16, -48)
    rosterRoleWarn:Hide()
    page.rosterRoleWarn = rosterRoleWarn
    local raidStrip = UI.Members:CreateRoster(rosterCard, 22, 5)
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
        row.crown:SetPoint("BOTTOM", row.avatar, "TOP", 0, 1)
        row.crown:Hide()
        row.nameText = Label(ctx, row, "", "font14", "text")
        row.nameText:SetPoint("TOPLEFT", 48, -10)
        row.nameText:SetWidth(164)
        row.subText = Label(ctx, row, "", "font12", "muted")
        row.subText:SetPoint("BOTTOMLEFT", 48, 10)
        row.subText:SetWidth(164)
        row.roleBtn = CreateFrame("Button", nil, row)
        row.roleBtn:SetSize(32, 30)
        row.roleBtn:SetPoint("RIGHT", -4, 0)
        row.roleBtn:RegisterForClicks("LeftButtonUp")
        row.roleBtn:SetScript("OnClick", function(button)
            page:OpenMemberRoleMenu(button, row.key)
        end)
        row.roleIcon = C.Icon(row.roleBtn, 18)
        row.roleIcon:SetPoint("RIGHT", -6, 0)
        row.roleIcon:Hide()
        row.unsetText = Label(ctx, row.roleBtn, UI:T("roleUnset"), "font12", "warning")
        row.unsetText:SetPoint("RIGHT", -6, 0)
        row.unsetText:SetJustifyH("RIGHT")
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
        if role then
            UI:SetRoleIcon(row.roleIcon, role)
            row.roleIcon:Show()
            row.unsetText:Hide()
            row.roleBtn:SetWidth(32)
            row.nameText:SetWidth(164)
            row.subText:SetWidth(164)
            row.roleToken = role
        elseif showUnset then
            row.roleIcon:Hide()
            ctx:SetText(row.unsetText, UI:T("roleUnset"))
            row.unsetText:Show()
            row.roleBtn:SetWidth(66)
            row.nameText:SetWidth(138)
            row.subText:SetWidth(138)
            row.roleToken = nil
        else
            row.roleIcon:Hide()
            row.unsetText:Hide()
            row.roleBtn:SetWidth(32)
            row.nameText:SetWidth(164)
            row.subText:SetWidth(164)
            row.roleToken = nil
        end
        local sandbox = page.group and page.group.isGuideSandbox == true
        local editable = not sandbox and (member.isSelf or (page.rosterIsGrouped and page.canManageRoles == true))
        row.roleBtn:EnableMouse(editable)
    end
    page.rosterList = rosterList

    local form = CreateFrame("Frame", nil, main)
    form:SetAllPoints()

    local formTitle = Label(ctx, form, UI:T("create"), "font24", "text")
    formTitle:SetPoint("TOPLEFT", 24, -24)

    local fields = CreateFrame("Frame", nil, form)
    fields:SetPoint("TOPLEFT", 24, -68)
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
    local description = C.Field(fields, 340, 76)
    description:SetPoint("TOPLEFT", 0, -116)
    description:SetPoint("TOPRIGHT", 0, -116)
    description:EnableMouse(true)
    description:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not page.active then return end
        if page.group and page.group.isGuideSandbox then return end
        if not page.comment then page:AcquireComment() end
        if page.comment and not UI.Native:IsAuthenticated(page.draft.categoryID) then UI.Native:ShowAuthenticatorPopup() end
    end)
    local unavailable = Label(ctx, description, "", "font14", "muted")
    unavailable:SetPoint("LEFT", 12, 0)
    unavailable:SetPoint("RIGHT", -12, 0)
    unavailable:Hide()

    local formCore = CreateFrame("Frame", nil, fields)
    formCore:SetPoint("TOPLEFT", fields, "TOPLEFT", 0, 0)
    formCore:SetPoint("TOPRIGHT", fields, "TOPRIGHT", 0, 0)
    formCore:SetPoint("BOTTOM", description, "BOTTOM", 0, 0)
    formCore:EnableMouse(false)

    local submit = C.Button(form, UI:T("publishSolo"), 146, function() page:Submit() end,
        { variant = "primary", height = 40 })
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
    local listingMeta = Label(ctx, summary, "", "font14", "muted")
    listingMeta:SetPoint("TOPLEFT", 80, -24)
    local listingTitle = Label(ctx, summary, "", "font18", "text")
    listingTitle:SetPoint("TOPLEFT", 80, -46)
    local unlist = C.Button(summary, UI:T("delist"), 116, function() page:Unlist() end,
        { variant = "tonal", height = 40 })
    unlist:SetPoint("TOPRIGHT", -24, -24)
    local edit = C.Button(summary, UI:T("edit"), 88, function() page:Edit() end,
        { variant = "tonal", height = 40 })
    edit:SetPoint("RIGHT", unlist, "LEFT", -8, 0)
    listingMeta:SetPoint("RIGHT", edit, "LEFT", -12, 0)
    listingTitle:SetPoint("RIGHT", edit, "LEFT", -12, 0)

    local tabs = CreateFrame("Frame", nil, summary)
    tabs:SetSize(246, 36)
    tabs:SetPoint("TOPLEFT", 24, -76)
    C.Panel(tabs, "surfaceContainer", 10)
    local tabButtons, whispersView = {}, nil
    for index, tab in ipairs({ "applicants", "whispers" }) do
        local button = C.Button(tabs, UI:T(tab), 118, function() page:SelectTab(tab) end,
            { variant = "compact", height = 28, radius = 7 })
        button:SetPoint("LEFT", 4 + (index - 1) * 120, 0)
        tabButtons[tab] = button
    end
    page.tabButtons = tabButtons
    local applicantsCount = Label(ctx, summary, "", "font14", "muted")
    applicantsCount:SetPoint("LEFT", tabs, "RIGHT", 8, 0)
    applicantsCount:SetPoint("RIGHT", -24, 0)
    applicantsCount:SetJustifyH("RIGHT")
    local applicantPane = CreateFrame("Frame", nil, summary)
    applicantPane:SetPoint("TOPLEFT", 24, -122)
    applicantPane:SetPoint("BOTTOMRIGHT", -24, 36)

    local roleFilterBar = CreateFrame("Frame", nil, applicantPane)
    roleFilterBar:SetPoint("TOPLEFT")
    roleFilterBar:SetSize(336, 36)
    C.Panel(roleFilterBar, "surfaceContainer", 10)
    page.roleFilter = "all"
    local filterButtons = {}
    local filterDefs = {
        { key = "all", label = UI:T("all") },
        { key = "tank", role = "TANK", label = UI:T("tank") },
        { key = "healer", role = "HEALER", label = UI:T("healer") },
        { key = "dps", role = "DAMAGER", label = UI:T("dps") },
    }
    local function SyncRoleFilters()
        for _, def in ipairs(filterDefs) do
            local btn = filterButtons[def.key]
            local active = page.roleFilter == def.key
            btn:SetActive(active)
            btn:SetPrimary(active)
        end
    end
    for index, def in ipairs(filterDefs) do
        local key = def.key
        local btn = C.Button(roleFilterBar, def.label, 80, function()
            page.roleFilter = key
            SyncRoleFilters()
            page:SyncApplicants()
        end, { variant = "compact", height = 28, radius = 7 })
        btn:SetPoint("LEFT", 4 + (index - 1) * 82, 0)
        if def.role then
            local icon = C.Icon(btn, 15)
            icon:SetPoint("LEFT", 12, 0)
            UI:SetRoleIcon(icon, def.role)
            btn.label:ClearAllPoints()
            btn.label:SetPoint("LEFT", icon, "RIGHT", 5, 0)
        end
        filterButtons[key] = btn
    end
    SyncRoleFilters()

    local applicantDefs = {}
    for index, col in ipairs(applicantColumns) do
        applicantDefs[index] = {
            key = col.key, label = S(col.labelEn, col.labelCn),
            width = col.width, min = col.min, align = col.align,
        }
    end
    local applicantsList
    local applicantHeader = C.TableHeader(applicantPane, applicantDefs, {
        onLayout = function()
            if applicantsList then
                for _, row in ipairs(applicantsList.rows) do page:LayoutApplicantRow(row) end
            end
        end,
    })
    applicantHeader:SetPoint("TOPLEFT", 0, -44)

    local function ApplicantNoteInfo(key)
        if not key or not A:GetSetting("notesEnabled") or A:GetSetting("noteMarks") == false then return false, nil end
        local notes = UI:GetNotes()
        if not notes then return false, nil end
        if notes.FindSummary then
            local hasNote, summary = notes:FindSummary(key)
            return hasNote ~= nil, summary
        elseif notes.Find then
            local rec = notes:Find(key)
            if rec then
                local summary = type(rec.note) == "string" and rec.note:match("[^\r\n]+") or nil
                return true, summary
            end
        end
        return false, nil
    end

    local function ShowApplicantTooltip(row, key)
        local entry = page.applicantByKey[key]
        if not entry then return end
        local hasNote, summary = ApplicantNoteInfo(key)
        if not hasNote then return end
        UI:ShowHintTooltip(row, (entry.name or key) .. " · " .. UI:T("notes"),
            (summary and summary ~= "") and summary or UI:T("noNote"), { width = 268 })
    end

    applicantsList = C.List(applicantPane, 520, 240, 56, function() end, ShowApplicantTooltip)
    applicantsList:SetPoint("TOPLEFT", applicantHeader, "BOTTOMLEFT", 0, -4)
    applicantsList:SetGutter(14)
    applicantsList:SetStyle({ alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local applicantsEmpty = Label(ctx, applicantPane, UI:T("noApplicants"), "font16", "muted")
    applicantsEmpty:SetPoint("CENTER", applicantsList, "CENTER", 0, 0)

    local function PositionApplicantRoles(row, count)
        local cols = applicantHeader.columns
        if not cols or not cols.role then return end
        local size, gap = 18, 3
        local totalW = count > 0 and (count * size + (count - 1) * gap) or 0
        local startX = cols.role.x + math.floor((cols.role.width - totalW) * 0.5)
        for index = 1, 3 do
            local icon = row.roleIcons[index]
            if index <= count then
                icon:ClearAllPoints()
                icon:SetPoint("LEFT", row, "LEFT", startX + (index - 1) * (size + gap), 0)
                icon:Show()
            else
                icon:Hide()
            end
        end
    end

    function page:LayoutApplicantRow(row)
        if not row.avatar then return end
        local cols = applicantHeader.columns
        if not cols or not cols.name then return end
        row.avatar:ClearAllPoints()
        row.avatar:SetPoint("LEFT", row, "LEFT", cols.name.x + 8, 0)
        row.nameText:ClearAllPoints()
        row.nameText:SetPoint("LEFT", row.avatar, "RIGHT", 8, 0)
        local maxNameW = math.max(1, cols.name.width - 48)
        if row.noteChip and row.hasNoteChip then
            local chipW = row.noteChipW or 34
            local textW = row.nameText.GetStringWidth and math.ceil(row.nameText:GetStringWidth()) or 0
            local availNameW = math.max(24, maxNameW - chipW - 6)
            row.nameText:SetWidth(textW > 0 and math.min(textW + 2, availNameW) or availNameW)
            row.noteChip:ClearAllPoints()
            row.noteChip:SetPoint("LEFT", row.nameText, "RIGHT", 6, 0)
            row.noteChip:Show()
        else
            row.nameText:SetWidth(maxNameW)
            if row.noteChip then row.noteChip:Hide() end
        end
        PositionApplicantRoles(row, row.roleCount or 0)
        row.levelText:ClearAllPoints()
        row.levelText:SetPoint("LEFT", row, "LEFT", cols.level.x + 2, 0)
        row.levelText:SetWidth(math.max(1, cols.level.width - 4))
        row.ilvlText:ClearAllPoints()
        row.ilvlText:SetPoint("LEFT", row, "LEFT", cols.ilvl.x + 2, 0)
        row.ilvlText:SetWidth(math.max(1, cols.ilvl.width - 4))
        row.noteText:ClearAllPoints()
        row.noteText:SetPoint("LEFT", row, "LEFT", cols.note.x + 4, 0)
        row.noteText:SetWidth(math.max(1, cols.note.width - 10))
        local actX = cols.actions.x + math.max(0, math.floor((cols.actions.width - 76) * 0.5))
        row.inviteBtn:ClearAllPoints()
        row.inviteBtn:SetPoint("LEFT", row, "LEFT", actX, 0)
        row.declineBtn:ClearAllPoints()
        row.declineBtn:SetPoint("LEFT", row.inviteBtn, "RIGHT", 4, 0)
        row.statusText:ClearAllPoints()
        row.statusText:SetPoint("LEFT", row, "LEFT", cols.actions.x + 2, 0)
        row.statusText:SetWidth(math.max(1, cols.actions.width - 4))
    end

    local goodC, accentC = theme.good or { 0.4, 0.85, 0.55 }, theme.accent or { 0.85, 0.25, 0.3 }
    local inviteSurfaces = {
        { 0, 0, 0, 0 },
        { goodC[1], goodC[2], goodC[3], 0.16 },
        { goodC[1], goodC[2], goodC[3], 0.28 },
    }
    local declineSurfaces = {
        { 0, 0, 0, 0 },
        { accentC[1], accentC[2], accentC[3], 0.16 },
        { accentC[1], accentC[2], accentC[3], 0.28 },
    }

    applicantsList:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.avatar = C.GameIcon(row, 28)
        row.nameText = Label(ctx, row, "", "font14", "text")
        row.noteChip = CreateFrame("Frame", nil, row)
        row.noteChip:EnableMouse(false)
        row.noteChip:SetHeight(18)
        C.Panel(row.noteChip, "surfaceHigh", 5)
        row.noteChipLabel = C.Text(row.noteChip, UI:T("noteTag"), "font12", "muted")
        row.noteChipLabel:SetPoint("CENTER")
        local chipTextW = row.noteChipLabel.GetStringWidth and math.ceil(row.noteChipLabel:GetStringWidth()) or 24
        row.noteChipW = math.max(30, chipTextW + 10)
        row.noteChip:SetWidth(row.noteChipW)
        row.noteChip:Hide()
        row.roleIcons = { C.Icon(row, 18), C.Icon(row, 18), C.Icon(row, 18) }
        for _, icon in ipairs(row.roleIcons) do icon:Hide() end
        row.levelText = Label(ctx, row, "", "font14", "text")
        row.levelText:SetJustifyH("CENTER")
        row.ilvlText = Label(ctx, row, "", "font14", "muted")
        row.ilvlText:SetJustifyH("CENTER")
        row.noteText = C.Text(row, "", "font13", "muted", 120)
        row.noteText:SetMaxLines(2)
        row.noteText:SetWordWrap(true)
        row.inviteBtn = C.IconButton(row, nil, 36, function()
            local ok, err = page.group:InviteApplicant(row.key)
            if not ok and err then UI:ShowNotice(err) end
        end, { iconSize = 24, radius = 18, surfaceColors = inviteSurfaces })
        row.inviteBtn.icon:SetTexture(A.Media("invite.tga"))
        row.declineBtn = C.IconButton(row, nil, 36, function()
            local ok, err = page.group:DeclineApplicant(row.key)
            if not ok and err then UI:ShowNotice(err) end
        end, { iconSize = 24, radius = 18, surfaceColors = declineSurfaces })
        row.declineBtn.icon:SetTexture(theme.media .. "decline.tga")
        row.statusText = Label(ctx, row, "", "font13", "good")
        row.statusText:SetJustifyH("CENTER")
        row.statusText:Hide()
        page:LayoutApplicantRow(row)
    end)

    local function RenderApplicant(row, key)
        local entry = page.applicantByKey[key]
        if not entry then return end
        UI:SetMemberIcon(row.avatar, entry)
        ctx:SetText(row.nameText, entry.name or key)
        local r, g, b = UI:ClassColor(entry.classFile)
        row.nameText:SetTextColor(r, g, b, 1)
        local hasNote = ApplicantNoteInfo(key)
        row.hasNoteChip = hasNote == true
        if row.noteChip then
            local tag = UI:T("noteTag")
            if row._noteTag ~= tag then
                row._noteTag = tag
                ctx:SetText(row.noteChipLabel, tag)
                local chipTextW = row.noteChipLabel.GetStringWidth and math.ceil(row.noteChipLabel:GetStringWidth()) or 24
                row.noteChipW = math.max(30, chipTextW + 10)
                row.noteChip:SetWidth(row.noteChipW)
            end
        end
        page:LayoutApplicantRow(row)
        local rCount = 0
        if entry.roles then
            for _, def in ipairs(roles) do
                if entry.roles[def[1]] and rCount < 3 then
                    rCount = rCount + 1
                    UI:SetRoleIcon(row.roleIcons[rCount], def[2])
                end
            end
        end
        row.roleCount = rCount
        PositionApplicantRoles(row, rCount)
        ctx:SetText(row.levelText, (entry.level and entry.level > 0) and tostring(entry.level) or "—")
        ctx:SetText(row.ilvlText, (entry.ilvl and entry.ilvl > 0) and tostring(entry.ilvl) or "—")
        ctx:SetText(row.noteText, (entry.note and entry.note ~= "") and entry.note or "—")
        local invited = entry.status == "invited"
        row.inviteBtn:SetShown(not invited)
        row.declineBtn:SetShown(not invited)
        row.statusText:SetShown(invited)
        if invited then
            ctx:SetText(row.statusText, UI:T("invited"))
            ctx:Color(row.statusText, UI:StatusColor("invited"))
        end
    end

    local summaryNotice = Label(ctx, summary, "", "font14", "muted")
    summaryNotice:SetPoint("BOTTOMLEFT", 24, 16)
    summaryNotice:SetPoint("BOTTOMRIGHT", -24, 16)
    summary:Hide()

    function page:LayoutRail()
        if not self.height then return end
        local rosterHeight = math.max(96, self.height - presets:GetHeight() - ROLE_CARD_HEIGHT - RAIL_GAP * 2)
        local warnOffset = rosterRoleWarn:IsShown() and 18 or 0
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
        for _, member in ipairs(Roster:Get() or {}) do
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
        local sandbox = self.group and self.group.isGuideSandbox == true
        for _, def in ipairs(roles) do
            local key, roleToken = def[1], def[2]
            local button = roleButtons[key]
            local can = avail[key] == true
            local active = can and activeRole == roleToken
            button:SetEnabled(can and not pending and (not grouped or not sandbox))
            button:SetActive(active)
            button:SetPrimary(active)
            button:SetAlpha(can and 1 or 0.35)
            if button.roleIcon then button.roleIcon:SetAlpha(active and 1 or 0.65) end
        end
    end

    function page:ToggleRole(key, roleToken)
        if self.group and self.group:IsListingPending() then return end
        local soloRole, canTank, canHealer, canDPS = self:GetSoloRole()
        local avail = { tank = canTank, healer = canHealer, dps = canDPS }
        if not avail[key] then return end
        if self.rosterIsGrouped then
            if self.group and self.group.isGuideSandbox then return end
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
        local key = self.editing and "update" or (self.rosterIsGrouped and "publish" or "publishSolo")
        ctx:SetText(submit.label, UI:T(key))
    end

    function page:OpenMemberRoleMenu(anchor, key)
        if not ctx.OpenMenu then return end
        local member = self.rosterByKey and self.rosterByKey[key]
        if not member then return end
        if self.group and self.group.isGuideSandbox then return end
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
            lycheeBeacon = true,
        }
    end

    function page:ResetDraft()
        local categories = self.group:GetCategories()
        local defaultActs = self.group.isGuideSandbox and self.group.GetSandboxActivities
            and CopyArray(self.group:GetSandboxActivities()) or {}
        self.draft = {
            categoryID = categories[1] and categories[1].id or 2, activityIDs = defaultActs,
        }
        self.resetComment = true
    end

    function page:AcquireComment()
        if self.group and self.group.isGuideSandbox then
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
            context = ctx,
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
        local message = self.message or (pending and self.group:T("listingPending")) or (not allowed and reason) or ""
        ctx:SetText(notice, message)
        ctx:SetText(summaryNotice, message)
        local draft = self.draft
        local sandbox = self.group and self.group.isGuideSandbox == true
        local commentValid = sandbox or (self.comment ~= nil and (not self.commentRequired
            or A.Platform.Compat.CleanValue(self.comment:HasText()) == true))
        submit:SetEnabled(enabled and commentValid and #draft.activityIDs > 0)
        cancel:SetEnabled(not pending)
        edit:SetEnabled(enabled and self.listing ~= nil and self.listing.activityID ~= nil)
        unlist:SetEnabled(enabled)
        activity:SetEnabled(enabled and not self.editing)
        presets:SetEnabled(enabled and not self.listing)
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

    function page:SyncApplicants()
        local entries = self.group:GetApplicants()
        ctx:SetText(tabButtons.applicants.label, ("%s (%d)"):format(UI:T("applicants"), #entries))
        if self.tab == "whispers" then return end
        local keys, byKey = {}, {}
        local filter = self.roleFilter or "all"
        for _, entry in ipairs(entries) do
            if filter == "all" or (entry.roles and entry.roles[filter]) then
                keys[#keys + 1] = entry.key
                byKey[entry.key] = entry
            end
        end
        self.applicantByKey = byKey
        applicantsList:SetItems(keys, RenderApplicant)
        applicantsEmpty:SetShown(#keys == 0)
        applicantHeader:SetShown(#keys > 0)
        ctx:SetText(applicantsCount, #entries > 0 and UI:T("applicantCount", #entries) or "")
    end

    function page:SyncWhispers()
        local total, _, uninvited = self.group:GetWhisperCount()
        ctx:SetText(tabButtons.whispers.label, ("%s (%d)"):format(UI:T("whispers"), total))
        if self.tab == "whispers" and summary:IsShown() then whispersView:Sync(total, uninvited) end
    end

    function page:SelectTab(tab)
        if tab == "whispers" then self.group:MarkWhispersRead() end
        if self.tab == tab then return end
        self.tab = tab
        for name, button in pairs(tabButtons) do
            button:SetActive(tab == name)
            button:SetPrimary(tab == name)
        end
        applicantPane:SetShown(tab == "applicants")
        if tab == "whispers" then
            whispersView = whispersView or UI:NewWhispersView(summary, self, ctx)
            whispersView:Resize(math.max(320, (self.width or 820) - RAIL_WIDTH - RAIL_GAP) - 48, self.height or 500)
            whispersView.frame:Show()
            ctx:SetText(applicantsCount, "")
        elseif whispersView then
            whispersView:Hide()
        end
        self:SyncApplicants()
        self:SyncWhispers()
    end

    function page:SyncRoster()
        local members = Roster:Get()
        local authority = Roster:GetAuthority()
        self.rosterIsGrouped = authority and authority.isGrouped == true
        self.canManageRoles = authority and (authority.canManageRoles == true or (authority.isGrouped == true and authority.isLeader == true)) or false
        self.soloRole = self:GetSoloRole()
        self:SyncSubmitLabel()
        ctx:SetText(rosterTitle, authority.isRaid and UI:PageText("currentRaid") or UI:T("yourGroup"))
        ctx:SetText(rosterCount, UI:T("rosterCount", #members))
        local sandbox = self.group and self.group.isGuideSandbox == true
        rolePollBtn:SetShown(self.rosterIsGrouped and self.canManageRoles and not sandbox)
        local unsetCount = 0
        if self.rosterIsGrouped then
            for _, member in ipairs(members) do
                local assigned = member.role or member.assignedRole
                if assigned ~= "TANK" and assigned ~= "HEALER" and assigned ~= "DAMAGER" then
                    unsetCount = unsetCount + 1
                end
            end
        end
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
            ctx:SetText(listingMeta, listing.activityName or UI:T("unknown"))
            ctx:SetText(listingTitle, (listing.comment and listing.comment ~= "") and listing.comment or self.group:T("recruiting"))
            if self.tab then
                self:SyncApplicants()
                self:SyncWhispers()
            else
                self:SelectTab("applicants")
            end
        else
            local wasHidden = not form:IsShown()
            self.tab = nil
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
            categoryID = listing.categoryID, activityIDs = CopyArray(listing.activityIDs),
        }
        self:SyncListing()
    end

    function page:CancelEdit()
        self.editing, self.copyComment, self.message = nil, nil, nil
        self:SyncListing()
    end

    function page:Submit()
        if not self.comment and not (self.group and self.group.isGuideSandbox) then return end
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
        local isSandbox = self.group and self.group.isGuideSandbox == true
        if not self.draft or self.draftSandbox ~= isSandbox then
            self:ResetDraft()
            self.draftSandbox = isSandbox
        end
        self.group:Attach(self, "create")
        self.group:Subscribe(function(event)
            if event == "listing" then self:SyncListing()
            elseif event == "applicants" then self:SyncApplicants()
            elseif event == "whispers" then self:SyncWhispers()
            elseif event == "presets" then presets:Refresh()
            elseif event == "roles" then
                self:SyncRoles()
                self:SyncRoster()
            elseif event == "permissions" then self:Validate()
            elseif event == "activities" then self:SyncForm() end
        end, self)
        E:On("notes:changed", function()
            if self.tab == "whispers" then self:SyncWhispers()
            elseif self.tab == "applicants" then self:SyncApplicants() end
        end, self)
        E:On(E.ROSTER_CHANGED, function() self:SyncRoster() end, self)
        Roster:Acquire(self)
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
        E:OffOwner(self)
        if picker then picker:Close() end
        ctx:CloseMenu()
        UI.Native:ReleaseComment()
        presets:Leave()
        Roster:Release(self)
        self.group:Detach(self)
        self.tab = nil
        if whispersView then whispersView:Hide() end
        applicantsList:Clear()
        rosterList:Clear()
        self.applicantByKey, self.rosterByKey = {}, {}
        self.soloRole, self.rosterIsGrouped, self.canManageRoles = nil, nil, nil
        self.comment, self.editing, self.copyComment, self.listing, self.message = nil, nil, nil, nil, nil
    end

    function page:Reflow(width, height)
        self.width, self.height = width, height
        if self.layoutWidth == width and self.layoutHeight == height then return end
        local mainWidth = math.max(320, width - RAIL_WIDTH - RAIL_GAP)
        if self.layoutWidth ~= width then
            local tableWidth = math.max(120, mainWidth - 48 - 14)
            applicantHeader:Layout(tableWidth)
            applicantsList:SetWidth(tableWidth + 14)
        end
        if self.layoutHeight ~= height then
            description:SetHeight(76)
            applicantsList:SetViewport(math.max(80, height - 220))
            presets:Reflow(height)
            self:LayoutRail()
        end
        if self.tab == "whispers" then whispersView:Resize(mainWidth - 48, height) end
        self.layoutWidth, self.layoutHeight = width, height
        if picker then picker:Reflow() end
    end

    function page:OnPreferencesChanged(changes)
        if not self.active then return end
        if changes["settings.font"] or changes["settings.fontScale"] then UI.Native:SyncFont() end
        if changes["settings.memberIconShape"] or changes["settings.memberClassBorder"]
            or changes["settings.memberLeaderMark"] then
            self:SyncRoster()
            self:SyncApplicants()
        end
        if self.tab == "whispers" then self:SyncWhispers() end
    end

    function page:GetGuideTarget(key)
        if key == "activity" then return activity end
        if key == "comment" then return description end
        if key == "presets" then return presets and presets.frame end
        if key == "submit" then return submit end
        if key == "unlist" then return unlist end
        if key == "formCore" then return formCore end
        if key == "applicantRow" or key == "inviteBtn" then
            for _, row in ipairs(applicantsList.rows) do
                if row:IsVisible() and row.key then
                    return key == "inviteBtn" and row.inviteBtn or row
                end
            end
        end
    end

    function page:GetMinSize() return 820, 500 end

    return page
end
