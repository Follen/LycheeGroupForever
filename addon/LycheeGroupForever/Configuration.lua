local A = _G.LycheeGroupForever
local C = { definitions = {}, schema = 1 }
A.Configuration = C

local roots
local globals = { account = "LycheeGroupForeverDB", character = "LycheeGroupForeverPrefsDB" }

local function PlainTable(value)
    return type(value) == "table" and not getmetatable(value)
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, child in pairs(value) do result[key] = Copy(child) end
    return result
end

local function Serializable(value, seen)
    local kind = type(value)
    if kind == "boolean" or kind == "string" then return true end
    if kind == "number" then return value > -math.huge and value < math.huge end
    if not PlainTable(value) or seen[value] then return false end
    seen[value] = true
    for key, child in pairs(value) do
        if (type(key) ~= "string" and type(key) ~= "number") or not Serializable(child, seen) then
            seen[value] = nil
            return false
        end
    end
    seen[value] = nil
    return true
end

local function Equal(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for key, value in pairs(left) do if not Equal(value, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end

local function Valid(definition, value)
    if not Serializable(value, {}) then return false end
    local kind, allowed = type(value), definition.type or type(definition.default)
    if type(allowed) == "table" then
        local matched = false
        for _, option in ipairs(allowed) do if kind == option then matched = true; break end end
        if not matched then return false end
    elseif kind ~= allowed then
        return false
    end
    if kind == "number" and ((definition.min and value < definition.min)
        or (definition.max and value > definition.max) or (definition.integer and value % 1 ~= 0)) then
        return false
    end
    if definition.enum then
        local matched = false
        for _, option in ipairs(definition.enum) do if value == option then matched = true; break end end
        if not matched then return false end
    end
    return not definition.validate or definition.validate(value) == true
end

local function Definition(path)
    return C.definitions[path]
end

function C:RegisterDefinitions(definitions)
    for path, definition in pairs(definitions) do
        if type(path) ~= "string" or self.definitions[path] or not PlainTable(definition)
            or (definition.storage and definition.storage ~= "account" and definition.storage ~= "character")
            or not Valid(definition, definition.default)
            or (definition.sessionDefault ~= nil and not Valid(definition, definition.sessionDefault)) then
            return false, A:T("invalidSetting", tostring(path))
        end
    end
    for path, definition in pairs(definitions) do self.definitions[path] = Copy(definition) end
    return true
end

function C:Bind()
    if roots then return end
    roots = { session = {} }
    for storage, global in pairs(globals) do
        local saved = _G[global]
        roots[storage] = PlainTable(saved) and saved or {}
    end
end

local function Persist(storage)
    local root = roots[storage]
    local global = globals[storage]
    if root.schema ~= C.schema then root.schema = C.schema end
    if _G[global] ~= root then _G[global] = root end
    return root
end

function C:GetAccountData()
    self:Bind()
    return Persist("account")
end

local function Store(definition, options)
    return options and options.storage or definition.storage or "account"
end

local function Stored(storage)
    local root = roots and roots[storage]
    local settings = root and root.settings
    if PlainTable(settings) then return settings end
end

local function Default(definition, storage)
    if storage == "session" and definition.sessionDefault ~= nil then return definition.sessionDefault end
    return definition.default
end

local function Effective(definition, path, storage)
    local settings = Stored(storage)
    local value = settings and settings[path]
    if value ~= nil and Valid(definition, value) then return value end
    return Default(definition, storage)
end

function C:Get(path, options)
    local definition = Definition(path)
    if definition then return Copy(Effective(definition, path, Store(definition, options))) end
end

local function Write(changes, options, reset)
    local staged, effective = {}, {}
    for path, value in pairs(changes) do
        local definition = Definition(path)
        if not definition then return false, A:T("unknownSetting", tostring(path)) end
        local storage = Store(definition, options)
        if storage ~= "session" and storage ~= (definition.storage or "account") then
            return false, A:T("invalidSetting", path)
        end
        if not reset and not Valid(definition, value) then return false, A:T("invalidSetting", path) end
        local default, target = Default(definition, storage)
        if not reset and not Equal(value, default) then target = Copy(value) end
        local settings = Stored(storage)
        local current = settings and settings[path]
        if (current ~= nil and not Valid(definition, current)) or not Equal(current, target) then
            staged[#staged + 1] = { path = path, storage = storage, value = target }
            local old, new = Effective(definition, path, storage), target
            if new == nil then new = default end
            if not Equal(old, new) then
                effective[path] = { old = Copy(old), new = Copy(new), storage = storage }
            end
        end
    end

    for _, entry in ipairs(staged) do
        local storage = entry.storage
        local root = roots[storage]
        local settings = Stored(storage)
        if not settings then settings = {}; root.settings = settings end
        settings[entry.path] = entry.value
        if globals[storage] then Persist(storage) end
    end
    if next(effective) then A.Events:Emit(A.Events.CONFIGURATION_CHANGED, effective) end
    return true
end

function C:Set(values, options)
    if not PlainTable(values) then return false, A:T("invalidSetting", "") end
    self:Bind()
    return Write(values, options, false)
end

function C:Reset(keys, options)
    if type(keys) == "string" then keys = { keys } end
    if not PlainTable(keys) then return false, A:T("invalidSetting", "") end
    local changes = {}
    for index, path in pairs(keys) do
        if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or not Definition(path) then
            return false, A:T("unknownSetting", tostring(path))
        end
        changes[path] = true
    end
    self:Bind()
    return Write(changes, options, true)
end

local settingPaths = {}

function C:GetSetting(key)
    if type(key) == "string" then
        local path = settingPaths[key]
        if not path then
            path = Definition(key) and key or ("settings." .. key)
            settingPaths[key] = path
        end
        return self:Get(path)
    end
end

function C:SetSetting(key, value)
    if type(key) ~= "string" or value == nil then return false, A:T("invalidSetting", tostring(key)) end
    local path = settingPaths[key]
    if not path then
        path = Definition(key) and key or ("settings." .. key)
        settingPaths[key] = path
    end
    return self:Set({ [path] = value })
end

local definitions = {}
local function Setting(key, default, storage, choices, min, max)
    definitions["settings." .. key] = {
        default = default, storage = storage, enum = choices,
        min = min, max = max, integer = min ~= nil and key ~= "minimapAngle",
    }
end

Setting("notesEnabled", true)
Setting("notesHasRecords", false)
Setting("askReason", true)
Setting("relations", true)
Setting("noteMarks", true)
Setting("defaultNote", "neutral", nil, { "positive", "neutral", "caution" })
Setting("reminders", "all", nil, { "all", "positive", "caution", "off" })
Setting("rememberFilters", true, "character")
Setting("searchAllLevels", false, "character")
Setting("autoAcceptInvite", false, "character")
Setting("autoApply", false, "character")
local whisperDefaults = {
    findOn = false, findTpl = "你好，{活动}还缺{职责}吗？{等级职业}。",
    soloOn = false, soloTpl = "{活动}现在能来吗？缺个{职责}。",
    recAskOn = false, recAskTpl = "老哥报下装等和职责哈~",
    recFullOn = false, recFullTpl = "不好意思老哥，人满了，下次一起~",
    selfReplyOn = false, selfReplyTpl = "在的，{等级职业}，可以拉我。",
}
Setting("autoWhisper", whisperDefaults, "character")
function C:GetWhisperDefaults()
    return Copy(whisperDefaults)
end
definitions["settings.autoWhisper"].validate = function(values)
    for key in pairs(values) do if whisperDefaults[key] == nil then return false end end
    for key, default in pairs(whisperDefaults) do
        local value = values[key]
        if type(value) ~= type(default) then return false end
        if type(value) == "string" and (#value > 255 or value:find("%c")
            or (values[key:sub(1, -4) .. "On"] and not value:find("%S"))) then return false end
    end
    return true
end
Setting("applyNote", "", "character")
Setting("applyRoleTank", false, "character")
Setting("applyRoleHealer", false, "character")
Setting("applyRoleDps", true, "character")
Setting("defaultSort", "default", "character", { "default", "oldest", "newest", "level", "activity", "leader" })
Setting("reduceMotion", false)
Setting("nativeLFGEntry", false)
Setting("minimap", true)
Setting("minimapAngle", 225, nil, nil, 0, 360)
Setting("font", "default")
definitions["settings.font"].validate = function(value) return value ~= "" end
Setting("fontScale", 100, nil, nil, 70, 130)
Setting("language", "auto", nil, { "auto", "zhCN", "zhTW", "enUS" })
Setting("floating", true)
Setting("floatingCompatibility", true)
Setting("floatingLocked", false)
Setting("floatingScale", 100, nil, nil, 50, 150)
Setting("uiScale", 100, nil, nil, 75, 125)
Setting("windowStrata", "HIGH", nil, { "HIGH", "MEDIUM", "LOW" })
Setting("memberIconShape", "square", nil, { "square", "circle" })
Setting("memberClassBorder", false)
Setting("memberLeaderMark", true)
Setting("memberIconScale", 100, nil, nil, 75, 175)

assert(C:RegisterDefinitions(definitions))
