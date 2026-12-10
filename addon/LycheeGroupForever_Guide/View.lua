local addonName, private = ...
local A = _G.LycheeGroupForever
local T = private.Text
local View = {}
View.__index = View
private.View = View

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function BlockScroll() end

local function Put(frame, x, y, width, height)
    if width <= 0.5 or height <= 0.5 then
        if frame:IsShown() then frame:Hide() end
        return
    end
    if frame._gx ~= x or frame._gy ~= y then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", frame:GetParent(), "TOPLEFT", x, -y)
        frame._gx, frame._gy = x, y
    end
    if frame._gw ~= width or frame._gh ~= height then
        frame:SetSize(width, height)
        frame._gw, frame._gh = width, height
    end
    if not frame:IsShown() then frame:Show() end
end

local function ReadRect(frame, relative, pad, out)
    out.valid = false
    if not frame or not frame:IsVisible() then return out end
    local left, top = frame:GetLeft(), frame:GetTop()
    local originX, originY = relative:GetLeft(), relative:GetTop()
    if not (left and top and originX and originY) then return out end
    local scale = frame:GetEffectiveScale() / relative:GetEffectiveScale()
    local rw, rh = relative:GetWidth(), relative:GetHeight()
    pad = pad or 4
    out.left = Clamp(left * scale - originX - pad, 0, rw)
    out.top = Clamp(originY - top * scale - pad, 0, rh)
    out.right = Clamp(left * scale - originX + frame:GetWidth() * scale + pad, 0, rw)
    out.bottom = Clamp(originY - top * scale + frame:GetHeight() * scale + pad, 0, rh)
    out.valid = out.right > out.left + 1 and out.bottom > out.top + 1
    return out
end

local function Overlaps(x, y, w, h, rect)
    return rect and rect.valid and x < rect.right and x + w > rect.left and y < rect.bottom and y + h > rect.top
end

