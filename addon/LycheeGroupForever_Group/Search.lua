local _, G = ...
local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local P = G.Preferences
local S = { state = "idle", failures = 0 }
G.Search = S

local delays = { 5, 10, 20, 40, 60 }
local requestTimeout = 25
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
    return self.inFlight ~= nil or (G:HasViews("search") and self.state == "done")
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

function S:EndBrowse()
    self:ClearRetryTimer()
    self:ClearInFlight()
    self.drainUntil = nil
    self.lastRequest = nil
    self.category, self.pending, self.errorKey, self.state, self.failures, self.retryAt = nil, nil, nil, "idle", 0, nil
    G.Results:Reset(nil)
    G.Game:RefreshSubscriptions()
    G:Notify("search")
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
    local request = { category = id, activities = ids }
    local now = GetTime()
    self.drainUntil = nil
    if self:GetRetryDelay() > 0 then
        self.pending, self.state = request, "throttled"
        G:Notify("search")
        return false, self:GetSearchError()
    end

    self:ClearRetryTimer()
    self:ClearInFlight()
    self.pending, self.errorKey, self.state = nil, nil, "searching"
    request.expires = now + requestTimeout
    self.inFlight = request
    self.lastRequest = request
    G.Results:Reset(id)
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
    local emptyRetries = request.emptyRetries
    local ok = self:StartFromClick(request.category, request.activities)
    if ok and self.lastRequest then
        self.lastRequest.hijackRetried = true
        self.lastRequest.emptyRetries = emptyRetries
    end
    return ok == true
end

function S:RetryIfEmpty()
    local request = self.lastRequest
    if not request or self.inFlight or self.retryTimer or not G:HasViews("search") then return false end
    if request.category ~= self.category or self:GetRetryDelay() > 0 then return false end
    local attempt = request.emptyRetries or 0
    if attempt >= maxEmptyRetries then return false end
    local nextAttempt = attempt + 1
    request.emptyRetries = nextAttempt
    self.state, self.errorKey = "searching", nil
    local category, activities, hijackRetried = request.category, request.activities, request.hijackRetried
    self.retryTimer = C_Timer.NewTimer(emptyRetryDelay, function()
        self.retryTimer = nil
        if not G:HasViews("search") or self.category ~= category or self.inFlight then return end
        local ok = self:StartFromClick(category, activities)
        if ok and self.lastRequest then
            self.lastRequest.emptyRetries = nextAttempt
            self.lastRequest.hijackRetried = hijackRetried
        end
    end)
    G.Game:RefreshSubscriptions()
    G:Notify("search")
    return true
end

function S:Complete()
    if not self:ClearInFlight() then
        if G:HasViews("search") and self.state == "done" and MatchesActiveCategory(self.category) then
            G.Results:QueueFull()
        end
        return
    end
    self.state, self.errorKey, self.failures, self.retryAt = "done", nil, 0, nil
    G.Results:QueueFull()
    G.Game:RefreshSubscriptions()
    G:Notify("search")
end

function S:Fail(errorKey, throttled)
    self:ClearRetryTimer()
    local request = self:ClearInFlight()
    if not request then return end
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
