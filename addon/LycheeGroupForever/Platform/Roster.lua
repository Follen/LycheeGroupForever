local A = _G.LycheeGroupForever
local C, I, W = A.Platform.Compat, A.Platform.Identity, A.Platform.WorldData
local R = {}
A.Platform.Roster = R

local consumers, count = {}, 0
local members, specs, attempted = {}, {}, {}
local authority = { isGrouped = false, isRaid = false, isLeader = false, isMasterLooter = false, canManageRoles = false }
local frame, library, timer, pending
local libraryWait, lastInspect = 0, -math.huge
local eventNames = {
    "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PARTY_LOOT_METHOD_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "PLAYER_SPECIALIZATION_CHANGED",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "INSPECT_READY", "PLAYER_REGEN_ENABLED",
}

local function Positive(value)
    value = C.CleanValue(value)
    if type(value) == "number" and value > 0 and value < math.huge then return value end
end

local function ReadMember(unit, raidIndex, playerIsLeader)
    local identity = I.FromUnit(unit)
    local name = I.FormatDisplay(identity)
    if not name then return end
    local guid = C.CleanValue(UnitGUID(unit))
    local isSelf = unit == "player" or C.CleanValue(UnitIsUnit(unit, "player")) == true
    local localizedClass, class = UnitClass(unit)
    local subgroup = raidIndex and Positive(select(3, GetRaidRosterInfo(raidIndex)))
    local specID
    if isSelf then specID = W.GetPlayerSpec() else specID = specs[guid] end
    return {
        unit = unit, guid = guid, identity = identity, name = name, nameKey = I.CanonicalKey(identity),
        isSelf = isSelf, class = C.CleanValue(class), localizedClass = C.CleanValue(localizedClass),
        level = Positive(UnitLevel(unit)), subgroup = subgroup or 1, specID = specID,
        role = C.CleanValue(UnitGroupRolesAssigned(unit)), connected = C.CleanValue(UnitIsConnected(unit)),
        isLeader = (isSelf and playerIsLeader) or C.CleanValue(UnitIsGroupLeader(unit)) == true,
    }
end

local function ReadAuthority()
    local isRaid = C.CleanValue(IsInRaid()) == true
    local grouped = isRaid or C.CleanValue(IsInGroup()) == true
    local leader = grouped and C.CleanValue(UnitIsGroupLeader("player")) == true
    local assistant = grouped and type(UnitIsGroupAssistant) == "function" and C.CleanValue(UnitIsGroupAssistant("player")) == true
    local canManageRoles = grouped and (leader or assistant)
    local master = false
    if grouped and C_PartyInfo and C_PartyInfo.GetLootMethod then
        local method, partyIndex, raidIndex = C_PartyInfo.GetLootMethod()
        local methods = Enum and Enum.LootMethod
        if methods and C.CleanValue(method) == methods.Masterlooter then
            raidIndex, partyIndex = Positive(raidIndex), C.CleanValue(partyIndex)
            if isRaid then
                master = raidIndex ~= nil and C.CleanValue(UnitIsUnit("raid" .. raidIndex, "player")) == true
            else
                master = partyIndex == 0
            end
        end
    end
    return { isGrouped = grouped, isRaid = isRaid, isLeader = leader, isMasterLooter = master, canManageRoles = canManageRoles }
end

local function CancelTimer()
    if timer then timer:Cancel(); timer = nil end
end

local function Pump()
    if count == 0 or pending or timer or InCombatLockdown() then return end
    if InspectFrame and InspectFrame:IsShown() then return end
    local target, oldest
    for _, member in ipairs(members) do
        local guid = member.guid
        if not member.isSelf and guid and not member.specID
            and C.CleanValue(UnitGUID(member.unit)) == guid and C.CleanValue(CanInspect(member.unit)) then
            local last = attempted[guid] or -math.huge
            if not oldest or last < oldest then target, oldest = member, last end
            if not attempted[guid] then break end
        end
    end
    if not target then return end
    local now = GetTime()
    local delay = math.max(libraryWait, lastInspect + 2, oldest + 5) - now
    if delay > 0 then
        timer = C_Timer.NewTimer(delay, function()
            timer = nil
            Pump()
        end)
        return
    end
    local guid, unit = target.guid, target.unit
    pending, attempted[guid], lastInspect = guid, now, now
    timer = C_Timer.NewTimer(5, function()
        timer, pending = nil, nil
        Pump()
    end)
    NotifyInspect(unit)
