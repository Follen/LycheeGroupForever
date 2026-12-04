local addonName, private = ...
local A = _G.LycheeGroupForever
local C, E, L, R = A.Configuration, A.Events, A.Loader, A.Registry

function A.Media(file)
    return "Interface\\AddOns\\LycheeGroupForever\\Media\\" .. file
end

function A.UIMedia(file)
    return "Interface\\AddOns\\LycheeGroupForever_UI\\Media\\" .. file
end

function A:GetUI()
    return (private and private.LycheeUI) or _G.LycheeUI
end

function A:GetService(name)
    return R:GetService(name)
end

function A:GetDB()
    return C:GetAccountData()
end

function A:GetSetting(key)
    return C:GetSetting(key)
end

function A:SetSetting(key, value)
    return C:SetSetting(key, value)
end

function A:EnsureModule(id)
    return L:EnsureModule(id)
end

function A:GetDefaultPage()
    return A.Platform.Compat.HasActiveListing() and "create" or "find"
end

local function Host()
    if L:GetState("ui") ~= "ready" then return end
    return R:GetService("ui") or R:GetModule("ui")
end

function A:Print(message)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(self:T("brand") .. " " .. tostring(message)) end
end

function A:Open(pageID, context)
    pageID = pageID or self:GetDefaultPage()
    local page = R:GetPage(pageID)
    if not page then return false, self:T("unknownPage", tostring(pageID)) end
    if page.module then
        local module, err = L:EnsureModule(page.module)
        if not module then return false, self:T("openFailed", err) end
    end
    local ui, err = L:EnsureModule("ui")
    if not ui then return false, self:T("openFailed", err) end
    ui = Host() or ui
    local open = ui.Open or ui.Show
    if type(open) ~= "function" then return false, self:T("moduleMissing", "LycheeGroupForever_UI") end
    local opened, detail = open(ui, pageID, context)
    if opened == false then return false, detail end
    return true
end

function A:Hide()
    local ui = Host()
    if ui and type(ui.Hide) == "function" then
        ui:Hide()
        return true
    end
    return false
end

function A:IsOpen()
    local ui = Host()
    if not ui then return false end
    local isOpen = ui.IsOpen or ui.IsShown
    return type(isOpen) == "function" and isOpen(ui) == true
end

function A:Toggle(pageID, context)
    if self:IsOpen() then return self:Hide() end
    return self:Open(pageID, context)
end

R:RegisterService("configuration", C)
R:RegisterService("findPreferences", A.FindPreferences)

local function Initialize(component)
    if component and type(component.Initialize) == "function" then component:Initialize() end
end

local initialized, loggedIn

local function InitializeAddon()
    if initialized then return end
    initialized = true
    C:Bind()
    A:InitializeLocale()
    Initialize(A.Appearance)
    E:On(E.CONFIGURATION_CHANGED, function(changes)
        if changes["settings.language"] then A:InitializeLocale() end
    end, A)
end

local function PlayerLogin()
    if loggedIn then return end
    InitializeAddon()
    loggedIn = true
    Initialize(A.Fonts)
    Initialize(A.Floating)
    Initialize(A.Minimap)
    Initialize(A.Entrypoints)
end

if CreateFrame then
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(self, event, ...)
        if event == "ADDON_LOADED" then
            if (...) ~= (addonName or "LycheeGroupForever") then return end
            self:UnregisterEvent("ADDON_LOADED")
            InitializeAddon()
            if IsLoggedIn and IsLoggedIn() then
                self:UnregisterEvent("PLAYER_LOGIN")
                PlayerLogin()
            end
        elseif event == "PLAYER_LOGIN" then
            self:UnregisterEvent("PLAYER_LOGIN")
            PlayerLogin()
        end
    end)
    frame:RegisterEvent("ADDON_LOADED")
    frame:RegisterEvent("PLAYER_LOGIN")
end
