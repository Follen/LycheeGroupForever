local addonName, private = ...
local A = _G.LycheeGroupForever
local T = private.Text
local View = {}
View.__index = View
private.View = View

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function Put(frame, x, y, width, height)
    if frame.x ~= x or frame.y ~= y then
        frame:SetPoint("TOPLEFT", frame:GetParent(), "TOPLEFT", x, -y)
        frame.x, frame.y = x, y
    end
    if frame.width ~= width or frame.height ~= height then
        frame:SetSize(math.max(1, width), math.max(1, height))
        frame.width, frame.height = width, height
    end
    frame:SetShown(width > 0 and height > 0)
end

local function ReadRect(frame, relative)
    if not frame or not frame:IsVisible() then return end
    local left, top = frame:GetLeft(), frame:GetTop()
    local originX, originY = relative:GetLeft(), relative:GetTop()
    if not (left and top and originX and originY) then return end
    local scale = frame:GetEffectiveScale() / relative:GetEffectiveScale()
    return left * scale - originX, originY - top * scale, frame:GetWidth() * scale, frame:GetHeight() * scale
end

function View:New()
    local ctx = A.UI and A.UI.context or A.Appearance:CreateContext("main")
    return setmetatable({ ctx = ctx }, self)
end

function View:BuildWelcome(guide)
    local C = self.ctx.C
    local card = CreateFrame("Frame", nil, UIParent)
    card:Hide()
    card:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    C.Shadow(card, 24)
    C.Panel(card, "raised", 24)
    local anchor = CreateFrame("Frame", nil, card)
    anchor:SetSize(112, 112)
    anchor:SetPoint("TOP", 0, -34)
    local logo = C.Icon(anchor, 112)
    logo:SetTexture(A.Media("lychee-logo.tga"))
    local service = A.BrandMotion
    local motion = service and service:CreateBrandMotion(self.ctx, logo, anchor, 112)
        or A:CreateBrandMotion(self.ctx, logo, anchor, 112)
    motion:Stop()
    anchor:EnableMouseMotion(true)
    anchor:SetScript("OnEnter", function() motion:Play() end)
    card:SetScript("OnHide", function() motion:Stop() end)
    local body = C.Text(card, "", "bodyFontSize", "text", 420, "bodyLineHeight")
    body:SetPoint("TOP", anchor, "BOTTOM", 0, -18)
    body:SetJustifyH("CENTER")
    body:SetWordWrap(true)
    local start = C.Button(card, "", 164, function() guide:Start() end, { variant = "primary", height = 42 })
    start:SetPoint("BOTTOM", 0, 24)
    local skip = C.Button(card, "", 88, function() guide:Stop() end, { variant = "text", height = 32 })
    skip:SetPoint("TOPRIGHT", -12, -10)
    self.welcome = { card = card, body = body, start = start, skip = skip, motion = motion }
end

function View:ShowWelcome(guide)
    if not self.welcome then self:BuildWelcome(guide) end
    self:HideStep()
    self.mode = "welcome"
    self:LayoutWelcome()
    self.welcome.card:Show()
    self.welcome.motion:Play()
end

function View:LayoutWelcome()
    local welcome, ctx = self.welcome, self.ctx
    if not welcome then return end
    local width = math.min(520, UIParent:GetWidth() - 24)
    ctx:SetText(welcome.body, T("welcome"))
    ctx:SetText(welcome.start.label, T("start"))
    ctx:SetText(welcome.skip.label, T("skip"))
    welcome.body:SetWidth(width - 56)
    welcome.card:SetSize(width, math.max(320, 242 + math.ceil(welcome.body:GetStringHeight())))
end

function View:BuildSteps(host, guide)
    local C, theme = self.ctx.C, self.ctx.Theme
    local root = CreateFrame("Frame", nil, host)
    root:Hide()
    root:SetAllPoints(host)
    root:SetFrameStrata("DIALOG")
    root:SetFrameLevel(host:GetFrameLevel() + 40)

    local shades = {}
    for i = 1, 4 do
        local shade = CreateFrame("Frame", nil, root)
        C.Fill(shade, { 0, 0, 0, .64 })
        shades[i] = shade
    end
    local border = CreateFrame("Frame", nil, root)
    border:SetFrameLevel(root:GetFrameLevel() + 1)
    for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = border:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(unpack(theme.brand))
        edge:SetPoint(points[1])
        edge:SetPoint(points[2])
        if i <= 2 then edge:SetHeight(1.5) else edge:SetWidth(1.5) end
    end

    local card = CreateFrame("Frame", nil, root)
    card:SetFrameLevel(root:GetFrameLevel() + 2)
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    C.Shadow(card, 16)
    C.Panel(card, "raised", 20)
    local counter = C.Text(card, "", "captionFontSize", "muted")
    counter:SetPoint("TOPLEFT", 18, -19)
    local body = C.Text(card, "", "bodyFontSize", "text", 300, "bodyLineHeight")
    body:SetPoint("TOPLEFT", 18, -46)
    body:SetWordWrap(true)
    local skip = C.Button(card, "", 74, function() guide:Stop() end, { variant = "text", height = 30 })
    skip:SetPoint("TOPRIGHT", -10, -8)
    local next = C.Button(card, "", 96, function() guide:Move(1) end, { variant = "primary" })
    next:SetPoint("BOTTOMRIGHT", -18, 14)
    local prev = C.Button(card, "", 96, function() guide:Move(-1) end)
    prev:SetPoint("RIGHT", next, "LEFT", -8, 0)
    self.steps = { root = root, shades = shades, border = border, card = card,
        counter = counter, body = body, skip = skip, next = next, prev = prev }
