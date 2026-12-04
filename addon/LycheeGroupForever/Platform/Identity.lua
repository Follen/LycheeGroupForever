local A = _G.LycheeGroupForever
local C = A.Platform.Compat
local I = {}
A.Platform.Identity = I

function I.GetSurnameSeparator()
    local separators = Constants and Constants.CharacterNameSeparatorConsts
    return separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or " "
end

local function WhisperSeparator()
    local separators = Constants and Constants.CharacterNameSeparatorConsts
    return separators and separators.CHARACTERNAME_REALMNAME_SEPARATOR or "-"
end

function I.IsRegionalUniqueNames()
    return RegionalUniqueNamesEnabled and C.CleanValue(RegionalUniqueNamesEnabled()) == true or false
end

local canonicalCache, canonicalCount, cacheRegional, cacheSep = {}, 0, nil, nil
local MAX_CANONICAL_CACHE = 512

local function CleanName(value)
    value = C.CleanValue(value)
    if type(value) ~= "string" then return end
    local len = #value
    if len == 0 then return end
    local trimmed = value
    if value:byte(1) <= 32 or value:byte(len) <= 32 then
        trimmed = value:match("^%s*(.-)%s*$")
    end
    if trimmed ~= "" and not trimmed:find("[%c|]") then return trimmed end
end

local function Separate(name, separator)
    local index = name:find(separator, 1, true)
    if not index then return name end
    return name:sub(1, index - 1), name:sub(index + #separator)
end

function I.SplitParts(name, surname)
    if type(C.CleanValue(name)) == "table" then name, surname = name.firstName, name.surname end
    if C.IsSecret(surname) then return end
    name = CleanName(name)
    if not name then return end
    local explicit = CleanName(surname)
    if surname ~= nil and (type(surname) ~= "string" or (surname ~= "" and not explicit)) then return end

    local first, embedded = Separate(name, I.GetSurnameSeparator())
    if embedded == nil and name:find(WhisperSeparator(), 1, true) then
        if explicit or not I.IsRegionalUniqueNames() then return end
        first, embedded = Separate(name, WhisperSeparator())
    end

    if embedded ~= nil then
        embedded = CleanName(embedded)
        if not embedded or (explicit and embedded ~= explicit) then return end
    end
    local last = explicit or embedded
    if first == "" or first:find("%s") or first:find(WhisperSeparator(), 1, true) then return end
    if last and (last:find("%s") or last:find(WhisperSeparator(), 1, true)) then return end
    return first, last
end

function I.ParseName(name, surname)
    local first, last = I.SplitParts(name, surname)
    if first then return { firstName = first, surname = last } end
end

function I.FromUnit(unit)
    unit = C.CleanValue(unit)
    if type(unit) ~= "string" or unit == "" then return end
    if UnitExists and not C.CleanValue(UnitExists(unit)) then return end
    if UnitIsPlayer and not C.CleanValue(UnitIsPlayer(unit)) then return end
    local getName = UnitNameUnmodified or UnitName
    if getName then return I.ParseName(getName(unit)) end
end

function I.FormatDisplay(name, surname)
    local first, last = I.SplitParts(name, surname)
    if last then return first .. I.GetSurnameSeparator() .. last end
    return first
end

function I.IsCompleteIdentity(name, surname)
    local first, last = I.SplitParts(name, surname)
    return first ~= nil and (last ~= nil or not I.IsRegionalUniqueNames())
end

function I.CanonicalKey(name, surname)
    if surname == nil and type(name) == "string" and not C.IsSecret(name) then
        local regional = I.IsRegionalUniqueNames()
        local sep = I.GetSurnameSeparator()
        if cacheRegional ~= regional or cacheSep ~= sep then
            for k in pairs(canonicalCache) do canonicalCache[k] = nil end
            canonicalCount, cacheRegional, cacheSep = 0, regional, sep
        end
        local cached = canonicalCache[name]
        if cached ~= nil then return cached ~= false and cached or nil end
        local first, last = I.SplitParts(name)
        local key
        if last then
            key = (#first + #sep + #last == #name and name:find(sep, 1, true) == #first + 1 and name:sub(1, #first) == first and name:sub(#first + #sep + 1) == last)
                and name or (first .. sep .. last)
        elseif not regional then
            key = first
        end
        if canonicalCount >= MAX_CANONICAL_CACHE then
            for k in pairs(canonicalCache) do canonicalCache[k] = nil end
            canonicalCount = 0
        end
        canonicalCount = canonicalCount + 1
        canonicalCache[name] = key or false
        return key
    end
    local first, last = I.SplitParts(name, surname)
    if last then return first .. I.GetSurnameSeparator() .. last end
    if not I.IsRegionalUniqueNames() then return first end
end

function I.IsPlayerMe(name, surname)
    local first, last = I.SplitParts(name, surname)
    if not first then return false end
    local player = I.FromUnit("player")
    if not player or first ~= player.firstName or last ~= player.surname then return false end
    if NameUtil and NameUtil.IsPlayerMe then
        return C.CleanValue(NameUtil.IsPlayerMe(first, last)) == true
    end
    return true
end

function I.BuildWhisperTarget(name, surname)
    local first, last = I.SplitParts(name, surname)
    if I.IsRegionalUniqueNames() then
        if last then return first .. WhisperSeparator() .. last end
    elseif last then
        return first .. I.GetSurnameSeparator() .. last
    else
        return first
    end
end
