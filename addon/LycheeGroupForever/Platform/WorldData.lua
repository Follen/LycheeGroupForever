local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local W = {}
A.Platform.WorldData = W

W.ClassIDs = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5,
    SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11,
}
W.CategoryOrder = { 2, 114, 116, 118, 120 }
W.DungeonEntrance = {
    [805] = 805, [827] = 805, [828] = 805, [829] = 805,
    [811] = 811, [812] = 811, [837] = 811,
    [813] = 813, [814] = 813, [815] = 813,
    [816] = 816, [1603] = 816,
}
W.RaidBuffs = {
    { key = "attackPower", class = "WARRIOR", labelKey = "buffAttackPower" },
    { key = "devotion", class = "PALADIN", labelKey = "buffBlessings" },
    { key = "huntersMark", class = "HUNTER", labelKey = "buffHuntersMark" },
    { key = "poisons", class = "ROGUE", labelKey = "buffPoisons" },
    { key = "stamina", class = "PRIEST", labelKey = "buffStamina" },
    { key = "bloodlust", class = "SHAMAN", labelKey = "buffBloodlust" },
    { key = "intellect", class = "MAGE", labelKey = "buffIntellect" },
    { key = "warlock", class = "WARLOCK", labelKey = "buffWarlock" },
    { key = "markOfTheWild", class = "DRUID", labelKey = "buffMarkOfTheWild" },
}

function W.HasBloodlust(class)
    return C.CleanValue(class) == "SHAMAN"
end

function W.GetDungeonEntrance(activityID)
    return W.DungeonEntrance[C.CleanValue(activityID)]
end

local specs = {}

local function Remember(id, name, _, icon, role)
    if type(id) == "number" and id > 0 and type(name) == "string" and icon then
        specs[id] = { name = name, icon = icon, role = role }
        return id, name, icon, role
    end
end

function W.GetSpec(id)
    id = C.CleanValue(id)
    if type(id) ~= "number" or id <= 0 or id ~= id then return end
    local cached = specs[id]
    if cached then return id, cached.name, cached.icon, cached.role end
    return Remember(C.GetSpecializationInfoByID(id))
end

function W.GetPlayerSpec()
    local index = C.GetSpecialization()
    if type(index) == "number" and index > 0 then
        return Remember(C.GetSpecializationInfo(index))
    end
end

function W.FindSpec(class, nameOrID)
    local classID = W.ClassIDs[C.CleanValue(class)]
    nameOrID = C.CleanValue(nameOrID)
    if not classID or nameOrID == nil then return end
    for index = 1, C.GetNumSpecializationsForClassID(classID) or 0 do
        local id, name, icon, role = Remember(C.GetSpecializationInfoForClassID(classID, index))
        if id and (id == nameOrID or name == nameOrID) then return id, name, icon, role end
    end
end
