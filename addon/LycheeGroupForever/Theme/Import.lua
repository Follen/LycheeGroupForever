local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local Service = {}
local API = { version = 1 }
A.ThemeService = Service
A.API = A.API or {}
A.API.Theme = API

local scopes = { "main", "floating" }
local defaultID = A.ThemeDefaults.id

local function Copy(value, active, depth)
    local kind = type(value)
    if kind == "number" and value == value and math.abs(value) < math.huge then return value end
    if kind == "string" or kind == "boolean" then return value end
    if kind ~= "table" or getmetatable(value) then error("Theme values must be plain serializable data", 0) end
    active, depth = active or {}, depth or 0
    if active[value] or depth > 24 then error("Theme tables must be acyclic and at most 24 levels deep", 0) end
    active[value] = true
    local copy = {}
    for key, item in pairs(value) do
        if type(key) ~= "string" and (type(key) ~= "number" or math.abs(key) == math.huge) then
            error("Invalid theme key", 0)
        end
        copy[key] = Copy(item, active, depth + 1)
    end
    active[value] = nil
    return copy
end
Service.Copy = Copy

local function Store()
    local db = A:GetDB()
    if type(db.themes) ~= "table" then db.themes = {} end
    local themes = db.themes
    if type(themes.packages) ~= "table" then themes.packages = {} end
    return themes
end

local function Builtin(id)
    return id == defaultID or A.BuiltinThemes[id] ~= nil
end

local function Package(id)
    if id == defaultID then return { schema = 1, id = id, revision = A.ThemeDefaults.revision, name = "Material 3" } end
    return A.BuiltinThemes[id] or Store().packages[id]
end

local function CheckFields(value, allowed, label)
    if type(value) ~= "table" then error(label .. " must be a table", 0) end
    for key in pairs(value) do
        if not allowed[key] then error("Unknown " .. label .. " field: " .. tostring(key), 0) end
    end
end

local packageFields = { schema = true, id = true, revision = true, name = true, appearance = true }
local scopeFields = { main = true, floating = true }
local partFields = { tokens = true, components = true, elements = true, utilities = true }

local function Declaration(definition)
    CheckFields(definition, packageFields, "theme")
    local id, revision, name = definition.id, definition.revision, definition.name
    if definition.schema ~= 1 or type(id) ~= "string" or #id > 96 or not id:match("^[%w][%w_.%-]*$")
        or type(revision) ~= "number" or revision < 1 or revision % 1 ~= 0
        or type(name) ~= "string" or name == "" or #name > 160 then
        error("Theme requires schema 1, an id, a positive integer revision and a display name", 0)
    end
    local appearance = definition.appearance
    if appearance == nil then appearance = {} end
    CheckFields(appearance, scopeFields, "appearance")
    for scope, part in pairs(appearance) do
        CheckFields(part, partFields, scope)
        for name, value in pairs(part) do
            if type(value) ~= "table" then error(scope .. "." .. name .. " must be a table", 0) end
        end
    end
    return definition
end

function Service:GetDefaults()
    local defaults = { main = {}, floating = {} }
    for _, provider in ipairs(A.Registry:GetThemeTokenProviders()) do
        local tokens = provider.tokens
        if type(tokens) == "function" then tokens = tokens(provider) end
        if tokens then
            local owner = provider.scope or "main"
            if tokens.main or tokens.floating then owner = nil end
            for _, scope in ipairs(scopes) do
                local contribution = owner and (scope == owner and tokens or nil) or not owner and tokens[scope]
                for key, value in pairs(contribution or {}) do defaults[scope][key] = Copy(value) end
            end
        end
    end
    for _, scope in ipairs(scopes) do
        for key, value in pairs(A.StyleDefaults[scope]) do defaults[scope][key] = value end
    end
    return defaults
end

local function Check(ok, message, value)
    if not ok then error(message, 0) end
    return value
end

local function CompileScope(definition, defaults, scope)
    local library = A:GetUI()
    local appearance = definition.appearance or {}
    local source = appearance[scope] or {}
    local tokens = source.tokens or {}
    local recipes = source.components or {}
    local elements = source.elements or {}
    local utilities = source.utilities or {}
    local base = A.ThemeDefaults.appearance[scope]
    local theme = Check(library:ValidateTheme(tokens, defaults[scope]))
    Check(library:ValidateRecipes(recipes, base.components, theme))
    Check(library:ValidateUtilities(utilities, theme))
    Check(library:ValidateElements(base.elements, nil, theme, utilities))
    Check(library:ValidateElements(elements, base.elements, theme, utilities))
    return {
        defaults = defaults[scope], theme = tokens, resolved = theme,
        recipes = recipes, elements = elements, utilities = utilities,
    }
