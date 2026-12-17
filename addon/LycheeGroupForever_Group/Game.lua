local _, G = ...
local A = _G.LycheeGroupForever
local C, E, roster = A.Platform.Compat, A.Events, A.Platform.Roster
local Game = {}
G.Game = Game

local frame, updating, rosterToken
local due, registered = {}, {}
local work = {
    groupResults = function() G.Results:Flush() end,
    groupRestriction = function()
        G.Relations:Invalidate()
        if G.Search.state == "done" then
            if C.InChatLockdown() then G.Results:Reset(G.Search.category)
            elseif G:HasViews("search") then
                G.Results:QueueBackgroundRefresh()
                G.Results:QueueDecorations()
            end
        end
        if not G.Listing:IsPending() then
            G.Listing:Restore()
            if G.Apply then G.Apply:SyncListing() end
            if G.WhisperMonitor then G.WhisperMonitor:SyncListing() end
            G:Notify("listing")
        end
    end,
}

local function CheckListingAuthority()
    if not rosterToken and G.Listing:IsActive() and G.Listing:CanManage() then
        G.Apply:SyncListing()
        G.WhisperMonitor:SyncListing()
    end
end

local dispatch = {
    LFG_LIST_AVAILABILITY_UPDATE = function()
        G.Catalog:Invalidate()
        if not G.Listing:IsPending() then
            G.Listing:Restore()
            G.Apply:SyncListing()
            G.WhisperMonitor:SyncListing()
        end
        G:Notify("activities")
    end,
    LFG_LIST_SEARCH_RESULTS_RECEIVED = function() G.Search:Complete() end,
    LFG_LIST_SEARCH_FAILED = function(reason) G.Search:OnSearchFailed(reason) end,
    LFG_LIST_UPDATE_SEARCH_RESULTS = function()
        if G:HasViews("search") and G.Search.state == "done" then G.Results:QueueBackgroundRefresh() end
    end,
    LFG_LIST_SEARCH_RESULT_UPDATED = function(id)
        if G:HasViews("search") and G.Search.state == "done" then
            G.Results:QueueUpdate(id)
        elseif G.Apply and G.Apply:HasActiveApplications() and G.Preferences.PositiveID(C.CleanValue(id)) then
            local info = C.CleanValue(C_LFGList.GetSearchResultInfo(id))
            if type(info) == "table" and C.CleanValue(info.isDelisted) == true then
                G.Apply:OnListingDelisted(C.CleanValue(info.partyGUID))
            end
        end
    end,
    LFG_LIST_ACTIVE_ENTRY_UPDATE = function(created) G.Listing:OnEntryUpdate(created) end,
    LFG_LIST_ENTRY_CREATION_FAILED = function() G.Listing:OnCreationFailed() end,
    LFG_LIST_ENTRY_EXPIRED_TIMEOUT = function() G.Listing:OnEntryExpired("listingExpired") end,
    LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS = function() G.Listing:OnEntryExpired("listingExpiredFull") end,
    LFG_LIST_ROLE_UPDATE = function()
        G.Listing:OnRoleUpdate()
        G:Notify("roles")
        G.Results:InvalidatePlayerRole()
    end,
    PLAYER_ROLES_ASSIGNED = function() G.Results:InvalidatePlayerRole() end,
    GROUP_ROSTER_UPDATE = function()
        G.Results:InvalidatePlayerRole()
        CheckListingAuthority()
    end,
    PARTY_LEADER_CHANGED = CheckListingAuthority,
    PLAYER_TALENT_UPDATE = function() G.Results:InvalidatePlayerRole() end,
    ACTIVE_TALENT_GROUP_CHANGED = function() G.Results:InvalidatePlayerRole() end,
    PLAYER_LEVEL_UP = function()
        if not G:HasViews("search") or G.Search.state ~= "done" then return end
        local filters = G:GetFilters()
        if filters.minLevel or filters.maxLevel then G.Results:QueueDecorations() end
    end,
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = function()
        if not G:HasViews("search") or G.Search.state ~= "done" then return end
        local filters = G:GetFilters()
        if filters.sameSpec or filters.sameClassRole then G.Results:QueueDecorations() end
    end,
    ADDON_RESTRICTION_STATE_CHANGED = function() Game:Schedule("groupRestriction", 0) end,
    CHAT_MSG_ADDON = function(...) if G.Apply then G.Apply:OnAddonMessage(...) end end,
    CHAT_MSG_WHISPER = function(...) G.WhisperMonitor:OnWhisperIncoming(...) end,
    CHAT_MSG_WHISPER_INFORM = function(...) G.WhisperMonitor:OnWhisperOutgoing(...) end,
    PARTY_INVITE_CANCEL = function() G.Apply:ClearInvite() end,
    GROUP_JOINED = function()
        G.Apply:ClearInvite(true)
        if G.Listing:IsActive() and not G.Listing:IsPending() then
            G.Listing:Restore(nil, true)
            G.Apply:SyncListing()
            G.WhisperMonitor:SyncListing()
            G:Notify("listing")
        end
    end,
    PARTY_INVITE_REQUEST = function(...) if G.Apply then G.Apply:OnPartyInviteRequest(...) end end,
    CHAT_MSG_SYSTEM = function(...) if G.Apply then G.Apply:OnSystemMessage(...) end end,
}

