local A = _G.LycheeGroupForever
local R, E = A.Registry, A.Events
local L = {}
A.Loader = L

local manifests = {}

function L:RegisterManifest(id, addonName)
    assert(type(id) == "string" and type(addonName) == "string", "manifest requires an id and addon name")
    if manifests[id] then return nil, "manifest already registered: " .. id end
    manifests[id] = { addonName = addonName, state = "unloaded" }
    return true
end

function L:GetState(id)
    local manifest = manifests[id]
    if manifest then return manifest.state, manifest.error end
end

local function Ready(id, manifest, module)
    manifest.state, manifest.module, manifest.candidate = "ready", module, nil
    E:Emit(E.MODULE_READY, id, module)
    E:OffOwner(manifest)
    return module
end

local function Fail(manifest, message)
    manifest.state, manifest.error, manifest.candidate = "failed", message, nil
    E:OffOwner(manifest)
    return nil, message
end

function L:MarkReady(id, module)
    local manifest = manifests[id]
    if not manifest then return nil, A:T("unknownModule", tostring(id)) end
    if manifest.state == "failed" then return nil, manifest.error end
    module = module or R:GetModule(id) or manifest.candidate
    if manifest.state == "ready" then
        if module and module ~= manifest.module then return nil, A:T("moduleConflict", id) end
        return manifest.module
    end
    if type(module) ~= "table" then return nil, A:T("moduleMissing", manifest.addonName) end
    local registered = R:RegisterModule(id, module)
    if not registered then return nil, A:T("moduleConflict", id) end
    if manifest.state == "loading" then
        manifest.candidate = module
        return module
    end
    return Ready(id, manifest, module)
end

local function LoadAddon(name)
    local loadedOrLoading, loaded = C_AddOns.IsAddOnLoaded(name)
    if loaded then return true end
    if loadedOrLoading then return nil, A:T("moduleLoading", name) end
    local ok, reason = C_AddOns.LoadAddOn(name)
    if ok then return true end
    local detail = reason and (_G["ADDON_" .. reason] or reason) or A:T("moduleMissing", name)
    return false, A:T("moduleLoadReason", name, detail)
end

function L:EnsureModule(id)
    local manifest = manifests[id]
    if not manifest then return nil, A:T("unknownModule", tostring(id)) end
    if manifest.state == "ready" then return manifest.module end
    if manifest.state == "failed" then return nil, manifest.error end
    if manifest.state == "loading" then return nil, A:T("moduleLoading", manifest.addonName) end
    manifest.state = "loading"
    local called, ok, reason = pcall(LoadAddon, manifest.addonName)
    if not called then return Fail(manifest, A:T("moduleLoadReason", manifest.addonName, tostring(ok))) end
    if ok == nil then
        manifest.state = "unloaded"
        return nil, reason
    end
    if not ok then return Fail(manifest, reason) end
    local module = manifest.candidate or R:GetModule(id)
    if type(module) ~= "table" then return Fail(manifest, A:T("moduleMissing", manifest.addonName)) end
    if type(module.Initialize) == "function" then
        local initialized, result, detail = pcall(module.Initialize, module)
        if not initialized or result == false then
            return Fail(manifest, A:T("moduleLoadReason", manifest.addonName, tostring(detail or result)))
        end
    end
    return Ready(id, manifest, module)
end

function L:EnsureModules(ids)
    local result = {}
    for _, id in ipairs(ids) do
        local module, err = self:EnsureModule(id)
        if not module then return nil, err end
        result[id] = module
    end
    return result
end

function L:OnModuleReady(id, fn)
    assert(type(fn) == "function", "ready callback must be a function")
    local manifest = manifests[id]
    if not manifest then return nil, A:T("unknownModule", tostring(id)) end
    if manifest.state == "failed" then return nil, manifest.error end
    if manifest.state == "ready" then
        fn(manifest.module, id)
        return
    end
    return E:On(E.MODULE_READY, function(readyID, module)
        if readyID == id then fn(module, readyID) end
    end, manifest)
end

L:RegisterManifest("group", "LycheeGroupForever_Group")
L:RegisterManifest("notes", "LycheeGroupForever_Notes")
L:RegisterManifest("ui", "LycheeGroupForever_UI")
L:RegisterManifest("guide", "LycheeGroupForever_Guide")

R:RegisterPage("find", { kind = "primary", order = 10, labelKey = "find", module = "group" })
R:RegisterPage("create", { kind = "primary", order = 20, labelKey = "create", module = "group" })
R:RegisterPage("notes", { kind = "primary", order = 30, labelKey = "notes", module = "notes" })
R:RegisterPage("settings", { kind = "utility", order = 40, labelKey = "settings" })
