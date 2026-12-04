local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A

local Fonts = {}
A.Fonts = Fonts

local function Chinese()
    local locale = A:GetSetting("language")
    if locale == nil or locale == "auto" then locale = GetLocale() end
    return locale == "zhCN" or locale == "zhTW"
end

function Fonts:GetDefaultPath()
    return A.Media(Chinese() and "Fonts\\LycheeFont-zhCN.ttf" or "Fonts\\LycheeFont-enUS.ttf")
end

function Fonts:GetPath()
    local selected = A:GetSetting("font")
    if selected == "game" then return STANDARD_TEXT_FONT end
    if type(selected) ~= "string" or selected == "default" or selected == "" then return self:GetDefaultPath() end
    if self.selected ~= selected then
        self.probe = self.probe or CreateFont("LycheeGroupForeverFontProbe")
        local ok = pcall(self.probe.SetFont, self.probe, selected, 14, "")
        self.resolved = ok and self.probe:GetFont() == selected and selected or nil
        self.selected = selected
    end
    return self.resolved or self:GetDefaultPath()
end

function Fonts:GetScale()
    local value = A:GetSetting("fontScale")
    if type(value) ~= "number" or value ~= value then value = 100 end
    return math.max(70, math.min(130, value)) / 100
end

local function Options(visit)
    local chinese = Chinese()
    if visit("default", chinese and "荔枝字体" or "LycheeFont") then return end
    if visit("game", chinese and "游戏默认" or "Game default") then return end
    if visit(ChatFontNormal and ChatFontNormal:GetFont(), chinese and "聊天字体" or "Chat font") then return end
    if visit(UNIT_NAME_FONT, chinese and "姓名字体" or "Name font") then return end
    if visit(DAMAGE_TEXT_FONT, chinese and "伤害数字字体" or "Damage font") then return end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if media then
        for _, name in ipairs(media:List("font")) do
            if visit(media:Fetch("font", name, true), name) then return end
        end
    end
    local current = Fonts:GetPath()
    visit(current, current:match("([^\\/]+)%.[^%.]+$") or current)
end

function Fonts:Choices()
    local result, seen = {}, {}
    seen[self:GetDefaultPath()] = true
    if STANDARD_TEXT_FONT then seen[STANDARD_TEXT_FONT] = true end
    Options(function(path, label)
        if path and not seen[path] then
            seen[path] = true
            result[#result + 1] = { value = path, label = label }
        end
    end)
    return result
end

function Fonts:ChoiceLabel(value)
    if value == nil or value == self:GetDefaultPath() or value == STANDARD_TEXT_FONT then return end
    local label
    Options(function(path, name)
        if path ~= value then return end
        label = name
        return true
    end)
    return label
end

function Fonts:IsOwned(region, window, menu, tooltip)
    while region do
        if region == window or region == menu or region == tooltip then return true end
        region = region:GetParent()
    end
    return false
end

function Fonts:Apply()
    A.Appearance:ApplyFont()
end