end

local function CardPosition(root, cardWidth, cardHeight, left, top, right, bottom)
    local originX, originY = root:GetLeft(), root:GetTop()
    local scale = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local inset, gap = 8, 12
    local minX, minY = inset - originX, originY - UIParent:GetHeight() / scale + inset
    local maxX, maxY = UIParent:GetWidth() / scale - originX - cardWidth - inset, originY - cardHeight - inset
    local x = Clamp((left + right - cardWidth) / 2, minX, maxX)
    local y = Clamp((top + bottom - cardHeight) / 2, minY, maxY)
    if right + gap <= maxX then return right + gap, y end
    if left - cardWidth - gap >= minX then return left - cardWidth - gap, y end
    if bottom + gap <= maxY then return x, bottom + gap end
    if top - cardHeight - gap >= minY then return x, top - cardHeight - gap end
    return Clamp(right - cardWidth, minX, maxX), Clamp(bottom - cardHeight, minY, maxY)
end

function View:LayoutStep()
    local step = self.steps
    if not step or not step.root:IsShown() then return end
    local root, target = step.root, step.target
    local width, height = root:GetSize()
    if width <= 0 or height <= 0 or not root:GetLeft() or not root:GetTop() then return end
    local x, y, w, h = ReadRect(target, root)
    local shades, border = step.shades, step.border
    local left, top, right, bottom
    if x then
        left, top = Clamp(x - 5, 0, width), Clamp(y - 5, 0, height)
        right, bottom = Clamp(x + w + 5, 0, width), Clamp(y + h + 5, 0, height)
    else
        left, top, right, bottom = 0, 0, width, height
    end
    Put(shades[1], 0, 0, width, top)
    Put(shades[2], 0, bottom, width, height - bottom)
    Put(shades[3], 0, top, left, bottom - top)
    Put(shades[4], right, top, width - right, bottom - top)
    Put(border, left, top, x and right - left or 0, x and bottom - top or 0)

    local cardWidth = math.min(344, UIParent:GetWidth() * UIParent:GetEffectiveScale() / root:GetEffectiveScale() - 24)
    local stepText = T(step.key)
    local fontPath, fontScale = self.ctx.fontPath, self.ctx.fontScale
    if step.measuredWidth ~= cardWidth or step.measuredText ~= stepText
        or step.fontPath ~= fontPath or step.fontScale ~= fontScale then
        self.ctx:SetText(step.body, stepText)
        step.body:SetWidth(cardWidth - 36)
        step.cardHeight = math.max(140, math.ceil(step.body:GetStringHeight()) + 104)
        step.measuredWidth, step.measuredText, step.fontPath, step.fontScale = cardWidth, stepText, fontPath, fontScale
    end
    local cardX, cardY = CardPosition(root, cardWidth, step.cardHeight, left, top, right, bottom)
    Put(step.card, cardX, cardY, cardWidth, step.cardHeight)
end

function View:ShowStep(host, guide, target, key, index, count)
    if not self.steps then self:BuildSteps(host, guide) end
    if self.welcome then self.welcome.card:Hide() end
    self.mode = "step"
    local step, ctx = self.steps, self.ctx
    step.target, step.key = target, key
    ctx:SetText(step.counter, T("counter", index, count))
    ctx:SetText(step.skip.label, T("skip"))
    ctx:SetText(step.next.label, T(index == count and "finish" or "next"))
    ctx:SetText(step.prev.label, T("prev"))
    step.prev:SetAvailable(index > 1)
    step.root:Show()
    self:LayoutStep()
end

function View:HideStep()
    if self.steps then
        self.steps.root:Hide()
        self.steps.target = nil
    end
end

function View:Hide()
    self.mode = nil
    if self.welcome then self.welcome.card:Hide() end
    self:HideStep()
end
