local addonName, private = ...
local A = _G.LycheeGroupForever
local Sandbox = {}
Sandbox.__index = Sandbox
private.Sandbox = Sandbox

local demoClass, demoRole = "MAGE", "DAMAGER"
local noMembers = {}

local function CopyTable(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do out[k] = CopyTable(v) end
    return out
end

local function DefaultFilters(cat)
    return {
        category = tostring(cat or 2),
        minLevel = false, maxLevel = false, minMembers = false, maxMembers = false,
        onlySelectedDungeons = false, lycheeOnly = false, intent = "team", soloRole = {},
        friendsOnly = false, guildOnly = false,
        tank = false, healer = false, dps = false, rolesMode = "any",
        bloodlust = false, sameClass = false, sameClassRole = false, sameClassRoleTarget = false, sameSpec = false,
        includedClasses = {},
        sort = "default", sortDescending = false,
        searchMode = "activity", keyword = "",
        selectedActivities = {}, selectedGroups = {},
    }
end

local function BuildFallbackCatalog(zh)
    local act1 = { id = 9901, groupKey = 9901, areaKey = 9901, categoryID = 2, name = zh and "斯坦索姆（主门）" or "Stratholme (Main)", shortName = zh and "斯坦索姆" or "Strat", maxNumPlayers = 5, minLevel = 55, maxLevel = 60, mapID = 329 }
    local act2 = { id = 9902, groupKey = 9902, areaKey = 9902, categoryID = 2, name = zh and "黑石塔上层" or "Upper Blackrock Spire", shortName = zh and "黑石塔上层" or "UBRS", maxNumPlayers = 10, minLevel = 55, maxLevel = 60, mapID = 229 }
    local act3 = { id = 9903, groupKey = 9903, areaKey = 9903, categoryID = 2, name = zh and "黑石深渊" or "Blackrock Depths", shortName = zh and "黑石深渊" or "BRD", maxNumPlayers = 5, minLevel = 48, maxLevel = 60, mapID = 230 }
    local act4 = { id = 9904, groupKey = 9904, areaKey = 9904, categoryID = 2, name = zh and "祖尔法拉克" or "Zul'Farrak", shortName = zh and "祖尔法拉克" or "ZF", maxNumPlayers = 5, minLevel = 42, maxLevel = 50, mapID = 209 }
    local acts = { act1, act2, act3, act4 }
    local byID = {}
    local groups = {}
    for index, act in ipairs(acts) do
        byID[act.id] = act
        groups[index] = { key = act.groupKey, name = act.name, activity = act, variants = { act }, children = {} }
    end
    local categories = {
        { id = 2, name = zh and "地下城" or "Dungeons", autoChooseActivity = false },
        { id = 114, name = zh and "团队副本" or "Raids", autoChooseActivity = false },
    }
    return categories, acts, byID, groups
end

local function PickRealActivities(realGroup)
    if not realGroup or not realGroup.GetActivities then return end
    local acts = realGroup:GetActivities(2)
    if type(acts) ~= "table" or #acts == 0 then return end
    local picked5, picked10 = {}, nil
    for _, act in ipairs(acts) do
        if act and act.id and act.name then
            if (act.maxNumPlayers or 5) > 5 and not picked10 then
                picked10 = act
            elseif (act.maxNumPlayers or 5) <= 5 and #picked5 < 3 then
                picked5[#picked5 + 1] = act
            end
        end
        if #picked5 >= 3 and picked10 then break end
    end
    if #picked5 >= 1 then
        return picked5[1], picked10 or picked5[1], picked5[2] or picked5[1], picked5[3] or picked5[1]
    end
end

function Sandbox:New(realGroup, onAction)
    local zh = A:GetLocale() ~= "enUS"
    local fbCats, fbActs, fbByID, fbGroups = BuildFallbackCatalog(zh)
    local a1, a2, a3, a4 = PickRealActivities(realGroup)
    if not a1 then a1, a2, a3, a4 = fbActs[1], fbActs[2], fbActs[3], fbActs[4] end

    local realCats = realGroup and realGroup.GetCategories and realGroup:GetCategories()
    local useRealCatalog = type(realCats) == "table" and #realCats > 0 and realGroup.GetActivity ~= nil
    local raidCap = math.max(10, a2.maxNumPlayers or 10)

    local demoRows = {
        {
            id = 90001, rev = 1, categoryID = 2,
            activityID = a1.id, activityIDs = { a1.id }, activities = { a1 }, activity = a1,
            activitiesComplete = true, activityName = a1.shortName or a1.name, fullActivityName = a1.name,
            mapID = a1.mapID, maxNumPlayers = 5,
            leaderName = zh and "苏野 六十" or "Aiden Vale", leaderKey = zh and "苏野 六十" or "Aiden Vale",
            leaderClass = "WARRIOR", leaderLevel = 60, partyGUID = "Guide-Party-1",
            numMembers = 3, age = 95,
            comment = zh and "效率全通来奶和法系，荔枝队一键进组" or "Fast full clear LF healer & caster, 1-click Lychee",
            numBNetFriends = 1, numCharFriends = 0, numGuildMates = 0,
            isFriend = false, isGuildMate = false, isLychee = true,
            noteType = "neutral", noteReason = zh and "靠谱防战，路线清晰" or "Reliable tank, clean pulls",
            isDelisted = false, hasSelf = false,
            rosterMembers = {
                { name = zh and "苏野 六十" or "Aiden Vale", nameKey = zh and "苏野 六十" or "Aiden Vale", class = "WARRIOR", level = 60, assignedRole = "TANK", isLeader = true, isBNetFriend = true, noteType = "neutral", noteReason = zh and "靠谱防战，路线清晰" or "Reliable tank, clean pulls" },
                { name = zh and "星落 霜语" or "Lyra Frost", nameKey = "lyra frost", class = "MAGE", level = 60, assignedRole = "DAMAGER", isLeader = false },
                { name = zh and "惊鸿 影刃" or "Kael Shade", nameKey = "kael shade", class = "ROGUE", level = 60, assignedRole = "DAMAGER", isLeader = false },
            },
            memberCounts = { TANK = 1, TANK_REMAINING = 0, HEALER = 0, HEALER_REMAINING = 1, DAMAGER = 2, DAMAGER_REMAINING = 1 },
        },
        {
            id = 90002, rev = 1, categoryID = 2,
            activityID = a2.id, activityIDs = { a2.id }, activities = { a2 }, activity = a2,
            activitiesComplete = true, activityName = a2.shortName or a2.name, fullActivityName = a2.name,
            mapID = a2.mapID, maxNumPlayers = raidCap,
            leaderName = zh and "执剑天涯 沧海" or "Bram Iron", leaderKey = zh and "执剑天涯 沧海" or "Bram Iron",
            leaderClass = "PALADIN", leaderLevel = 60, partyGUID = "Guide-Party-2",
            numMembers = 8, age = 210,
            comment = zh and "公会团全通开荒，点击成员数可切总人数" or "Guild run, click member counts to toggle total",
            numBNetFriends = 0, numCharFriends = 0, numGuildMates = 2,
            isFriend = false, isGuildMate = true, isLychee = false,
            blocked = false, isDelisted = false, hasSelf = false,
            rosterCounts = { TANK = 2, TANK_REMAINING = 0, HEALER = 2, HEALER_REMAINING = 1, DAMAGER = 4, DAMAGER_REMAINING = 1 },
            memberCounts = { TANK = 2, TANK_REMAINING = 0, HEALER = 2, HEALER_REMAINING = 1, DAMAGER = 4, DAMAGER_REMAINING = 1 },
        },
        {
            id = 90003, rev = 1, categoryID = 2,
            activityID = a3.id, activityIDs = { a3.id }, activities = { a3 }, activity = a3,
            activitiesComplete = true, activityName = a3.shortName or a3.name, fullActivityName = a3.name,
            mapID = a3.mapID, maxNumPlayers = 5,
            leaderName = zh and "清风 拂柳" or "Nora Wind", leaderKey = zh and "清风 拂柳" or "Nora Wind",
            leaderClass = "PRIEST", leaderLevel = 58, partyGUID = "Guide-Party-3",
            numMembers = 2, age = 48,
            comment = zh and "任务全通队 来T和DPS 轻松不压力" or "Quest full run LF Tank & DPS, chill",
            numBNetFriends = 0, numCharFriends = 1, numGuildMates = 0,
            isFriend = true, isGuildMate = false, isLychee = true,
            blocked = false, isDelisted = false, hasSelf = false,
            rosterMembers = {
                { name = zh and "清风 拂柳" or "Nora Wind", nameKey = zh and "清风 拂柳" or "Nora Wind", class = "PRIEST", assignedRole = "HEALER", isLeader = true },
                { name = zh and "赤焰 狂澜" or "Dax Ember", nameKey = "dax ember", class = "HUNTER", assignedRole = "DAMAGER", isLeader = false },
            },
            memberCounts = { TANK = 0, TANK_REMAINING = 1, HEALER = 1, HEALER_REMAINING = 0, DAMAGER = 1, DAMAGER_REMAINING = 2 },
        },
        {
            id = 90004, rev = 1, categoryID = 2,
            activityID = a4.id, activityIDs = { a4.id }, activities = { a4 }, activity = a4,
            activitiesComplete = true, activityName = a4.shortName or a4.name, fullActivityName = a4.name,
            mapID = a4.mapID, maxNumPlayers = 5,
            leaderName = zh and "霜叶 寒江" or "Toren Ash", leaderKey = zh and "霜叶 寒江" or "Toren Ash",
            leaderClass = "MAGE", leaderLevel = 46, partyGUID = "Guide-Party-4",
            numMembers = 4, age = 420,
            comment = zh and "AA 升级队来最后一坑治疗" or "AoE leveling group LF last healer",
            numBNetFriends = 0, numCharFriends = 0, numGuildMates = 0,
            isFriend = false, isGuildMate = false, isLychee = false,
            blocked = false, isDelisted = false, hasSelf = false,
            rosterMembers = {
                { name = zh and "霜叶 寒江" or "Toren Ash", nameKey = zh and "霜叶 寒江" or "Toren Ash", class = "MAGE", assignedRole = "DAMAGER", isLeader = true },
                { name = zh and "暮雪 青衫" or "Vira Snow", nameKey = "vira snow", class = "MAGE", assignedRole = "DAMAGER", isLeader = false },
                { name = zh and "石盾 铁卫" or "Orin Stone", nameKey = "orin stone", class = "WARRIOR", assignedRole = "TANK", isLeader = false },
                { name = zh and "暗影 游侠" or "Sera Dusk", nameKey = "sera dusk", class = "WARLOCK", assignedRole = "DAMAGER", isLeader = false },
            },
            memberCounts = { TANK = 1, TANK_REMAINING = 0, HEALER = 0, HEALER_REMAINING = 1, DAMAGER = 3, DAMAGER_REMAINING = 0 },
        },
    }

    local demoApplicants = {
        {
            key = "guide-app-1",
            name = zh and "月影 灵歌" or "Elara Moon",
            classFile = "PRIEST", level = 60, ilvl = 64,
            roles = { healer = true },
            note = zh and "神牧满附魔，随时可进组" or "Holy priest ready to go",
            status = "pending",
        },
        {
            key = "guide-app-2",
            name = zh and "炎龙 破军" or "Garrick Flame",
            classFile = "WARRIOR", level = 60, ilvl = 66,
            roles = { tank = true, dps = true },
            note = zh and "双修防狂战，熟悉全路线" or "Tank/DPS warrior, know all routes",
            status = "pending",
        },
    }

    local self = setmetatable({
        isGuideSandbox = true,
        realGroup = realGroup,
        FilterSort = realGroup and realGroup.FilterSort or nil,
        onAction = onAction,
        zh = zh,
        useRealCatalog = useRealCatalog,
        fbCats = fbCats, fbActs = fbActs, fbByID = fbByID, fbGroups = fbGroups,
        defaultActivity = a1,
        demoRows = demoRows,
        demoApplicants = demoApplicants,
        subscribers = {},
        category = 2,
        filters = DefaultFilters(2),
        roles = { tank = false, healer = false, dps = true },
        applications = {}, contacts = {},
        listing = nil,
        sandboxAutoApply = false,
        sandboxAutoAccept = false,
        sandboxApplyNote = "",
        presets = {
            { id = "guide-preset-1", name = (a1.shortName or a1.name) .. (zh and " · 效率队" or " · Fast"), categoryID = 2, activityIDs = { a1.id }, roles = { dps = true } },
        },
        view = { rows = {}, byID = {}, changedKeys = {}, total = #demoRows },
    }, Sandbox)
    self:RebuildView()
    return self
end

function Sandbox:Emit(kind, payload)
    for token, cb in pairs(self.subscribers) do
        if type(cb) == "function" then cb(kind, payload) end
    end
end

function Sandbox:NotifyAction(action, detail)
    if self.onAction then self.onAction(action, detail) end
end

function Sandbox:T(key, ...)
    if self.realGroup and self.realGroup.T then return self.realGroup:T(key, ...) end
    return tostring(key)
end

function Sandbox:Attach() end
function Sandbox:Detach() end

function Sandbox:Subscribe(callback)
    local token = {}
    self.subscribers[token] = callback
    return function() self.subscribers[token] = nil end
end

function Sandbox:GetCategories()
    if self.useRealCatalog then return self.realGroup:GetCategories() end
    return self.fbCats
end

function Sandbox:GetCategory(key)
    if self.useRealCatalog then return self.realGroup:GetCategory(key) end
    for _, cat in ipairs(self.fbCats) do if cat.id == tonumber(key) then return cat end end
    return self.fbCats[1]
end

function Sandbox:GetActivity(id)
    if self.useRealCatalog then
        local act = self.realGroup:GetActivity(id)
        if act then return act end
    end
    return self.fbByID[id] or self.defaultActivity
end

function Sandbox:GetActivities(key)
    if self.useRealCatalog then
        local list = self.realGroup:GetActivities(key)
        if list and #list > 0 then return list end
    end
    return self.fbActs
end

function Sandbox:GetActivityGroups(key)
    if self.useRealCatalog then
        local groups = self.realGroup:GetActivityGroups(key)
        if groups and #groups > 0 then return groups end
    end
    return self.fbGroups
end

function Sandbox:GetFilters()
    return self.filters
end

function Sandbox:SetCategory(category)
    self.category = tonumber(category) or 2
    self.filters.category = tostring(self.category)
    self:RebuildView()
    self:Emit("results", self.view.changedKeys)
    self:NotifyAction("category", self.category)
    return true
end

function Sandbox:SetFilters(changes)
    if type(changes) ~= "table" then return false end
    for k, v in pairs(changes) do
        if k ~= "category" then self.filters[k] = v end
    end
    if changes.intent then self.filters.lycheeOnly = changes.intent == "lychee"
    elseif changes.lycheeOnly ~= nil then self.filters.intent = changes.lycheeOnly and "lychee" or "team" end
    self:RebuildView()
    self:Emit("results", self.view.changedKeys)
    if changes.lycheeOnly ~= nil or changes.intent then
        self:NotifyAction("lycheeOnly", self.filters.lycheeOnly)
    elseif changes.tank ~= nil or changes.healer ~= nil or changes.dps ~= nil then
        self:NotifyAction("roleFilter", changes)
    else
        self:NotifyAction("filters", changes)
    end
    return true
end

function Sandbox:RebuildView()
    local rows, byID, changed = {}, {}, {}
    local f = self.filters
    local kw = type(f.keyword) == "string" and f.keyword:lower() or ""
    local classes = type(f.includedClasses) == "table" and f.includedClasses
    local needsClass = classes and next(classes) ~= nil
    for _, row in ipairs(self.demoRows) do
        local keep = true
        if f.intent == "solo" and (row.numMembers ~= 1 or row.isLychee) then keep = false end
        if f.lycheeOnly and not row.isLychee then keep = false end
        if keep and f.friendsOnly and not (row.isFriend or (row.numBNetFriends or 0) > 0) then keep = false end
        if keep and f.guildOnly and not row.isGuildMate then keep = false end
        if keep and f.minLevel and (row.leaderLevel or 0) < f.minLevel then keep = false end
        if keep and f.maxLevel and (row.leaderLevel or 0) > f.maxLevel then keep = false end
        if keep and f.minMembers and row.numMembers < f.minMembers then keep = false end
        if keep and f.maxMembers and row.numMembers > f.maxMembers then keep = false end
        if keep and (f.sameClassRole or needsClass) then
            local hasClass = needsClass and classes[row.leaderClass] == true
            for _, member in ipairs(row.rosterMembers or noMembers) do
                if f.sameClassRole and member.class == demoClass and member.assignedRole == (f.sameClassRoleTarget or demoRole) then
                    keep = false
                    break
                end
                if needsClass and classes[member.class] == true then hasClass = true end
            end
            if needsClass and not hasClass then keep = false end
        end
        if keep and (f.tank or f.healer or f.dps) then
            local mc = row.memberCounts
            local req, hit = 0, 0
            if f.tank then req = req + 1; if mc and (mc.TANK_REMAINING or 0) > 0 then hit = hit + 1 end end
            if f.healer then req = req + 1; if mc and (mc.HEALER_REMAINING or 0) > 0 then hit = hit + 1 end end
            if f.dps then req = req + 1; if mc and (mc.DAMAGER_REMAINING or 0) > 0 then hit = hit + 1 end end
            if (f.rolesMode == "all" and hit < req) or (f.rolesMode ~= "all" and hit == 0) then keep = false end
        end
        if keep and kw ~= "" then
            local hay = f.searchMode == "leader" and (row.leaderName or "") or ((row.activityName or "") .. " " .. (row.comment or ""))
            if not hay:lower():find(kw, 1, true) then keep = false end
        end
        if keep then
            rows[#rows + 1] = row
            byID[row.id] = row
            changed[row.id] = true
        end
    end
    self.view.rows, self.view.byID, self.view.changedKeys, self.view.total = rows, byID, changed, #self.demoRows
end

function Sandbox:GetSearchState() return "done", false end
function Sandbox:GetSearchError() return nil end
function Sandbox:SubmitPendingSearchFromClick() return self:SearchFromClick() end

function Sandbox:SearchFromClick()
    self:RebuildView()
    self:Emit("results", self.view.changedKeys)
    self:NotifyAction("search")
    return true
end

function Sandbox:GetResultsView() return self.view end
function Sandbox:GetResult(id) return self.view.byID[id] end

function Sandbox:GetResultDetails(id)
    local row = self.view.byID[id]
    if not row then return end
    return {
        members = CopyTable(row.rosterMembers or {}),
        counts = CopyTable(row.rosterCounts or row.memberCounts),
    }
end

function Sandbox:WhisperResult()
    return true
end

function Sandbox:CanInviteResult()
    return false
end

function Sandbox:InviteResult()
    return false
end

function Sandbox:ApplyToResult(id, guid, leader)
    local row = self.view.byID[id]
    local thread = self:TrackContact(id, guid, leader)
    self.applications[guid] = {
        leaderKey = thread.key,
        partyGUID = guid,
        resultID = id,
        categoryID = row and row.categoryID or self.category,
        activityID = row and row.activityID,
        mapID = row and row.mapID,
        leaderName = leader or (row and row.leaderName) or "",
        leaderClass = row and row.leaderClass,
        activityName = row and row.activityName or "",
        comment = row and row.comment or "",
        maxNumPlayers = row and row.maxNumPlayers or 5,
        numMembers = row and row.numMembers or 1,
        status = "applied",
    }
    self:Emit("applications")
    self:NotifyAction("apply", id)
    return true
end

function Sandbox:CancelApplication(guid)
    self.applications[guid] = nil
    self:Emit("applications")
    self:NotifyAction("cancelApp", guid)
    return true
end

function Sandbox:GetApplications()
    local out = {}
    for _, app in pairs(self.applications) do out[#out + 1] = app end
    return out
end

function Sandbox:GetApplicationForGUID(guid)
    return self.applications[guid]
end

function Sandbox:GetActiveApplicationCount()
    local n = 0
    for _ in pairs(self.applications) do n = n + 1 end
    return n
end

function Sandbox:GetRoles() return self.roles end
function Sandbox:GetSavedRoles() return self.roles end
function Sandbox:SetRoles(r)
    if type(r) == "table" then
        self.roles = CopyTable(r)
        self:Emit("roles")
    end
    return true
end

function Sandbox:GetSandboxActivities() return { self.defaultActivity.id } end
function Sandbox:GetSandboxComment()
    return self.zh and "效率全通来T奶，荔枝队可直接申请（演示）" or "Fast clear LF Tank/Healer, 1-click Lychee (Demo)"
end

function Sandbox:GetListing() return self.listing end
function Sandbox:CanManageListing() return true end
function Sandbox:IsListingPending() return false end
function Sandbox:ConsumeListingResult() return nil end

function Sandbox:Publish(data)
    local ids = {}
    if data and type(data.activityIDs) == "table" then
        for _, id in ipairs(data.activityIDs) do ids[#ids + 1] = id end
    end
    if #ids == 0 then ids[1] = self.defaultActivity.id end
    local act = self:GetActivity(ids[1])
    local names = {}
    for _, id in ipairs(ids) do
        local entry = self:GetActivity(id)
        if entry and entry.name then names[#names + 1] = entry.name end
    end
    self.listing = {
        mode = data and data.mode or "recruit", lycheeBeacon = not data or data.mode ~= "self",
        activityID = act.id,
        activityIDs = ids,
        categoryID = act.categoryID or 2,
        activityName = #names > 0 and table.concat(names, " · ") or act.name,
        comment = self:GetSandboxComment(),
    }
    for _, app in ipairs(self.demoApplicants) do app.status, app.messages, app.lastText, app.lastAt = "pending", nil, nil, nil end
    self:Emit("listing")
    self:Emit("applicants")
    self:NotifyAction("publish")
    return true
end

function Sandbox:Update(data) return self:Publish(data) end

function Sandbox:RemoveListing()
    self.listing = nil
    self:Emit("listing")
    return true
end

function Sandbox:GetApplicants()
    return self.listing and self.demoApplicants or {}
end

function Sandbox:GetWhispers() return {} end
function Sandbox:GetWhisperCount() return 0, 0, 0 end
function Sandbox:MarkWhispersRead() return false end
function Sandbox:InviteWhisper() return false end
function Sandbox:ReplyWhisper(key, text)
    if not self.listing or self.listing.mode == "self" or not text:find("%S") then return false end
    for _, app in ipairs(self.demoApplicants) do
        if app.key == key then
            app.messages = app.messages or {}
            if #app.messages >= 10 then table.remove(app.messages, 1) end
            app.messages[#app.messages + 1] = { dir = "out", text = text }
            app.lastText, app.lastAt = text, GetTime()
            self:Emit("whispers")
            return true
        end
    end
    return false
end
function Sandbox:DismissWhisper() return false end
function Sandbox:ClearWhispers() return false end

function Sandbox:InviteApplicant(key)
    for _, app in ipairs(self.demoApplicants) do
        if app.key == key then app.status = "invited" end
    end
    self:Emit("applicants")
    self:NotifyAction("invite", key)
    return true
end

function Sandbox:DeclineApplicant(key)
    for index, app in ipairs(self.demoApplicants) do
        if app.key == key then table.remove(self.demoApplicants, index); break end
    end
    self:Emit("applicants")
    return true
end

function Sandbox:GetCreationPresets() return self.presets end
function Sandbox:SaveCreationPreset() return true end
function Sandbox:RemoveCreationPreset() return true end

local function NormalizeKey(player)
    local identity = A.Platform and A.Platform.Identity
    if identity and identity.CanonicalKey then
        local data = type(player) == "table" and player or nil
        local raw = data and (data.identity or data.nameKey or data.key or data.displayName or data.name) or player
        local key = identity.CanonicalKey(raw)
        if key then return key end
    end
    local text = type(player) == "table" and (player.nameKey or player.key or player.displayName or player.name) or player
    if type(text) ~= "string" then return nil end
    text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return text ~= "" and text or nil
end

local SandboxNotes = {}
SandboxNotes.__index = SandboxNotes

function Sandbox:GetNotesSandbox()
    if self.notesSandbox then return self.notesSandbox end
    local zh = self.zh
    local now = time and time() or 1700000000
    local records = {}
    local firstKey = NormalizeKey(zh and "苏野 六十" or "Aiden Vale")
    local secondKey = NormalizeKey(zh and "寒霜 断魂" or "Vex Frost")
    records[firstKey] = {
        key = firstKey,
        classFile = "WARRIOR",
        rating = "none",
        note = zh and "靠谱防战，路线清晰" or "Reliable tank, clean pulls",
        createdAt = now - 86400,
        updatedAt = now - 3600,
    }
    records[secondKey] = {
        key = secondKey,
        classFile = "ROGUE",
        rating = "none",
        note = zh and "半路跳车不打招呼" or "Left mid-run without saying anything",
        createdAt = now - 172800,
        updatedAt = now - 7200,
    }
    self.notesSandbox = setmetatable({
        isGuideSandbox = true,
        group = self,
        zh = zh,
        records = records,
    }, SandboxNotes)
    return self.notesSandbox
end

function SandboxNotes:T(key)
    if key == "empty" then return self.zh and "还没有玩家记录" or "No player notes yet" end
    if key == "noNote" then return self.zh and "无备注" or "No note" end
    return tostring(key)
end

function SandboxNotes:Find(player)
    local key = NormalizeKey(player)
    if not key then return nil, nil end
    local rec = self.records[key]
    if rec then return rec, key end
    local lower = key:lower()
    for k, v in pairs(self.records) do
        if k:lower() == lower then return v, k end
    end
    return nil, key
end

function SandboxNotes:FindSummary(player)
    local rec, key = self:Find(player)
    if not rec then return nil, nil, key end
    local summary = type(rec.note) == "string" and rec.note:match("[^\r\n]+") or nil
    return "note", summary, key
end

function SandboxNotes:List(opts)
    local query = opts and type(opts.query) == "string" and opts.query:lower() or ""
    local out = {}
    for _, rec in pairs(self.records) do
        local keep = true
        if query ~= "" then
            local hay = ((rec.key or "") .. " " .. (rec.note or "")):lower()
            if not hay:find(query, 1, true) then keep = false end
        end
        if keep then out[#out + 1] = rec end
    end
    table.sort(out, function(a, b) return (a.key or "") < (b.key or "") end)
    return out
end

function SandboxNotes:SyncRowMarks(key, record)
    local lower = key and key:lower()
    local changed = false
    for _, row in ipairs(self.group.demoRows) do
        local rKey = row.leaderKey and row.leaderKey:lower()
        local rName = row.leaderName and row.leaderName:lower()
        if lower and (rKey == lower or rName == lower) then
            if record then
                row.noteType = "neutral"
                row.noteReason = record.note or ""
            else
                row.noteType = nil
                row.noteReason = nil
            end
            changed = true
        end
    end
    if changed then
        self.group:RebuildView()
        self.group:Emit("results", self.group.view.changedKeys)
    end
end

function SandboxNotes:Save(source, changes)
    local existing, key = self:Find(source)
    if not key then return nil, self.zh and "请输入玩家的名字和姓氏。" or "Enter first name and surname." end
    local now = time and time() or 1700000000
    local rec = existing or { key = key, createdAt = now }
    if changes then
        if changes.note ~= nil then rec.note = changes.note end
        if changes.classFile ~= nil then rec.classFile = changes.classFile end
        if changes.specID ~= nil then rec.specID = changes.specID end
    end
    if not rec.classFile and type(source) == "table" then
        rec.classFile = source.classFile or source.class
    end
    rec.rating = "none"
    rec.updatedAt = now
    self.records[rec.key] = rec
    self:SyncRowMarks(rec.key, rec)
    if A.Events then A.Events:Emit("notes:changed", { [rec.key] = true }) end
    self.group:NotifyAction("noteSaved", rec.key)
    return rec
end

function SandboxNotes:Remove(key)
    local existing, resolved = self:Find(key)
    if not existing then return false end
    self.records[resolved] = nil
    self:SyncRowMarks(resolved, nil)
    if A.Events then A.Events:Emit("notes:changed", { [resolved] = true }) end
    return true
end

function Sandbox:TrackContact(id, guid, leader)
    local key = leader or self.view.byID[id].leaderName
    self.contacts[key] = self.contacts[key] or { key = key, name = key, partyGUID = guid, messages = {}, status = "read" }
    return self.contacts[key]
end

function Sandbox:GetContact(key) return self.contacts[key] end
function Sandbox:GetContactCounts()
    local total, unread = 0, 0
    for _, thread in pairs(self.contacts) do
        total = total + 1
        if thread.status == "unread" then unread = unread + 1 end
    end
    return total, unread, self:GetActiveApplicationCount()
end

function Sandbox:GetContactsView(tab)
    local view = { keys = {}, byKey = {} }
    for key, thread in pairs(self.contacts) do
        local app = self.applications[thread.partyGUID]
        if tab == "all" or not tab or tab == "applications" and app or tab == "unread" and thread.status == "unread" then
            view.keys[#view.keys + 1] = key
            view.byKey[key] = { thread = thread, application = app }
        end
    end
    return view
end

function Sandbox:MarkContactRead(key)
    if self.contacts[key] then self.contacts[key].status = "read"; self:Emit("whispers") end
end

function Sandbox:DismissContact(key)
    self.contacts[key] = nil
    self:Emit("whispers")
end

function Sandbox:ReplyContact(key, text)
    local thread = self.contacts[key]
    if not thread then return false end
    if #thread.messages >= 10 then table.remove(thread.messages, 1) end
    thread.messages[#thread.messages + 1] = { dir = "out", text = text }
    self:Emit("whispers")
    return true
end

function Sandbox:CanAcceptInvite(guid)
    return self.applications[guid] and self.applications[guid].status == "invited" or false
end

function Sandbox:AcceptApplicationInvite(guid)
    if not self:CanAcceptInvite(guid) then return false end
    return self:CancelApplication(guid)
end

function Sandbox:ReportResult() return false end

function Sandbox:GetActiveApplicationsView() return self:GetApplications() end

function Sandbox:GetIncomingView(role, uninvited)
    local view = { keys = {}, byKey = {}, total = 0, uninvited = 0 }
    local flags = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
    if self.listing and self.listing.mode ~= "self" then
        for _, app in ipairs(self.demoApplicants) do
            view.total = view.total + 1
            if app.status == "pending" then view.uninvited = view.uninvited + 1 end
            local roleOk = true
            if type(role) == "table" then
                if next(role) ~= nil then
                    roleOk = false
                    for token, enabled in pairs(role) do
                        if enabled and flags[token] and app.roles[flags[token]] then roleOk = true; break end
                    end
                end
            elseif flags[role] then
                roleOk = app.roles[flags[role]] == true
            end
            if roleOk and (not uninvited or app.status == "pending") then
                view.keys[#view.keys + 1] = app.key
                view.byKey[app.key] = setmetatable({ applicant = app, messages = app.messages or {}, messageCount = app.messages and #app.messages or 0,
                    lastAt = app.lastAt or GetTime(), lastText = app.lastText or app.note, lastDir = app.lastText and "out" }, { __index = app })
            end
        end
    end
    return view
end

function Sandbox:GetAutoWhisperSettings()
    if not self.whisperSettings then self.whisperSettings = A:GetSetting("autoWhisper") end
    return self.whisperSettings
end

function Sandbox:SetAutoWhisperSettings(values)
    self.whisperSettings = values
    return true
end

function Sandbox:PreviewAutoWhisper(kind, context)
    if self.realGroup then return self.realGroup:PreviewAutoWhisper(kind, context) end
    return context.template
end