local function StopIfClean()
    if updating and not next(due) then
        updating = nil
        frame:SetScript("OnUpdate", nil)
    end
end

local function RunDue(name, now)
    if due[name] and due[name] <= now then
        due[name] = nil
        StopIfClean()
        work[name]()
    end
end

local function Flush()
    local now = GetTime()
    RunDue("groupRestriction", now)
    RunDue("groupResults", now)
end

function Game:Schedule(name, delay)
    if not frame then return end
    due[name] = GetTime() + delay
    if not updating then
        updating = true
        frame:SetScript("OnUpdate", Flush)
    end
end

function Game:Cancel(name)
    due[name] = nil
    StopIfClean()
end

local function OnEvent(_, event, ...)
    local handler = dispatch[event]
    if handler then
        handler(...)
    else
        local source = G.Relations.events[event]
        if source then
            G.Relations:Invalidate(source)
            if G:HasViews("search") and G.Search.state == "done" then G.Results:QueueDecorations() end
            G:Notify("relations")
        end
    end
end

local function SetEvent(event, enabled)
    if enabled and not registered[event] then
        frame:RegisterEvent(event)
        registered[event] = true
    elseif not enabled and registered[event] then
        frame:UnregisterEvent(event)
        registered[event] = nil
    end
end

function Game:RefreshSubscriptions()
    if not frame then return end
    local searching, creating = G:HasViews("search"), G:HasViews("create")
    local watchSearch = G.Search:WatchesNativeSearch()
    local watchResults = searching and G.Search.state == "done"
    local watchListing = creating or G.Listing:IsPending()
    local watchApply = G.Apply and G.Apply:NeedsEvents() or false
    local watchApps = G.Apply and G.Apply:HasActiveApplications() or false
    local watchCreate = G.WhisperMonitor and G.WhisperMonitor:IsActive() or false
    local watchWhispers = watchCreate or G:HasViews("contacts") or G:GetContactCounts() > 0
    local needRoster = creating or watchCreate
    local watchAuthority = not needRoster and G.Listing:IsActive()

    SetEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED", watchSearch)
    SetEvent("LFG_LIST_SEARCH_FAILED", watchSearch)
    SetEvent("LFG_LIST_UPDATE_SEARCH_RESULTS", watchResults)
    SetEvent("LFG_LIST_SEARCH_RESULT_UPDATED", watchResults or watchApps)
    SetEvent("LFG_LIST_ENTRY_CREATION_FAILED", watchListing)
    SetEvent("LFG_LIST_ENTRY_EXPIRED_TIMEOUT", watchListing or G.Listing:IsActive())
    SetEvent("LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS", watchListing or G.Listing:IsActive())
    SetEvent("LFG_LIST_ROLE_UPDATE", watchListing or searching)
    SetEvent("PLAYER_ROLES_ASSIGNED", searching)
    SetEvent("GROUP_ROSTER_UPDATE", searching or watchAuthority)
    SetEvent("PARTY_LEADER_CHANGED", watchAuthority)
    SetEvent("PLAYER_TALENT_UPDATE", searching)
    SetEvent("ACTIVE_TALENT_GROUP_CHANGED", searching)
    SetEvent("PLAYER_LEVEL_UP", searching)
    SetEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", searching)
    SetEvent("ADDON_RESTRICTION_STATE_CHANGED", searching or creating or watchResults)
    SetEvent("CHAT_MSG_ADDON", watchApply)
    SetEvent("CHAT_MSG_WHISPER", watchWhispers)
    SetEvent("CHAT_MSG_WHISPER_INFORM", watchWhispers)
    local listing = G.Listing:GetView()
    local watchInvite = watchApps or listing and listing.mode == "self"
    SetEvent("PARTY_INVITE_REQUEST", watchInvite)
    SetEvent("PARTY_INVITE_CANCEL", watchInvite)
    SetEvent("GROUP_JOINED", watchInvite or watchCreate)
    SetEvent("CHAT_MSG_SYSTEM", watchApps)
    if not searching and not creating and not watchResults then self:Cancel("groupRestriction") end
    for event in pairs(G.Relations.events) do SetEvent(event, G.Relations.count > 0) end

    if needRoster and not rosterToken then
        rosterToken = E:On(E.ROSTER_CHANGED, function()
            if G.Apply then G.Apply:OnRosterChanged() end
            if G.WhisperMonitor then G.WhisperMonitor:OnRosterChanged() end
            G:Notify("roster")
            G:Notify("permissions")
        end, self)
        roster:Acquire(self)
    elseif not needRoster and rosterToken then
        E:Off(rosterToken)
        rosterToken = nil
        roster:Release(self)
    end
end

function Game:Initialize()
    if frame then return end
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", OnEvent)
    SetEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
    SetEvent("LFG_LIST_AVAILABILITY_UPDATE", true)
    self:RefreshSubscriptions()
end
