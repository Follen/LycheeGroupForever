local A = _G.LycheeGroupForever
local C, E, I, W = A.Configuration, A.Events, A.Platform.Identity, A.Platform.WorldData
local Compat = A.Platform.Compat
local K = {}
local B = { Keywords = K }
A.BlockedLeaders = B

local Wipe = wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

local boundRoot, store, count = nil, nil, 0
local blockedSet, byLower = {}, {}
local keywords, keywordCount

local function ExtractTarget(player)
    player = Compat.CleanValue(player)
    if type(player) == "table" then
        return Compat.CleanValue(player.identity)
            or (Compat.CleanValue(player.firstName) ~= nil and player)
            or Compat.CleanValue(player.nameKey)
            or Compat.CleanValue(player.key)
            or Compat.CleanValue(player.displayName)
            or Compat.CleanValue(player.name)
    end
    return player
end

local function CleanClass(classFile)
    classFile = Compat.CleanValue(classFile)
    if type(classFile) == "string" and W.ClassIDs[classFile] then return classFile end
end

local function CleanTimestamp(value)
    value = Compat.CleanValue(value)
    if type(value) == "number" and value >= 0 and value <= 9007199254740991 and value % 1 == 0 then
        return value
    end
    return 0
end

local function EnsureBound()
    local root = C:GetAccountData()
    if boundRoot == root and type(root.blockedLeaders) == "table" and store == root.blockedLeaders then
        return store
    end
    boundRoot = root
    keywords, keywordCount = {}, 0
    if type(root.blockedMemberKeywords) == "table" then
        for _, item in pairs(root.blockedMemberKeywords) do
            if type(item) == "table" and type(item.name) == "string" and item.name:find("%S") then
                local key = item.name:lower()
                if not keywords[key] then
                    keywords[key] = { key = key, name = item.name, blockedAt = CleanTimestamp(item.blockedAt) }
                    keywordCount = keywordCount + 1
                end
            end
        end
    end
    root.blockedMemberKeywords = keywords
    if type(root.blockedLeaders) ~= "table" then root.blockedLeaders = {} end
    local raw = root.blockedLeaders
    local normalized = {}
    Wipe(blockedSet)
    Wipe(byLower)
    count = 0
    for rawKey, data in pairs(raw) do
        local key = I.CanonicalKey(type(data) == "table" and (data.key or data.name) or rawKey)
        if key then
            local lower = key:lower()
            if not byLower[lower] then
                local entry = {
                    key = key,
                    name = key,
                    classFile = type(data) == "table" and CleanClass(data.classFile) or nil,
                    blockedAt = type(data) == "table" and CleanTimestamp(data.blockedAt) or 0,
                }
                normalized[key] = entry
                blockedSet[key] = true
                blockedSet[lower] = true
                byLower[lower] = key
                count = count + 1
            end
        end
    end
    root.blockedLeaders = normalized
    store = normalized
    return store
end

function B:GetSet()
    EnsureBound()
    return blockedSet
end

function B:Count()
    EnsureBound()
    return count
end

function B:IsBlocked(player)
    EnsureBound()
    if type(player) == "string" and blockedSet[player] then return true end
    local key = I.CanonicalKey(ExtractTarget(player))
    return key ~= nil and byLower[key:lower()] ~= nil
end

function B:Add(player, info)
    EnsureBound()
    local key = I.CanonicalKey(ExtractTarget(player))
    if not key then return nil, A:T("badIdentity") end
    if I.IsPlayerMe(key) then return nil, A:T("selfBlock") end
    local classFile = CleanClass((type(info) == "table" and info.classFile) or (type(player) == "table" and (player.classFile or player.class)))
    local lower = key:lower()
    local existingKey = byLower[lower]
    if existingKey then
        local existing = store[existingKey]
        if classFile and not existing.classFile then
            existing.classFile = classFile
            E:Emit(E.BLOCKED_LEADERS_CHANGED, { [existingKey] = true })
        end
        return { key = existing.key, name = existing.name, classFile = existing.classFile, blockedAt = existing.blockedAt }, false
    end
    local now = type(time) == "function" and CleanTimestamp(time()) or 0
    local entry = { key = key, name = key, classFile = classFile, blockedAt = now }
    store[key] = entry
    blockedSet[key] = true
    blockedSet[lower] = true
    byLower[lower] = key
    count = count + 1
    E:Emit(E.BLOCKED_LEADERS_CHANGED, { [key] = true })
    return { key = entry.key, name = entry.name, classFile = entry.classFile, blockedAt = entry.blockedAt }, true
end

function B:Remove(player)
    EnsureBound()
    local target = ExtractTarget(player)
    local key = type(target) == "string" and blockedSet[target] and target or I.CanonicalKey(target)
    local lower = key and key:lower()
    local storedKey = byLower[lower]
    if not storedKey then return false end
    store[storedKey] = nil
    blockedSet[storedKey] = nil
    blockedSet[lower] = nil
    byLower[lower] = nil
    count = math.max(0, count - 1)
    E:Emit(E.BLOCKED_LEADERS_CHANGED, { [storedKey] = true })
    return true
end

function B:Clear()
    EnsureBound()
    if count == 0 then return 0 end
    local removed, n = {}, 0
    for key in pairs(store) do
        removed[key] = true
        store[key] = nil
        n = n + 1
    end
    Wipe(blockedSet)
    Wipe(byLower)
    count = 0
    E:Emit(E.BLOCKED_LEADERS_CHANGED, removed)
    return n
end

function K:Count()
    EnsureBound()
    return keywordCount
end

function K:GetSet()
    EnsureBound()
    return keywordCount > 0 and keywords or nil
end

function K:Add(raw)
    EnsureBound()
    local name = type(raw) == "string" and raw:match("^%s*(.-)%s*$")
    if not name or name == "" or name:find("[|%c]") then return nil end
    local key = name:lower()
    if keywords[key] then return keywords[key], false end
    local entry = { name = name, key = key, blockedAt = type(time) == "function" and time() or 0 }
    keywords[key], keywordCount = entry, keywordCount + 1
    E:Emit(E.BLOCKED_LEADERS_CHANGED, {})
    return entry, true
end

function K:Remove(key)
    EnsureBound()
    key = key:lower()
    if not keywords[key] then return false end
    keywords[key], keywordCount = nil, keywordCount - 1
    E:Emit(E.BLOCKED_LEADERS_CHANGED, {})
    return true
end

function K:Clear()
    EnsureBound()
    local removed = keywordCount
    Wipe(keywords)
    keywordCount = 0
    if removed > 0 then E:Emit(E.BLOCKED_LEADERS_CHANGED, {}) end
    return removed
end

function B:List(query)
    EnsureBound()
    local q = type(query) == "string" and query:match("^%s*(.-)%s*$"):lower() or ""
    local out = {}
    for _, entry in pairs(self == K and keywords or store) do
        if q == "" or entry.key:lower():find(q, 1, true) then
            out[#out + 1] = {
                key = entry.key, name = entry.name, classFile = entry.classFile, blockedAt = entry.blockedAt,
            }
        end
    end
    table.sort(out, function(left, right)
        if left.blockedAt ~= right.blockedAt then return left.blockedAt > right.blockedAt end
        return left.key:lower() < right.key:lower()
    end)
    return out
end

K.List = B.List
