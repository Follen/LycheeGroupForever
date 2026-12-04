local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local Appearance = {}
A.Appearance = Appearance
local runtime
local contexts = setmetatable({}, { __mode = "k" })
local tableStates, stateIDs = {}, {}
local layout = A.ThemeDefaults.layout
local Copy = A.ThemeService.Copy
local Configuration = A.Configuration

function Appearance:Initialize()
    if not runtime then
        runtime = A.ThemeService:Load()
        A.RuntimeTheme = setmetatable({}, {
            __index = function(_, key)
                local value = runtime[key]
                if type(value) == "table" then return Copy(value) end
                return value
            end,
            __newindex = function() error("Runtime theme is read-only until reload", 2) end,
            __metatable = false,
        })
    end
    return A.RuntimeTheme
end

function A:InitializeRuntimeTheme()
    return Appearance:Initialize()
end

local function Scope(scope)
    Appearance:Initialize()
    local compiled = runtime.scopes[scope]
    if not compiled and runtime._definition then
        compiled = A.ThemeService:CompileScope(runtime, scope)
    end
    return assert(compiled, "Unknown theme scope: " .. tostring(scope))
end

function Appearance:GetTheme(scope) return Copy(Scope(scope).theme) end
function Appearance:GetResolvedTheme(scope) return Copy(Scope(scope).resolved) end
function Appearance:GetRecipes(scope) return Copy(Scope(scope).recipes) end
function Appearance:GetElements(scope) return Copy(Scope(scope).elements) end
function Appearance:GetUtilities(scope) return Copy(Scope(scope).utilities) end
function Appearance:HasCustomElements(scope)
    Appearance:Initialize()
    local def = runtime._definition
    local part = def and def.appearance and def.appearance[scope]
    return part and part.elements and next(part.elements) ~= nil or false
end
function Appearance:GetStartupTokens(scope)
    Appearance:Initialize()
    local compiled = runtime.scopes[scope]
    if compiled then return compiled.resolved end
    local def = runtime._definition
    local overrides = def and def.appearance and def.appearance[scope] and def.appearance[scope].tokens
    if overrides and next(overrides) ~= nil then return Scope(scope).resolved end
    local lib = A:GetUI()
    return lib and lib.Theme or A.StyleDefaults[scope]
end

function Appearance:CreateContext(scope, options)
    local part, base = Scope(scope), A.ThemeDefaults.appearance[scope]
    local settings = {}
    for key, value in pairs(options or {}) do settings[key] = value end
    settings.themeDefaults, settings.theme = part.defaults, part.theme
    settings.recipeDefaults, settings.recipes = base.components, part.recipes
    settings.elementDefaults, settings.elements = base.elements, part.elements
    settings.utilities = part.utilities
    settings.font, settings.fontScale = A.Fonts:GetPath(), A.Fonts:GetScale()
    settings.reducedMotion = function() return A:GetSetting("reduceMotion") == true end
    local context = A:GetUI():CreateContext(settings)
    contexts[context] = true
    return context
end

local function Preference(path, default)
    local value = Configuration:Get(path)
    if value == nil then return default end
    return value
end

local function Positive(value, fallback)
    if type(value) == "number" and value > 0 and value < math.huge then return value end
    return fallback
end

local function TableKey(id, field)
    return "layout.tables." .. id .. "." .. field
end

function Appearance:RefreshTableState(id)
    local defaults = layout.tables[id]
    if not defaults then return end
    local state = tableStates[id]
    if not state then
        state = {}
        tableStates[id], stateIDs[state] = state, id
    end
    local widths = {}
    for key, value in pairs(defaults.widths) do widths[key] = value end
    local saved = Preference(TableKey(id, "widths"), false)
    if type(saved) == "table" then
        for key, value in pairs(saved) do
            if defaults.widths[key] or id == "blockedLeaders" and (key == "name" or key == "realm" or key == "actions") then
                widths[key] = Positive(value, widths[key])
            end
        end
    end
    state.widths = next(widths) and widths or nil
    state.sortKey = Preference(TableKey(id, "sortKey"), defaults.sortKey) or nil
    state.descending = Preference(TableKey(id, "descending"), defaults.descending)
    return state
end

function Appearance:GetTableState(id)
    return tableStates[id] or self:RefreshTableState(id)
end

function Appearance:GetTableID(state)
    return stateIDs[state]
end

function Appearance:SaveTableState(header, changes)
    local id = stateIDs[header.state]
    if not id then return end
    local values = {}
    if changes.widths ~= nil then values[TableKey(id, "widths")] = changes.widths end
    if changes.descending ~= nil then
        values[TableKey(id, "sortKey")] = changes.sortKey or false
        values[TableKey(id, "descending")] = changes.descending
    end
    self.savingTable = id
    local ok, err = Configuration:Set(values)
    self.savingTable = nil
    if not ok then return ok, err end
    self:RefreshTableState(id)
    if changes.widths == false and header.layoutWidth then header:Layout(header.layoutWidth) end
    return true
end

function Appearance:GetWindowSize()
    return Configuration:Get("layout.window.width"), Configuration:Get("layout.window.height")
end

