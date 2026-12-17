local A = _G.LycheeGroupForever
local C = {}
A.Platform = A.Platform or {}
A.Platform.Compat = C

function C.IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

function C.CleanValue(value, fallback)
    if C.IsSecret(value) or value == nil then return fallback end
    return value
end

local function CleanReturns(count, value, ...)
    if count == 0 then return end
    return C.CleanValue(value), CleanReturns(count - 1, ...)
end

local function PublicReturns(...)
    return CleanReturns(select("#", ...), ...)
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return end
    for index = 1, select("#", ...) do
        if C.IsSecret(select(index, ...)) then return end
    end
    return PublicReturns(fn(...))
end

local function IsIndex(value)
    value = C.CleanValue(value)
    return type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0
end

function C.InChatLockdown()
    local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    return check and C.CleanValue(check(), true) == true or false
end

function C.SendTell(target)
    target = C.CleanValue(target)
    if type(target) ~= "string" or target == "" then return false, A:T("invalidName") end
    if C.InChatLockdown() then return false, A:T("chatLocked") end
    if not (ChatFrameUtil and ChatFrameUtil.SendTell) then return false, A:T("whisperUnavailable") end
    ChatFrameUtil.SendTell(target)
    return true
end

function C.RegisterAddonPrefix(prefix)
    if type(prefix) ~= "string" or prefix == "" then return false end
    local fn = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
    if type(fn) ~= "function" then return false end
    local ok, result = pcall(fn, prefix)
    return ok and (result == true or result == 0 or result == 1)
end

function C.SendWhisper(target, message)
    if C.InChatLockdown() then return false, A:T("chatLocked") end
    target, message = C.CleanValue(target), C.CleanValue(message)
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage
    if type(target) == "string" and target ~= "" and type(message) == "string" and message ~= ""
        and type(send) == "function" and pcall(send, message, "WHISPER", nil, target) then return true end
    return false, A:T("whisperUnavailable")
end

function C.GetPlayerClassByGUID(guid)
    guid = C.CleanValue(guid)
    local lookup = _G.GetPlayerInfoByGUID
    if type(guid) ~= "string" or guid == "" or type(lookup) ~= "function" then return end
    local ok, _, class = pcall(lookup, guid)
    class = C.CleanValue(class)
    if ok and type(class) == "string" and class ~= "" then return class end
end

function C.SendAddonWhisper(prefix, message, target)
    prefix, message, target = C.CleanValue(prefix), C.CleanValue(message), C.CleanValue(target)
    if type(prefix) ~= "string" or prefix == "" or type(message) ~= "string" or message == ""
        or type(target) ~= "string" or target == "" then return false, 2 end
    if C.InChatLockdown() then return false, 11 end
    local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if type(fn) ~= "function" then return false, 9 end
    local ok, result = pcall(fn, prefix, message, "WHISPER", target)
    if not ok then return false, 9 end
    result = C.CleanValue(result)
    return result == 0 or result == true, result
end

function C.CanInviteToGroup()
    local grouped = (type(IsInRaid) == "function" and C.CleanValue(IsInRaid()) == true)
        or (type(IsInGroup) == "function" and C.CleanValue(IsInGroup()) == true)
    if not grouped then return true end
    return (type(UnitIsGroupLeader) == "function" and C.CleanValue(UnitIsGroupLeader("player")) == true)
        or (type(UnitIsGroupAssistant) == "function" and C.CleanValue(UnitIsGroupAssistant("player")) == true)
end

function C.CanManageRoles()
    local grouped = (type(IsInRaid) == "function" and C.CleanValue(IsInRaid()) == true)
        or (type(IsInGroup) == "function" and C.CleanValue(IsInGroup()) == true)
    if not grouped then return false end
    return (type(UnitIsGroupLeader) == "function" and C.CleanValue(UnitIsGroupLeader("player")) == true)
        or (type(UnitIsGroupAssistant) == "function" and C.CleanValue(UnitIsGroupAssistant("player")) == true)
end

function C.SetUnitRole(unit, role)
    unit, role = C.CleanValue(unit), C.CleanValue(role)
    if type(unit) ~= "string" or unit == "" then return false end
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then return false end
    if type(UnitSetRole) ~= "function" then return false end
    if type(InCombatLockdown) == "function" and C.CleanValue(InCombatLockdown()) == true then return false end
    local ok, result = pcall(UnitSetRole, unit, role)
    return ok and C.CleanValue(result) ~= false
end

function C.SetPlayerRole(role)
    return C.SetUnitRole("player", role)
end

function C.InitiateRolePoll()
    if not C.CanManageRoles() then return false end
    if type(InCombatLockdown) == "function" and C.CleanValue(InCombatLockdown()) == true then return false end
    if type(InitiateRolePoll) ~= "function" then return false end
    local ok = pcall(InitiateRolePoll)
    return ok
