local addonName, private = ...
local A = _G.LycheeGroupForever
local Events = A.Events
local T = private.Text
local Guide = {}

local steps = {
    { page = "find", target = "rail" },
    { page = "find", target = "activity" },
    { page = "find", target = "filter" },
    { page = "find", target = "results" },
    { page = "create", target = "comment" },
    { page = "notes", target = "notes" },
    { page = "settings", target = "floating", params = { section = "floating" } },
}

local function Region(value)
    if not value then return end
    local frame = value.frame or value
    if type(frame.IsVisible) == "function" and frame:IsVisible() then return frame end
end

local function FindControl(parent, predicate, depth)
    if not parent or not Region(parent) then return end
    if predicate(parent) then return parent end
    if depth == 0 then return end
    for _, child in ipairs({ parent:GetChildren() }) do
        local target = FindControl(child, predicate, depth - 1)
        if target then return target end
    end
end

local function PageTarget(ui, id, key)
    local instance = ui.controllers and ui.controllers[id]
    local controller = instance and instance.controller
    if controller then
        local target = controller.GetGuideTarget and Region(controller:GetGuideTarget(key))
            or controller.guideTargets and Region(controller.guideTargets[key])
        if target then return target end
        if id == "find" then
            if key == "rail" then
                local first = controller.categoryButtons and Region(controller.categoryButtons[1])
                target = first and Region(first:GetParent())
            elseif key == "results" then
                target = FindControl(instance.container, function(frame)
                    return frame.SetItems and frame.Select and frame.GetContentHeight and frame.canvas
                end, 3)
            else
                local label = key == "filter" and ui:T("filters") or ui:PageText("chooseActivity")
                target = FindControl(instance.container, function(frame)
                    return frame.label and frame.label:GetText() == label
                end, 4)
            end
        elseif id == "create" then
            target = Region(controller.comment)
            if not target then
                target = FindControl(instance.container, function(frame)
                    return frame.SetFocused and not frame.box and frame:GetScript("OnMouseDown") ~= nil
                end, 4)
            end
        end
        if target then return target end
    end
    return ui.navItems and Region(ui.navItems[id]) or Region(instance and instance.container)
end

function Guide:BindHost(ui)
    local frame = ui and ui.frame
    if not frame or self.host == frame then return end
    self.host = frame
    frame:HookScript("OnHide", function() self:Stop() end)
    frame:HookScript("OnSizeChanged", function()
        if self.active then self.view:LayoutStep() end
    end)
end

function Guide:Open()
    if InCombatLockdown() then return false, T("combat") end
    if self.active then self:Stop() end
    self.view = self.view or private.View:New()
    self.view.ctx:SetFont(A.Fonts:GetPath(), A.Fonts:GetScale())
    self:BindHost(A.UI)
    self.active, self.index = true, nil
    if not self.events then
        self.events = CreateFrame("Frame")
        self.events:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then self:Stop()
            elseif self.active then
                if self.index then self.view:LayoutStep() else self.view:LayoutWelcome() end
            end
        end)
    end
    self.events:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.events:RegisterEvent("DISPLAY_SIZE_CHANGED")
    Events:On(Events.CONFIGURATION_CHANGED, function(changes)
        if changes["settings.language"] or changes["settings.font"] or changes["settings.fontScale"] then
            self.view.ctx:SetFont(A.Fonts:GetPath(), A.Fonts:GetScale())
            if self.index then
                local step = steps[self.index]
                self.view:ShowStep(self.host, self, PageTarget(A.UI, step.page, step.target), step.target, self.index, #steps)
            else
                self.view:LayoutWelcome()
            end
        elseif changes["settings.reduceMotion"] and A:GetSetting("reduceMotion") and self.view.welcome then
            self.view.welcome.motion:Stop()
        end
    end, self)
    self.view:ShowWelcome(self)
    return true
end

function Guide:Start()
    if not self.active then return end
    return self:Move(1)
end

function Guide:Move(direction)
    if not self.active then return end
    if InCombatLockdown() then self:Stop(); return end
    local index = (self.index or 0) + direction
    if index < 1 then return end
    local step = steps[index]
    if not step then self:Stop(); return end

    local ok, err = A:Open(step.page, step.params)
    if not ok then
        self:Stop()
        A:Print(err or T("unavailable"))
        return
    end
    local ui = A.UI
    self:BindHost(ui)
    if not self.host then
        self:Stop()
        A:Print(T("unavailable"))
        return
    end
    if ui.current and ui.GetMotion then ui:GetMotion():FinishPlacement(ui.current.container) end
    self.index = index
    self.view:ShowStep(self.host, self, PageTarget(ui, step.page, step.target), step.target, index, #steps)
end

function Guide:Stop()
    if not self.active then return end
    self.active, self.index = nil, nil
    Events:OffOwner(self)
    self.events:UnregisterAllEvents()
    self.view:Hide()
end

A.Registry:RegisterSlashCommand("guide", { run = function()
    local ok, err = Guide:Open()
    if not ok then A:Print(err) end
    return ok, err
end })
A.Loader:MarkReady("guide", Guide)
