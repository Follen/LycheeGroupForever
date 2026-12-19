local _, G = ...
local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local P = G.Preferences
local S = { state = "idle", failures = 0 }
G.Search = S

local delays = { 5, 10, 20, 40, 60 }
local requestTimeout = 60
local maxEmptyRetries = 2
local emptyRetryDelay = 2

local function IsThrottle(reason)
    reason = C.CleanValue(reason)
    if type(reason) ~= "string" then return false end
    local value = reason:lower()
    return value:find("throttl", 1, true) ~= nil or value:find("rate limit", 1, true) ~= nil
        or value:find("rate_limit", 1, true) ~= nil or value:find("too_many_search", 1, true) ~= nil
end

function S:GetRetryDelay()
    return math.max(0, math.ceil((self.retryAt or 0) - GetTime()))
end

function S:GetState()
    return self.state, self.pending ~= nil, self:GetRetryDelay()
end

function S:GetSearchError()
    if self.state == "throttled" then
        local delay = self:GetRetryDelay()
        if delay > 0 then return G:T("searchThrottled", delay) end
        return G:T("searchRestricted")
    end
    return self.errorKey and G:T(self.errorKey)
end

function S:WatchesNativeSearch()
    return self.inFlight ~= nil or self.drainUntil ~= nil or (G:HasViews("search") and self.state == "done")
end

function S:SelectCategory(category)
    local id = P.CategoryID(category)
    if not id then return false, G:T("invalidActivity") end
    if self.category == id then return true end
    self:EndBrowse()
    self.category = id
    return true
end

function S:ClearRetryTimer()
    if self.retryTimer then
        self.retryTimer:Cancel()
        self.retryTimer = nil
    end
end

function S:ClearInFlight()
    local request = self.inFlight
    self.inFlight = nil
    if request and request.timer then request.timer:Cancel() end
    return request
end

function S:CancelDrainTimer()
    if self.drainTimer then
        self.drainTimer:Cancel()
        self.drainTimer = nil
    end
end

function S:EndBrowse()
    self:ClearRetryTimer()
    self.lastRequest = nil
    self:CancelDrainTimer()
    local request = self:ClearInFlight()
    if request then self.drainUntil = request.expires end
    self.category, self.pending, self.errorKey, self.state, self.failures, self.retryAt = nil, nil, nil, "idle", 0, nil
    G.Results:Reset(nil)
    G.Game:RefreshSubscriptions()
    G:Notify("search")
end

local function SameActivities(left, right)
    if #left ~= #right then return false end
    for i = 1, #left do
        if left[i] ~= right[i] then return false end
    end
    return true
end

function S:ContinuePending()
    self:CancelDrainTimer()
    self.drainUntil = nil
    local request = self.pending
    if request and G:HasViews("search") then
        self:StartRequest(request)
        return true
    end
    G.Game:RefreshSubscriptions()
    return false
end

function S:SuspendBrowse()
    self:ClearRetryTimer()
    if self.state ~= "done" or self.inFlight then return self:EndBrowse() end
    self.pending, self.errorKey, self.failures, self.retryAt = nil, nil, 0, nil
    G.Results:Suspend()
    G.Game:RefreshSubscriptions()
    G:Notify("search")
end

function S:StartFromClick(category, activities)
    local id = P.CategoryID(category)
    if not id then return false, G:T("invalidActivity") end
    local allLevels = A.Configuration and A.Configuration:GetSetting("searchAllLevels") == true or false
    local ids = G.Catalog:ResolveSearchActivityIDs(id, activities, allLevels)
    if #ids == 0 then return false, G:T("invalidActivity") end
    self:SelectCategory(id)
    if self.state == "done" and G.Results:IsSyncing() and self.lastRequest and SameActivities(self.lastRequest.activities, ids) then return true end
    if self.retryTimer and self.lastRequest and SameActivities(self.lastRequest.activities, ids) then return true end
    self:ClearRetryTimer()
    local request = { category = id, activities = ids }
    local now = GetTime()
    if self.drainUntil and self.drainUntil <= now then
        self:CancelDrainTimer()
        self.drainUntil = nil
    end
    if self.inFlight and SameActivities(self.inFlight.activities, ids) then
        self.pending = nil
        return true
    end
    if self.inFlight or self.drainUntil then
        self.pending, self.state = request, "searching"
        if self.drainUntil and not self.drainTimer then
            self.drainTimer = C_Timer.NewTimer(self.drainUntil - now, function() self:ContinuePending() end)
        end
        G:Notify("search")
        return false, G:T("searchQueued")
    end
    if self:GetRetryDelay() > 0 then
        self.pending, self.state = request, "throttled"
        G:Notify("search")
        return false, self:GetSearchError()
    end

    return self:StartRequest(request)
