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
    [812] = 812, [837] = 812,
    [813] = 813, [814] = 813, [815] = 813,
    [816] = 816, [1603] = 816,
}
W.DungeonGroupNames = {
    [805] = { "Scarlet Monastery", "血色修道院", "血色修道院" },
    [812] = { "Blackrock Spire", "黑石塔", "黑石塔" },
    [813] = { "Dire Maul", "厄运之槌", "厄運之槌" },
    [816] = { "Stratholme", "斯坦索姆", "斯坦索姆" },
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

function W.GetDungeonGroupName(groupKey)
    local entry = W.DungeonGroupNames[C.CleanValue(groupKey)]
    if not entry then return nil end
    local locale = A.GetLocale and A:GetLocale() or "enUS"
    return entry[locale == "zhCN" and 2 or locale == "zhTW" and 3 or 1]
end

local specs, byClassLoaded, byClassName = {}, {}, {}

local function Remember(id, name, _, icon, role, classID)
    if type(id) ~= "number" or id <= 0 or type(name) ~= "string" or not icon then return end
    local entry = specs[id]
    if not entry then
        entry = { id = id, name = name, icon = icon, role = role }
        specs[id] = entry
    else
        entry.name, entry.icon, entry.role = name, icon, role
    end
    if classID then
        local map = byClassName[classID]
        if not map then map = {}; byClassName[classID] = map end
        map[name] = entry
    end
    return id, name, icon, role
end

local function LoadClassSpecs(classID)
    if byClassLoaded[classID] then return byClassName[classID] end
    local count = C.GetNumSpecializationsForClassID(classID) or 0
    for index = 1, count do
        local id, name, desc, icon, role = C.GetSpecializationInfoForClassID(classID, index)
        Remember(id, name, desc, icon, role, classID)
    end
    if count > 0 then byClassLoaded[classID] = true end
    return byClassName[classID]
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
    nameOrID = C.CleanValue(nameOrID)
    if nameOrID == nil then return end
    if type(nameOrID) == "number" then return W.GetSpec(nameOrID) end
    local classID = W.ClassIDs[C.CleanValue(class)]
    if not classID then return end
    local map = LoadClassSpecs(classID)
    local entry = map and map[nameOrID]
    if entry then return entry.id, entry.name, entry.icon, entry.role end
end

function W.GetPlayerItemLevel()
    if type(_G.GetAverageItemLevel) == "function" then
        local ok, overall, equipped = pcall(_G.GetAverageItemLevel)
        local value = ok and (C.CleanValue(equipped) or C.CleanValue(overall))
        if type(value) == "number" and value > 0 and value < math.huge then
            return math.floor(value + 0.5)
        end
    end
    if C_Item and C_Item.GetCurrentItemLevel and ItemLocation then
        local sum, count = 0, 0
        for slot = 1, 17 do
            if slot ~= 4 then
                local loc = ItemLocation:CreateFromEquipmentSlot(slot)
                if loc and loc:IsValid() then
                    local ok, ilvl = pcall(C_Item.GetCurrentItemLevel, loc)
                    ilvl = ok and C.CleanValue(ilvl)
                    if type(ilvl) == "number" and ilvl > 0 and ilvl < math.huge then
                        sum, count = sum + ilvl, count + 1
                    end
                end
            end
        end
        if count > 0 then return math.floor(sum / count + 0.5) end
    end
    return 0
end
