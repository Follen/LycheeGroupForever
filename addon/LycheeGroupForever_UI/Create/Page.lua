local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local E, Roster = A.Events, A.Platform.Roster
local roles = { { "tank", "TANK" }, { "healer", "HEALER" }, { "dps", "DAMAGER" } }
local RAIL_WIDTH = 288
local RAIL_GAP = 16

local function CopyArray(source)
    local copy = {}
    for index, value in ipairs(source or {}) do copy[index] = value end
    return copy
end

local function CopyRoles(source)
    source = source or {}
    return { tank = source.tank == true, healer = source.healer == true, dps = source.dps == true }
end

local function Label(ctx, parent, text, size, color)
    local label = ctx.C.Text(parent, text, size, color)
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    return label
end

local function RoleSummaryText(roleTable)
    if type(roleTable) ~= "table" then return "" end
    local parts = {}
    if roleTable.tank then parts[#parts + 1] = UI:T("tank") end
    if roleTable.healer then parts[#parts + 1] = UI:T("healer") end
    if roleTable.dps then parts[#parts + 1] = UI:T("dps") end
    return table.concat(parts, "/")
end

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

    local rosterCard = CreateFrame("Frame", nil, rail)
    rosterCard:SetPoint("TOPLEFT", presets.frame, "BOTTOMLEFT", 0, -RAIL_GAP)
    rosterCard:SetPoint("BOTTOMRIGHT")
    C.Panel(rosterCard, "surfaceLow", 24)
    local rosterTitle = Label(ctx, rosterCard, UI:T("yourGroup"), "font18", "text")
    rosterTitle:SetPoint("TOPLEFT", 20, -20)
    local rosterCount = Label(ctx, rosterCard, "", "font14", "muted")
    rosterCount:SetPoint("LEFT", rosterTitle, "RIGHT", 10, 0)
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
        row.roleIcon = C.Icon(row, 18)
        row.roleIcon:SetPoint("RIGHT", -10, 0)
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
        local role = member.role or member.assignedRole
        if role and role ~= "NONE" then
            UI:SetRoleIcon(row.roleIcon, role)
            row.roleIcon:Show()
        else
            row.roleIcon:Hide()
        end
    end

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
    local description = C.Field(fields, 340, 140)
    description:SetPoint("TOPLEFT", 0, -116)
    description:SetPoint("TOPRIGHT", 0, -116)
    description:EnableMouse(true)
    description:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not page.active then return end
        if not page.comment then page:AcquireComment() end
        if page.comment and not UI.Native:IsAuthenticated(page.draft.categoryID) then UI.Native:ShowAuthenticatorPopup() end
    end)
    local unavailable = Label(ctx, description, "", "font14", "muted")
    unavailable:SetPoint("LEFT", 12, 0)
    unavailable:SetPoint("RIGHT", -12, 0)
    unavailable:Hide()

    local roleBar = CreateFrame("Frame", nil, fields)
    roleBar:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -20)
    roleBar:SetPoint("TOPRIGHT", description, "BOTTOMRIGHT", 0, -20)
    roleBar:SetHeight(68)
    local roleTitle = Label(ctx, roleBar, UI:PageText("chooseRoles"), "font14", "muted")
    roleTitle:SetPoint("TOPLEFT", 0, 0)
    local roleTrack = CreateFrame("Frame", nil, roleBar)
    roleTrack:SetPoint("TOPLEFT", 0, -24)
    roleTrack:SetSize(316, 40)
    C.Panel(roleTrack, "surfaceContainer", 10)
    local roleButtons = {}
    for index, definition in ipairs(roles) do
        local key, role = definition[1], definition[2]
        local button = C.Button(roleTrack, UI:T(key), 100, function()
            page.draft.roles[key] = not page.draft.roles[key]
            page.rolesEdited = true
            page:SyncRoles()
        end, { variant = "compact", height = 32, radius = 8 })
        button:SetPoint("LEFT", 4 + (index - 1) * 104, 0)
        local icon = C.Icon(button, 16)
        icon:SetPoint("LEFT", 16, 0)
        UI:SetRoleIcon(icon, role)
        button.roleIcon = icon
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        roleButtons[key] = button
    end

    local submit = C.Button(form, UI:T("publish"), 146, function() page:Submit() end,
        { variant = "primary", height = 40 })
    submit:SetPoint("BOTTOMRIGHT", -24, 24)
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

    local applicantsHeading = Label(ctx, summary, UI:T("applicants"), "font18", "text")
    applicantsHeading:SetPoint("TOPLEFT", 24, -92)
    local applicantsCount = Label(ctx, summary, "", "font14", "muted")
    applicantsCount:SetPoint("TOPRIGHT", -24, -95)
    local applicantsList = C.List(summary, 520, 240, 56, function() end)
    applicantsList:SetPoint("TOPLEFT", 24, -124)
    applicantsList:SetGutter(14)
    applicantsList:SetStyle({ alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local applicantsEmpty = Label(ctx, summary, UI:T("noApplicants"), "font16", "muted")
    applicantsEmpty:SetPoint("CENTER", applicantsList, "CENTER", 0, 0)

    applicantsList:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.avatar = C.GameIcon(row, 28)
        row.avatar:SetPoint("LEFT", 10, 0)
        row.nameText = Label(ctx, row, "", "font16", "text")
        row.nameText:SetPoint("TOPLEFT", 48, -8)
        row.infoText = Label(ctx, row, "", "font12", "muted")
        row.infoText:SetPoint("BOTTOMLEFT", 48, 8)
        row.noteText = Label(ctx, row, "", "font14", "muted")
        row.noteText:SetPoint("LEFT", 224, 0)
        row.declineBtn = C.IconButton(row, "close", 32, function()
            local ok, err = page.group:DeclineApplicant(row.key)
            if not ok and err then UI:ShowNotice(err) end
        end, { variant = "tonal", radius = 8 })
        row.declineBtn:SetPoint("RIGHT", -8, 0)
        row.inviteBtn = C.Button(row, UI:T("invite"), 76, function()
            local ok, err = page.group:InviteApplicant(row.key)
            if not ok and err then UI:ShowNotice(err) end
        end, { variant = "primary", height = 32, radius = 8 })
        row.inviteBtn:SetPoint("RIGHT", row.declineBtn, "LEFT", -6, 0)
        row.noteText:SetPoint("RIGHT", row.inviteBtn, "LEFT", -10, 0)
        row.nameText:SetWidth(168)
        row.infoText:SetWidth(168)
    end)

    local function RenderApplicant(row, key)
        local entry = page.applicantByKey[key]
        if not entry then return end
        UI:SetMemberIcon(row.avatar, entry)
        ctx:SetText(row.nameText, entry.name or key)
        local r, g, b = UI:ClassColor(entry.classFile)
        row.nameText:SetTextColor(r, g, b, 1)
        local specName = UI:SpecName(entry) or ""
        local metaParts = {}
        if entry.level and entry.level > 0 then metaParts[#metaParts + 1] = UI:T("levelValue", entry.level) end
        if entry.ilvl and entry.ilvl > 0 then metaParts[#metaParts + 1] = UI:T("itemLevel") .. " " .. entry.ilvl end
        local roleText = RoleSummaryText(entry.roles)
        if roleText ~= "" then metaParts[#metaParts + 1] = roleText end
        if specName ~= "" then metaParts[#metaParts + 1] = specName end
        ctx:SetText(row.infoText, table.concat(metaParts, " · "))
        ctx:SetText(row.noteText, (entry.note and entry.note ~= "") and entry.note or "—")
        local invited = entry.status == "invited"
        ctx:SetText(row.inviteBtn.label, UI:T(invited and "invited" or "invite"))
        row.inviteBtn:SetEnabled(not invited)
    end

    local summaryNotice = Label(ctx, summary, "", "font14", "muted")
    summaryNotice:SetPoint("BOTTOMLEFT", 24, 16)
    summaryNotice:SetPoint("BOTTOMRIGHT", -24, 16)
    summary:Hide()

    function page:LayoutRail()
        if not self.height then return end
        local rosterHeight = math.max(96, self.height - presets:GetHeight() - RAIL_GAP)
        local listTop = raidStrip:IsShown() and 86 or 52
        rosterList:ClearAllPoints()
        rosterList:SetPoint("TOPLEFT", 12, -listTop)
        rosterList:SetViewport(math.max(56, rosterHeight - listTop - 16))
    end

    function page:Payload()
        local data = self.draft
        return {
            categoryID = data.categoryID, activityIDs = CopyArray(data.activityIDs),
            lycheeBeacon = true,
            roles = not Roster:GetAuthority().isGrouped and CopyRoles(data.roles) or nil,
        }
    end

    function page:ResetDraft()
        local categories = self.group:GetCategories()
        self.draft = {
            categoryID = categories[1] and categories[1].id or 2, activityIDs = {},
            roles = CopyRoles(self.group:GetRoles()),
        }
        self.rolesEdited = nil
        self.resetComment = true
    end

    function page:AcquireComment()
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
        local commentValid = self.comment ~= nil and (not self.commentRequired
            or A.Platform.Compat.CleanValue(self.comment:HasText()) == true)
        submit:SetEnabled(enabled and commentValid and #draft.activityIDs > 0)
        cancel:SetEnabled(not pending)
        edit:SetEnabled(enabled and self.listing ~= nil and self.listing.activityID ~= nil)
        unlist:SetEnabled(enabled)
        activity:SetEnabled(enabled and not self.editing)
        local canTank, canHealer, canDPS = UI:GetAvailableRoles()
        local avail = { tank = canTank, healer = canHealer, dps = canDPS }
        for key, button in pairs(roleButtons) do button:SetEnabled(enabled and avail[key] == true) end
        presets:SetEnabled(enabled and not self.listing)
    end

    function page:SyncRoles(external)
        if external and not self.rolesEdited then self.draft.roles = CopyRoles(self.group:GetRoles()) end
        local solo = not Roster:GetAuthority().isGrouped
        roleBar:SetShown(solo)
        local canTank, canHealer, canDPS = UI:GetAvailableRoles()
        local avail = { tank = canTank, healer = canHealer, dps = canDPS }
        for key, button in pairs(roleButtons) do
            local canRole = avail[key] == true
            if not canRole then self.draft.roles[key] = false end
            local active = canRole and self.draft.roles[key] == true
            button:SetActive(active)
            button:SetPrimary(active)
            button:SetAlpha(canRole and 1 or 0.35)
            if button.roleIcon then button.roleIcon:SetAlpha(active and 1 or 0.6) end
        end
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
        self:SyncRoles()
        self:Validate()
    end

    function page:SyncApplicants()
        local entries = self.group:GetApplicants()
        local keys, byKey = {}, {}
        for index, entry in ipairs(entries) do
            keys[index], byKey[entry.key] = entry.key, entry
        end
        self.applicantByKey = byKey
        applicantsList:SetItems(keys, RenderApplicant)
        applicantsEmpty:SetShown(#keys == 0)
        ctx:SetText(applicantsCount, #keys > 0 and UI:T("applicantCount", #keys) or "")
    end

    function page:SyncRoster()
        local members = Roster:Get()
        local authority = Roster:GetAuthority()
        ctx:SetText(rosterTitle, authority.isRaid and UI:PageText("currentRaid") or UI:T("yourGroup"))
        ctx:SetText(rosterCount, UI:T("rosterCount", #members))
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
        self:SyncRoles()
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
        if not listing and (previous or self.editing) then
            self.editing = nil
            self:ResetDraft()
        end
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
            self:SyncApplicants()
        else
            local wasHidden = not form:IsShown()
            summary:Hide()
            form:Show()
            if wasHidden then ctx.Motion:Alpha(form, 1, 0.14, 0.25) end
            if not self.comment then self:AcquireComment() end
        end
        cancel:SetShown(self.editing == true)
        ctx:SetText(formTitle, UI:T(self.editing and "edit" or "create"))
        ctx:SetText(submit.label, UI:T(self.editing and "update" or "publish"))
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
            roles = CopyRoles(preset.roles or self.group:GetRoles()),
        }
        self.rolesEdited = preset.roles ~= nil
        self.message = nil
        self:AcquireComment()
        self:SyncForm()
    end

    function page:Edit()
        local listing = self.group:GetListing()
        if not listing or not listing.activityID then return end
        self.editing, self.copyComment, self.message = true, true, nil
        self.rolesEdited = nil
        self.draft = {
            categoryID = listing.categoryID, activityIDs = CopyArray(listing.activityIDs),
            roles = CopyRoles(self.group:GetRoles()),
        }
        self:SyncListing()
    end

    function page:CancelEdit()
        self.editing, self.copyComment, self.message = nil, nil, nil
        self:SyncListing()
    end

    function page:Submit()
        if not self.comment then return end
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
        self:ResetDraft()
        self.group:Attach(self, "create")
        self.group:Subscribe(function(event)
            if event == "listing" then self:SyncListing()
            elseif event == "applicants" then self:SyncApplicants()
            elseif event == "presets" then presets:Refresh()
            elseif event == "permissions" then self:Validate()
            elseif event == "roles" and not self.group:IsListingPending() then self:SyncRoles(true)
            elseif event == "activities" then self:SyncForm() end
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
        applicantsList:Clear()
        rosterList:Clear()
        self.applicantByKey, self.rosterByKey = {}, {}
        self.comment, self.editing, self.copyComment, self.listing, self.message = nil, nil, nil, nil, nil
    end

    function page:Reflow(width, height)
        self.width, self.height = width, height
        if self.layoutWidth == width and self.layoutHeight == height then return end
        local mainWidth = math.max(320, width - RAIL_WIDTH - RAIL_GAP)
        if self.layoutWidth ~= width then
            applicantsList:SetWidth(math.max(120, mainWidth - 48))
        end
        if self.layoutHeight ~= height then
            local descHeight = math.max(96, height - 356)
            description:SetHeight(descHeight)
            applicantsList:SetViewport(math.max(80, height - 172))
            presets:Reflow(height)
            self:LayoutRail()
        end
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
    end

    function page:GetMinSize() return 820, 500 end

    return page
end
