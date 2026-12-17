local _, private = ...
local A = _G.LycheeGroupForever
local Group, Notes, Roster = { isSandbox = true }, { isSandbox = true }, {}
Group.__index, Notes.__index, Roster.__index = Group, Notes, Roster
private.Sandbox = Group

local function L(en, zh)
    return A:GetLocale() == "enUS" and en or zh
end
private.L = L

local function Remove(items, field, key)
    for i, item in ipairs(items) do
        if item[field] == key then return table.remove(items, i) end
    end
end

local function Catalog(g)
    g.categories = { { id = 2, name = L("Dungeons", "地下城") }, { id = 114, name = L("Raids", "团队副本") } }
    g.activities, g.groups, g.byID = { [2] = {}, [114] = {} }, { [2] = {}, [114] = {} }, {}
    local function Add(id, name, map, level, size)
        local cat = size > 5 and 114 or 2
        local act = { id = id, name = name, shortName = name, categoryID = cat, mapID = map, minLevel = level,
            maxLevel = 60, maxNumPlayers = size, groupKey = id, areaKey = id }
        g.byID[id] = act
        table.insert(g.activities[cat], act)
        table.insert(g.groups[cat], { key = id, name = name, activity = act, variants = { act }, children = {} })
    end
    Add(901, L("Stratholme", "斯坦索姆"), 329, 55, 5)
    Add(902, L("Scholomance", "通灵学院"), 289, 55, 5)
    Add(903, L("Blackrock Depths", "黑石深渊"), 230, 48, 5)
    Add(904, L("Dire Maul", "厄运之槌"), 429, 55, 5)
    Add(905, L("Zul'Farrak", "祖尔法拉克"), 209, 42, 5)
    Add(906, L("Zul'Gurub", "祖尔格拉布"), 309, 60, 20)
    Add(907, L("Molten Core", "熔火之心"), 409, 60, 40)
    g.presets, g.favorites = {}, {}
    for i, id in ipairs({ 901, 902 }) do
        local label = g.byID[id].name .. (i == 1 and L(" · Full clear", " · 任务全通") or L(" · Guild", " · 公会带新"))
        g.presets[i] = { id = i, label = label, categoryID = 2, activityIDs = { id }, roles = { dps = true }, mode = "recruit" }
        g.favorites[i] = { key = label, label = label, category = 2, activityID = id, selectedActivities = { [id] = true }, selectedGroups = {} }
    end
end

local function Players()
    return {
        { "WARRIOR", L("Aiden Vale", "苏野 星河"), "TANK", L("Knows the timed gate route. Waits for mana.", "防战熟悉限时路线，开怪前会等治疗回蓝。") },
        { "PALADIN", L("Bram Iron", "执剑 沧海"), "HEALER", L("Calls dispels on Hakkar. Guild raid on Friday.", "哈卡会指挥驱散，周五晚有公会团。") },
        { "PRIEST", L("Nora Wind", "清风 拂柳"), "HEALER", L("Holy priest, helped finish the key chain.", "神牧，陪我做完了通灵学院钥匙任务。") },
        { "MAGE", L("Toren Ash", "霜叶 寒江"), "DAMAGER", L("Keeps moon sheeped until the last pull.", "冰法控月亮很稳，尾王前记得补水。") },
        { "HUNTER", L("Sera Dusk", "暮雪 青衫"), "DAMAGER", L("Can kite the guards past the bridge.", "会把卫兵风筝到桥后，宝宝全程被动。") },
        { "DRUID", L("Elara Moon", "月影 灵歌"), "TANK", L("Feral with healing gear. Can cover either spot.", "熊德随身带治疗装，可切奶补位。") },
        { "ROGUE", L("Kael Shade", "惊鸿 影刃"), "DAMAGER" },
        { "SHAMAN", L("Gale Storm", "寒潮 逐风"), "HEALER" },
        { "WARLOCK", L("Dax Ember", "赤焰 狂澜"), "DAMAGER" },
        { "MAGE", L("Lyra Frost", "星落 霜语"), "DAMAGER" },
        { "DRUID", L("Mira Reed", "雾凇 青芦"), "TANK" },
    }
end

