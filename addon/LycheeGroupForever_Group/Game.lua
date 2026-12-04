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
            if C.InChatLockdown() then G.Results:Reset(G.Search.category) else G.Results:QueueFull() end
        end
        if not G.Listing:IsPending() then
            G.Listing:Restore()
            G:Notify("listing")
        end
    end,
}

local dispatch = {
    LFG_LIST_AVAILABILITY_UPDATE = function()
        G.Catalog:Invalidate()
        if G.Search.state == "done" then G.Results:QueueFull() end
        if not G.Listing:IsPending() then G.Listing:Restore() end
        G:Notify("activities")
    end,
    LFG_LIST_SEARCH_RESULTS_RECEIVED = function() G.Search:Complete() end,
    LFG_LIST_SEARCH_FAILED = function(reason) G.Search:OnSearchFailed(reason) end,
    LFG_LIST_UPDATE_SEARCH_RESULTS = function()
        if G.Search.state == "done" then G.Results:QueueFull() end
    end,
    LFG_LIST_SEARCH_RESULT_UPDATED = function(id)
        if G.Search.state == "done" then G.Results:QueueUpdate(id) end
    end,
    LFG_LIST_ACTIVE_ENTRY_UPDATE = function(created) G.Listing:OnEntryUpdate(created) end,
    LFG_LIST_ENTRY_CREATION_FAILED = function() G.Listing:OnCreationFailed() end,
    LFG_LIST_ROLE_UPDATE = function() G:Notify("roles") end,
    PLAYER_LEVEL_UP = function() G.Results:InvalidateView() end,
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = function() G.Results:InvalidateView() end,
    ADDON_RESTRICTION_STATE_CHANGED = function() Game:Schedule("groupRestriction", 0) end,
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
            G.Results:InvalidateView()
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
    local watchResults = G.Search.state == "done"
    local watchListing = creating or G.Listing:IsPending()
    SetEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED", watchSearch)
    SetEvent("LFG_LIST_SEARCH_FAILED", watchSearch)
    SetEvent("LFG_LIST_UPDATE_SEARCH_RESULTS", watchResults)
    SetEvent("LFG_LIST_SEARCH_RESULT_UPDATED", watchResults)
    SetEvent("LFG_LIST_ENTRY_CREATION_FAILED", watchListing)
    SetEvent("LFG_LIST_ROLE_UPDATE", watchListing)
    SetEvent("PLAYER_LEVEL_UP", searching)
    SetEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", searching)
    SetEvent("ADDON_RESTRICTION_STATE_CHANGED", searching or creating or watchResults)
    if not searching and not creating and not watchResults then self:Cancel("groupRestriction") end
    for event in pairs(G.Relations.events) do SetEvent(event, G.Relations.count > 0) end

    if creating and not rosterToken then
        rosterToken = E:On(E.ROSTER_CHANGED, function()
            G:Notify("roster")
            G:Notify("permissions")
        end, self)
        roster:Acquire(self)
    elseif not creating and rosterToken then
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
