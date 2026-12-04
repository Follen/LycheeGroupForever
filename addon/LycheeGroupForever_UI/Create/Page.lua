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

local function Playstyles()
    return {
        { value = 0, label = UI:T("none") },
        { value = 1, label = UI:PageText("playstyleLearning") },
        { value = 2, label = UI:PageText("playstyleRelaxed") },
        { value = 3, label = UI:PageText("playstyleSerious") },
        { value = 4, label = UI:PageText("playstyleExpert") },
    }
end

UI.Pages.create = function(host, container, ctx)
    local C = ctx.C
    local page = {}
    local main = CreateFrame("Frame", nil, container)
    main:SetPoint("TOPLEFT")
    main:SetPoint("BOTTOMLEFT")
    local form = CreateFrame("Frame", nil, main)
    form:SetPoint("TOPLEFT")
    form:SetPoint("BOTTOMRIGHT", 0, 112)
    C.Panel(form, "surface", 24)
    local picker
    local presets = UI:NewPresetsDrawer(container, ctx, function() return page:Payload() end,
        function(preset) page:ApplyPreset(preset) end, function() page:LayoutDrawer() end)

    local formTitle = Label(ctx, form, UI:T("create"), "font24", "text")
    formTitle:SetPoint("TOPLEFT", 24, -24)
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
    local description = C.Field(fields, 340, 118)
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

    local requirements = CreateFrame("Frame", nil, fields)
    requirements:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -12)
    requirements:SetPoint("TOPRIGHT", description, "BOTTOMRIGHT", 0, -12)
    requirements:SetHeight(114)
    local friendly = C.Checkbox(requirements, function(value)
        page.draft.newPlayerFriendly = value
    end, { size = 32, boxSize = 18, radius = 5 })
    friendly:SetPoint("TOPLEFT")
    local friendlyLabel = Label(ctx, requirements, UI:T("newPlayerFriendly"), "font16", "text")
    friendlyLabel:SetPoint("LEFT", friendly, "RIGHT", 4, 0)
    local playstyleLabel = Label(ctx, requirements, UI:PageText("playstyle"), "font16", "text")
    playstyleLabel:SetPoint("TOPLEFT", 0, -44)
    local voiceLabel = Label(ctx, requirements, UI:T("voice"), "font16", "text")
    voiceLabel:SetPoint("TOP", playstyleLabel, "TOP")
    local playstyle = C.Choice(requirements, 220, Playstyles, function(value) page.draft.generalPlaystyle = value end)
    playstyle:SetHeight(40)
    playstyle:SetPoint("TOPLEFT", 0, -70)
    local voice = C.Choice(requirements, 220, function() return page:VoiceOptions() end, function(value)
        page.draft.voiceMode = value
    end)
    voice:SetHeight(40)
    voice:SetPoint("TOPRIGHT", 0, -70)

    local roleBar = CreateFrame("Frame", nil, fields)
    roleBar:SetPoint("TOPLEFT", requirements, "BOTTOMLEFT", 0, -12)
    roleBar:SetPoint("TOPRIGHT", requirements, "BOTTOMRIGHT", 0, -12)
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
        { variant = "filled", height = 40 })
    submit:SetPoint("BOTTOMRIGHT", -24, 20)
    local cancel = C.Button(form, UI:T("cancel"), 96, function() page:CancelEdit() end, { height = 40 })
    cancel:SetPoint("RIGHT", submit, "LEFT", -8, 0)
    local notice = Label(ctx, form, "", "font14", "muted")
    notice:SetPoint("LEFT", form, "BOTTOMLEFT", 24, 40)
    notice:SetPoint("RIGHT", cancel, "LEFT", -12, 0)

    local summary = CreateFrame("Frame", nil, main)
    summary:SetAllPoints(form)
    C.Panel(summary, "surface", 24)
    local summaryTitle = Label(ctx, summary, "", "font24", "text")
    summaryTitle:SetPoint("TOPLEFT", 24, -24)
    local card = CreateFrame("Frame", nil, summary)
    card:SetPoint("TOPLEFT", 24, -76)
    card:SetPoint("TOPRIGHT", -24, -76)
    card:SetHeight(166)
    C.Panel(card, "surfaceLow", 16)
    local listingIcon = C.Icon(card, 32)
    listingIcon:SetPoint("TOPLEFT", 20, -20)
    local listingTitle = Label(ctx, card, "", "font24", "text")
    listingTitle:SetPoint("LEFT", listingIcon, "RIGHT", 12, 0)
    listingTitle:SetPoint("RIGHT", -20, 0)
    local listingDetail = C.Text(card, "", "font16", "muted")
    listingDetail:SetPoint("TOPLEFT", 64, -62)
    listingDetail:SetPoint("BOTTOMRIGHT", -20, 54)
    listingDetail:SetJustifyV("TOP")
    listingDetail:SetMaxLines(2)
    local unlist = C.Button(card, UI:T("delist"), 126, function() page:Unlist() end, { height = 40 })
    unlist:SetPoint("BOTTOMRIGHT", -12, 12)
    local edit = C.Button(card, UI:T("edit"), 100, function() page:Edit() end, { variant = "tonal", height = 40 })
    edit:SetPoint("RIGHT", unlist, "LEFT", -8, 0)
    local summaryNotice = Label(ctx, summary, "", "font14", "muted")
    summaryNotice:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -12)
    summaryNotice:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    summary:Hide()

    local roster = CreateFrame("Frame", nil, main)
    roster:SetHeight(96)
    roster:SetPoint("BOTTOMLEFT")
    roster:SetPoint("BOTTOMRIGHT")
    C.Panel(roster, "surface", 24)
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
            newPlayerFriendly = data.newPlayerFriendly, generalPlaystyle = data.generalPlaystyle,
            voiceMode = data.voiceMode, roles = not Roster:GetAuthority().isGrouped and CopyRoles(data.roles) or nil,
        }
    end

    function page:VoiceOptions()
        local entries = {}
        for index, value in ipairs(self.group:GetVoiceOptions()) do
            entries[index] = { value = value.mode, label = value.label, disabled = not value.enabled }
        end
        return entries
    end

    function page:ResetDraft()
        local categories = self.group:GetCategories()
        self.draft = {
            categoryID = categories[1] and categories[1].id or 2, activityIDs = {},
            roles = CopyRoles(self.group:GetRoles()), voiceMode = self.group:GetActiveVoiceMode(),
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
            elseif self.resetComment then native:ClearText() end
            self.resetComment = nil
        else ctx:SetText(unavailable, reason or UI:T("nativeUnavailable")) end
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
        friendly:SetEnabled(enabled)
        playstyle:SetEnabled(enabled and not self.editing)
        voice:SetEnabled(enabled)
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
        friendly:SetValue(data.newPlayerFriendly)
        local playstyleName
        for _, option in ipairs(Playstyles()) do
            if option.value == data.generalPlaystyle then playstyleName = option.label; break end
        end
        playstyle:SetValue(data.generalPlaystyle, playstyleName or UI:PageText("choosePlaystyle"))
        local voiceName
        for _, option in ipairs(self:VoiceOptions()) do
            if option.value == data.voiceMode then voiceName = option.label; break end
        end
        voice:SetValue(data.voiceMode, voiceName or UI:T("voiceNone"))
        self:SyncRoles()
        self:Validate()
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
            listingIcon:SetTexture(A.ActivityLabels.CategoryIcon(listing.categoryID))
            ctx:SetText(listingTitle, listing.activityName or UI:T("unknown"))
            ctx:SetText(listingDetail, listing.comment or "")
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
            newPlayerFriendly = preset.newPlayerFriendly, generalPlaystyle = preset.generalPlaystyle,
            voiceMode = preset.voiceMode, roles = CopyRoles(preset.roles or self.group:GetRoles()),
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
            newPlayerFriendly = listing.newPlayerFriendly, generalPlaystyle = listing.generalPlaystyle,
            voiceMode = listing.voiceMode, roles = CopyRoles(self.group:GetRoles()),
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
        self.comment, self.editing, self.copyComment, self.listing, self.message = nil, nil, nil, nil, nil
    end

    function page:Reflow(width, height)
        self.width, self.height = width, height
        if self.layoutWidth == width and self.layoutHeight == height then return end
        if self.layoutWidth ~= width then
            local fieldsWidth = math.max(20, width - presets:GetWidth() - 64)
            local half = (fieldsWidth - 12) / 2
            playstyle:SetWidth(half)
            voice:SetWidth(half)
            voiceLabel:SetPoint("TOPLEFT", requirements, "TOPLEFT", half + 12, -44)
            friendly:SetHitRectInsets(0, -math.max(0, fieldsWidth - 32), 0, 0)
        end
        if self.layoutHeight ~= height then
            description:SetHeight(math.max(84, math.min(188, height - 548)))
            presets:Reflow(height)
        end
        self.layoutWidth, self.layoutHeight = width, height
        if picker then picker:Reflow() end
    end

    function page:OnPreferencesChanged(changes)
        if not self.active then return end
        if changes["settings.font"] or changes["settings.fontScale"] then UI.Native:SyncFont() end
        if changes["settings.memberIconShape"] or changes["settings.memberLeaderMark"] then self:SyncRoster() end
    end

    function page:GetMinSize() return 840, 632 end

    return page
end
