local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local Entry = {}
A.Entrypoints = Entry
local E, R, Loader = A.Events, A.Registry, A.Loader
local events = CreateFrame("Frame")
local wake = {}
local activeListing = "LFG_LIST_ACTIVE_ENTRY_UPDATE"
local action, defaultKey = "LYCHEEGROUPFOREVER_TOGGLE", ";"

assert(A.Configuration:RegisterDefinitions({
    ["settings.defaultAccountBindingSet"] = { default = false },
    ["settings.defaultCharacterBindingSet"] = { default = false, storage = "character" },
}))

local function BindDefault()
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local compat = A.Platform.Compat
    local scope = compat.GetWritableBindingSet()
    if not scope then
        events:RegisterEvent("UPDATE_BINDINGS")
        return
    end
    events:UnregisterEvent("UPDATE_BINDINGS")
    local setting = scope == Enum.BindingSet.Character and "defaultCharacterBindingSet" or "defaultAccountBindingSet"
    if A:GetSetting(setting) then return end
    local context = C_KeyBindings.GetBindingContextForAction(action)
    if not GetBindingKey(action, nil, context) and GetBindingAction(defaultKey, nil, context) == "" then
        if not SetBinding(defaultKey, action, context) then return end
        if not compat.SaveBindings(scope) then
            SetBinding(defaultKey, nil, context)
            return
        end
    end
    A:SetSetting(setting, true)
end

local function HasNativeQueue()
    for category = 1, NUM_LE_LFG_CATEGORYS do
        local mode, submode = GetLFGMode(category)
        if mode and submode ~= "noteleport" then return true end
    end
    local roleCheck, _, _, _, _, battleground = GetLFGRoleUpdate()
    if roleCheck and battleground then return true end
    local readyCheck, battlegroundReady = GetLFGReadyCheckUpdate()
    if readyCheck and battlegroundReady then return true end
    for index = 1, GetMaxBattlefieldID() do
        local status = GetBattlefieldStatus(index)
        if status and status ~= "none" then return true end
    end
    for index = 1, MAX_WORLD_PVP_QUEUES do
        local status = GetWorldPVPQueueStatus(index)
        if status and status ~= "none" then return true end
    end
    return IsInLFDBattlefield() or IsActiveBattlefieldArena()
end

local function ShouldIntercept(button)
    return button and button.Eye and button:IsMouseEnabled() and A:GetSetting("nativeLFGEntry") == true
        and not EditModeManagerFrame:IsEditModeActive() and A.Platform.Compat.HasActiveListing() and not HasNativeQueue()
end

function Entry:SyncNativeLFGEntry()
    local button = QueueStatusButton
    if not (button and button.Eye and QueueStatusFrame and EditModeManagerFrame) then
        events:RegisterEvent("ADDON_LOADED")
        return
    end
    events:UnregisterEvent("ADDON_LOADED")
    local intercept = ShouldIntercept(button)
    if intercept and not self.eyeTarget then
        local target = CreateFrame("Button", nil, button)
        target:SetAllPoints(button)
        target:RegisterForClicks("LeftButtonUp")
        target:SetPassThroughButtons("RightButton", "MiddleButton", "Button4", "Button5")
        target:SetMouseMotionEnabled(false)
        target:SetScript("OnClick", function()
            if ShouldIntercept(button) then A:Open("create") end
            Entry:SyncNativeLFGEntry()
        end)
        self.eyeTarget = target
    end
    if self.eyeTarget then self.eyeTarget:SetShown(intercept == true) end
end

local function Terminal(module)
    local state = Loader:GetState(module)
    return state == "ready" or state == "failed"
end

