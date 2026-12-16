local addonName, private = ...
local A = _G.LycheeGroupForever
local Events = A.Events
local T = private.Text
local Guide = {}

local steps = {
    { key = "search", page = "find", pad = 4 },
    { key = "filter", page = "find", pad = 4 },
    { key = "apply", page = "find", pad = 4 },
    { key = "notes", page = "find", pad = 3 },
    { key = "create", page = "create", pad = 5 },
    { key = "invite", page = "create", pad = 4 },
}

local function Visible(value)
    if not value then return end
    local frame = value.frame or value
    if type(frame.IsVisible) == "function" and frame:IsVisible() then return frame end
end

local function HasBounds(frame)
    return frame ~= nil and frame:IsVisible() and frame:GetLeft() ~= nil and frame:GetTop() ~= nil
        and (frame:GetWidth() or 0) > 0 and (frame:GetHeight() or 0) > 0
end

local function PageController(ui, pageId)
    local instance = ui and ui.controllers and ui.controllers[pageId]
    return instance and instance.controller
end

local function PageTarget(ui, pageId, key)
    if not key then return end
    if key == "navCreate" then return ui.navItems and Visible(ui.navItems.create) end
    if key == "navNotes" then return ui.navItems and Visible(ui.navItems.notes) end
    local controller = PageController(ui, pageId)
    if controller and controller.GetGuideTarget then
        return Visible(controller:GetGuideTarget(key))
    end
end

local function ActiveTooltip(ui)
    local tip = ui and ui.Tooltip
    if tip and tip.frame and tip.frame:IsVisible() then return tip.frame end
end

local function MarkSeen()
    if A and A.SetSetting then A:SetSetting("guideSeen", true) end
end

function Guide:CancelTimers()
    if self.layoutTimer then
        self.layoutTimer:Cancel()
        self.layoutTimer = nil
    end
    if self.advanceTimer then
        self.advanceTimer:Cancel()
        self.advanceTimer = nil
    end
    self.retryCount = 0
end

function Guide:ScheduleRelayout(delay)
    if self.layoutTimer then self.layoutTimer:Cancel() end
    self.layoutTimer = C_Timer.NewTimer(delay or 0, function()
        self.layoutTimer = nil
        if self.active and self.index then self:RefreshStep() end
    end)
end

function Guide:ScheduleAdvance(delay)
    if self.advanceTimer then self.advanceTimer:Cancel() end
    self.advanceTimer = C_Timer.NewTimer(delay or 0.35, function()
        self.advanceTimer = nil
        if self.active and self.index then self:Move(1) end
    end)
end

function Guide:ScheduleFinish(delay)
    if self.advanceTimer then self.advanceTimer:Cancel() end
    self.advanceTimer = C_Timer.NewTimer(delay or 0.75, function()
        self.advanceTimer = nil
        if self.active and self.index then self:Finish() end
    end)
end

function Guide:FinishAnimations(ui)
    local findCtrl = PageController(ui, "find")
    if findCtrl and findCtrl.FinishGuideMotion then findCtrl:FinishGuideMotion() end
    if ui and ui.current and ui.GetMotion then
        ui:GetMotion():FinishPlacement(ui.current.container)
    end
end

