local _, G = ...
local A = _G.LycheeGroupForever
local C, E, registry = A.Platform.Compat, A.Events, A.Registry
local P, F = G.Preferences, G.FilterSort
local views, current, extras, filterCache = {}, nil, {}, {}
local Wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
local requestedActivities, initialized
G.CHANGED = "GROUP_CHANGED"
G.Roster = A.Platform.Roster

function G:Notify(kind, ...)
    if kind == "applications" or kind == "applicants" then self.WhisperMonitor:Invalidate() end
    if (kind == "listing" or kind == "applications" or kind == "applicants" or kind == "whispers") and A.Floating and A.Floating.initialized then
        A.Floating:Update()
    end
    E:Emit(self.CHANGED, kind, ...)
end

function G:Subscribe(callback, owner)
    local token = E:On(self.CHANGED, callback, owner)
    return function() return E:Off(token) end
end

function G:HasViews(kind)
    for _, value in pairs(views) do
        if not kind or value == kind then return true end
    end
    return false
end

local function EnsureNotes()
    if A:GetSetting("notesEnabled") and A:GetSetting("notesHasRecords") then A:EnsureModule("notes") end
end

function G:Attach(owner, kind)
    assert(owner ~= nil, "group view requires an owner")
    kind = kind or "search"
    assert(kind == "search" or kind == "create" or kind == "contacts", "unknown group view")
    if views[owner] == kind then return end
    if views[owner] then self:Detach(owner) end
    views[owner] = kind
    if kind == "contacts" then self.Game:RefreshSubscriptions(); return end
    if kind == "search" then
        current = current or A.FindPreferences:InitialCategory()
        self.Search:SelectCategory(current)
        if self.Search.state == "done" then
            if C.InChatLockdown() then self.Results:Reset(self.Search.category)
            else self.Results:Resume() end
        end
        self.Results:SetFilters(self:GetFilters())
        EnsureNotes()
    end
    self.Relations:Acquire(owner)
    self.Game:RefreshSubscriptions()
    if not requestedActivities then requestedActivities = C.RequestAvailableActivities() end
end

function G:Detach(owner)
    local kind = views[owner]
    if not kind then return end
    views[owner] = nil
    if kind ~= "contacts" then self.Relations:Release(owner) end
    if kind == "search" and not self:HasViews("search") then self.Search:SuspendBrowse() end
    self.Game:RefreshSubscriptions()
end

function G:GetFilters(category)
    category = tostring(P.CategoryID(category) or P.CategoryID(current) or tonumber(A.FindPreferences:InitialCategory()))
    local cached = filterCache[category]
    if cached then return cached end
    local filters = A.FindPreferences:Category(category)
    local session = extras[category]
    if session then filters.keyword = session.keyword end
    cached = P.Normalize(filters, category)
    filterCache[category] = cached
    return cached
end

function G:SetCategory(category)
    local id = P.CategoryID(category)
    if not id then return false, self:T("invalidActivity") end
    current = tostring(id)
    filterCache[current] = nil
    self.Search:SelectCategory(id)
    local ok, reason = A.FindPreferences:SetCategory(current)
    if self:HasViews("search") then self.Results:SetFilters(self:GetFilters()) end
    return ok, reason
end

function G:SetFilters(changes)
    if type(changes) ~= "table" then return false, self:T("invalidAction") end
    local currentFilters = self:GetFilters()
    local filters = {}
    for key, value in pairs(currentFilters) do filters[key] = value end
    for key, value in pairs(changes) do
        if filters[key] == nil or key == "category" then return false, self:T("unknownSetting", tostring(key)) end
        filters[key] = value
    end
    if changes.intent == nil and changes.lycheeOnly ~= nil then filters.intent = changes.lycheeOnly and "lychee" or "team" end
    local category = filters.category
    filters = P.Normalize(filters, category)
    local session = { keyword = filters.keyword }
    filters.category, filters.keyword = nil, nil
    local ok, reason = A.FindPreferences:SetFilters(category, filters)
    if not ok then return false, reason end
    extras[category] = session
    filterCache[category] = nil
    if self:HasViews("search") then
        EnsureNotes()
        self.Results:SetFilters(self:GetFilters(category))
    end
    return true