local function RegisterWake(descriptor)
    local event, module = descriptor.event, descriptor.module
    if type(event) ~= "string" or type(module) ~= "string" or Terminal(module) then return end
    local list = wake[event]
    if not list then
        list = {}
        wake[event] = list
        events:RegisterEvent(event)
    end
    list[#list + 1] = descriptor
end

local function PruneWake()
    for event, list in pairs(wake) do
        for index = #list, 1, -1 do
            if Terminal(list[index].module) then table.remove(list, index) end
        end
        if #list == 0 then
            wake[event] = nil
            if event ~= activeListing then events:UnregisterEvent(event) end
        end
    end
end

local function WakeModules(event, ...)
    local list = wake[event]
    if not list then return end
    for _, descriptor in ipairs(list) do
        if not Terminal(descriptor.module) and (not descriptor.when or descriptor.when(...)) then
            local module, reason = Loader:EnsureModule(descriptor.module)
            if module and descriptor.handler then
                descriptor.handler(module, ...)
            elseif not module and Loader:GetState(descriptor.module) == "failed" then
                A:Print(A:T("loadFailed", reason))
            end
        end
    end
    PruneWake()
end

local function Slash(message)
    local command, rest = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" then return A:Toggle() end
    for _, descriptor in ipairs(R:GetSlashCommands()) do
        if command == (descriptor.command or descriptor.id) then return descriptor.run(rest) end
    end
    A:Print(A:T("cmdUsage"))
end

local function PageCommand(page)
    return { run = function() return A:Open(page) end }
end

R:RegisterWakeEvent("notes-invite", {
    event = "PARTY_INVITE_REQUEST",
    module = "notes",
    when = function()
        return A:GetSetting("notesEnabled") == true and A:GetSetting("notesHasRecords") == true
            and A:GetSetting("reminders") ~= "off" and A:GetSetting("notesRemindOnInvite") ~= false
    end,
    handler = function(module, ...)
        if module and module.OnPartyInviteRequest then module:OnPartyInviteRequest(...) end
    end,
})
R:RegisterWakeEvent("notes-party", {
    event = "GROUP_ROSTER_UPDATE",
    module = "notes",
    when = function()
        return A:GetSetting("notesEnabled") == true and A:GetSetting("notesHasRecords") == true
            and A:GetSetting("reminders") ~= "off" and A:GetSetting("notesRemindOnParty") ~= false
    end,
})
R:RegisterWakeEvent("group-active-listing", {
    event = activeListing,
    module = "group",
    when = function()
        return A.Platform.Compat.HasActiveListing() == true
    end,
})

R:RegisterSlashCommand("find", PageCommand("find"))
R:RegisterSlashCommand("search", PageCommand("find"))
R:RegisterSlashCommand("list", PageCommand("create"))
R:RegisterSlashCommand("create", PageCommand("create"))
R:RegisterSlashCommand("notes", PageCommand("notes"))
R:RegisterSlashCommand("settings", PageCommand("settings"))
R:RegisterSlashCommand("guide", {
    run = function()
        local guide, reason = Loader:EnsureModule("guide")
        if guide and guide.Open then
            local ok, err = guide:Open()
            if not ok and err then A:Print(err) end
            return ok, err
        elseif not guide then
            A:Print(A:T("loadFailed", reason))
        end
    end,
})

SLASH_LYCHEEGROUPFOREVER1 = "/lgf"
SLASH_LYCHEEGROUPFOREVER2 = "/lg"
SLASH_LYCHEEGROUPFOREVER3 = "/lycheelfg"
SlashCmdList.LYCHEEGROUPFOREVER = Slash

local function SyncEye()
    Entry:SyncNativeLFGEntry()
    if QueueStatusButton and QueueStatusFrame and not Entry.eyeHooks then
        Entry.eyeHooks = true
        QueueStatusButton:HookScript("OnShow", function() Entry:SyncNativeLFGEntry() end)
        hooksecurefunc(QueueStatusFrame, "Update", function() Entry:SyncNativeLFGEntry() end)
        EventRegistry:RegisterCallback("EditMode.Enter", function() Entry:SyncNativeLFGEntry() end, Entry)
        EventRegistry:RegisterCallback("EditMode.Exit", function() Entry:SyncNativeLFGEntry() end, Entry)
    end
end

function Entry:Initialize()
    if self.initialized then return end
    self.initialized = true
    for _, descriptor in ipairs(R:GetWakeEvents()) do RegisterWake(descriptor) end
    E:On(E.CONTRIBUTION_REGISTERED, function(kind, descriptor)
        if kind == "wakeEvent" then RegisterWake(descriptor) end
    end, self)
    E:On(E.CONFIGURATION_CHANGED, function(changes)
        if changes["settings.nativeLFGEntry"] then SyncEye() end
    end, self)
    SyncEye()
    BindDefault()
    events:RegisterEvent(activeListing)
    for _, adapter in pairs(A.Adapters or {}) do adapter:Initialize() end
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_ENABLED" or event == "UPDATE_BINDINGS" then
        BindDefault()
    elseif event == "ADDON_LOADED" then
        if (...) == "Blizzard_QueueStatusFrame" or (...) == "Blizzard_EditMode" then SyncEye() end
    else
        WakeModules(event, ...)
        if event == activeListing then
            A.Floating:Update()
            Entry:SyncNativeLFGEntry()
        end
    end
end)