function Guide:ResolveStepVisuals(ui, step)
    local key, phase = step.key, self.phase or 1
    if key == "search" then
        local picker = PageTarget(ui, "find", "picker")
        if picker then
            local confirm = PageTarget(ui, "find", "pickerConfirm")
            if confirm and confirm:IsEnabled() then
                return confirm, picker, "searchConfirm", false, false
            end
            local row = PageTarget(ui, "find", "pickerFirstRow")
            if row then return row, picker, "searchRow", false, false end
            return picker, nil, "searchRow", true, false
        end
        self.phase = 1
        return PageTarget(ui, "find", "category"), nil, "search", false, false
    elseif key == "filter" then
        if phase >= 3 then
            return PageTarget(ui, "find", "resultsList"), PageTarget(ui, "find", "filterBtn"), "filterDone", false, true
        end
        local drawer = PageTarget(ui, "find", "filterDrawer")
        if drawer then
            local healer = PageTarget(ui, "find", "filterHealer")
            if healer and HasBounds(healer) then
                return healer, drawer, "filterPick", false, false
            end
            return drawer, nil, "filterPick", true, false
        end
        self.phase = 1
        return PageTarget(ui, "find", "filterBtn"), nil, "filter", false, false
    elseif key == "apply" then
        if phase >= 4 then
            return ui.contactsApplications or ui.contactsButton, nil, "applyTracker", false, true
        end
        local dialog = PageTarget(ui, "find", "applyDialog")
        if dialog then
            local submit = PageTarget(ui, "find", "applySubmit")
            if submit and HasBounds(submit) then
                return submit, dialog, "applySubmit", false, false
            end
            return dialog, nil, "applySubmit", true, false
        end
        if phase >= 2 then
            return PageTarget(ui, "find", "lycheeRow") or PageTarget(ui, "find", "firstRow"),
                PageTarget(ui, "find", "intentBar"), "applyDouble", false, false
        end
        return PageTarget(ui, "find", "intentLychee"), PageTarget(ui, "find", "intentBar"), "applyToggle", false, false
    elseif key == "notes" then
        if ui.pageID == "notes" then
            self.phase = 3
            return PageTarget(ui, "notes", "list"), PageTarget(ui, "notes", "editor"), "notesPreview", false, true
        end
        if phase >= 2 then
            return PageTarget(ui, "find", "navNotes"), nil, "notesNav", false, false
        end
        return PageTarget(ui, "find", "firstRow"), ActiveTooltip(ui), "notesMark", false, false
    elseif key == "create" then
        if ui.pageID ~= "create" then
            return PageTarget(ui, ui.pageID, "navCreate"), nil, "createNav", false, false
        end
        return PageTarget(ui, "create", "submit"), PageTarget(ui, "create", "formCore"), "publish", false, false
    elseif key == "invite" then
        return PageTarget(ui, "create", "inviteBtn"), PageTarget(ui, "create", "applicantRow"), "invite", false, false
    end
end

function Guide:OnSandboxAction(action)
    if not self.active or not self.index or self.suppressAction then return end
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    local step = steps[self.index]
    if not step then return end
    if step.key == "search" and action == "search" then
        self:ScheduleAdvance(0.35)
    elseif step.key == "filter" and (action == "roleFilter" or action == "filters") and (self.phase or 1) < 3 then
        self.phase = 3
        local findCtrl = PageController(A.UI, "find")
        if findCtrl and findCtrl.CloseFilterDrawer then findCtrl:CloseFilterDrawer() end
        self:ScheduleRelayout(0.05)
    elseif step.key == "apply" and action == "lycheeOnly" and (self.phase or 1) == 1 then
        self.phase = 2
        self:RefreshStep()
        self:ScheduleRelayout(0.03)
    elseif step.key == "apply" and action == "apply" then
        self.phase = 4
        self:RefreshStep()
        self:ScheduleRelayout(0.06)
    elseif step.key == "apply" and action == "cancelApp" and (self.phase or 1) >= 4 then
        self:ScheduleAdvance(0.45)
    elseif step.key == "notes" and action == "noteSaved" and (self.phase or 1) == 1 then
        self.phase = 2
        self:ScheduleRelayout(0.05)
    elseif step.key == "create" and action == "publish" then
        self:ScheduleAdvance(0.85)
    elseif step.key == "invite" and action == "invite" then
        self:ScheduleFinish(0.8)
    end
end

function Guide:HookTarget(frame, tag)
    if not frame or frame._lgfGuideHooks and frame._lgfGuideHooks[tag] then return end
    frame._lgfGuideHooks = frame._lgfGuideHooks or {}
    frame._lgfGuideHooks[tag] = true
    if not frame.HookScript then return end

    if frame.HasScript and frame:HasScript("OnEnter") and tag == "notesMark" then
        frame:HookScript("OnEnter", function()
            if self.active and self.index and steps[self.index] and steps[self.index].key == "notes" and (self.phase or 1) == 1 then
                self:ScheduleRelayout(0.04)
            end
        end)
    end
end

function Guide:BindHost(ui)
    local frame = ui and ui.frame
    if not frame or self.host == frame then return end
    self.host = frame
    frame:HookScript("OnHide", function()
        if self.active then self:Stop() end
    end)
    frame:HookScript("OnSizeChanged", function()
        if self.active and self.index then self:RefreshStep() end
    end)
end