end

function G:SearchFromClick(category, activities)
    category = category or current or A.FindPreferences:InitialCategory()
    local id = P.CategoryID(category)
    if id and tostring(id) ~= current then
        local ok, reason = self:SetCategory(category)
        if not ok then return false, reason end
    end
    if id and activities == nil then
        local filters = self:GetFilters(id)
        if next(filters.selectedActivities) or next(filters.selectedGroups) then
            activities = {}
            self.Catalog:GetGroups(id)
            for _, activity in ipairs(self.Catalog:GetActivities(id)) do
                if F.ActivitySelected(activity, filters) then activities[#activities + 1] = activity.id end
            end
        end
    end
    return self.Search:StartFromClick(category, activities)
end

function G:GetCategories() return self.Catalog:GetCategories() end
function G:GetCategory(key) return self.Catalog:GetCategory(key) end
function G:GetActivity(id) return self.Catalog:GetActivity(id) end
function G:GetActivities(key) return self.Catalog:GetActivities(key) end
function G:GetActivityGroups(key) return self.Catalog:GetGroups(key) end
function G:GetSearchState() return self.Search:GetState() end
function G:GetSearchError() return self.Search:GetSearchError() end
function G:IsResultsSyncing() return self.Results:IsSyncing() end
function G:SubmitPendingSearchFromClick() return self.Search:SubmitPendingFromClick() end
function G:GetResultsView() return self.Results:GetView() end
function G:GetResult(id) return self.Results:GetResult(id) end
function G:GetResultDetails(id) return self.Results:GetDetails(id) end
function G:GetSnapshot() return self.Results:GetSnapshot() end
function G:GetChangedResults() return self.Results:GetChangedResults() end
function G:GetIDsForNote(key) return self.Results:GetIDsForNote(key) end
function G:WhisperResult(id, guid, leader, message) return self.Whisper:Send(id, guid, leader, message) end
function G:CanInviteResult(result) return self.Whisper:CanInviteResult(result) end
function G:InviteResult(id, guid, leader) return self.Whisper:Invite(id, guid, leader) end
function G:ApplyToResult(id, guid, leader, roles, note) return self.Apply:ApplyToResult(id, guid, leader, roles, note) end
function G:ReportResult(id, guid, leader, kind) return self.Whisper:ReportResult(id, guid, leader, kind) end
function G:DeclineApplicationInvite(guid) return self.Apply:DeclineApplicationInvite(guid) end
function G:AcceptApplicationInvite(guid) return self.Apply:AcceptApplicationInvite(guid) end
function G:CancelApplication(partyGUID) return self.Apply:CancelApplication(partyGUID) end
function G:GetActiveApplicationsView() return self.Apply:ActiveView() end
function G:GetApplications(categoryID) return self.Apply:GetApplications(categoryID) end
function G:GetApplicationForGUID(partyGUID) return self.Apply:GetApplicationForGUID(partyGUID) end
function G:GetActiveApplicationCount() return self.Apply:GetActiveApplicationCount() end
function G:GetApplicants() return self.Apply:GetApplicants() end
function G:GetApplicantCount() return self.Apply:GetApplicantCount() end
function G:InviteApplicant(key) return self.Apply:InviteApplicant(key) end
function G:DeclineApplicant(key) return self.Apply:DeclineApplicant(key) end
function G:TrackContact(id, guid, leader)
    local ok, reason, row, target = self.Whisper:ValidateTarget(id, guid, leader)
    if not ok then return nil, reason end
    return self.WhisperMonitor:Track(row, target)
end
function G:GetContactsView(tab) return self.WhisperMonitor:ContactsView(tab) end
function G:GetContact(key) return self.WhisperMonitor:Contact(key) end
function G:GetContactCounts() return self.WhisperMonitor:ContactCounts() end
function G:ReplyContact(key, text) return self.WhisperMonitor:ReplyContact(key, text) end
function G:MarkAllContactsRead() return self.WhisperMonitor:ReadAllContacts() end
function G:MarkContactRead(key) return self.WhisperMonitor:ReadContact(key) end
function G:DismissContact(key) return self.WhisperMonitor:DismissContact(key) end
function G:GetIncomingView(role, uninvited, floating) return self.WhisperMonitor:IncomingView(role, uninvited, floating) end
function G:CanAcceptInvite(guid) return self.Apply:CanAcceptInvite(guid) end
function G:GetWhispers(filterMode)
    EnsureNotes()
    return self.WhisperMonitor:GetEntries(filterMode)
end
function G:GetWhisperCount() return self.WhisperMonitor:GetCounts() end
function G:MarkWhispersRead(key) return self.WhisperMonitor:MarkRead(key) end
function G:InviteWhisper(key) return self.WhisperMonitor:InviteSender(key) end
function G:ReplyWhisper(key, text) return self.WhisperMonitor:ReplySender(key, text) end
function G:DismissWhisper(key) return self.WhisperMonitor:DismissSender(key) end
function G:ClearWhispers() return self.WhisperMonitor:Clear() end
function G:GetListing() return self.Listing:GetListing() end
function G:CanManageListing() return self.Listing:CanManage() end
function G:Publish(data) return self.Listing:Publish(data) end
function G:Update(data) return self.Listing:Update(data) end
function G:RemoveListing() return self.Listing:RemoveListing() end
function G:IsListingPending() return self.Listing:IsPending() end
function G:ConsumeListingResult() return self.Listing:ConsumeResult() end
function G:GetRoles() return self.Listing:GetRoles() end
function G:GetSavedRoles() return self.Listing:GetSavedRoles() end
function G:SetRoles(roles) return self.Listing:SetRoles(roles) end
function G:GetVoiceOptions() return self.Voice:GetOptions() end
function G:GetActiveVoiceMode() return self.Voice:GetActiveMode() end
function G:GetCreationPresets() return self.CreationPresets:Get() end
function G:SaveCreationPreset(data, id) return self.CreationPresets:Save(data, id) end
function G:RemoveCreationPreset(id) return self.CreationPresets:Remove(id) end

function G:Initialize()
    if initialized then return true end
    initialized = true
    self.Listing:Restore()
    self.Game:Initialize()
    self.Apply:Initialize()
    self.playerDecorators = registry:GetPlayerDecorators()
    self.AutoWhisper:Configure(self:GetAutoWhisperSettings())
    self.WhisperMonitor:Initialize()
    E:On(E.CONTRIBUTION_REGISTERED, function(kind)
        if kind == "playerDecorator" then
            self.playerDecorators = registry:GetPlayerDecorators()
            if self:HasViews("search") then self.Results:NoteChanged() end
        end
    end, self)
    E:On("notes:changed", function(keys)
        if not self:HasViews("search") then return end
        for key in pairs(keys) do self.Results:NoteChanged(key) end
    end, self)
    E:On(E.BLOCKED_LEADERS_CHANGED, function()
        self.WhisperMonitor:RemoveBlocked()
        if self:HasViews("search") then self.Results:QueueRebuild() end
    end, self)
    E:On(E.CONFIGURATION_CHANGED, function(changes)
        if changes["settings.autoWhisper"] then self.AutoWhisper:Configure(changes["settings.autoWhisper"].new) end
        Wipe(filterCache)
        if self:HasViews("search") then
            if changes["settings.notesEnabled"] or changes["settings.notesHasRecords"] then
                EnsureNotes()
                self.Results:NoteChanged()
            end
            if current and (changes["settings.rememberFilters"] or changes["settings.find.categories." .. current]) then
                self.Results:SetFilters(self:GetFilters())
            end
        end
    end, self)
    return true
end

G:Initialize()
assert(registry:RegisterService("group", G))
assert(registry:RegisterFloatingProvider("group.listing", {
    order = 10, page = "create",
    getSummary = function() return G.Listing:GetFloatingSummary() end,
}))
assert(registry:RegisterFloatingProvider("group.applications", {
    order = 20, page = "find",
    getSummary = function() return G.Apply:GetFloatingSummary() end,
}))
assert(A.Loader:MarkReady("group", G))