end

function S:StartRequest(request)
    local id, ids = request.category, request.activities
    self.pending, self.errorKey, self.state = nil, nil, "searching"
    request.expires = GetTime() + requestTimeout
    self.inFlight = request
    local previous = self.lastRequest
    self.lastRequest = request
    if previous and previous.category == id and SameActivities(previous.activities, ids) and G.Results:GetCount() > 0 then
        G.Results:Suspend()
    else
        G.Results:Reset(id)
    end
    G.Game:RefreshSubscriptions()
    request.timer = C_Timer.NewTimer(requestTimeout, function()
        if self.inFlight == request then self:Fail("searchTimeout") end
    end)
    local ok, accepted = pcall(C_LFGList.Search, id, 0, 0, nil, false, nil, ids)
    if not ok or C.CleanValue(accepted) == false then
        if self.inFlight == request then self:Fail("searchRestricted", not ok and IsThrottle(accepted)) end
        return false, self:GetSearchError() or G:T("searchRestricted")
    end
    if self.inFlight == request then G:Notify("search") end
    return true
end

function S:SubmitPendingFromClick()
    local request = self.pending
    if not request then return false, G:T("searchRestricted") end
    return self:StartFromClick(request.category, request.activities)
end

local function MatchesActiveCategory(category)
    if not category then return false end
    local _, ids = C_LFGList.GetSearchResults()
    local idList = C.CleanValue(ids)
    if type(idList) ~= "table" or #idList == 0 then return false end
    for index = 1, math.min(5, #idList) do
        local info = C.CleanValue(C_LFGList.GetSearchResultInfo(idList[index]))
        local actIDs = type(info) == "table" and C.CleanValue(info.activityIDs)
        local firstID = type(actIDs) == "table" and C.CleanValue(actIDs[1])
        local act = firstID and G.Catalog:GetActivity(firstID)
        if act and act.categoryID == category then return true end
    end
    return false
end

function S:RetryIfHijacked()
    local request = self.lastRequest
    if not request or request.hijackRetried or self.inFlight or self.retryTimer or not G:HasViews("search") then return false end
    if request.category ~= self.category or self:GetRetryDelay() > 0 then return false end
    request.hijackRetried = true
    return self:StartRequest(request)
end

function S:RetryIfEmpty()
    local request = self.lastRequest
    if not request or self.inFlight or self.retryTimer or not G:HasViews("search") then return false end
    if request.category ~= self.category or self:GetRetryDelay() > 0 then return false end
    local attempt = request.emptyRetries or 0
    if attempt >= maxEmptyRetries then return false end
    request.emptyRetries = attempt + 1
    self.state, self.errorKey = "searching", nil
    self.retryTimer = C_Timer.NewTimer(emptyRetryDelay, function()
        self.retryTimer = nil
        if self.lastRequest == request and G:HasViews("search") and not self.inFlight then
            if MatchesActiveCategory(request.category) then
                self.state = "done"
                G.Results:QueueFull()
                G.Game:RefreshSubscriptions()
                G:Notify("search")
            else
                self:StartRequest(request)
            end
        end
    end)
    G.Game:RefreshSubscriptions()
    G:Notify("search")
    return true
end

function S:Complete()
    if self.drainUntil then
        self:ContinuePending()
        return
    end
    local request = self:ClearInFlight()
    if not request then
        if self.state == "done" and G:HasViews("search") and not G.Results:IsSyncing()
            and MatchesActiveCategory(self.category) then
            G.Results:QueueFull()
        end
        return
    end
    self.state, self.errorKey, self.failures, self.retryAt = "done", nil, 0, nil
    if self.pending and self:ContinuePending() then return end
    G.Results:QueueFull()
    G.Game:RefreshSubscriptions()
    G:Notify("search")
end

function S:Fail(errorKey, throttled)
    if self.drainUntil then
        if not throttled or not self.pending then self:ContinuePending() return end
        self:CancelDrainTimer()
        self.drainUntil = nil
    end
    local request = self:ClearInFlight() or (self.state == "searching" and self.pending)
    if not request then return end
    if not throttled and self.pending and self:ContinuePending() then return end
    if throttled then
        self.failures = math.min(self.failures + 1, #delays)
        self.retryAt = GetTime() + delays[self.failures]
        self.pending = self.pending or request
        self.pending.timer = nil
        self.state, self.errorKey = "throttled", nil
    else
        self.state, self.errorKey = "failed", errorKey
    end
    G.Game:RefreshSubscriptions()
    G:Notify("search")
end

function S:OnSearchFailed(reason)
    self:Fail("searchFailed", IsThrottle(reason))
end
