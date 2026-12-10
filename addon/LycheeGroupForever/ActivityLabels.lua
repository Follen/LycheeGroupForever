local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local Labels = {}
A.ActivityLabels = Labels

local categories = {
    [2] = { labelKey = "dungeon", icon = A.Media("mountain.tga") },
    [114] = { labelKey = "raid", icon = A.Media("tower.tga") },
    [116] = { labelKey = "quest", icon = A.Media("flag.tga") },
    [118] = { labelKey = "pvp", icon = A.UIMedia("pvp-battleground.tga") },
    [120] = { labelKey = "other", icon = "Interface\\AddOns\\LycheeGroupForever\\Libs\\LycheeUI\\Media\\plus.tga" },
}

local mapArt = {
    [30] = 236388,
    [33] = 136357,
    [34] = 136358,
    [36] = 136332,
    [43] = 136364,
    [47] = 136353,
    [48] = 136325,
    [70] = 136363,
    [90] = 136336,
    [109] = 136360,
    [129] = 136352,
    [189] = 136354,
    [209] = 136368,
    [229] = 136327,
    [230] = 136326,
    [249] = 254650,
    [289] = 136355,
    [309] = 136369,
    [329] = 136359,
    [349] = 136345,
    [389] = 136350,
    [409] = 136346,
    [429] = 136333,
    [469] = 136329,
    [489] = 136365,
    [509] = 136320,
    [529] = 136322,
    [531] = 136321,
    [533] = 136347,
}

local wideMapArt = {
    [2784] = 6213069,
    [2789] = 6213071,
    [2791] = 6213070,
    [2804] = 6650900,
    [2832] = 6730949,
    [2856] = 6422642,
    [2875] = 6514589,
    [2959] = 7963775,
    [2970] = 7963741,
    [2974] = 7963784,
    [2981] = 7963778,
    [2994] = 7963734,
    [2997] = 8423398,
    [2998] = 7963777,
    [2999] = 7963782,
    [3001] = 7963783,
    [3039] = 7963780,
    [3052] = 7963774,
    [3065] = 7963781,
}

function Labels.Display(value)
    value = C.CleanValue(value)
    if type(value) == "string" then return value end
end

function Labels.Category(categoryID)
    local entry = categories[tonumber(C.CleanValue(categoryID))]
    return entry and A:T(entry.labelKey) or A:T("other"), entry and entry.icon
end

function Labels.CategoryIcon(categoryID)
    local entry = categories[tonumber(C.CleanValue(categoryID))]
    return entry and entry.icon
end

function Labels.ActivityArt(activityOrMapID)
    local mapID = type(activityOrMapID) == "table" and activityOrMapID.mapID or activityOrMapID
    mapID = tonumber(C.CleanValue(mapID))
    if not mapID or mapID <= 0 then return nil, false end
    local square = mapArt[mapID]
    if square then return square, false end
    local wide = wideMapArt[mapID]
    if wide then return wide, true end
    return nil, false
end