end

local function Compile(definition, defaults)
    local result = { id = definition.id, revision = definition.revision, scopes = {} }
    for _, scope in ipairs(scopes) do
        result.scopes[scope] = CompileScope(definition, defaults, scope)
    end
    return result
end

local function Failure(scope, reason)
    return scope .. ": " .. (type(reason) == "string" and reason or "Theme validation failed")
end

function Service:CompileScope(runtime, scope)
    if runtime.scopes[scope] then return runtime.scopes[scope] end
    local ok, compiled = pcall(CompileScope, runtime._definition, runtime._defaults, scope)
    if not ok then
        local fallback = Package(defaultID)
        runtime.error = Failure(scope, compiled)
        compiled = CompileScope(fallback, A.StyleDefaults, scope)
        runtime.id, runtime.revision = fallback.id, fallback.revision
    end
    runtime.scopes[scope] = compiled
    return compiled
end

function Service:Compile(definition, defaults)
    local ok, result = pcall(function()
        return Compile(Declaration(Copy(definition)), defaults or self:GetDefaults())
    end)
    if ok then return result end
    return nil, tostring(result)
end

function Service:Load()
    local store = Store()
    local selected = store.selected or defaultID
    local definition = Package(selected)
    local ok, defaults = pcall(self.GetDefaults, self)
    local reason
    if ok and definition then
        local runtime = {
            id = definition.id, revision = definition.revision,
            scopes = {}, _definition = definition, _defaults = defaults,
        }
        local okFloat, floatScope = pcall(CompileScope, definition, defaults, "floating")
        if okFloat then
            runtime.scopes.floating = floatScope
            return runtime
        end
        reason = Failure("floating", floatScope)
    elseif not ok then
        reason = Failure("defaults", defaults)
    else
        reason = "Selected theme is unavailable"
    end
    local fallback, errorMessage = self:Compile(Package(defaultID), ok and defaults or A.StyleDefaults)
    if not fallback then fallback, errorMessage = self:Compile(Package(defaultID), A.StyleDefaults) end
    if not fallback then error(errorMessage, 0) end
    fallback.error = reason
    return fallback
end

function API:Import(definition, options)
    local ok, package = pcall(function() return Declaration(Copy(definition)) end)
    if not ok then return nil, tostring(package) end
    if Builtin(package.id) then return nil, "Built-in themes cannot be replaced" end
    local store = Store()
    local existing = store.packages[package.id]
    if type(existing) == "table" and type(existing.revision) == "number" and existing.revision >= package.revision then
        return nil, "Theme revision must increase"
    end
    local valid, reason = Service:Compile(package)
    if not valid then return nil, reason end
    store.packages[package.id] = package
    if options and options.activate then store.selected = package.id end
    A.Events:Emit("theme.changed", package.id)
    return package.id
end

function API:Activate(id)
    if not Package(id) then return nil, "Unknown theme: " .. tostring(id) end
    local valid, reason = Service:Compile(Package(id))
    if not valid then return nil, reason end
    Store().selected = id
    A.Events:Emit("theme.changed", id)
    return true
end

function API:Remove(id)
    if Builtin(id) or not Store().packages[id] then return false end
    local store = Store()
    store.packages[id] = nil
    if store.selected == id then store.selected = nil end
    A.Events:Emit("theme.changed", id)
    return true
end

function API:Export(id)
    local definition = Package(id or Store().selected or defaultID)
    if not definition then return nil, "Unknown theme" end
    return Copy(definition)
end

function API:List()
    local list = {}
    local function Add(definition, builtin)
        list[#list + 1] = { id = definition.id, revision = definition.revision, name = definition.name, builtin = builtin }
    end
    Add(Package(defaultID), true)
    for _, package in pairs(A.BuiltinThemes) do Add(package, true) end
    for _, package in pairs(Store().packages) do
        if type(package) == "table" and type(package.id) == "string" then Add(package, false) end
    end
    table.sort(list, function(left, right) return left.id < right.id end)
    return list
end

function API:GetStatus()
    local runtime = A.Appearance:Initialize()
    local selected = Store().selected or defaultID
    local package = Package(selected)
    return {
        active = runtime.id, selected = selected, revision = runtime.revision,
        pending = runtime.error ~= nil or type(package) ~= "table" or selected ~= runtime.id or package.revision ~= runtime.revision,
        error = runtime.error,
    }
end
