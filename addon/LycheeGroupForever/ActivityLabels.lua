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
