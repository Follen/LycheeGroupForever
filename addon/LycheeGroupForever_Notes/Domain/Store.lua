local _, private = ...
local Store = {}
Store.__index = Store
private.Store = Store

local allowedRatings = { none = true, recommended = true, blocked = true }
local optionalFields = { "guid", "classFile", "specID" }
local editableFields = { "note", "tags" }
local valueFields = { "key", "guid", "classFile", "specID", "note", "createdAt", "updatedAt" }

local function Integer(value, minimum)
    return type(value) == "number" and value >= minimum and value <= 9007199254740991 and value % 1 == 0
end

local function PlainTable(value)
    return type(value) == "table" and getmetatable(value) == nil
end

local function CopyTags(tags)
    if not PlainTable(tags) then return end
    local copied, count, size = {}, 0, #tags
    for index, value in pairs(tags) do
        if not Integer(index, 1) or index > size or type(value) ~= "string" or value == "" then return end
        copied[index], count = value, count + 1
    end
    if count == size then return copied end
end

local function Copy(record)
    if not record then return end
    local copy = {}
    for key, value in pairs(record) do copy[key] = value end
    copy.tags = CopyTags(record.tags)
    return copy
end

local function Equal(a, b)
    if not a or not b then return a == b end
    for _, field in ipairs(valueFields) do
        if a[field] ~= b[field] then return false end
    end
    if #a.tags ~= #b.tags then return false end
    for index, tag in ipairs(a.tags) do
        if b.tags[index] ~= tag then return false end
    end
    return true
end

local function Normalize(identity, name, data)
    local key = identity.CanonicalKey(name)
    if not key then return nil, "badIdentity" end
    local firstName, surname = identity.SplitParts(key)
    local guid, classFile, specID = data.guid, data.classFile, data.specID
    local rating, note, tags = data.rating, data.note, CopyTags(data.tags)
    if (guid ~= nil and (type(guid) ~= "string" or guid == "" or guid:find("[%s%c|]")))
        or (classFile ~= nil and (type(classFile) ~= "string" or not classFile:find("^[A-Z]+$")))
        or (specID ~= nil and not Integer(specID, 1))
        or (rating ~= nil and (type(rating) ~= "string" or not allowedRatings[rating]))
        or type(note) ~= "string" or not tags
        or not Integer(data.createdAt, 0) or not Integer(data.updatedAt, data.createdAt) then
        return nil, "invalidRecord"
    end
    return {
        key = key, displayName = key, firstName = firstName, surname = surname,
        guid = guid, classFile = classFile, specID = specID, rating = "none", note = note, tags = tags,
        createdAt = data.createdAt, updatedAt = data.updatedAt,
    }
end

local function Index(store, record)
    local key = record.key
    local text = { key, record.note }
    for _, tag in ipairs(record.tags) do text[#text + 1] = tag end
    store.records[key] = record
    store.byName[key:lower()] = key
    if record.guid then store.byGUID[record.guid] = key end
    store.search[key] = table.concat(text, "\0"):lower()
end

local function Unindex(store, record)
    local key = record.key
    store.records[key], store.byName[key:lower()], store.search[key] = nil, nil, nil
    if record.guid then store.byGUID[record.guid] = nil end
end

function Store.New(identity, saved)
    local store = setmetatable({
        identity = identity, records = {}, byName = {}, byGUID = {}, search = {},
    }, Store)
    if saved == nil then return store end
    if not PlainTable(saved) then return nil, "invalidRecord" end
    for key, data in pairs(saved) do
        if type(key) ~= "string" or not PlainTable(data) then return nil, "invalidRecord" end
        local record, err = Normalize(identity, key, data)
        if not record then return nil, err end
        if record.key ~= key or store.byName[key:lower()] then return nil, "invalidRecord" end
        if record.guid and store.byGUID[record.guid] then return nil, "duplicateGUID" end
        Index(store, record)
    end
    return store
end

function Store:HasRecords()
    return next(self.records) ~= nil
end

function Store:Find(name, surname)
    local key = self.identity.CanonicalKey(name, surname)
    key = key and self.byName[key:lower()]
    return Copy(self.records[key]), key
end

function Store:FindSummary(name, surname)
    local key = self.identity.CanonicalKey(name, surname)
    key = key and self.byName[key:lower()]
    local record = key and self.records[key]
    if not record then return nil, nil, key end
    return "note", record.note:match("[^\r\n]+"), key
end

function Store:FindByGUID(guid)
    local key = type(guid) == "string" and self.byGUID[guid] or nil
    return Copy(self.records[key]), key
end

function Store:Save(name, changes, now)
    local key = self.identity.CanonicalKey(name)
    if not key then return nil, "badIdentity" end
    if not PlainTable(changes) or not Integer(now, 0) then return nil, "invalidRecord" end
    key = self.byName[key:lower()] or key
    local current = self.records[key]
    local data = current and Copy(current) or { rating = "none", note = "", tags = {}, createdAt = now, updatedAt = now }
    for _, field in ipairs(optionalFields) do
        if changes[field] ~= nil then data[field] = changes[field] end
        if data[field] == false then data[field] = nil end
    end
    if data.classFile == "" then data.classFile = nil end
    for _, field in ipairs(editableFields) do
        if changes[field] ~= nil then data[field] = changes[field] end
    end
    local record, err = Normalize(self.identity, key, data)
    if not record then return nil, err end
    local guidKey = record.guid and self.byGUID[record.guid]
    if guidKey and guidKey ~= key then return nil, "duplicateGUID" end
    if Equal(current, record) then return Copy(current), {} end
    record.updatedAt = math.max(record.updatedAt, now)
    if current then Unindex(self, current) end
    Index(self, record)
    return Copy(record), { [key] = true }
end

function Store:Remove(name)
    local key = self.identity.CanonicalKey(name)
    key = key and self.byName[key:lower()]
    if not key then return {} end
    Unindex(self, self.records[key])
    return { [key] = true }
end

function Store:List(options)
    options = options or {}
    local query = type(options.query) == "string" and options.query:match("^%s*(.-)%s*$"):lower() or ""
    local matches = {}
    for key in pairs(self.records) do
        if query == "" or self.search[key]:find(query, 1, true) then
            matches[#matches + 1] = key
        end
    end
    table.sort(matches, function(left, right)
        local a, b = self.records[left], self.records[right]
        if options.sort ~= "name" and a.updatedAt ~= b.updatedAt then
            if options.descending == false then return a.updatedAt < b.updatedAt end
            return a.updatedAt > b.updatedAt
        end
        if options.sort == "name" and options.descending then return left:lower() > right:lower() end
        return left:lower() < right:lower()
    end)
    for index, key in ipairs(matches) do matches[index] = Copy(self.records[key]) end
    return matches
end
