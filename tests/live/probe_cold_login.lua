local probe = ...
local packages = { "LycheeGroupForever", "LycheeGroupForever_Group", "LycheeGroupForever_Notes",
    "LycheeGroupForever_UI", "LycheeGroupForever_Guide" }
local version, build, _, interface = GetBuildInfo()
assert(interface == 16001 and IsLoggedIn(), "expected a logged-in Forever 16001 client")

local A = assert(LycheeGroupForever, "LycheeGroupForever is unavailable")
assert(A.Entrypoints.initialized, "Core has not completed login initialization")
local ui = assert(A:GetUI(), "LycheeUI did not load")
assert(ui.version >= 10002, "LycheeUI version is older than 10002")

local reminders = A:GetSetting("notesEnabled") == true and A:GetSetting("notesHasRecords") == true
    and A:GetSetting("reminders") ~= "off"
    and (A:GetSetting("notesRemindOnInvite") ~= false or A:GetSetting("notesRemindOnParty") ~= false)
local checked, updates, queues = {}, 0, 0
local function Inspect(frame)
    if not frame or checked[frame] then return end
    checked[frame] = true
    if frame:IsVisible() and frame:GetScript("OnUpdate") then updates = updates + 1 end
    for _, child in ipairs({ frame:GetChildren() }) do Inspect(child) end
end
for _, owner in ipairs({ A.Floating, A.Minimap }) do
    Inspect(owner.frame)
    Inspect(owner.button)
    Inspect(owner.panel)
    local ctx = owner.context
    if ctx then
        Inspect(ctx.Motion.driver)
        local scheduler = ctx.layoutScheduler
        if scheduler then
            Inspect(scheduler.driver)
            queues = queues + #scheduler.queue + #scheduler.notifications
        end
    end
end
local timers = A.Floating.hideTask and 1 or 0

UpdateAddOnMemoryUsage()
local loaded, bytes, total = {}, {}, 0
for index, name in ipairs(packages) do
    local isLoaded = C_AddOns.IsAddOnLoaded(name) == true
    loaded[name] = isLoaded
    bytes[name] = isLoaded and math.ceil(GetAddOnMemoryUsage(name) * 1024) or 0
    total = total + bytes[name]
    probe:Log(name, isLoaded, bytes[name])
    assert(isLoaded == (index == 1) or index == 3 and reminders, "cold-login load mismatch for " .. name)
end
probe:Log("cold idle", updates, timers, queues)
assert(total > 0 and total <= 20000000, "cold memory exceeds 20000000 bytes or is unavailable")
assert(updates == 0 and timers == 0 and queues == 0, "Core has work scheduled on cold login")

return { probe = "probe_cold_login", clientVersion = version, clientBuild = build, interface = interface,
    lycheeUIVersion = ui.version, notesRemindersEnabled = reminders, loaded = loaded, memoryBytes = bytes,
    peakMemoryBytes = total, onUpdates = updates, timers = timers, layoutQueues = queues }
