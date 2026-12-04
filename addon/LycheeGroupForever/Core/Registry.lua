local A = _G.LycheeGroupForever
local R = {}
A.Registry = R

local modules, moduleList, services = {}, {}, {}

local function ValidID(id)
    return type(id) == "string" and id ~= ""
end

local function Copy(entry)
    local copy = {}
    for key, value in pairs(entry) do copy[key] = value end
    return copy
end

function R:RegisterModule(id, module)
    if type(id) == "table" then module, id = id, id.id end
    assert(ValidID(id) and type(module) == "table", "module requires an id and implementation")
    if modules[id] == module then return module end
    if modules[id] then return nil, "module already registered: " .. id end
    modules[id] = module
    moduleList[#moduleList + 1] = id
    return module
end

function R:GetModule(id)
    return modules[id]
end

function R:ListModules()
    local list = {}
    for index, id in ipairs(moduleList) do list[index] = { id = id, module = modules[id] } end
    return list
end

function R:RegisterService(name, service)
    assert(ValidID(name) and (type(service) == "table" or type(service) == "function"),
        "service requires a name and an implementation")
    if services[name] and services[name] ~= service then return nil, "service already registered: " .. name end
    services[name] = service
    return service
end

function R:GetService(name)
    return services[name]
end

local function RegisterPoint(kind, registerName, getName)
    local entries, sorted = {}, {}
    R[registerName] = function(_, id, descriptor)
        if type(id) == "table" then descriptor, id = id, id.id end
        assert(ValidID(id) and type(descriptor) == "table", kind .. " requires an id and descriptor")
        if descriptor.order ~= nil then
            assert(type(descriptor.order) == "number" and descriptor.order == descriptor.order, "invalid order")
        end
        if entries[id] then return nil, kind .. " already registered: " .. id end
        local entry = Copy(descriptor)
        entry.id = id
        entries[id] = entry
        sorted[#sorted + 1] = entry
        table.sort(sorted, function(left, right)
            local a, b = left.order or 0, right.order or 0
            if a == b then return left.id < right.id end
            return a < b
        end)
        A.Events:Emit(A.Events.CONTRIBUTION_REGISTERED, kind, Copy(entry))
        return Copy(entry)
    end
    R[getName] = function()
        local result = {}
        for index, entry in ipairs(sorted) do result[index] = Copy(entry) end
        return result
    end
    return entries
end

local pages = RegisterPoint("page", "RegisterPage", "GetPages")
RegisterPoint("settingsSection", "RegisterSettingsSection", "GetSettingsSections")
RegisterPoint("floatingProvider", "RegisterFloatingProvider", "GetFloatingProviders")
RegisterPoint("playerDecorator", "RegisterPlayerDecorator", "GetPlayerDecorators")
RegisterPoint("themeTokens", "RegisterThemeTokens", "GetThemeTokenProviders")
RegisterPoint("wakeEvent", "RegisterWakeEvent", "GetWakeEvents")
RegisterPoint("slashCommand", "RegisterSlashCommand", "GetSlashCommands")

function R:GetPage(id)
    if pages[id] then return Copy(pages[id]) end
end
