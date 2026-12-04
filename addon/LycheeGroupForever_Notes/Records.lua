local _, private = ...
local A = _G.LycheeGroupForever
local Store = private.Store
local Records = {}
private.Records = Records

local db, store

function Records.Initialize()
    local saved = _G.LycheeGroupForeverNotesDB
    if saved == nil then saved = { schemaVersion = 1, records = {} } end
    if type(saved) ~= "table" or saved.schemaVersion ~= 1 then return false, "badStorage" end
    local loaded = Store.New(A.Platform.Identity, saved.records)
    if not loaded then return false, "badStorage" end
    db, store = saved, loaded
    db.records = store.records
    _G.LycheeGroupForeverNotesDB = db
    A:SetSetting("notesHasRecords", store:HasRecords())
    return true
end

local function Publish(changed)
    if not next(changed) then return end
    db.records = store.records
    local hasRecords = store:HasRecords()
    if A:GetSetting("notesHasRecords") ~= hasRecords then A:SetSetting("notesHasRecords", hasRecords) end
    A.Events:Emit("notes:changed", changed)
end

function Records.Find(name, surname)
    return store:Find(name, surname)
end

function Records.FindSummary(name, surname)
    return store:FindSummary(name, surname)
end

function Records.FindByGUID(guid)
    return store:FindByGUID(guid)
end

function Records.List(options)
    return store:List(options)
end

function Records.Save(name, changes)
    local record, changed = store:Save(name, changes, time())
    if not record then return nil, changed end
    Publish(changed)
    return record
end

function Records.Remove(name)
    local changed = store:Remove(name)
    Publish(changed)
    return next(changed) ~= nil
end

function Records.Export()
    if not store then return nil, "exportFailed" end
    return store:Export()
end

function Records.Import(text, mode)
    local changed, err = store:Import(text, mode)
    if not changed then return nil, err end
    Publish(changed)
    return changed
end
