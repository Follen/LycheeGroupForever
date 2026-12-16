local _, G = ...
local W = { MAX_THREADS = 40, MAX_SENDERS = 40, MAX_MESSAGES = 10, MAX_TEXT_BYTES = 255 }
G.WhisperInbox = W

local pureDamage = { MAGE = true, ROGUE = true, HUNTER = true, WARLOCK = true }
local cues = {
    { "TANK", "防战", "防戰", "熊", "防骑", "防騎", "坦克", "mt", "ft", "tank", "prot", "bear" },
    { "HEALER", "治疗", "治療", "奶", "神牧", "戒律", "恢复", "恢復", "神骑", "神騎", "heal", "healer", "resto", "holy" },
    { "DAMAGER", "输出", "輸出", "dps", "暗牧", "狂暴", "武器", "惩戒", "懲戒", "冰法", "火法", "奥法", "奧法",
        "毁灭", "毀滅", "痛苦", "敏锐", "敏銳", "战斗", "戰鬥", "刺杀", "刺殺", "野德", "猫德", "貓德", "元素", "增强", "增強" },
}

function W.ParseHints(text, classFile)
    local lower = text:lower()
    local number = lower:match("%f[%a]lvl?%.?%s*(%d+)%f[%D]")
        or lower:match("(%d+)%s*级") or lower:match("(%d+)%s*級")
    if not number then
        for start, digits, after in lower:gmatch("()(%d+)()") do
            if #digits == 2 and tonumber(digits) >= 10 and tonumber(digits) <= 60
                and (start == 1 or lower:sub(start - 1, start - 1):match("%s"))
                and (after > #lower or lower:sub(after, after):match("[%s\128-\255]")) then
                number = digits
                break
            end
        end
    end
    local level = tonumber(number)
    if level and (level < 1 or level > 60) then level = nil end
    for _, group in ipairs(cues) do
        for i = 2, #group do
            local cue = group[i]
            if cue:byte() > 127 and lower:find(cue, 1, true)
                or cue:byte() < 128 and lower:find("%f[%a]" .. cue .. "%f[%A]") then
                return level, group[1]
            end
        end
    end
    return level, pureDamage[classFile] and "DAMAGER" or nil
end

function W.NewState()
    return { listingActive = false, canManage = false, byKey = {}, order = {}, unreadCount = 0, threadPool = {}, messagePool = {} }
end

local function ForgetPosition(order, key)
    for i = 1, #order do
        if order[i] == key then table.remove(order, i); return end
    end
end

local function SetStatus(state, entry, status)
    if not entry or entry.status == status then return false end
    if entry.status == "unread" then state.unreadCount = state.unreadCount - 1 end
    if status == "unread" then state.unreadCount = state.unreadCount + 1 end
    entry.status = status
    return true
end

local function Append(state, entry, dir, text, now)
    if #text > W.MAX_TEXT_BYTES then
        local after = W.MAX_TEXT_BYTES + 1
        while text:byte(after) >= 128 and text:byte(after) < 192 do after = after - 1 end
        text = text:sub(1, after - 1)
    end
    local messages = entry.messages
    local message = #messages == W.MAX_MESSAGES and table.remove(messages, 1) or table.remove(state.messagePool) or {}
    message.dir, message.text, message.at = dir, text, now
    messages[#messages + 1] = message
    entry.lastDir, entry.lastText, entry.lastAt = dir, text, now
    entry.messageCount = entry.messageCount + 1
    ForgetPosition(state.order, entry.key)
    table.insert(state.order, 1, entry.key)
end

function W.RemoveSender(state, key)
    local entry = state.byKey[key]
    if not entry then return false end
    if entry.status == "unread" then state.unreadCount = state.unreadCount - 1 end
    local messages = entry.messages
    for i = #messages, 1, -1 do
        local message = messages[i]
        message.text = nil
        state.messagePool[#state.messagePool + 1], messages[i] = message, nil
    end
    for field in pairs(entry) do entry[field] = nil end
    entry.messages = messages
    state.threadPool[#state.threadPool + 1] = entry
    state.byKey[key] = nil
    ForgetPosition(state.order, key)
    return true
end

function W.Clear(state)
    if #state.order == 0 then return false end
    while #state.order > 0 do W.RemoveSender(state, state.order[#state.order]) end
    return true
end

function W.SetListingState(state, active, canManage)
    canManage = active and canManage or false
    local changed = state.listingActive ~= active or state.canManage ~= canManage
    state.listingActive, state.canManage = active, canManage
    if not canManage then return W.Clear(state) or changed end
    return changed
end

function W.Track(state, key, name, target, protected)
    local entry = state.byKey[key]
    if entry then return entry end
    if #state.order == W.MAX_THREADS then
        for i = #state.order, 1, -1 do
            local victim = state.order[i]
            if not protected or not protected(victim) then W.RemoveSender(state, victim); break end
        end
        if #state.order == W.MAX_THREADS then return end
    end
    entry = table.remove(state.threadPool) or { messages = {} }
    entry.key, entry.name, entry.whisperTarget = key, name, target
    entry.messageCount, entry.status = 0, "read"
    state.byKey[key] = entry
    table.insert(state.order, 1, key)
    return entry
end

function W.ReceiveIncoming(state, incoming, now)
    if not state.canManage or not state.listingActive then return false end
    local entry = W.Track(state, incoming.key, incoming.name, incoming.whisperTarget)
    entry.guid = incoming.guid or entry.guid
    entry.classFile = incoming.classFile or entry.classFile
    Append(state, entry, "in", incoming.text, now)
    local level, role = W.ParseHints(entry.lastText, entry.classFile)
    entry.ilvl = tonumber(entry.lastText:match("装等%s*(%d+)") or entry.lastText:lower():match("ilvl%s*(%d+)") or entry.lastText:match("(%d+)%s*装等")) or entry.ilvl
    entry.level, entry.role = level or entry.level, role or entry.role
    if entry.status ~= "invited" and entry.status ~= "joined" then SetStatus(state, entry, "unread") end
    return true
end

function W.MarkRead(state, key)
    local entry = state.byKey[key]
    return entry ~= nil and entry.status == "unread" and SetStatus(state, entry, "read")
end

function W.MarkAllRead(state)
    if state.unreadCount == 0 then return false end
    for _, key in ipairs(state.order) do W.MarkRead(state, key) end
    return true
end

function W.RecordOutgoing(state, key, text, now)
    local entry = state.byKey[key]
    if not entry then return false end
    Append(state, entry, "out", text, now)
    W.MarkRead(state, key)
    return true
end

function W.MarkInvited(state, key)
    local entry = state.byKey[key]
    return entry ~= nil and entry.status ~= "joined" and SetStatus(state, entry, "invited")
end

function W.SyncRoster(state, memberKeys)
    local changed = false
    for key in pairs(memberKeys) do
        if SetStatus(state, state.byKey[key], "joined") then changed = true end
    end
    return changed
end

local function Uninvited(entry)
    return entry.status == "unread" or entry.status == "read"
end

function W.GetEntries(state, filterMode)
    local result = {}
    for _, key in ipairs(state.order) do
        local entry = state.byKey[key]
        if filterMode ~= "uninvited" or Uninvited(entry) then result[#result + 1] = entry end
    end
    return result
end

function W.GetCounts(state)
    local uninvited = 0
    for _, entry in pairs(state.byKey) do
        if Uninvited(entry) then uninvited = uninvited + 1 end
    end
    return #state.order, state.unreadCount, uninvited
end
