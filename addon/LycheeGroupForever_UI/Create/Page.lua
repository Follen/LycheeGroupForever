local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local E, Roster = A.Events, A.Platform.Roster
local roles = { { "tank", "TANK" }, { "healer", "HEALER" }, { "dps", "DAMAGER" } }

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
    local page = { applicantByKey = {} }
    local main = CreateFrame("Frame", nil, container)
    main:SetPoint("TOPLEFT")
    main:SetPoint("BOTTOMLEFT")
    local form = CreateFrame("Frame", nil, main)
    form:SetPoint("TOPLEFT")
    form:SetPoint("BOTTOMRIGHT", 0, 112)
    C.Panel(form, "surfaceLow", 24)
    local picker
    local presets = UI:NewPresetsDrawer(container, ctx, function() return page:Payload() end,
        function(preset) page:ApplyPreset(preset) end, function() page:LayoutDrawer() end)

    local formTitle = Label(ctx, form, UI:T("create"), "font24", "text")
    formTitle:SetPoint("TOPLEFT", 24, -24)
    local beaconChip = UI.Components.CreateChip(form, UI:T("lycheePremade"), "brand")
    beaconChip:SetPoint("LEFT", formTitle, "RIGHT", 12, 0)

    local fields = CreateFrame("Frame", nil, form)
    fields:SetPoint("TOPLEFT", 24, -68)
    fields:SetPoint("BOTTOMRIGHT", -24, 72)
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
    activity:SetHeight(44)
    activity:SetPoint("TOPLEFT")
    activity:SetPoint("TOPRIGHT")
    local descriptionLabel = Label(ctx, fields, UI:T("comment"), "font16", "text")
    descriptionLabel:SetPoint("TOPLEFT", 0, -60)
    local description = C.Field(fields, 340, 148)
    description:SetPoint("TOPLEFT", 0, -88)
    description:SetPoint("TOPRIGHT", 0, -88)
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
    roleBar:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -16)
    roleBar:SetPoint("TOPRIGHT", description, "BOTTOMRIGHT", 0, -16)
    roleBar:SetHeight(74)
    local roleTitle = Label(ctx, roleBar, UI:PageText("chooseRoles"), "font16", "text")
    roleTitle:SetPoint("TOPLEFT")
    local roleChecks = {}
    for index, definition in ipairs(roles) do
        local key, role = definition[1], definition[2]
        local control = C.Checkbox(roleBar, function(value)
            page.draft.roles[key] = value
            page.rolesEdited = true
        end, { size = 32, boxSize = 18, radius = 5 })
        control:SetPoint("TOPLEFT", (index - 1) * 120, -28)
        local icon = C.Icon(control, 16)
        icon:SetPoint("LEFT", control, "RIGHT", 0, 0)
        UI:SetRoleIcon(icon, role)
        local label = Label(ctx, roleBar, UI:T(key), "font14", "text")
        label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        control:SetHitRectInsets(0, -88, 0, 0)
        roleChecks[key] = control
    end

    local submit = C.Button(form, UI:T("publish"), 146, function() page:Submit() end,
        { variant = "primary", height = 40 })
    submit:SetPoint("BOTTOMRIGHT", -24, 20)
    local cancel = C.Button(form, UI:T("cancel"), 96, function() page:CancelEdit() end,
        { variant = "tonal", height = 40 })
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)
    local notice = Label(ctx, form, "", "font14", "muted")
    notice:SetPoint("LEFT", form, "BOTTOMLEFT", 24, 40)
    notice:SetPoint("RIGHT", cancel, "LEFT", -12, 0)

    local summary = CreateFrame("Frame", nil, main)
    summary:SetAllPoints(form)
    C.Panel(summary, "surfaceLow", 24)
    local summaryTitle = Label(ctx, summary, "", "font24", "text")
    summaryTitle:SetPoint("TOPLEFT", 24, -24)
    local card = CreateFrame("Frame", nil, summary)
    card:SetPoint("TOPLEFT", 24, -68)
    card:SetPoint("TOPRIGHT", -24, -68)
    card:SetHeight(124)
    C.Panel(card, "surfaceContainer", 16)
    local listingIcon = C.GameIcon(card, 36)
    listingIcon:SetPoint("TOPLEFT", 18, -18)
    local listingTitle = Label(ctx, card, "", "font20", "text")
    listingTitle:SetPoint("LEFT", listingIcon, "RIGHT", 12, 0)
    listingTitle:SetPoint("RIGHT", -248, 0)
    local listingDetail = C.Text(card, "", "font14", "muted")
    listingDetail:SetPoint("TOPLEFT", 66, -54)
    listingDetail:SetPoint("BOTTOMRIGHT", -20, 16)
    listingDetail:SetJustifyV("TOP")
    listingDetail:SetMaxLines(2)
    local unlist = C.Button(card, UI:T("delist"), 116, function() page:Unlist() end,
        { variant = "tonal", height = 36 })
    unlist:SetPoint("TOPRIGHT", -14, -18)
    local edit = C.Button(card, UI:T("edit"), 88, function() page:Edit() end,
        { variant = "tonal", height = 36 })
    edit:SetPoint("RIGHT", unlist, "LEFT", -8, 0)

    local applicantsHeading = Label(ctx, summary, UI:T("applicants"), "font18", "text")
    applicantsHeading:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -18)
    local applicantsCount = Label(ctx, summary, "", "font14", "muted")
    applicantsCount:SetPoint("LEFT", applicantsHeading, "RIGHT", 10, 0)
    local applicantsList = C.List(summary, 520, 120, 56, function() end)
    applicantsList:SetPoint("TOPLEFT", applicantsHeading, "BOTTOMLEFT", 0, -8)
    applicantsList:SetGutter(14)
    applicantsList:SetStyle({ alternateRows = true, selectionFill = false, selectionMark = false, radius = 8 })
    local applicantsEmpty = Label(ctx, summary, UI:T("noApplicants"), "font14", "muted")
    applicantsEmpty:SetPoint("TOPLEFT", applicantsList, "TOPLEFT", 8, -12)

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

    local roster = CreateFrame("Frame", nil, main)
    roster:SetHeight(96)
    roster:SetPoint("BOTTOMLEFT")
    roster:SetPoint("BOTTOMRIGHT")
    C.Panel(roster, "surfaceLow", 24)
    local rosterTitle = Label(ctx, roster, UI:T("yourGroup"), "font20", "text")
    rosterTitle:SetPoint("TOPLEFT", 20, -16)
    local rosterCount = Label(ctx, roster, "", "font14", "muted")
    rosterCount:SetPoint("LEFT", rosterTitle, "RIGHT", 12, 0)
    local rosterNames = Label(ctx, roster, "", "font14", "text")
    rosterNames:SetPoint("BOTTOMLEFT", 20, 16)
    rosterNames:SetPoint("RIGHT", -20, 0)
    local groupSlots = UI.Members:CreateRoster(roster, 26, 6)
    groupSlots:SetPoint("TOPRIGHT", -20, -16)

    function page:LayoutDrawer()
        local inset = presets:GetWidth() + 16
        main:SetPoint("TOPRIGHT", container, "TOPRIGHT", -inset, 0)
        main:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -inset, 0)
        self.layoutWidth = nil
        if self.width then self:Reflow(self.width, self.height) end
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
        for _, button in pairs(roleChecks) do button:SetEnabled(enabled) end
        presets:SetEnabled(enabled and not self.listing)
    end

    function page:SyncRoles(external)
        if external and not self.rolesEdited then self.draft.roles = CopyRoles(self.group:GetRoles()) end
        local solo = not Roster:GetAuthority().isGrouped
        roleBar:SetShown(solo)
        for key, button in pairs(roleChecks) do button:SetValue(self.draft.roles[key]) end
    end

    function page:SyncForm()
        local data = self.draft
        local names = {}
        for _, id in ipairs(data.activityIDs) do
            local entry = self.group:GetActivity(id)
            if entry and entry.name then names[#names + 1] = entry.name end
        end
        activity:SetValue(data.activityIDs[1], #names > 0 and table.concat(names, " · ") or UI:PageText("chooseActivity"))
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
        local names = {}
        for index, member in ipairs(members) do names[index] = member.name end
        ctx:SetText(rosterNames, table.concat(names, " · "))
        groupSlots:Update(members, UI:MemberCounts(members), authority.isRaid and 40 or 5)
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
            form:Hide()
            summary:Show()
            ctx:SetText(summaryTitle, self.group:T("recruiting"))
            local act = listing.activityID and self.group:GetActivity(listing.activityID)
            UI:SetActivityIcon(listingIcon, act or { categoryID = listing.categoryID })
            ctx:SetText(listingTitle, listing.activityName or UI:T("unknown"))
            ctx:SetText(listingDetail, listing.comment or "")
            self:SyncApplicants()
        else
            summary:Hide()
            form:Show()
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
        self:LayoutDrawer()
        self:SyncListing()
        self:SyncRoster()
    end

    function page:Leave()
        if not self.active then return end
        self.active = nil
        E:OffOwner(self)
        if picker then picker:Close() end
        ctx:CloseMenu()
        UI.Native:ReleaseComment()
        presets:Leave()
        Roster:Release(self)
        self.group:Detach(self)
        applicantsList:Clear()
        self.applicantByKey = {}
        self.comment, self.editing, self.copyComment, self.listing, self.message = nil, nil, nil, nil, nil
    end

    function page:Reflow(width, height)
        self.width, self.height = width, height
        if self.layoutWidth == width and self.layoutHeight == height then return end
        local listWidth = math.max(120, width - presets:GetWidth() - 64)
        if self.layoutWidth ~= width then
            applicantsList:SetWidth(listWidth)
        end
        if self.layoutHeight ~= height then
            description:SetHeight(math.max(96, math.min(220, height - 420)))
            applicantsList:SetViewport(math.max(80, height - 388))
            presets:Reflow(height)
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

    function page:GetMinSize() return 840, 600 end

    return page
end
