local addonName, private = ...
local A = _G.LycheeGroupForever
local E, P = A.Events, A.Platform
local C, I = P.Compat, P.Identity
local Records, Reminder, PlayerInfo, Text = private.Records, private.RosterReminder, private.PlayerInfo, private.Text
local N = {}

local function Key(player, surname)
    player = C.CleanValue(player)
    if type(player) == "table" then
        player = C.CleanValue(player.identity) or (C.CleanValue(player.firstName) ~= nil and player)
            or C.CleanValue(player.nameKey) or C.CleanValue(player.key) or C.CleanValue(player.displayName)
            or C.CleanValue(player.name)
    end
    return I.CanonicalKey(player, surname)
end

local function GUID(player)
    player = C.CleanValue(player)
    if type(player) == "table" then return C.CleanValue(player.guid) end
end

function N:T(key, ...)
    return Text(key, ...)
end

function N:Find(player, surname)
    local record, key = Records.FindByGUID(GUID(player))
    if record then return record, key end
    return Records.Find(Key(player, surname))
end

function N:FindSummary(player, surname)
    return Records.FindSummary(Key(player, surname))
end

function N:FindByGUID(guid)
    return Records.FindByGUID(C.CleanValue(guid))
end

function N:List(options)
    return Records.List(options)
end

function N:GetPlayerInfo(unit)
    return PlayerInfo.ForUnit(unit)
end

function N:Save(player, changes)
    local key = Key(player)
    changes = C.CleanValue(changes)
    if not key then return nil, Text("badIdentity") end
    if type(changes) ~= "table" then return nil, Text("invalidRecord") end
    local details = {}
    for _, field in ipairs({ "guid", "classFile", "specID", "rating", "note", "tags" }) do
        details[field] = C.CleanValue(changes[field])
    end
    if details.guid == nil then details.guid = GUID(player) end
    if type(player) == "table" and (details.guid == nil or details.classFile == nil or details.specID == nil) then
        local info = PlayerInfo.ForUnit(C.CleanValue(player.unit), key)
        if info and (not details.guid or details.guid == info.guid) then
            for _, field in ipairs({ "guid", "classFile", "specID" }) do
                if details[field] == nil then details[field] = info[field] end
            end
        end
    end
    local record, err = Records.Save(key, details)
    if not record then return nil, Text(err) end
    return record
end

function N:Remove(player)
    local _, key = self:Find(player)
    return key ~= nil and Records.Remove(key)
end

function N:Export()
    local text, err = Records.Export()
    if not text then return nil, Text(err) end
    return text
end

function N:Import(text, mode)
    local changed, err = Records.Import(text, mode)
    if not changed then return nil, Text(err) end
    return changed
end

function N:OnPartyInviteRequest(...)
    return Reminder.OnPartyInviteRequest(...)
end

local function Decorate(player)
    if not A:GetSetting("notesEnabled") then return end
    local record, key = N:Find(player)
    key = key or Key(player)
    if not key then return end
    local decoration = {}
    if record and A:GetSetting("noteMarks") then
        if record.rating ~= "none" then decoration.badge = { id = record.rating, label = Text(record.rating) } end
        decoration.summary = record.note:match("[^\r\n]+")
    end
    decoration.action = {
        id = "notes:quickEdit", label = Text(record and "edit" or "add"),
        run = function() return A:Open("notes", { playerKey = key, mode = "edit" }) end,
    }
    return decoration
end

function N:Initialize()
    if self.initialized then return true end
    local ok, err = Records.Initialize()
    if not ok then return false, Text(err) end
    A.Registry:RegisterService("notes", self)
    A.Registry:RegisterPlayerDecorator({ id = "notes", order = 10, decorate = Decorate })
    E:On(E.CONFIGURATION_CHANGED, function(changes)
        if changes["settings.notesEnabled"] or changes["settings.notesHasRecords"] or changes["settings.reminders"] then
            Reminder.Sync()
        end
    end, self)
    self.initialized = true
    Reminder.Sync()
    return true
end

if A.Loader:GetState("notes") == "loading" then
    A.Loader:MarkReady("notes", N)
else
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(self, _, name)
        if name ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")
        self:SetScript("OnEvent", nil)
        local ok, err = N:Initialize()
        if ok then A.Loader:MarkReady("notes", N) else A:Print(err) end
    end)
    frame:RegisterEvent("ADDON_LOADED")
end
