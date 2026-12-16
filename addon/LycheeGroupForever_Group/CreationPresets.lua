local _, G = ...
local C = _G.LycheeGroupForever.Platform.Compat
local P = G.Preferences
local D = {}
G.CreationPresets = D

local function GetStore()
    local db = _G.LycheeGroupForeverGroupDB
    if type(db) ~= "table" then
        db = {}
        _G.LycheeGroupForeverGroupDB = db
    end
    if type(db.creationPresets) ~= "table" then db.creationPresets = {} end
    return db.creationPresets
end

local function Normalize(source)
    source = C.CleanValue(source)
    if type(source) ~= "table" then return end
    local category = P.CategoryID(C.CleanValue(source.categoryID))
    local label, ids = C.CleanValue(source.label), C.CleanValue(source.activityIDs)
    if not category or type(label) ~= "string" or type(ids) ~= "table" then return end
    label = label:match("^%s*(.-)%s*$")
    if label == "" then return end

    local selected, seen = {}, {}
    for _, id in ipairs(ids) do
        id = C.CleanValue(id)
        if not P.PositiveID(id) then return end
        if not seen[id] then selected[#selected + 1], seen[id] = id, true end
    end
    if #selected == 0 then return end
    local playstyle = C.CleanValue(source.generalPlaystyle)
    if playstyle ~= nil and (type(playstyle) ~= "number" or playstyle < 0 or playstyle > 4 or playstyle % 1 ~= 0) then return end
    local rawVoice = C.CleanValue(source.voiceMode)
    local voice = G.Voice:Normalize(rawVoice)
    if rawVoice ~= nil and voice == nil then return end
    local roles = C.CleanValue(source.roles)
    if type(roles) == "table" then
        roles = P.Roles({ tank = C.CleanValue(roles.tank), healer = C.CleanValue(roles.healer), dps = C.CleanValue(roles.dps) })
    else
        roles = nil
    end
    return {
        mode = (source.mode == "recruit" or source.mode == "self") and source.mode or nil,
        label = label, categoryID = category, activityIDs = selected, roles = roles,
        newPlayerFriendly = C.CleanValue(source.newPlayerFriendly) == true, generalPlaystyle = playstyle, voiceMode = voice,
    }
end

function D:Get()
    local presets = {}
    for id, raw in pairs(GetStore()) do
        if P.PositiveID(id) then
            local preset = Normalize(raw)
            if preset then
                preset.id = id
                presets[#presets + 1] = preset
            end
        end
    end
    table.sort(presets, function(left, right) return left.id < right.id end)
    return presets
end

function D:Save(source, id)
    local preset = Normalize(source)
    if not preset then return false, G:T("invalidPreset") end
    local store = GetStore()
    if id == nil then
        id = 1
        for key in pairs(store) do
            if P.PositiveID(key) and key >= id then id = key + 1 end
        end
    elseif not P.PositiveID(id) or store[id] == nil then
        return false, G:T("invalidPreset")
    end
    store[id] = preset
    G:Notify("presets")
    return true, id
end

function D:Remove(id)
    if not P.PositiveID(id) then return false end
    local store = GetStore()
    if store[id] == nil then return false end
    store[id] = nil
    G:Notify("presets")
    return true
end
