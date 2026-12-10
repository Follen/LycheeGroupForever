local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local M = {}
A.Minimap = M

local shapes = {
    ROUND = {true, true, true, true}, SQUARE = {false, false, false, false},
    ["CORNER-TOPLEFT"] = {false, false, false, true},
    ["CORNER-TOPRIGHT"] = {false, false, true, false},
    ["CORNER-BOTTOMLEFT"] = {false, true, false, false},
    ["CORNER-BOTTOMRIGHT"] = {true, false, false, false},
    ["SIDE-LEFT"] = {false, true, false, true},
    ["SIDE-RIGHT"] = {true, false, true, false},
    ["SIDE-TOP"] = {false, false, true, true},
    ["SIDE-BOTTOM"] = {true, true, false, false},
    ["TRICORNER-TOPLEFT"] = {false, true, true, true},
    ["TRICORNER-TOPRIGHT"] = {true, false, true, true},
    ["TRICORNER-BOTTOMLEFT"] = {true, true, false, true},
    ["TRICORNER-BOTTOMRIGHT"] = {true, true, true, false},
}

function M:UpdatePosition()
    if self.button:GetParent() ~= Minimap then return end
    local angle = math.rad(self.dragAngle or A:GetSetting("minimapAngle") or 225)
    local x, y = math.cos(angle), math.sin(angle)
    local quadrant = 1 + (x < 0 and 1 or 0) + (y > 0 and 2 or 0)
    local shape = shapes[GetMinimapShape and GetMinimapShape() or "ROUND"] or shapes.ROUND
    if not shape[quadrant] then
        local extent = math.max(math.abs(x), math.abs(y))
        x, y = x / extent, y / extent
    end
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", x * (Minimap:GetWidth() / 2 + self.theme.minimapOrbitInset), y * (Minimap:GetHeight() / 2 + self.theme.minimapOrbitInset))
end

function M:Drag()
    local x, y = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    if not centerX or not centerY then return end
    local scale = Minimap:GetEffectiveScale()
    self.dragAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
    self:UpdatePosition()
end

function M:StopDragging()
    self.dragging = nil
    self.button:SetScript("OnUpdate", nil)
    if self.dragAngle then
        local angle=self.dragAngle;self.dragAngle=nil
        A:SetSetting("minimapAngle",angle)
    end
end

function M:ApplyElements()
 if self.context then self.context:ApplyElements("minimap") end
end

function M:ApplyStartupTheme()
    if not self.button then return end
    local configured = false
    local customBackground = false
    if A.Appearance:HasCustomElements("main") then
        local elements = A.Appearance:GetElements("main")
        customBackground = elements["minimap.background"] ~= nil
        configured = elements["minimap.entry"] or customBackground or elements["minimap.icon"]
    end
    if configured and not self.context then
        self.context = A.Appearance:CreateContext("main")
        local C = self.context.C
        C.Element(self.button, "minimap.entry", { scope = "minimap", slots = { root = self.button, background = self.background, icon = self.button.icon }, stateOwner = self.button })
        C.Element(self.background, "minimap.background", { scope = "minimap", stateOwner = self.button })
        C.Element(self.button.icon, "minimap.icon", { scope = "minimap", stateOwner = self.button })
    end
    local theme = self.context and self.context.Theme or A.Appearance:GetStartupTokens("main")
    local defaults = A.StyleDefaults.main
    local function Tok(key) return theme[key] ~= nil and theme[key] or defaults[key] end
    self.customBackground = customBackground
    self.theme = {
        minimapButtonSize = Tok("minimapButtonSize") or 32,
        minimapFrameLevelOffset = Tok("minimapFrameLevelOffset") or 5,
        minimapIconSize = Tok("minimapIconSize") or 26,
        minimapOrbitInset = Tok("minimapOrbitInset") or 6,
        minimapPressedAlpha = Tok("minimapPressedAlpha") or 0.75,
        minimapTooltipTextColor = Tok("minimapTooltipTextColor") or { 1, 1, 1, 1 },
        surfaceLow = Tok("surfaceLow"),
        surfaceLowHover = Tok("surfaceLowHover"),
        media = Tok("media") or (A:GetUI() and A:GetUI().media),
        productMedia = Tok("productMedia") or A.Media(""),
    }
    self.button:SetSize(self.theme.minimapButtonSize, self.theme.minimapButtonSize)
    self.button:SetFrameLevel(Minimap:GetFrameLevel() + self.theme.minimapFrameLevelOffset)
    self.button.icon:SetSize(self.theme.minimapIconSize, self.theme.minimapIconSize)
    if customBackground then
        self.background:SetTexture(self.theme.media .. "circle.tga")
        self.background:SetVertexColor(unpack(self.inside and self.theme.surfaceLowHover or self.theme.surfaceLow))
        self.background:Show()
    else
        self.background:SetTexture(nil)
        self.background:Hide()
    end
    local iconPath = self.theme.productMedia .. "addon-logo.tga"
    self.button.icon:SetTexture(iconPath)
    if self.highlight then
        self.highlight:SetTexture(iconPath)
        self.highlight:SetShown(self.inside == true and not self.dragging)
    end
    self:UpdatePosition()
    self:ApplyElements()