function Appearance:SaveWindowSize(width, height)
    width, height = Positive(width), Positive(height)
    if not width or not height then return false end
    self.savingWindow = true
    local ok, err = Configuration:Set({ ["layout.window.width"] = width, ["layout.window.height"] = height })
    self.savingWindow = nil
    return ok, err
end

function Appearance:GetUIScale()
    return Positive(A:GetSetting("uiScale"), A.ThemeDefaults.settings.uiScale) / 100
end

local anchors = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function IsPosition(value)
    return type(value) == "table" and anchors[value.point] and anchors[value.relativePoint]
        and type(value.x) == "number" and math.abs(value.x) < math.huge
        and type(value.y) == "number" and math.abs(value.y) < math.huge
end

function Appearance:GetFloatingPosition()
    local value = Configuration:Get("layout.floating.position")
    if IsPosition(value) then return value end
end

function Appearance:SaveFloatingPosition(position)
    return Configuration:Set({ ["layout.floating.position"] = position or false })
end

function Appearance:GetRailCollapsed()
    return Preference("layout.find.railCollapsed", layout.find.railCollapsed)
end

function Appearance:SaveRailCollapsed(collapsed)
    return Configuration:Set({ ["layout.find.railCollapsed"] = collapsed == true })
end

local definitions = {
    ["layout.window.width"] = { default = layout.window.width, storage = "character", min = 1 },
    ["layout.window.height"] = { default = layout.window.height, storage = "character", min = 1 },
    ["layout.find.railCollapsed"] = { default = layout.find.railCollapsed, storage = "character" },
    ["layout.floating.position"] = {
        default = false, type = { "table", "boolean" },
        validate = function(value) return value == false or IsPosition(value) == true end,
    },
}
local blockedWidths = { name = true, realm = true, actions = true }
local function ValidWidths(id, value)
    if value == false then return true end
    if type(value) ~= "table" then return false end
    for key, width in pairs(value) do
        if not (layout.tables[id].widths[key] or id == "blockedLeaders" and blockedWidths[key]) or not Positive(width) then
            return false
        end
    end
    return true
end
for id, defaults in pairs(layout.tables) do
    local tableID = id
    definitions[TableKey(id, "widths")] = {
        default = false, type = { "table", "boolean" }, storage = "character",
        validate = function(value) return ValidWidths(tableID, value) end,
    }
    definitions[TableKey(id, "sortKey")] = {
        default = defaults.sortKey, type = { "string", "boolean" }, storage = "character",
        validate = function(value) return value == false or type(value) == "string" and value ~= "" end,
    }
    definitions[TableKey(id, "descending")] = { default = defaults.descending, storage = "character" }
end
assert(Configuration:RegisterDefinitions(definitions))

function Appearance:ApplyFont()
    local path, scale = A.Fonts:GetPath(), A.Fonts:GetScale()
    local ui = A:GetService("ui") or A.Registry:GetModule("ui") or A.UI
    local floating = A.Floating
    local uiContext = ui and ui.ApplyFont and ui.context
    local floatingContext = floating and floating.context
    if ui and ui.ApplyFont then ui:ApplyFont(path, scale) end
    if floatingContext then floating:ApplyFont(path, scale) end
    for context in pairs(contexts) do
        if context ~= uiContext and context ~= floatingContext then context:SetFont(path, scale) end
    end
end

local function OnConfigurationChanged(changes)
    if type(changes) == "string" then changes = { [changes] = true } end
    if type(changes) ~= "table" then return end
    local ui = A:GetService("ui") or A.Registry:GetModule("ui") or A.UI
    local tables, window, rail, font, scale = {}
    for path in pairs(changes) do
        path = path:gsub("^settings%.", "")
        local id = path:match("^layout%.tables%.([^.]+)%.")
        if id and layout.tables[id] and id ~= Appearance.savingTable then tables[id] = true end
        if path:match("^layout%.window%.") then window = not Appearance.savingWindow end
        if path == "layout.find.railCollapsed" then rail = true end
        if path == "font" or path == "fontScale" then font = true end
        if path == "uiScale" then scale = true end
    end
    if next(tables) then
        for context in pairs(contexts) do
            for header in pairs(context.tableHeaders or {}) do
                if tables[stateIDs[header.state]] then header:StopDrag(false) end
            end
        end
        for id in pairs(tables) do Appearance:RefreshTableState(id) end
        for context in pairs(contexts) do
            for header in pairs(context.tableHeaders or {}) do
                if tables[stateIDs[header.state]] and header.layoutWidth then header:Layout(header.layoutWidth) end
            end
        end
    end
    if font then Appearance:ApplyFont() end
    if ui and ui.frame then
        if scale then ui.frame:SetScale(Appearance:GetUIScale()) end
        if window and ui.LoadWindowSize then ui:LoadWindowSize() end
        if (window or scale) and ui.RefreshWindowSize then ui:RefreshWindowSize() end
        if (next(tables) or rail) and ui.OnLayoutPreferencesChanged then ui:OnLayoutPreferencesChanged(tables, rail) end
    end
end

A.Events:On(A.Events.CONFIGURATION_CHANGED, OnConfigurationChanged, Appearance)