end

local function Refresh(inspectedGUID)
    authority = ReadAuthority()
    local roster, seen = {}, {}
    local function Add(unit, raidIndex)
        local member = ReadMember(unit, raidIndex, authority.isLeader)
        if not member then return end
        if inspectedGUID and member.guid == inspectedGUID then
            member.specID = Positive(C.GetInspectSpecialization(unit))
            specs[inspectedGUID] = member.specID
        end
        roster[#roster + 1] = member
        if member.guid then seen[member.guid] = true end
    end
    if authority.isRaid then
        for index = 1, C.CleanValue(GetNumGroupMembers(), 0) do Add("raid" .. index, index) end
    else
        Add("player")
        for index = 1, C.CleanValue(GetNumSubgroupMembers(), 0) do Add("party" .. index) end
    end
    members = roster
    for guid in pairs(specs) do if not seen[guid] then specs[guid] = nil end end
    for guid in pairs(attempted) do if not seen[guid] then attempted[guid] = nil end end
    if pending and not seen[pending] then
        pending = nil
        CancelTimer()
    end
    A.Events:Emit(A.Events.ROSTER_CHANGED, members, authority)
    Pump()
end

local function OnInspectReady(guid)
    guid = C.CleanValue(guid)
    if not pending or guid ~= pending then return end
    CancelTimer()
    pending = nil
    Refresh(guid)
end

local function OnEvent(_, event, argument)
    if event == "INSPECT_READY" then
        OnInspectReady(argument)
    elseif event == "PLAYER_REGEN_ENABLED" then
        Pump()
    else
        if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "UNIT_CONNECTION" then
            local unit = C.CleanValue(argument)
            local guid = type(unit) == "string" and C.CleanValue(UnitGUID(unit))
            if guid then
                attempted[guid] = nil
                if event == "PLAYER_SPECIALIZATION_CHANGED" then specs[guid] = nil end
            end
        end
        Refresh()
    end
end

local function OnLibrarySpec(specID, _, _, name)
    local key = I.CanonicalKey(name)
    specID = Positive(specID)
    if not key or not specID or count == 0 then return end
    for _, member in ipairs(members) do
        local guid = member.guid
        if member.nameKey == key and guid and not member.isSelf and C.CleanValue(UnitGUID(member.unit)) == guid then
            if specs[guid] == specID then return end
            specs[guid] = specID
            if pending == guid then
                CancelTimer()
                pending = nil
            end
            Refresh()
            return
        end
    end
end

function R:Acquire(owner)
    assert(owner ~= nil, "roster consumer requires an owner")
    if consumers[owner] then return self end
    consumers[owner], count = true, count + 1
    if not library then
        library = LibStub and LibStub:GetLibrary("LibSpecialization", true)
        if library then
            library.RegisterGroup(self, OnLibrarySpec)
            libraryWait = GetTime() + 1
        end
    end
    if count == 1 then
        if not frame then
            frame = CreateFrame("Frame")
            frame:SetScript("OnEvent", OnEvent)
        end
        for _, event in ipairs(eventNames) do frame:RegisterEvent(event) end
        Refresh()
    end
    return self
end

function R:Release(owner)
    if not consumers[owner] then return false end
    consumers[owner], count = nil, count - 1
    if count == 0 then
        if frame then frame:UnregisterAllEvents() end
        if library then library.UnregisterGroup(self); library = nil end
        CancelTimer()
        pending, libraryWait = nil, 0
        members, specs, attempted = {}, {}, {}
        authority = { isGrouped = false, isRaid = false, isLeader = false, isMasterLooter = false, canManageRoles = false }
    end
    return true
end

function R:Get()
    return members
end

function R:GetAuthority()
    if count > 0 then return authority end
    return ReadAuthority()
end

function R:CanManageListing()
    local current = self:GetAuthority()
    return not current.isGrouped or current.isLeader
end

A.Registry:RegisterService("roster", R)
