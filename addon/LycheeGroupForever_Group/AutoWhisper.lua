local _, G = ...
local A = _G.LycheeGroupForever
local C, T = A.Platform.Compat, G.WhisperTemplates
local Auto = {}
G.AutoWhisper = Auto

local kinds = { "find", "solo", "recAsk", "recFull", "selfReply" }
local templates, marks, pending = {}, {}, {}
local count, timer, deadline = 0
local roleKeys = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }

local function FormatRoleLabel(explicitRole, roles)
    if explicitRole and roleKeys[explicitRole] then return A:T(roleKeys[explicitRole]) end
    if roles then
        local out
        if roles.tank then out = A:T("tank") end
        if roles.healer then
            local h = A:T("healer")
            out = out and (out .. "/" .. h) or h
        end
        if roles.dps then
            local d = A:T("dps")
            out = out and (out .. "/" .. d) or d
        end
        if out then return out end
    end
    return A:T("dps")
end

local function Render(parts, context)
    local label = FormatRoleLabel(context.role, G:GetRoles())
    local ilvl = A.Platform.WorldData.GetPlayerItemLevel()
    local lvl = tonumber(C.CleanValue(UnitLevel("player"))) or 0
    local className = C.CleanValue(UnitClass("player")) or ""
    local info = ilvl > 0 and A:T("whisperSelfInfoIlvl", lvl, className, label, ilvl)
        or A:T("whisperSelfInfo", lvl, className, label)
    return T.Render(parts, context.activityName or "", label, info, ilvl, A:T("levelValue", lvl) .. " " .. className)
end

function G:GetAutoWhisperSettings() return A:GetSetting("autoWhisper") end
function G:SetAutoWhisperSettings(values) return A:SetSetting("autoWhisper", values) end
function G:PreviewAutoWhisper(kind, context)
    return Render(T.Compile(context.template or self:GetAutoWhisperSettings()[kind .. "Tpl"]), context)
end

local function Allowed(key)
    return not InCombatLockdown() and not C.InChatLockdown()
        and not (A.BlockedLeaders and A.BlockedLeaders:IsBlocked(key))
end

local function Mark(key, now)
    local mark = marks[key]
    if mark then return mark end
    if count >= 100 then
        local victim, oldest
        for other, value in pairs(marks) do
            if not pending[other] and (not oldest or value.at < oldest) then victim, oldest = other, value.at end
        end
        if not victim or now - oldest < 30 then return end
        mark, marks[victim] = marks[victim], nil
        for field in pairs(mark) do mark[field] = nil end
    else
        mark, count = {}, count + 1
    end
    mark.at, marks[key] = now - 30, mark
    return mark
end

local function Send(kind, key, context, outbound)
    local parts = templates[kind]
    if not parts or not Allowed(key) then return end
    local now = GetTime()
    local mark = Mark(key, now)
    if not mark or now - mark.at < 30 then return end
    local epoch = context.listingEpoch or context.partyGUID or true
    if mark[kind] == epoch then return end
    local message = Render(parts, context)
    if not message:find("%S") then return end
    local monitor = G.WhisperMonitor
    local reply = outbound and monitor.ReplyContact or monitor.ReplySender
    if reply(monitor, key, message, true) then
        mark.at, mark[kind] = now, epoch
    end
end

function Auto:Find(thread)
    if thread.messageCount == 0 then Send(thread.isSolo and "solo" or "find", thread.key, thread, true) end
end

function Auto:Solo(thread)
    Send("solo", thread.key, thread, true)
end

local function NeedInfo(key)
    local thread = G.WhisperMonitor:Sender(key)
    local applicant = G.Apply:GetApplicantIndex()[key]
    if not thread and not applicant then return false end
    if thread and (thread.status == "joined" or thread.status == "invited" or thread.manual)
        or applicant and (applicant.status ~= "pending" or applicant.manual) then return false end
    local role = applicant and (applicant.roleMask or 0) > 0 or thread and thread.role
    local gear = applicant and (applicant.ilvl or 0) > 0 or thread and thread.ilvl
    return not role or not gear
end

local function Full(listing)
    local count = C.CleanValue(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME), 0)
    local ids = listing.activityIDs
    for i = 1, ids and #ids or 1 do
        local activity = G.Catalog:GetActivity(ids and ids[i] or listing.activityID)
        local cap = activity and activity.maxNumPlayers
        if cap and cap > 0 and count >= cap then return true end
    end
    return false
end

local Schedule
local function Wake()
    timer, deadline = nil, nil
    local now, listing = GetTime(), G.Listing:GetView()
    for key, mark in pairs(pending) do
        if mark.due <= now then
            pending[key] = nil
            if listing and listing.mode == "recruit" and mark.epoch == listing.listingEpoch
                and G.Listing:CanManage() and NeedInfo(key) then
                Send(Full(listing) and "recFull" or "recAsk", key, listing)
            end
        end
    end
    Schedule()
end

Schedule = function()
    local nextDue
    for _, mark in pairs(pending) do
        if not nextDue or mark.due < nextDue then nextDue = mark.due end
    end
    if nextDue == deadline then return end
    if timer then timer:Cancel(); timer = nil end
    deadline = nextDue
    if nextDue then timer = C_Timer.NewTimer(math.max(0, nextDue - GetTime()), Wake) end
end

function Auto:Cancel(key)
    if not pending[key] then return end
    pending[key] = nil
    Schedule()
end

function Auto:CancelAll()
    for key in pairs(pending) do pending[key] = nil end
    Schedule()
end

function Auto:Configure(config)
    self:CancelAll()
    for _, kind in ipairs(kinds) do
        templates[kind] = config and config[kind .. "On"] and T.Compile(config[kind .. "Tpl"]) or nil
    end
end

function Auto:Incoming(key)
    if not (templates.recAsk or templates.recFull or templates.selfReply) then return end
    local listing = G.Listing:GetView()
    if not listing or not G.Listing:CanManage() or not Allowed(key) then return self:Cancel(key) end
    local thread = G.WhisperMonitor:Sender(key)
    local applicant = G.Apply:GetApplicantIndex()[key]
    if thread and thread.manual or applicant and applicant.manual then return self:Cancel(key) end
    if listing.mode == "self" then return Send("selfReply", key, listing) end
    if listing.mode ~= "recruit" then return end
    if Full(listing) then
        self:Cancel(key)
        return Send("recFull", key, listing)
    end
    if not templates.recAsk or not NeedInfo(key) then return self:Cancel(key) end
    local now = GetTime()
    local mark = Mark(key, now)
    if not mark or now - mark.at < 30 or pending[key] or mark.recAsk == listing.listingEpoch then return end
    mark.due, mark.epoch = now + 2, listing.listingEpoch
    pending[key] = mark
    Schedule()
end

function Auto:HasDeadline()
    return timer ~= nil
end