function Guide:EnsureEscapeHandler()
    if self.escapeRegistered then return end
    self.escapeRegistered = true
    _G.LycheeGroupForeverGuideEscape = {
        IsShown = function()
            if not self.active or self.index then return false end
            return self.view and (self.view.mode == "welcome" or self.view.mode == "complete")
        end,
        Hide = function() self:Stop() end,
    }
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "LycheeGroupForeverGuideEscape")
    end
end

function Guide:Open()
    if InCombatLockdown() then return false, T("combat") end
    if self.active then self:Stop() end
    self:EnsureEscapeHandler()
    self.view = self.view or private.View:New()
    self.view.ctx:SetFont(A.Fonts:GetPath(), A.Fonts:GetScale())
    self.active, self.index, self.phase, self.retryCount = true, nil, 1, 0
    if A.UI then
        A.UI.activeGuide = self
        self:BindHost(A.UI)
    end
    if not self.events then
        self.events = CreateFrame("Frame")
        self.events:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then self:Stop()
            elseif self.active then
                if self.index then self:RefreshStep()
                elseif self.view.mode == "complete" then self.view:LayoutComplete()
                else self.view:LayoutWelcome() end
            end
        end)
    end
    self.events:RegisterEvent("PLAYER_REGEN_DISABLED")
    self.events:RegisterEvent("DISPLAY_SIZE_CHANGED")
    Events:On("overlay:changed", function()
        if not self.active or not self.index then return end
        self.retryCount = 0
        self:RefreshStep()
        self:ScheduleRelayout(0.03)
    end, self)
    Events:On("picker:changed", function()
        if not self.active or not self.index then return end
        self:RefreshStep()
        self:ScheduleRelayout(0.02)
    end, self)
    Events:On("ui:pageChanged", function()
        if not self.active or not self.index then return end
        self.retryCount = 0
        self:RefreshStep()
        self:ScheduleRelayout(0.04)
    end, self)
    Events:On(Events.CONFIGURATION_CHANGED, function(changes)
        if not self.active then return end
        if changes["settings.language"] or changes["settings.font"] or changes["settings.fontScale"] then
            self.view.ctx:SetFont(A.Fonts:GetPath(), A.Fonts:GetScale())
            if self.index then self:RefreshStep()
            elseif self.view.mode == "complete" then self.view:LayoutComplete()
            else self.view:LayoutWelcome() end
        elseif changes["settings.reduceMotion"] and A:GetSetting("reduceMotion") then
            if self.view.welcome then self.view.welcome.motion:Stop() end
            if self.view.complete then self.view.complete.motion:Stop() end
        end
    end, self)
    self.view:ShowWelcome(self)
    return true
end

function Guide:Start()
    if not self.active or self.sandbox or self.index then return end
    if InCombatLockdown() then self:Stop(); return end
    MarkSeen()
    local group = A.Registry:GetService("group")
    if not group then group = A:EnsureModule("group") end
    local ui = A.UI
    if not ui then
        A:EnsureModule("ui")
        ui = A.UI
    end
    if not ui then
        self:Stop()
        A:Print(T("unavailable"))
        return
    end
    ui.activeGuide = self
    self.returnPage = ui:IsOpen() and ui.pageID or "find"
    if ui.frame then
        self.savedWindowW, self.savedWindowH = ui.frame:GetWidth(), ui.frame:GetHeight()
    end
    self.sandbox = private.Sandbox:New(group, function(action, detail)
        self:OnSandboxAction(action, detail)
    end)
    self.notesSandbox = self.sandbox:GetNotesSandbox()
    if ui.SetGuideProviders then
        ui:SetGuideProviders(self.sandbox, self.notesSandbox)
    else
        ui:SetGuideGroup(self.sandbox)
    end
    return self:Move(1)
end

function Guide:RefreshStep()
    if not self.active or not self.index then return end
    if A.Floating and A.Floating.initialized then A.Floating:Update() end
    local step = steps[self.index]
    local ui = A.UI
    if not step or not ui or not self.host then return end
    self:FinishAnimations(ui)
    local target, reveal, copyKey, pendingBounds, primaryNext = self:ResolveStepVisuals(ui, step)
    if target then self:HookTarget(target, copyKey) end
    self.view:ShowStep(self.host, self, {
        target = target,
        reveal = reveal,
        avoid = step.key ~= "notes" and ActiveTooltip(ui) or nil,
        pad = step.pad,
        copyKey = copyKey,
        primaryNext = primaryNext,
        index = self.index,
        count = #steps,
    })
    if (pendingBounds or (target and not HasBounds(target))) and (self.retryCount or 0) < 6 then
        self.retryCount = (self.retryCount or 0) + 1
        self:ScheduleRelayout(0.03)
    end