end

function M:Initialize()
    if self.button then self:UpdateSettings(); return end
    if not Minimap then return end
    local button = CreateFrame("Button", "LycheeGroupForeverMinimapButton", Minimap)
    self.button = button
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local background = button:CreateTexture(nil, "BACKGROUND")
    self.background = background
    background:SetAllPoints()
    background:Hide()
    local icon = button:CreateTexture(nil, "ARTWORK")
    button.icon = icon
    icon:SetPoint("CENTER")
    local highlight = button:CreateTexture(nil, "OVERLAY")
    self.highlight = highlight
    highlight:SetAllPoints(icon)
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.18)
    highlight:Hide()
    button:SetScript("OnEnter", function()
        M.inside = true
        if M.customBackground then background:SetVertexColor(unpack(M.theme.surfaceLowHover)) end
        if not M.dragging then highlight:Show() end
        M:ApplyElements()
        if M.dragging then return end
        local zh = GetLocale() == "zhCN"
        GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        GameTooltip:AddLine(A:T("brand"))
        GameTooltip:AddLine(zh and "左键：打开／关闭荔枝组队" or "Left-click: toggle Lychee Group Forever", unpack(M.theme.minimapTooltipTextColor, 1, 3))
        GameTooltip:AddLine(zh and "右键：快捷菜单" or "Right-click: quick menu", unpack(M.theme.minimapTooltipTextColor, 1, 3))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        M.inside = nil
        if M.customBackground then background:SetVertexColor(unpack(M.theme.surfaceLow)) end
        highlight:Hide()
        M:ApplyElements()
        GameTooltip:Hide()
    end)
    button:SetScript("OnMouseDown", function(_, mouseButton)
        M.suppressClick = nil
        if mouseButton == "LeftButton" then
            icon:SetAlpha(M.theme.minimapPressedAlpha)
            highlight:Hide()
            M:ApplyElements()
        end
    end)
    button:SetScript("OnMouseUp", function()
        icon:SetAlpha(1)
        if M.inside and not M.dragging then highlight:Show() end
        M:ApplyElements()
    end)
    button:SetScript("OnClick", function(_, mouseButton)
        if M.suppressClick then return end
        if mouseButton == "RightButton" then
            M:OpenMenu()
        elseif mouseButton == "LeftButton" then
            A:Toggle()
        end
    end)
    button:SetScript("OnDragStart", function()
        M.dragging, M.suppressClick = true, true
        highlight:Hide()
        GameTooltip:Hide()
        button:SetScript("OnUpdate", function() M:Drag() end)
        M:Drag()
    end)
    button:SetScript("OnDragStop", function()
        if M.dragging then M:Drag() end
        M:StopDragging()
        icon:SetAlpha(1)
        if M.inside then highlight:Show() end
    end)
    button:SetScript("OnHide", function()
        M:StopDragging()
        icon:SetAlpha(1)
        M.inside = nil
        if M.customBackground then background:SetVertexColor(unpack(M.theme.surfaceLow)) end
        highlight:Hide()
        M:ApplyElements()
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end)
    self:ApplyStartupTheme()
    self:UpdateSettings()
end

function M:UpdateSettings()
    if not self.button then return end
    self:UpdatePosition()
    if A:GetSetting("minimap") == true then self.button:Show() else self.button:Hide() end
end

function M:OpenMenu()
    if GameTooltip:IsOwned(self.button) then GameTooltip:Hide() end
    MenuUtil.CreateContextMenu(self.button, function(_, root)
        root:CreateTitle(A:T("brand"))
        for _, page in ipairs({"find", "create", "notes", "settings"}) do
            local id = page
            root:CreateButton(A:T(id), function() A:Open(id) end)
        end
    end)
end

A.Events:On(A.Events.CONFIGURATION_CHANGED, function(changes)
    if changes["settings.minimap"] or changes["settings.minimapAngle"] then M:UpdateSettings() end
end, M)