end

function C.InviteUnit(target)
    target = C.CleanValue(target)
    if type(target) ~= "string" or target == "" then return false end
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or _G.InviteUnit
    if type(fn) ~= "function" then return false end
    local ok = pcall(fn, target)
    return ok
end

function C.DeclineGroupInvite()
    if type(_G.DeclineGroup) ~= "function" then return false end
    local ok = pcall(_G.DeclineGroup)
    if ok and type(_G.StaticPopup_Hide) == "function" then pcall(_G.StaticPopup_Hide, "PARTY_INVITE") end
    return ok
end

function C.AcceptGroupInvite()
    if type(_G.AcceptGroup) ~= "function" then return false end
    local ok = pcall(_G.AcceptGroup)
    if ok and type(_G.StaticPopup_Hide) == "function" then pcall(_G.StaticPopup_Hide, "PARTY_INVITE") end
    return ok
end

function C.GetSpecialization(...)
    return Call(C_SpecializationInfo and C_SpecializationInfo.GetSpecialization, ...)
end

function C.GetSpecializationInfo(index, ...)
    if IsIndex(index) then
        return Call(C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo, index, ...)
    end
end

function C.GetInspectSpecialization(unit)
    unit = C.CleanValue(unit)
    if type(unit) == "string" and unit ~= "" then
        return Call(C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization, unit)
    end
end

function C.GetSpecializationInfoByID(id, ...)
    if IsIndex(id) then return Call(GetSpecializationInfoForSpecID, id, ...) end
end

function C.GetSpecializationInfoForClassID(classID, index, ...)
    if not IsIndex(classID) or not IsIndex(index) then return end
    local getInfo = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoForClassID
    return Call(getInfo or GetSpecializationInfoForClassID, classID, index, ...)
end

function C.GetNumSpecializationsForClassID(classID)
    if IsIndex(classID) then
        return Call(C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID, classID)
    end
end

function C.CanUsePremadeGroup()
    local allowed, reason = Call(C_LFGInfo and C_LFGInfo.CanPlayerUsePremadeGroup)
    return allowed == true, reason
end

function C.GetPremadeGroupFinderStyle()
    return Call(C_LFGList and C_LFGList.GetPremadeGroupFinderStyle)
end

function C.IsVanillaStyle()
    local styles = Enum and Enum.PremadeGroupFinderStyle
    return styles ~= nil and styles.Vanilla ~= nil and C.GetPremadeGroupFinderStyle() == styles.Vanilla
end

function C.RequestAvailableActivities()
    local request = C_LFGList and C_LFGList.RequestAvailableActivities
    if not request then return false end
    request()
    return true
end

function C.HasActiveListing()
    return Call(C_LFGList and C_LFGList.HasActiveEntryInfo) == true
end

local function ReadGuild()
    local clubID = C.CleanValue(C_Club.GetGuildClubId())
    if not clubID then return end
    local memberIDs = C.CleanValue(C_Club.GetClubMembers(clubID))
    if type(memberIDs) ~= "table" then return end
    local members = {}
    for _, memberID in ipairs(memberIDs) do
        memberID = C.CleanValue(memberID)
        local member = memberID and C.CleanValue(C_Club.GetMemberInfo(clubID, memberID))
        local name = member and C.CleanValue(member.name)
        if type(name) == "string" and name ~= "" then
            members[#members + 1] = {
                memberID = memberID, name = name, guid = C.CleanValue(member.guid),
                role = C.CleanValue(member.role), presence = C.CleanValue(member.presence),
            }
        end
    end
    return members
end

function C.GetGuildClubMembers()
    if C.InChatLockdown() or not (C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo) then
        return
    end
    local ok, members = pcall(ReadGuild)
    if ok then return members end
end

function C.GetWritableBindingSet()
    local scope = GetCurrentBindingSet and C.CleanValue(GetCurrentBindingSet())
    if scope == 1 or scope == 2 then return scope end
    return nil
end

function C.SaveBindings(scope)
    if scope == nil then scope = C.GetWritableBindingSet() end
    if scope ~= 1 and scope ~= 2 then return false end
    if type(SaveBindings) ~= "function" then return false end
    local ok, result = pcall(SaveBindings, scope)
    return ok and result ~= false
end

function C.ReportResult(id, leader, kind)
    if kind ~= "advertisement" and kind ~= "listing" then return false end
    local key = kind == "advertisement" and "LFGBrowseUtil_ReportAdvertisement" or "LFGBrowseUtil_ReportListing"
    if type(_G[key]) ~= "function" then
        if not C_AddOns or not C_AddOns.LoadAddOn then return false end
        C_AddOns.LoadAddOn("Blizzard_GroupFinder_VanillaStyle")
    end
    if type(_G[key]) ~= "function" then return false end
    return pcall(_G[key], id, leader)
end