end

function Guide:Move(direction)
    if not self.active then return end
    if InCombatLockdown() then self:Stop(); return end
    self:CancelTimers()
    local prevIndex = self.index or 0
    local index = prevIndex + direction
    if index < 1 then return end
    local step = steps[index]
    if not step then self:Finish(); return end

    self.phase, self.retryCount = 1, 0
    self.suppressAction = true
    if step.key == "create" and self.sandbox and self.sandbox:GetListing() then
        self.sandbox:RemoveListing()
    elseif step.key == "invite" and self.sandbox and not self.sandbox:GetListing() then
        self.sandbox:Publish({ activityIDs = self.sandbox:GetSandboxActivities() })
    elseif (step.key == "filter" or step.key == "apply" or step.key == "notes") and self.sandbox then
        self.sandbox:SetFilters({
            lycheeOnly = false, healer = false, tank = false, dps = false,
            sameClassRole = false, sameClassRoleTarget = false, includedClasses = {}, minMembers = false, maxMembers = false,
        })
    end
    self.suppressAction = nil

    local ui = A.UI
    local stayForNav = step.key == "create" and direction > 0 and ui and ui:IsOpen()
        and (ui.pageID == "notes" or ui.pageID == "find")
    if not stayForNav then
        local ok, err = A:Open(step.page, { skipFirstRunGuide = true })
        if not ok then
            self:Stop()
            A:Print(err or T("unavailable"))
            return
        end
    end
    ui = A.UI
    self:BindHost(ui)
    if not self.host then
        self:Stop()
        A:Print(T("unavailable"))
        return
    end
    if not self.savedWindowW and ui.frame then
        self.savedWindowW, self.savedWindowH = ui.frame:GetWidth(), ui.frame:GetHeight()
    end
    if ui.overlays then ui.overlays:CloseAll("guide") end
    if ui.CloseMenu then ui:CloseMenu() end
    if ui.HideTooltip then ui:HideTooltip(true) end
    self:FinishAnimations(ui)
    self.index = index
    self:RefreshStep()
    self:ScheduleRelayout(0.04)
end

function Guide:RestoreSandbox()
    local ui = A.UI
    local returnPage = self.returnPage
    local savedW, savedH = self.savedWindowW, self.savedWindowH
    self.returnPage, self.savedWindowW, self.savedWindowH = nil, nil, nil
    if ui and self.sandbox then
        self.sandbox = nil
        self.notesSandbox = nil
        if ui.SetGuideProviders then
            ui:SetGuideProviders(nil, nil)
        elseif ui.SetGuideGroup then
            ui:SetGuideGroup(nil)
        end
        if A.Floating and A.Floating.initialized then A.Floating:Update() end
        if savedW and savedH and ui.frame and (ui.frame:GetWidth() ~= savedW or ui.frame:GetHeight() ~= savedH) then
            ui:SetWindowSize(savedW, savedH)
            ui:LayoutPage(true)
        end
        if returnPage and ui:IsOpen() and ui.pageID ~= returnPage then
            A:Open(returnPage, { skipFirstRunGuide = true })
        end
    else
        self.sandbox = nil
        self.notesSandbox = nil
    end
end

function Guide:Finish()
    if not self.active then return end
    self:CancelTimers()
    MarkSeen()
    self.index, self.phase = nil, nil
    self:RestoreSandbox()
    self.view:ShowComplete(self)
end

function Guide:Stop()
    if not self.active then return end
    self:CancelTimers()
    MarkSeen()
    self.active, self.index, self.phase = nil, nil, nil
    Events:OffOwner(self)
    if self.events then self.events:UnregisterAllEvents() end
    self.view:Hide()
    self:RestoreSandbox()
    if A.UI and A.UI.activeGuide == self then A.UI.activeGuide = nil end
end

A.Registry:RegisterSlashCommand("guide", { run = function()
    local ok, err = Guide:Open()
    if not ok then A:Print(err) end
    return ok, err
end })
A.Loader:MarkReady("guide", Guide)
