local A = _G.LycheeGroupForever
local UI = A.UI
local Resize = {}
UI.Resize = Resize

local grip = {
    normal = UI.uiMedia("resize-grip-lines-normal.tga"),
    hover = UI.uiMedia("resize-grip-lines-hover.tga"),
    pressed = UI.uiMedia("resize-grip-lines-pressed.tga"),
}

function Resize:GetMinimum(host)
    local theme = host:GetTheme()
    local growth = math.max(0, math.min(1.3, host:GetContext().fontScale) - 1)
    local width = theme.windowMinWidth + math.floor(growth * theme.windowFontWidthGrowth + .5)
    local height = theme.windowMinHeight + math.floor(growth * theme.windowFontHeightGrowth + .5)
    local page = host.current
    if page and page.controller.GetMinSize then
        local w, h = page.controller:GetMinSize()
        if type(w) == "number" then width = math.max(width, w + 2 * theme.pageInset) end
        if type(h) == "number" then height = math.max(height, h + theme.headerHeight + theme.pageInset) end
    end
    return math.ceil(width), math.ceil(height)
end

function Resize:GetScreenBounds(frame)
    local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    return UIParent:GetWidth() * ratio, UIParent:GetHeight() * ratio, ratio
end

function Resize:Fit(host, width, height)
    local minWidth, minHeight = self:GetMinimum(host)
    local maxWidth, maxHeight = self:GetScreenBounds(host.frame)
    local padding = host:GetTheme().windowScreenInset
    return math.min(math.max(width, minWidth), math.max(1, maxWidth - (host.dockWidth or 0) - 2 * padding)),
        math.min(math.max(height, minHeight), math.max(1, maxHeight - 2 * padding))
end

local function Paint(handle)
    local state = handle.drag and "pressed" or handle.inside and "hover" or "normal"
    if handle.state ~= state then
        handle.state = state
        handle.icon:SetTexture(grip[state])
        handle.icon:SetAlpha(state == "normal" and 0 or 1)
    end
end

function Resize:Create(host)
    local frame = host.frame
    local handle = CreateFrame("Button", nil, frame)
    handle:SetSize(28, 28)
    handle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    handle:SetFrameLevel(frame:GetFrameLevel() + 20)
    handle.icon = host:GetContext().C.Icon(handle, 14)
    handle.icon:SetPoint("BOTTOMRIGHT", -8, 8)
    Paint(handle)
    self.handle = handle
    host:Element(handle, "host.resize", "host", { root = handle, icon = handle.icon })

    local function Update()
        local drag = handle.drag
        if not drag then return end
        local x, y = GetCursorPosition()
        local width = math.max(drag.minWidth, math.min(drag.maxWidth, drag.width + (x - drag.x) / drag.scale))
        local height = math.max(drag.minHeight, math.min(drag.maxHeight, drag.height - (y - drag.y) / drag.scale))
        host:SetWindowSize(math.floor(width + .5), math.floor(height + .5))
    end

    handle:SetScript("OnEnter", function()
        handle.inside = true
        Paint(handle)
    end)
    handle:SetScript("OnLeave", function()
        handle.inside = nil
        Paint(handle)
    end)
    handle:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or host.hiding or host.overlays:HasModal() or host:IsPresenceMoving() then return end
        host.drag:Stop()
        host:CloseMenu()
        host:HideTooltip(true)
        host:GetMotion():StopPresence()
        host:GetMotion():SetPresence(1)
        local left, top = frame:GetLeft(), frame:GetTop()
        if not left or not top then return end
        local screenWidth, _, ratio = self:GetScreenBounds(frame)
        left, top = left - (UIParent:GetLeft() or 0) * ratio, top - (UIParent:GetBottom() or 0) * ratio
        local maxWidth, maxHeight = math.max(1, screenWidth - left - (host.dockWidth or 0)), math.max(1, top)
        local minWidth, minHeight = self:GetMinimum(host)
        local x, y = GetCursorPosition()
        handle.drag = {
            x = x, y = y, width = frame:GetWidth(), height = frame:GetHeight(), scale = frame:GetEffectiveScale(),
            minWidth = math.min(minWidth, maxWidth), minHeight = math.min(minHeight, maxHeight),
            maxWidth = maxWidth, maxHeight = maxHeight,
        }
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        host:GetMotion():CapturePosition()
        Paint(handle)
        handle:SetScript("OnUpdate", function()
            Update()
            if not IsMouseButtonDown("LeftButton") then self:Stop(host, true) end
        end)
    end)
    handle:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and handle.drag then
            Update()
            self:Stop(host, true)
        end
    end)
    handle:SetScript("OnHide", function()
        handle.inside = nil
        self:Stop(host, false)
        Paint(handle)
    end)
end

function Resize:Stop(host, save)
    local handle = self.handle
    if not handle or not handle.drag then return end
    local drag = handle.drag
    handle.drag = nil
    handle:SetScript("OnUpdate", nil)
    Paint(handle)
    local width, height = host.frame:GetSize()
    if save and not host.sandboxGroup and (width ~= drag.width or height ~= drag.height) then
        host.desiredWidth, host.desiredHeight = width, height
        A.Appearance:SaveWindowSize(width, height)
    end
end
