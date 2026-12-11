local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local E = { CONFIGURATION_CHANGED = "CONFIGURATION_CHANGED", MODULE_READY = "MODULE_READY",
    CONTRIBUTION_REGISTERED = "CONTRIBUTION_REGISTERED", ROSTER_CHANGED = "ROSTER_CHANGED",
    BLOCKED_LEADERS_CHANGED = "BLOCKED_LEADERS_CHANGED" }
A.Events = E

local listeners, subscriptions = {}, {}

function E:On(event, fn, owner)
    assert(type(event) == "string" and event ~= "", "event must be a nonempty string")
    assert(type(fn) == "function", "listener must be a function")
    local bucket = listeners[event]
    if not bucket then
        bucket = { depth = 0 }
        listeners[event] = bucket
    end
    local token = {}
    local entry = { event = event, fn = fn, owner = owner, token = token }
    subscriptions[token] = entry
    bucket[#bucket + 1] = entry
    return token
end

local function Compact(event, bucket)
    bucket.dirty = nil
    local count = 0
    for _, entry in ipairs(bucket) do
        if entry.fn then
            count = count + 1
            bucket[count] = entry
        end
    end
    for index = #bucket, count + 1, -1 do bucket[index] = nil end
    if count == 0 then listeners[event] = nil end
end

function E:Off(token)
    local entry = subscriptions[token]
    if not entry then return false end
    subscriptions[token] = nil
    entry.fn, entry.owner = nil, nil
    local bucket = listeners[entry.event]
    if bucket.depth == 0 then Compact(entry.event, bucket) else bucket.dirty = true end
    return true
end

function E:OffOwner(owner)
    if owner == nil then return 0 end
    local count = 0
    for token, entry in pairs(subscriptions) do
        if entry.owner == owner then
            count = count + 1
            self:Off(token)
        end
    end
    return count
end

local function Report(err)
    if geterrorhandler then pcall(geterrorhandler(), err) end
end

function E:Emit(event, ...)
    assert(type(event) == "string" and event ~= "", "event must be a nonempty string")
    local bucket = listeners[event]
    if not bucket then return end
    bucket.depth = bucket.depth + 1
    for index = 1, #bucket do
        local fn = bucket[index].fn
        if fn then
            local ok, err = pcall(fn, ...)
            if not ok then Report(err) end
        end
    end
    bucket.depth = bucket.depth - 1
    if bucket.depth == 0 and bucket.dirty then Compact(event, bucket) end
end