local function PushUniqueSorted(list, val)
    for index = 1, #list do
        if math.abs(list[index] - val) < 0.5 then return end
    end
    list[#list + 1] = val
    table.sort(list)
end

local function LayoutShades(shades, width, height, hole1, hole2)
    local used = 0
    local function Emit(x, y, w, h)
        if w <= 0.5 or h <= 0.5 then return end
        used = used + 1
        if shades[used] then Put(shades[used], x, y, w, h) end
    end

    if not hole1.valid and not (hole2 and hole2.valid) then
        Emit(0, 0, width, height)
    elseif not (hole2 and hole2.valid) then
        Emit(0, 0, width, hole1.top)
        Emit(0, hole1.bottom, width, height - hole1.bottom)
        Emit(0, hole1.top, hole1.left, hole1.bottom - hole1.top)
        Emit(hole1.right, hole1.top, width - hole1.right, hole1.bottom - hole1.top)
    else
        local ys = { 0, height }
        if hole1.valid then
            PushUniqueSorted(ys, hole1.top)
            PushUniqueSorted(ys, hole1.bottom)
        end
        if hole2.valid then
            PushUniqueSorted(ys, hole2.top)
            PushUniqueSorted(ys, hole2.bottom)
        end
        for band = 1, #ys - 1 do
            local y1, y2 = ys[band], ys[band + 1]
            local bh = y2 - y1
            if bh > 0.5 then
                local midY = (y1 + y2) * 0.5
                local aIn = hole1.valid and midY > hole1.top and midY < hole1.bottom
                local bIn = hole2.valid and midY > hole2.top and midY < hole2.bottom
                if not aIn and not bIn then
                    Emit(0, y1, width, bh)
                elseif aIn and not bIn then
                    Emit(0, y1, hole1.left, bh)
                    Emit(hole1.right, y1, width - hole1.right, bh)
                elseif bIn and not aIn then
                    Emit(0, y1, hole2.left, bh)
                    Emit(hole2.right, y1, width - hole2.right, bh)
                else
                    local l1, r1 = hole1.left, hole1.right
                    local l2, r2 = hole2.left, hole2.right
                    if l2 < l1 then l1, r1, l2, r2 = l2, r2, l1, r1 end
                    if l2 <= r1 then
                        local mergedR = math.max(r1, r2)
                        Emit(0, y1, l1, bh)
                        Emit(mergedR, y1, width - mergedR, bh)
                    else
                        Emit(0, y1, l1, bh)
                        Emit(r1, y1, l2 - r1, bh)
                        Emit(r2, y1, width - r2, bh)
                    end
                end
            end
        end
    end

    for index = used + 1, #shades do
        if shades[index]:IsShown() then shades[index]:Hide() end
    end
end

local function CreateHighlightBorder(parent, color, thickness)
    local frame = CreateFrame("Frame", nil, parent)
    frame:EnableMouse(false)
    local specs = {
        { "TOPLEFT", "TOPRIGHT", true },
        { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT", false },
        { "TOPRIGHT", "BOTTOMRIGHT", false },
    }
    for _, spec in ipairs(specs) do
        local edge = frame:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
        edge:SetPoint(spec[1])
        edge:SetPoint(spec[2])
        if spec[3] then edge:SetHeight(thickness) else edge:SetWidth(thickness) end
    end
    frame:Hide()
    return frame
end

function View:New()
    local ctx = A.UI and A.UI.context or A.Appearance:CreateContext("main")
    return setmetatable({ ctx = ctx }, self)
end

function View:BuildWelcome(guide)
    local C = self.ctx.C
    local card = CreateFrame("Frame", nil, UIParent)
    card:Hide()
    card:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    card:SetFrameStrata("FULLSCREEN_DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    C.Shadow(card, 24)
    C.Panel(card, "raised", 24)
    local anchor = CreateFrame("Frame", nil, card)
    anchor:SetSize(72, 72)
    anchor:SetPoint("TOP", 0, -26)
    local logo = C.Icon(anchor, 72)
    logo:SetTexture(A.Media("brand-logo.tga"), nil, nil, "TRILINEAR")
    local service = A.BrandMotion
    local motion = service and service:CreateBrandMotion(self.ctx, logo, anchor, 72)
        or A:CreateBrandMotion(self.ctx, logo, anchor, 72)
    motion:Stop()
    anchor:EnableMouseMotion(true)
    anchor:SetScript("OnEnter", function() motion:Play() end)
    card:SetScript("OnHide", function() motion:Stop() end)
    local title = C.Text(card, "", "font20", "text", 360)
    title:SetPoint("TOP", anchor, "BOTTOM", 0, -12)
    title:SetJustifyH("CENTER")
    local body = C.Text(card, "", "font14", "muted", 360, "line20")
    body:SetPoint("TOP", title, "BOTTOM", 0, -8)
    body:SetJustifyH("CENTER")
    body:SetWordWrap(true)
    local start = C.Button(card, "", 148, function() guide:Start() end, { variant = "primary", height = 40, radius = 20 })
    start:SetPoint("BOTTOM", 0, 22)
    local skip = C.Button(card, "", 68, function() guide:Stop() end, { variant = "text", height = 30 })
    skip:SetPoint("TOPRIGHT", -10, -8)
    self.welcome = { card = card, title = title, body = body, start = start, skip = skip, motion = motion }
end

function View:ShowWelcome(guide)
    if not self.welcome then self:BuildWelcome(guide) end
    self:HideStep()
    self:HideComplete()
    self.mode = "welcome"
    self:LayoutWelcome()
    self.welcome.card:Show()
    self.welcome.motion:Play()
end

function View:LayoutWelcome()
    local welcome, ctx = self.welcome, self.ctx
    if not welcome then return end
    local width = math.min(410, UIParent:GetWidth() - 32)
    ctx:SetText(welcome.title, T("welcomeTitle"))
    ctx:SetText(welcome.body, T("welcomeBody"))
    ctx:SetText(welcome.start.label, T("start"))
    ctx:SetText(welcome.skip.label, T("skip"))
    welcome.title:SetWidth(width - 48)
    welcome.body:SetWidth(width - 48)
    local h = 26 + 72 + 12 + math.ceil(welcome.title:GetStringHeight()) + 8 + math.ceil(welcome.body:GetStringHeight()) + 80
    welcome.card:SetSize(width, math.max(256, h))
end

function View:BuildComplete(guide)
    local C = self.ctx.C
    local card = CreateFrame("Frame", nil, UIParent)
    card:Hide()
    card:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    card:SetFrameStrata("FULLSCREEN_DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    C.Shadow(card, 24)
    C.Panel(card, "raised", 24)
    local anchor = CreateFrame("Frame", nil, card)
    anchor:SetSize(60, 60)
    anchor:SetPoint("TOP", 0, -24)
    local logo = C.Icon(anchor, 60)
    logo:SetTexture(A.Media("brand-logo.tga"), nil, nil, "TRILINEAR")
    local service = A.BrandMotion
    local motion = service and service:CreateBrandMotion(self.ctx, logo, anchor, 60)
        or A:CreateBrandMotion(self.ctx, logo, anchor, 60)
    motion:Stop()
    card:SetScript("OnHide", function() motion:Stop() end)
    local title = C.Text(card, "", "font20", "text", 360)
    title:SetPoint("TOP", anchor, "BOTTOM", 0, -10)
    title:SetJustifyH("CENTER")
    local body = C.Text(card, "", "font14", "muted", 360, "line20")
    body:SetPoint("TOP", title, "BOTTOM", 0, -8)
    body:SetJustifyH("CENTER")
    body:SetWordWrap(true)
    local tipBox = CreateFrame("Frame", nil, card)
    tipBox:SetPoint("TOP", body, "BOTTOM", 0, -14)
    C.Panel(tipBox, "surfaceContainer", 12)
    local tips = C.Text(tipBox, "", "font13", "muted", 336, "line20")
    tips:SetPoint("TOPLEFT", 14, -10)
    tips:SetWordWrap(true)
    local okBtn = C.Button(card, "", 148, function() guide:Stop() end, { variant = "primary", height = 40, radius = 20 })
    okBtn:SetPoint("BOTTOM", 0, 22)
    self.complete = { card = card, title = title, body = body, tipBox = tipBox, tips = tips, okBtn = okBtn, motion = motion }
end

function View:ShowComplete(guide)
    if not self.complete then self:BuildComplete(guide) end
    self:HideStep()
    if self.welcome then self.welcome.card:Hide() end
    self.mode = "complete"
    self:LayoutComplete()
    self.complete.card:Show()
    self.complete.motion:Play()
end

function View:LayoutComplete()
    local comp, ctx = self.complete, self.ctx
    if not comp then return end
    local width = math.min(420, UIParent:GetWidth() - 32)
    ctx:SetText(comp.title, T("doneTitle"))
    ctx:SetText(comp.body, T("doneBody"))
    ctx:SetText(comp.tips, T("doneTips"))
    ctx:SetText(comp.okBtn.label, T("doneStart"))
    comp.title:SetWidth(width - 48)
    comp.body:SetWidth(width - 48)
    local boxW = width - 48
    comp.tips:SetWidth(boxW - 28)
    local tipH = math.ceil(comp.tips:GetStringHeight()) + 20
    comp.tipBox:SetSize(boxW, tipH)
    local h = 24 + 72 + 10 + math.ceil(comp.title:GetStringHeight()) + 8 + math.ceil(comp.body:GetStringHeight()) + 14 + tipH + 80
    comp.card:SetSize(width, math.max(296, h))
end

function View:HideComplete()
    if self.complete then self.complete.card:Hide() end
end

function View:BuildSteps(host, guide)
    local C, theme = self.ctx.C, self.ctx.Theme
    local root = CreateFrame("Frame", nil, host)
    root:Hide()
    root:SetAllPoints(host)
    root:SetFrameStrata("FULLSCREEN_DIALOG")
    root:SetFrameLevel(host:GetFrameLevel() + 120)
    root:EnableMouse(false)

    local shades = {}
    for i = 1, 12 do
        local shade = CreateFrame("Frame", nil, root)
        shade:SetFrameLevel(root:GetFrameLevel() + 1)
        shade:EnableMouse(true)
        shade:EnableMouseWheel(true)
        shade:SetScript("OnMouseWheel", BlockScroll)
        C.Fill(shade, { 0, 0, 0, .62 })
        shades[i] = shade
    end

    local border = CreateHighlightBorder(root, theme.brand, 2)
    border:SetFrameStrata("TOOLTIP")
    border:SetFrameLevel(root:GetFrameLevel() + 2)

    local revealBorder = CreateHighlightBorder(root, { 1, 1, 1, .22 }, 1)
    revealBorder:SetFrameLevel(root:GetFrameLevel() + 2)

    local badge = CreateFrame("Frame", nil, root)
    badge:SetFrameLevel(root:GetFrameLevel() + 4)
    badge:SetPoint("TOPRIGHT", root, "TOPRIGHT", -64, -14)
    badge:SetSize(84, 24)
    C.Panel(badge, "secondaryContainer", 12)
    local badgeText = C.Text(badge, T("demoBanner"), "font12", "brand")
    badgeText:SetPoint("CENTER")

    local card = CreateFrame("Frame", nil, root)
    card:SetFrameStrata("TOOLTIP")
    card:SetFrameLevel(root:GetFrameLevel() + 10)
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", BlockScroll)
    C.Shadow(card, 16)
    C.Panel(card, "raised", 16)

    local counter = C.Text(card, "", "font12", "muted")
    counter:SetPoint("TOPLEFT", 16, -14)

    local skip = C.Button(card, "", 56, function() guide:Stop() end, { variant = "text", height = 26 })
    skip:SetPoint("TOPRIGHT", -8, -8)

    local title = C.Text(card, "", "font16", "text", 268)
    title:SetPoint("TOPLEFT", 16, -34)
    title:SetWordWrap(true)

    local body = C.Text(card, "", "font14", "muted", 268, "line20")
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    body:SetWordWrap(true)

    local nextBtn = C.Button(card, "", 32, function() guide:Move(1) end, { variant = "tonal", height = 30, radius = 15 })
    nextBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    local nextIcon = C.Icon(nextBtn, 12)
    nextIcon:SetTexture(theme.media .. "chevron.tga")
    nextIcon:SetVertexColor(unpack(theme.muted))
    nextIcon:SetPoint("CENTER", 1, 0)
    nextBtn.chevron = nextIcon
    nextBtn:HookScript("OnEnter", function(btn)
        if btn.chevron and btn.chevron:IsShown() then
            btn.chevron:SetVertexColor(theme.text[1], theme.text[2], theme.text[3], 1)
        end
    end)
    nextBtn:HookScript("OnLeave", function(btn)
        if btn.chevron and btn.chevron:IsShown() then
            btn.chevron:SetVertexColor(unpack(theme.muted))
        end
    end)

    local prevBtn = C.Button(card, "", 30, function() guide:Move(-1) end, { variant = "tonal", height = 30, radius = 15 })
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)
    local prevIcon = C.Icon(prevBtn, 12)
    prevIcon:SetTexture(theme.media .. "chevron.tga")
    prevIcon:SetRotation(math.pi)
    prevIcon:SetVertexColor(unpack(theme.muted))
    prevIcon:SetPoint("CENTER", -1, 0)
    prevBtn.chevron = prevIcon
    prevBtn:HookScript("OnEnter", function(btn)
        btn.chevron:SetVertexColor(theme.text[1], theme.text[2], theme.text[3], 1)
    end)
    prevBtn:HookScript("OnLeave", function(btn)
        btn.chevron:SetVertexColor(unpack(theme.muted))
    end)

    local dots = {}
    for index = 1, 8 do
        local dot = card:CreateTexture(nil, "ARTWORK")
        dot:SetTexture(theme.media .. "circle.tga")
        dot:Hide()
        dots[index] = dot
    end

    self.steps = {
        root = root, shades = shades, border = border, revealBorder = revealBorder,
        badge = badge, badgeText = badgeText,
        card = card, counter = counter, title = title, body = body,
        skip = skip, nextBtn = nextBtn, prevBtn = prevBtn, dots = dots,
        hole1 = { valid = false }, hole2 = { valid = false }, avoid = { valid = false },
    }
end

local function OverlapArea(x, y, w, h, rect)
    if not (rect and rect.valid) then return 0 end
    local ox = math.max(0, math.min(x + w, rect.right) - math.max(x, rect.left))
    local oy = math.max(0, math.min(y + h, rect.bottom) - math.max(y, rect.top))
    return ox * oy
end

local function ChooseCardPos(root, cw, ch, h1, h2, avoid)
    local rw, rh = root:GetWidth(), root:GetHeight()
    local gap, margin = 12, 10
    local cx = h1.valid and (h1.left + h1.right - cw) * 0.5 or (rw - cw) * 0.5
    local cy = h1.valid and (h1.top + h1.bottom - ch) * 0.5 or (rh - ch) * 0.5
    local minX, maxX = margin, math.max(margin, rw - cw - margin)
    local minY, maxY = margin, math.max(margin, rh - ch - margin)

    local candidates = {}
    local function Push(x, y)
        candidates[#candidates + 1] = { x, y }
    end

    if h1.valid then
        Push(h1.right + gap, Clamp(cy, minY, maxY))
        Push(h1.left - cw - gap, Clamp(cy, minY, maxY))
        Push(Clamp(cx, minX, maxX), h1.bottom + gap)
        Push(Clamp(cx, minX, maxX), h1.top - ch - gap)
        Push(h1.right + gap, h1.top)
        Push(h1.left - cw - gap, h1.top)
        Push(Clamp(h1.left, minX, maxX), h1.bottom + gap)
        Push(Clamp(h1.right - cw, minX, maxX), h1.top - ch - gap)
    end

    if h2 and h2.valid then
        local uLeft = h1.valid and math.min(h1.left, h2.left) or h2.left
        local uTop = h1.valid and math.min(h1.top, h2.top) or h2.top
        local uRight = h1.valid and math.max(h1.right, h2.right) or h2.right
        local uBottom = h1.valid and math.max(h1.bottom, h2.bottom) or h2.bottom
        local ucx = (uLeft + uRight - cw) * 0.5
        local ucy = (uTop + uBottom - ch) * 0.5
        Push(Clamp(ucx, minX, maxX), uBottom + gap)
        Push(uRight + gap, Clamp(ucy, minY, maxY))
        Push(uLeft - cw - gap, Clamp(ucy, minY, maxY))
        Push(Clamp(ucx, minX, maxX), uTop - ch - gap)
        Push(uRight + gap, Clamp(uTop, minY, maxY))
        Push(uLeft - cw - gap, Clamp(uTop, minY, maxY))
        Push(uRight + gap, Clamp(uBottom - ch, minY, maxY))
        Push(uLeft - cw - gap, Clamp(uBottom - ch, minY, maxY))
    end

    Push(maxX, maxY)
    Push(minX, maxY)
    Push(maxX, minY)
    Push(minX, minY)

    for _, cand in ipairs(candidates) do
        local x, y = cand[1], cand[2]
        if x >= minX and x <= maxX and y >= minY and y <= maxY
            and not Overlaps(x, y, cw, ch, h1)
            and not Overlaps(x, y, cw, ch, h2)
            and not Overlaps(x, y, cw, ch, avoid) then
            return x, y
        end
    end

    local bestX, bestY, bestPenalty = nil, nil, math.huge
    for _, cand in ipairs(candidates) do
        local x, y = Clamp(cand[1], minX, maxX), Clamp(cand[2], minY, maxY)
        if not Overlaps(x, y, cw, ch, h1) then
            local penalty = OverlapArea(x, y, cw, ch, h2) + OverlapArea(x, y, cw, ch, avoid) * 2
            if penalty < bestPenalty then
                bestPenalty, bestX, bestY = penalty, x, y
                if penalty == 0 then return x, y end
            end
        end
    end
    if bestX then return bestX, bestY end
    return Clamp(rw - cw - 16, minX, maxX), Clamp(rh - ch - 16, minY, maxY)
end

function View:LayoutStep()
    local step = self.steps
    if not step or not step.root:IsShown() then return end
    local root = step.root
    local width, height = root:GetSize()
    if width <= 0 or height <= 0 or not root:GetLeft() or not root:GetTop() then return end

    local h1 = ReadRect(step.target, root, step.pad or 4, step.hole1)
    local h2 = ReadRect(step.reveal, root, 4, step.hole2)
    local avoid = ReadRect(step.avoidTarget, root, 6, step.avoid)

    LayoutShades(step.shades, width, height, h1, h2)

    if h1.valid then
        Put(step.border, h1.left, h1.top, h1.right - h1.left, h1.bottom - h1.top)
    else
        step.border:Hide()
    end
    if h2.valid then
        Put(step.revealBorder, h2.left, h2.top, h2.right - h2.left, h2.bottom - h2.top)
    else
        step.revealBorder:Hide()
    end

    local cardWidth = math.min(300, math.max(244, width - 32))
    local innerW = cardWidth - 32
    local titleText = T(step.copyKey .. "Title")
    local bodyText = T(step.copyKey .. "Body")
    local ctx = self.ctx
    if step.mWidth ~= cardWidth or step.mKey ~= step.copyKey or step.mFont ~= ctx.fontPath or step.mScale ~= ctx.fontScale then
        ctx:SetText(step.title, titleText)
        ctx:SetText(step.body, bodyText)
        step.title:SetWidth(innerW)
        step.body:SetWidth(innerW)
        local th = math.ceil(step.title:GetStringHeight())
        local bh = math.ceil(step.body:GetStringHeight())
        step.cardHeight = math.max(114, 34 + th + 5 + bh + 52)
        step.mWidth, step.mKey, step.mFont, step.mScale = cardWidth, step.copyKey, ctx.fontPath, ctx.fontScale
    end

    local cardX, cardY = ChooseCardPos(root, cardWidth, step.cardHeight, h1, h2, avoid)
    Put(step.card, cardX, cardY, cardWidth, step.cardHeight)
end

function View:ShowStep(host, guide, opts)
    if not self.steps then self:BuildSteps(host, guide) end
    if self.welcome then self.welcome.card:Hide() end
    self:HideComplete()
    self.mode = "step"
    local step, ctx = self.steps, self.ctx
    step.target = opts.target
    step.reveal = opts.reveal
    step.avoidTarget = opts.avoid
    step.pad = opts.pad or 4
    step.copyKey = opts.copyKey
    ctx:SetText(step.counter, T("counter", opts.index, opts.count))
    ctx:SetText(step.badgeText, T("demoBanner"))
    ctx:SetText(step.skip.label, T("skip"))
    local isPrimary = opts.primaryNext == true
    if isPrimary then
        local nextLabel = opts.index == opts.count and "finish" or "next"
        ctx:SetText(step.nextBtn.label, T(nextLabel))
        step.nextBtn.label:Show()
        step.nextBtn.chevron:Hide()
        step.nextBtn:SetPrimary(true)
        step.nextBtn:SetWidth(76)
    else
        ctx:SetText(step.nextBtn.label, "")
        step.nextBtn.label:Hide()
        step.nextBtn.chevron:Show()
        step.nextBtn.chevron:SetVertexColor(unpack(ctx.Theme.muted))
        step.nextBtn:SetPrimary(false)
        step.nextBtn:SetWidth(30)
    end
    ctx:SetText(step.prevBtn.label, "")
    step.prevBtn.label:Hide()
    step.prevBtn.chevron:SetVertexColor(unpack(ctx.Theme.muted))
    step.prevBtn:SetShown(opts.index > 1)
    local x, theme = 16, ctx.Theme
    for i = 1, #step.dots do
        local dot = step.dots[i]
        if i <= opts.count then
            local active = i == opts.index
            local size = active and 7 or 5
            dot:ClearAllPoints()
            dot:SetPoint("LEFT", step.card, "BOTTOMLEFT", x, 27)
            dot:SetSize(size, size)
            if active then
                dot:SetVertexColor(theme.brand[1], theme.brand[2], theme.brand[3], 1)
            elseif i < opts.index then
                dot:SetVertexColor(theme.muted[1], theme.muted[2], theme.muted[3], 0.85)
            else
                dot:SetVertexColor(theme.outlineVariant[1], theme.outlineVariant[2], theme.outlineVariant[3], 0.65)
            end
            dot:Show()
            x = x + size + 6
        else
            dot:Hide()
        end
    end
    step.root:Show()
    self:LayoutStep()
end

function View:HideStep()
    if self.steps then
        self.steps.root:Hide()
        self.steps.border:Hide()
        self.steps.revealBorder:Hide()
        self.steps.target = nil
        self.steps.reveal = nil
        self.steps.avoidTarget = nil
    end
end

function View:Hide()
    self.mode = nil
    if self.welcome then self.welcome.card:Hide() end
    self:HideComplete()
    self:HideStep()
end
