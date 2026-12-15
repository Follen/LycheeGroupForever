local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local F = A.Floating
local API = { version = 1 }
A.API = A.API or {}
A.API.Floating = API

local subscribers = {}
local mount, last

local function Call(callback, ...)
    local ok, err = pcall(callback, ...)
    if not ok then geterrorhandler()(err) end
end

local function Size(value)
    return type(value) == "number" and value > 0 and value < math.huge
end

function API:IsAvailable()
    return A:GetSetting("floating") == true and A:GetSetting("floatingCompatibility") == true
end

function API:IsAttached()
    return mount ~= nil
end

function API:GetSummary()
    local summary = F:GetSummary()
    return {
        available = self:IsAvailable(), text = summary.text, count = summary.count,
        recruiting = summary.recruiting, idle = summary.idle, attention = summary.attention, page = summary.page,
    }
end

API.GetStatus = API.GetSummary

function API:Subscribe(callback)
    assert(type(callback) == "function", "Subscribe requires a callback")
    local subscription = {}
    subscribers[callback] = subscription
    Call(callback, self:GetSummary())
    return function()
        if subscribers[callback] == subscription then subscribers[callback] = nil end
    end
end

function API:Attach(owner, host, logoSize, label, onDetach)
    if not owner or not host or not label or not Size(logoSize) or type(onDetach) ~= "function" then
        return false, "Attach requires an owner, frame, positive logo size, label and release callback"
    end
    if not self:IsAvailable() then return false, "unavailable" end
    if mount and mount.owner ~= owner then return false, "occupied" end
    if mount and (mount.host ~= host or mount.label ~= label) then
        self:Detach(owner)
        if mount then return false, "occupied" end
    end
    if mount then return self:Refresh(owner, logoSize) end
    mount = { owner = owner, host = host, size = logoSize, label = label, release = onDetach }
    F:SetHost(host, logoSize, label)
    return true
end

function API:Refresh(owner, logoSize)
    if not mount or mount.owner ~= owner or logoSize and not Size(logoSize) then return false end
    mount.size = logoSize or mount.size
    F:SetHost(mount.host, mount.size, mount.label)
    return true
end

function API:SetPopupBounds(owner, frames)
    if not mount or mount.owner ~= owner or frames and type(frames) ~= "table" then return false end
    local current = F.popupBounds
    if current and frames and #current == #frames then
        local same = true
        for index, frame in ipairs(frames) do
            if current[index] ~= frame then same = false; break end
        end
        if same then return true end
    end
    F:SetPopupBounds(frames)
    return true
end

function API:Detach(owner)
    if not mount or mount.owner ~= owner then return false end
    local release = mount.release
    mount = nil
    F:SetHost(nil)
    Call(release)
    return true
end

function API:ShowPopup(owner, anchor)
    if not owner or not self:IsAvailable() then return false end
    if anchor then return F:ShowPanel(owner, anchor) end
    if not mount or mount.owner ~= owner then return false end
    return F:ShowPanel(owner)
end

function API:HidePopup(owner, immediate)
    if owner == nil or F.popupOwner ~= owner then return false end
    if immediate then F:Dismiss() else F:ScheduleHide() end
    return true
end

function API:Toggle(page)
    if page then return A:Toggle(page) end
    return F:Toggle()
end

function API:Open(page)
    return A:Open(page or F:GetSummary().page)
end

function F:PublishStatus()
    local status = API:GetSummary()
    if mount and not status.available then API:Detach(mount.owner) end
    if F.popupOwner and not status.available then F:Dismiss() end
    if last then
        local changed
        for key, value in pairs(status) do
            if value ~= last[key] then changed = true; break end
        end
        if not changed and status.page == last.page then return end
    end
    last = status
    local callbacks = {}
    for callback, subscription in pairs(subscribers) do callbacks[callback] = subscription end
    for callback, subscription in pairs(callbacks) do
        if subscribers[callback] == subscription then Call(callback, API:GetSummary()) end
    end
end
