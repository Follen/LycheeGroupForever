local A = _G.LycheeGroupForever
local UI = A.UI
local OverlayHost = {}
OverlayHost.__index = OverlayHost
UI.OverlayHost = OverlayHost

function OverlayHost:New(parent, context)
    return setmetatable({
        parent = parent, context = context, RuntimeTheme = A.RuntimeTheme, entries = {}, serial = 0,
    }, self)
end

function OverlayHost:Register(key, frame, options)
    assert(not self.entries[key], "Overlay already registered: " .. key)
    local entry = { frame = frame, options = options or {} }
    self.entries[key] = entry
    frame:HookScript("OnHide", function()
        if not entry.order then return end
        local reason = entry.reason
        entry.order, entry.reason = nil, nil
        if frame:IsShown() then frame:Hide() end
        if entry.options.onClose then entry.options.onClose(reason) end
        A.Events:Emit("overlay:changed", key, false)
    end)
    return frame
end

local function ApplyLayer(parent, entry)
    if entry.frame.GetFrameStrata and entry.frame:GetFrameStrata() ~= "TOOLTIP" then
        local strata = parent.GetFrameStrata and parent:GetFrameStrata() or "HIGH"
        local base = parent:GetFrameLevel() + (entry.options.modal and 60 or 80)
        if entry.frame.scrim then
            entry.frame.scrim:SetFrameStrata(strata)
            entry.frame.scrim:SetFrameLevel(base)
            entry.frame:SetFrameStrata(strata)
            entry.frame:SetFrameLevel(base + 1)
        else
            entry.frame:SetFrameStrata(strata)
            entry.frame:SetFrameLevel(base)
            if entry.options.content then
                entry.options.content:SetFrameStrata(strata)
                entry.options.content:SetFrameLevel(base + 1)
            end
        end
    end
end

function OverlayHost:SyncLayers()
    for _, entry in pairs(self.entries) do
        if entry.order then ApplyLayer(self.parent, entry) end
    end
end

function OverlayHost:Show(key)
    local entry = assert(self.entries[key], "Unknown overlay: " .. key)
    if not self.parent:IsShown() or self.context:IsHiding() then return false end
    if entry.options.modal then
        for other, candidate in pairs(self.entries) do
            if other ~= key and candidate.options.modal then self:Close(other, "replace") end
        end
    end
    self.serial = self.serial + 1
    entry.order = self.serial
    ApplyLayer(self.parent, entry)
    entry.frame:Show()
    if entry.options.reflow then entry.options.reflow() end
    A.Events:Emit("overlay:changed", key, true)
    return true
end

function OverlayHost:Close(key, reason)
    local entry = self.entries[key]
    if not entry or not entry.order then return false end
    entry.reason = reason
    entry.frame:Hide()
    return true
end

function OverlayHost:CloseDock(host)
    if self:HasModal() or not host.dockWidth then return false end
    host:CloseContacts()
    return true
end

function OverlayHost:CloseAll(reason)
    for key in pairs(self.entries) do self:Close(key, reason) end
end

function OverlayHost:HasModal()
    for _, entry in pairs(self.entries) do
        if entry.order and entry.options.modal then return true end
    end
    return false
end

function OverlayHost:CloseTop(reason)
    local key, highest, modal
    for id, entry in pairs(self.entries) do
        if entry.order and entry.options.escape then
            if not highest or entry.options.modal and not modal or (entry.options.modal == modal and entry.order > highest) then
                key, highest, modal = id, entry.order, entry.options.modal
            end
        end
    end
    return key and self:Close(key, reason) or false
end

function OverlayHost:Reflow()
    for _, entry in pairs(self.entries) do
        if entry.order and entry.options.reflow then entry.options.reflow() end
    end
end