local function Member(p)
    return { class = p[1], classFile = p[1], name = p[2], nameKey = p[2], assignedRole = p[3], level = 60,
        noteType = p[4] and "note", noteReason = p[4] }
end

local function Results(g)
    local function Add(index, activity, comment, members, flags)
        local p, act = g.players[index], g.byID[activity]
        local id = #g.results + 1
        local row = flags or {}
        row.id, row.rev, row.partyGUID = id, 1, "Preview-Party-" .. id
        row.leaderName, row.leaderKey, row.leaderClass, row.leaderRole = p[2], p[2], p[1], p[3]
        row.leaderLevel, row.noteType, row.noteReason = row.level or 60, p[4] and "note", p[4]
        row.activity, row.activityID, row.categoryID, row.mapID = act, activity, act.categoryID, act.mapID
        row.activityIDs, row.activities, row.activitiesComplete = row.activityIDs or { activity }, {}, true
        local names = {}
        for i, key in ipairs(row.activityIDs) do row.activities[i], names[i] = g.byID[key], g.byID[key].name end
        row.fullActivityName = table.concat(names, " / ")
        row.activityName = act.name .. (#names > 1 and " +" .. (#names - 1) or "")
        row.name, row.comment, row.age = comment, comment, 18 * id
        row.maxNumPlayers, row.numMembers = act.maxNumPlayers, members
        row.isSolo, row.isLychee = members == 1, row.isLychee == true
        row.rosterMembers = {}
        local counts = row.rosterCounts or { TANK = 0, HEALER = 0, DAMAGER = 0 }
        if not row.rosterCounts then
            for i = 1, members do
                local m = Member(g.players[i == 1 and index or row.party[i - 1]])
                if i == 1 then
                    m.level, m.isLeader, m.isSolo = row.leaderLevel, not row.isSolo, row.isSolo
                    m.isGuildMate, m.isBNetFriend, m.isFriend = row.isGuildMate, row.isBNetFriend, row.isFriend
                end
                row.rosterMembers[i] = m
                counts[m.assignedRole] = counts[m.assignedRole] + 1
            end
            counts.TANK_REMAINING, counts.HEALER_REMAINING, counts.DAMAGER_REMAINING = 1 - counts.TANK, 1 - counts.HEALER, 3 - counts.DAMAGER
        end
        row.memberCounts = counts
        g.results[id] = row
        return row
    end
    Add(1, 901, L("Timed Baron run, then a full clear for quests and keys. Need healer and caster, summons ready at the side gate.",
        "限时救公主接男爵全通，顺路做爱与家庭和钥匙任务，来一位治疗和远程输出，侧门集合可以拉人"), 3,
        { isLychee = true, isBNetFriend = true, numBNetFriends = 1, party = { 7, 10 } })
    Add(2, 906, L("Guild clear at 20:00, mounts open roll. Need two ranged and a healer for Hakkar. Bring consumables and join voice.",
        "今晚八点公会团全通，龙虎坐骑全团自由投点，哈卡还缺两名远程和一名治疗，请带好药剂并提前进语音听指挥。"), 17,
        { isLychee = true, isGuildMate = true, numGuildMates = 6, rosterCounts = { TANK = 2, HEALER = 3, DAMAGER = 12, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2 } })
    Add(3, 902, L("Key ready, looking for a tank", "有钥匙，来坦克"), 2, { party = { 5 }, isLychee = true, isFriend = true })
    Add(4, 903, L("Arena and emperor", "竞技场加皇帝"), 3, { party = { 1, 5 }, isLychee = true })
    Add(5, 904, L("Tribute run", "完美贡品队"), 3, { party = { 6, 7 }, isLychee = true })
    Add(11, 902, L("Guild quest circuit", "公会任务连刷"), 2, { party = { 7 }, isGuildMate = true, numGuildMates = 2, activityIDs = { 902, 901, 903, 904 } })
    Add(7, 907, L("Fresh run, bring fire resistance", "全新进度，带火抗装"), 31,
        { rosterCounts = { TANK = 3, HEALER = 8, DAMAGER = 20, TANK_REMAINING = 1, HEALER_REMAINING = 2, DAMAGER_REMAINING = 6 } })
    Add(10, 901, L("Our evening run", "晚间固定队"), 2, { party = { 1 }, hasSelf = true, isLychee = true })
    Add(9, 904, L("One healer, then go", "来奶就开"), 4, { party = { 1, 4, 7 } })
    Add(8, 905, L("Stairs and mallet quests", "百人斩加锤子任务"), 2, { party = { 7 }, level = 48 })
    local names = {
        L("Elara Moon", "月影 灵歌"), L("Bram Dawn", "执剑 晓光"), L("Gale Mist", "寒潮 云雾"),
        L("Aiden Ash", "苏野 灰烬"), L("Nora Pine", "清风 松林"), L("Toren Snow", "霜叶 白雪"),
        L("Sera Hawk", "暮雪 猎鹰"), L("Kael Dagger", "惊鸿 锋刃"), L("Dax Night", "赤焰 夜幕"),
    }
    for i, index in ipairs({ 6, 2, 8, 1, 3, 4, 5, 7, 9 }) do
        local p = g.players[index]
        local row = Add(index, 901, i == 1 and L("Feral or resto, both sets enchanted. Happy to help with quests and stay for multiple runs.",
            "熊猫双修也能切奶，两套装备满附魔，熟悉全部路线，可以陪做任务，能连刷到晚上十一点。")
            or L("Ready at the stone, can stay for two runs", "集合石等组，可连刷两趟"), 1,
            { inviteEligible = i % 2 == 1, isFriend = i == 2, isGuildMate = i == 3, isBNetFriend = i == 1,
              numBNetFriends = i == 1 and 1 or 0, activityIDs = i == 1 and { 901, 902, 903, 904, 905 } or nil })
        local member = row.rosterMembers[1]
        row.leaderName, row.leaderKey = names[i], names[i]
        member.name, member.nameKey = names[i], names[i]
        if i > 1 then
            row.noteType, row.noteReason, member.noteType, member.noteReason = nil, nil, nil, nil
        end
        row.LEADER_ROLE_TANK = p[3] == "TANK" or p[1] == "PALADIN"
        row.LEADER_ROLE_HEALER = p[3] == "HEALER" or p[1] == "DRUID"
        row.LEADER_ROLE_DAMAGER = p[3] == "DAMAGER" or p[1] == "DRUID" or p[1] == "SHAMAN"
    end
end

function Group:Attach() end
function Group:Detach() end
function Group:Subscribe(callback)
    self.subscribers[callback] = true
    return function() self.subscribers[callback] = nil end
end
function Group:Emit(event, changed)
    for callback in pairs(self.subscribers) do callback(event, changed) end
end

function Group:GetCategories() return self.categories end
function Group:GetCategory(id) return self.categories[tonumber(id or self.category) == 114 and 2 or 1] end
function Group:GetActivity(id) return self.byID[id] end
function Group:GetActivities(id) return self.activities[tonumber(id or self.category)] end
function Group:GetActivityGroups(id) return self.groups[tonumber(id or self.category)] end
function Group:GetFavorites() return self.favorites end
function Group:RemoveFavorite(key) return Remove(self.favorites, "key", key) ~= nil end
function Group:GetCreationPresets() return self.presets end
function Group:SaveCreationPreset(data)
    self.serial = self.serial + 1
    data.id = self.serial
    table.insert(self.presets, data)
    self:Emit("presets")
    return true, data.id
end
function Group:RemoveCreationPreset(id)
    if not Remove(self.presets, "id", id) then return false end
    self:Emit("presets")
    return true
end

local function Selected(act, f)
    return f.selectedActivities[act.id] or f.selectedGroups[act.groupKey]
end
Group.FilterSort = { ActivitySelected = Selected }

local remaining = { TANK = "TANK_REMAINING", HEALER = "HEALER_REMAINING", DAMAGER = "DAMAGER_REMAINING" }
local flags = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local advertised = { TANK = "LEADER_ROLE_TANK", HEALER = "LEADER_ROLE_HEALER", DAMAGER = "LEADER_ROLE_DAMAGER" }
local function Matches(row, f)
    if row.isSolo ~= (f.intent == "solo") or f.lycheeOnly and not row.isLychee then return false end
    if f.friendsOnly and not (row.isFriend or row.isBNetFriend) or f.guildOnly and not row.isGuildMate then return false end
    if f.minLevel and row.leaderLevel < f.minLevel or f.maxLevel and row.leaderLevel > f.maxLevel then return false end
    if row.isSolo then
        if next(f.soloRole) then
            local match = false
            for role in pairs(f.soloRole) do if row[advertised[role]] then match = true end end
            if not match then return false end
        end
    else
        if f.minMembers and row.numMembers < f.minMembers or f.maxMembers and row.numMembers > f.maxMembers then return false end
        local requested, matched = 0, 0
        for role, key in pairs(flags) do
            if f[key] then
                requested = requested + 1
                if (row.memberCounts[remaining[role]] or 0) > 0 then matched = matched + 1 end
            end
        end
        if requested > 0 and (matched == 0 or f.rolesMode == "all" and matched < requested) then return false end
    end
    local included = not next(f.includedClasses) or f.includedClasses[row.leaderClass]
    for _, m in ipairs(row.rosterMembers) do
        if f.includedClasses[m.class] then included = true end
        if m.class == "MAGE" and (f.sameClass or f.sameClassRole and m.assignedRole == (f.sameClassRoleTarget or "DAMAGER")) then return false end
    end
    if not included then return false end
    if next(f.selectedActivities) or next(f.selectedGroups) then
        local any
        for _, act in ipairs(row.activities) do
            if Selected(act, f) then any = true elseif f.onlySelectedDungeons then return false end
        end
        if not any then return false end
    end
    if f.keyword == "" then return true end
    local text = f.searchMode == "leader" and row.leaderName or row.fullActivityName .. " " .. row.comment .. (row.isSolo and " " .. row.leaderName or "")
    return text:lower():find(f.keyword:lower(), 1, true) ~= nil
end

local columns = { activity = "activityName", leader = "leaderName", members = "numMembers", level = "leaderLevel", newest = "age", oldest = "age" }
function Group:SearchFromClick()
    local view, f = self.view, self.filters
    wipe(view.rows)
    wipe(view.byID)
    wipe(view.changedKeys)
    view.total, view.modeTotal = 0, 0
    for _, row in ipairs(self.results) do
        if not self.empty and row.categoryID == self.category then
            view.total = view.total + 1
            if row.isSolo == (f.intent == "solo") and (not f.lycheeOnly or row.isLychee) then
                view.modeTotal = view.modeTotal + 1
            end
            if Matches(row, f) then
                table.insert(view.rows, row)
                view.byID[row.id], view.changedKeys[row.id] = row, true
            end
        end
    end
    local field = columns[f.sort]
    if field then
        local desc = f.sort == "oldest" or f.sort ~= "newest" and ((f.sort == "level") ~= f.sortDescending)
        table.sort(view.rows, function(a, b)
            if a[field] == b[field] then return a.id < b.id end
            return (a[field] > b[field]) == desc
        end)
    end
    self:Emit("results", view.changedKeys)
    return true
end
function Group:GetFilters() return self.filters end
function Group:SetCategory(id)
    self.category = tonumber(id)
    self.filters.category = tostring(id)
    return self:SearchFromClick()
end
function Group:SetFilters(changes)
    for key, value in pairs(changes) do self.filters[key] = value end
    if changes.intent == nil and changes.lycheeOnly ~= nil then self.filters.intent = changes.lycheeOnly and "lychee" or "team" end
    local nextFilters = A.FindPreferences:NormalizeFilters(self.filters, self.category)
    for key, value in pairs(nextFilters) do self.filters[key] = value end
    return self:SearchFromClick()
end
function Group:GetSearchState() return "done", false end
function Group:GetSearchError() end
function Group:IsResultsSyncing() return false end
Group.SubmitPendingSearchFromClick = Group.SearchFromClick
function Group:GetResultsView() return self.view end
function Group:GetResult(id) return self.view.byID[id] end
function Group:GetResultDetails(id)
    local row = self:GetResult(id)
    if row then return { members = row.rosterMembers, counts = row.rosterCounts or row.memberCounts } end
end

local function Message(thread, direction, text)
    if #thread.messages == 10 then table.remove(thread.messages, 1) end
    thread.lastAt, thread.lastText, thread.lastDir = GetTime(), text, direction
    table.insert(thread.messages, { dir = direction, text = text, at = thread.lastAt })
    thread.messageCount = #thread.messages
    thread.status = direction == "in" and "unread" or "read"
end

function Group:TrackContact(id, guid, leader)
    local row = self.results[id]
    if not row or row.partyGUID ~= guid or row.leaderName ~= leader or row.hasSelf then return end
    local key = row.leaderKey
    if not self.contacts[key] then
        self.contacts[key] = { name = leader, key = key, classFile = row.leaderClass, resultID = id, partyGUID = guid,
            activityName = row.activityName, isSolo = row.isSolo, status = "read", messages = {} }
        table.insert(self.order, key)
    end
    return self.contacts[key]
end
function Group:GetContact(key) return self.contacts[key] end
function Group:GetContactsView(tab)
    local view = { keys = {}, byKey = {} }
    for _, key in ipairs(self.order) do
        local thread = self.contacts[key]
        local app = self.applications[thread.partyGUID]
        if not tab or tab == "all" or tab == "applications" and app or tab == "unread" and thread.status == "unread" then
            table.insert(view.keys, key)
            view.byKey[key] = { thread = thread, application = app }
        end
    end
    return view
end
function Group:GetContactCounts()
    return #self.order, #self:GetContactsView("unread").keys, self:GetActiveApplicationCount()
end
function Group:MarkAllContactsRead()
    for _, thread in pairs(self.contacts) do
        if thread.status == "unread" then thread.status = "read" end
    end
    self:Emit("whispers")
end
function Group:MarkContactRead(key)
    local thread = self.contacts[key]
    if not thread then return false end
    if thread.status == "unread" then thread.status = "read"; self:Emit("whispers") end
    return true
end
function Group:DismissContact(key)
    local thread = self.contacts[key]
    if not thread then return false end
    self.contacts[key], self.applications[thread.partyGUID] = nil, nil
    for i, value in ipairs(self.order) do if key == value then table.remove(self.order, i); break end end
    self:Emit("whispers")
    return true
end
function Group:ReplyContact(key, text)
    local thread = self.contacts[key]
    if not thread or not text:find("%S") then return false end
    Message(thread, "out", text)
    self:Emit("whispers")
    return true
end
function Group:WhisperResult(...) return self:TrackContact(...) ~= nil end
function Group:CanInviteResult(row) return row.isSolo and row.inviteEligible and not row.invited or false end
function Group:InviteResult(id, guid, name)
    local row = self.results[id]
    if not row or not self:CanInviteResult(row) or not self:TrackContact(id, guid, name) then return false end
    row.invited = true
    self:Emit("whispers")
    return true
end
function Group:ReportResult() return false end

function Group:ApplyToResult(id, guid, leader, roles, note)
    local row = self.results[id]
    if not row or not row.isLychee or not self:TrackContact(id, guid, leader) then return false end
    self.applications[guid] = setmetatable({ resultID = id, status = "applied", roles = roles, note = note }, { __index = row })
    self:Emit("applications")
    return true
end
function Group:CancelApplication(guid)
    if not self.applications[guid] then return false end
    self.applications[guid] = nil
    self:Emit("applications")
    return true
end
function Group:GetApplicationForGUID(guid) return self.applications[guid] end
function Group:GetApplications(active)
    local apps = {}
    for _, key in ipairs(self.order) do
        local app = self.applications[self.contacts[key].partyGUID]
        if app and (not active or app.status == "applied" or app.status == "invited") then table.insert(apps, app) end
    end
    return apps
end
function Group:GetActiveApplicationsView() return self:GetApplications(true) end
function Group:GetActiveApplicationCount() return #self:GetActiveApplicationsView() end
function Group:CanAcceptInvite(guid)
    local app = self.applications[guid]
    return app ~= nil and app.status == "invited"
end
function Group:DeclineApplicationInvite(guid)
    return self:CanAcceptInvite(guid) and self:CancelApplication(guid)
end
function Group:AcceptApplicationInvite(guid)
    return self:CanAcceptInvite(guid) and self:CancelApplication(guid)
end
local function Contacts(g)
    for _, id in ipairs({ 4, 3, 5, 9, 11 }) do
        local row = g.results[id]
        local thread = g:TrackContact(id, row.partyGUID, row.leaderName)
        if row.isLychee then
            g:ApplyToResult(id, row.partyGUID, row.leaderName, g.roles)
            g.applications[row.partyGUID].status = id == 4 and "invited" or id == 5 and "declined" or "applied"
        end
        if id == 4 then
            Message(thread, "out", L("Mage here. Need a portal afterwards?", "冰法，打完要开门吗？"))
            Message(thread, "in", L("Yes please! Invite sent, meet at the chain.", "要的，已发邀请，铁链集合。"))
            g.invitedKey = thread.key
        elseif id == 9 then
            Message(thread, "in", L("Can your friend heal? Last spot.", "你朋友能奶吗？最后一位了。"))
        elseif id == 11 then
            Message(thread, "out", L("Can you tank the live side?", "血色区能切熊扛吗？"))
        end
    end
end

function Roster:Acquire() end
function Roster:Release() end
function Roster:Get() return self.members end
function Roster:GetAuthority() return self.authority end

local function Party(g, mode)
    local grouped = mode == "draft_party" or mode == "draft_member"
    local leader = mode ~= "draft_member"
    local members = { Member(g.players[10]) }
    members[1].isSelf, members[1].isLeader = true, leader
    if grouped then
        members[2], members[3], members[4] = Member(g.players[1]), Member(g.players[3]), Member(g.players[7])
        members[2].isLeader, members[4].assignedRole = not leader, nil
    end
    g.roster = setmetatable({ members = members, authority = { isGrouped = grouped, isLeader = leader,
        isRaid = false, canManageRoles = grouped and leader } }, Roster)
    g.showPresets = mode == "draft_solo"
end

function Group:GetRoles() return self.roles end
Group.GetSavedRoles = Group.GetRoles
function Group:SetRoles(roles)
    self.roles = roles
    self:Emit("roles")
    return true
end
function Group:T(key)
    local labels = { lycheeRecruit = L("Lychee premade", "荔枝招募"), seeking = L("Looking for a group", "个人求组"),
        recruiting = L("Recruiting", "招募中"), invalidActivity = L("Invalid activity", "无效活动"),
        listingCapacity = L("Activity limit reached", "已达到活动上限") }
    return labels[key] or key
end
function Group:GetSandboxActivities() return { 901 } end
function Group:GetSandboxComment() return L("Full clear, need healer and tank. Summons ready.", "任务全通，缺坦克和治疗，门口可拉人。") end
function Group:CanManageListing()
    if self.roster.authority.isLeader then return true end
    return false, L("Only the party leader can list the group.", "只有队长可以发布招募。")
end
function Group:GetListing() return self.listing end
function Group:IsListingPending() return false end
function Group:ConsumeListingResult()
    local result = self.outcome
    self.outcome = nil
    return result
end
function Group:Publish(data)
    if not self:CanManageListing() then return false end
    local ids = data.activityIDs or self:GetSandboxActivities()
    local act = self:GetActivity(ids[1])
    if not act then return false, self:T("invalidActivity") end
    self.outcome = { kind = self.listing and "update" or "create" }
    self.listing = { mode = data.mode or "recruit", lycheeBeacon = data.mode ~= "self", activityIDs = ids,
        activityID = act.id, categoryID = act.categoryID, activityName = act.name, comment = data.comment or self:GetSandboxComment() }
    self:Emit("listing")
    return true
end
Group.Update = Group.Publish
function Group:RemoveListing()
    if not self:CanManageListing() then return false end
    self.listing, self.applicants, self.whispers = nil, {}, {}
    self:Emit("listing")
    return true
end

local function Inbox(g, mode)
    local applicants = mode == "active_applicants"
    local entries = applicants and g.applicants or g.whispers
    local texts = {
        L("60 holy priest, item level 64. Ready at the gate.", "60 神牧，装等64，已到门口。"),
        L("60 warrior, can tank or DPS. Have the key.", "60 战士，可坦可输出，有钥匙。"),
        L("60 mage DPS, can bring water.", "60 冰法输出，面包水管够。"),
        L("58 rogue DPS, need the quest book.", "58 盗贼输出，想拿任务书。"),
    }
    for i, index in ipairs({ 3, 1, 4, 7 }) do
        local entry = Member(g.players[index])
        entry.key, entry.level = entry.name, i == 4 and 58 or 60
        entry.roles = { healer = i == 1, tank = i == 2, dps = i > 1 }
        entry.role, entry.messages, entry.messageCount = entry.assignedRole, {}, 0
        entry.lastText = texts[i]
        if applicants then
            entry.note, entry.ilvl = texts[i], 65 - i
            entry.status = i == 3 and "invited" or "pending"
        else
            Message(entry, "in", texts[i])
            if i == 1 then Message(entry, "in", L("I can summon too.", "我也可以帮忙拉人。")) end
            if i > 2 then entry.status = i == 3 and "invited" or "read" end
            entry.unread = entry.status == "unread" and entry.messageCount or 0
        end
        entry.lastAt = GetTime() - i * 26
        entries[i] = entry
    end
end
function Group:GetApplicants() return self.applicants end
function Group:GetWhispers() return self.whispers end
function Group:GetWhisperCount()
    local unread, uninvited = 0, 0
    for _, item in ipairs(self.whispers) do
        if item.status == "unread" then unread = unread + 1 end
        if item.status ~= "invited" then uninvited = uninvited + 1 end
    end
    return #self.whispers, unread, uninvited
end
local function HasRole(entry, roles)
    if not roles or type(roles) == "table" and not next(roles) then return true end
    if type(roles) == "string" then return entry.roles[flags[roles]] end
    for role, enabled in pairs(roles) do if enabled and entry.roles[flags[role]] then return true end end
end
function Group:GetIncomingView(roles, uninvited)
    local view = { keys = {}, byKey = {}, total = 0, uninvited = 0 }
    if not self.listing or self.listing.mode == "self" then return view end
    for _, entries in ipairs({ self.applicants, self.whispers }) do
        for _, item in ipairs(entries) do
            local pending = item.status == "pending" or item.status == "read" or item.status == "unread"
            view.total = view.total + 1
            if pending then view.uninvited = view.uninvited + 1 end
            if (not uninvited or pending) and HasRole(item, roles) then
                table.insert(view.keys, item.key)
                local kind = entries == self.applicants and "applicant" or "thread"
                view.byKey[item.key] = setmetatable({ [kind] = item, canInvite = pending }, { __index = item })
            end
        end
    end
    return view
end
function Group:SetStatus(items, key, status)
    for _, item in ipairs(items) do
        if item.key == key then
            if status == "read" and item.status ~= "unread" then return false end
            item.status, item.unread = status, 0
            self:Emit(items == self.applicants and "applicants" or "whispers")
            return true
        end
    end
    return false
end
function Group:MarkWhispersRead(key) return self:SetStatus(self.whispers, key, "read") end
function Group:InviteWhisper(key) return self:SetStatus(self.whispers, key, "invited") end
function Group:InviteApplicant(key) return self:SetStatus(self.applicants, key, "invited") end
function Group:DeclineApplicant(key) return self:SetStatus(self.applicants, key, "declined") end
function Group:ReplyWhisper(key, text)
    local entry = self:GetIncomingView().byKey[key]
    if not entry or not text:find("%S") then return false end
    local item = entry.thread or entry.applicant
    local status = item.status
    Message(item, "out", text)
    if status ~= "unread" then item.status = status end
    item.unread = 0
    self:Emit("whispers")
    return true
end
function Group:DismissWhisper(key)
    if not Remove(self.whispers, "key", key) then return false end
    self:Emit("whispers")
    return true
end
function Group:ClearWhispers()
    wipe(self.whispers)
    self:Emit("whispers")
    return true
end
function Group:GetAutoWhisperSettings() return self.templates end
function Group:SetAutoWhisperSettings(values)
    self.templates = values
    return true
end
function Group:PreviewAutoWhisper(kind, context)
    local tokens = { ["活动"] = context.activityName, ["职责"] = L("DPS", "输出"), ["装等"] = "64", ["信息"] = L("60 mage", "60级法师"), ["等级职业"] = L("60 mage", "60 级 法师") }
    return (context.template:gsub("{(.-)}", tokens))
end

function Notes:T(key)
    return key == "empty" and L("No player notes yet", "还没有玩家记录") or L("No note", "无备注")
end
function Notes:Find(source)
    local raw = type(source) == "table" and (source.identity or source.nameKey or source.key or source.name) or source
    local key = A.Platform.Identity.CanonicalKey(raw)
    local record = key and self.records[key:lower()]
    return record, record and record.key or key
end
function Notes:FindSummary(source)
    local record, key = self:Find(source)
    return record and "note", record and record.note, key
end
function Notes:List(options)
    local query = (options and options.query or ""):lower()
    local out = {}
    for _, record in pairs(self.records) do
        if (record.key .. " " .. record.note):lower():find(query, 1, true) then table.insert(out, record) end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end
function Notes:Changed(key, record)
    for _, row in ipairs(self.group.results) do
        if row.leaderKey == key then
            row.noteType, row.noteReason, row.rev = record and "note", record and record.note, row.rev + 1
        end
        for _, m in ipairs(row.rosterMembers) do
            if m.nameKey == key then m.noteType, m.noteReason = record and "note", record and record.note end
        end
    end
    self.group:SearchFromClick()
end
function Notes:Save(source, changes)
    local record, key = self:Find(source)
    if not key then return nil, L("Enter a full name.", "请输入完整姓名。") end
    record = record or { key = key, createdAt = time(), rating = "none", note = "" }
    for field, value in pairs(changes) do record[field] = value end
    record.updatedAt = time()
    self.records[key:lower()] = record
    self:Changed(key, record)
    return record
end
function Notes:Remove(source)
    local record, key = self:Find(source)
    if not record then return false end
    self.records[key:lower()] = nil
    self:Changed(key)
    return true
end

local function Blocked(g)
    local view = { entries = {} }
    local real = A.BlockedLeaders
    function view:IsBlocked(key) return real:IsBlocked(key) end
    function view:GetSet() return real:GetSet() end
    for i = 7, 9 do
        local p = g.players[i]
        table.insert(view.entries, { key = p[2], name = p[2], classFile = p[1], blockedAt = time() - (i - 6) * 86400 })
    end
    function view:Count() return #self.entries end
    function view:List(query)
        local out = {}
        for _, entry in ipairs(self.entries) do
            if entry.name:lower():find((query or ""):lower(), 1, true) then table.insert(out, entry) end
        end
        return out
    end
    return view
end

function Group:New(state)
    state = state or {}
    local g = setmetatable({
        category = 2, serial = 2, players = Players(), subscribers = {}, results = {},
        filters = A.FindPreferences:NormalizeFilters({ intent = state.intent }, 2),
        view = { rows = {}, byID = {}, changedKeys = {} }, empty = state.emptyResults,
        roles = { dps = true }, applications = {}, contacts = {}, order = {}, applicants = {}, whispers = {},
        templates = {
            findOn = true, findTpl = L("Any room for {职责} in {活动}? {等级职业}.", "{活动}还缺{职责}吗？{等级职业}。"),
            soloOn = true, soloTpl = L("Can you join {活动}?", "{活动}现在能来吗？"),
            recAskOn = true, recAskTpl = L("What role and item level?", "请问什么职责和装等？"),
            recFullOn = false, recFullTpl = L("Full now, thanks!", "人满了，下次一起！"),
            selfReplyOn = true, selfReplyTpl = L("Ready, {等级职业}, ilvl {装等}.", "在的，{等级职业}，装等{装等}。"),
        },
    }, Group)
    g.filters.keyword = ""
    Catalog(g)
    Results(g)
    Party(g, state.create)
    if not state.emptyContacts then Contacts(g) end
    if state.create and state.create:find("^active_") then
        g:Publish({ mode = "recruit" })
        g.outcome = nil
        if state.create ~= "active_empty" then Inbox(g, state.create) end
    end
    g.notes = setmetatable({ group = g, records = {} }, Notes)
    if not state.emptyNotes then
        for i = 1, 6 do
            local p = g.players[i]
            g.notes.records[p[2]:lower()] = { key = p[2], classFile = p[1], rating = "none", note = p[4],
                createdAt = time() - i * 86400, updatedAt = time() - i * 3600 }
        end
    end
    if state.section == "blockedLeaders" then g.blocked = Blocked(g) end
    g:SetCategory(2)
    return g
end
