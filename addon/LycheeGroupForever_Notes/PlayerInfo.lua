local _, private = ...
local P = _G.LycheeGroupForever.Platform
local C, I = P.Compat, P.Identity
local PlayerInfo = {}
private.PlayerInfo = PlayerInfo

local function PublicString(value)
    value = C.CleanValue(value)
    if type(value) == "string" and value ~= "" then return value end
end

function PlayerInfo.GetGUIDName(guid)
    guid = PublicString(guid)
    if not guid then return end
    local _, _, _, _, _, name, realm = GetPlayerInfoByGUID(guid)
    return PublicString(name), PublicString(realm)
end

function PlayerInfo.ForUnit(unit, expectedKey)
    unit = PublicString(unit)
    if not unit then return end
    local identity = I.FromUnit(unit)
    local key = identity and I.CanonicalKey(identity)
    if not key or (expectedKey and key:lower() ~= expectedKey:lower()) then return end
    local guid = PublicString(UnitGUID(unit))
    local _, class = UnitClass(unit)
    local specID
    if unit == "player" then
        local index = C.GetSpecialization()
        specID = C.GetSpecializationInfo(index)
    else
        specID = C.GetInspectSpecialization(unit)
    end
    specID = C.CleanValue(specID)
    if type(specID) ~= "number" or specID <= 0 or specID >= math.huge or specID % 1 ~= 0 then specID = nil end
    return { key = key, identity = identity, guid = guid, classFile = PublicString(class), specID = specID }
end
