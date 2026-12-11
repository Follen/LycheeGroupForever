local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local API = A.API.Floating
A.Adapters = A.Adapters or {}
local R = {}
A.Adapters.Rurutia = R
local events = CreateFrame("Frame")
local popupBounds = {}
local watched = setmetatable({}, { __mode = "k" })

local function SavePoints(frame)
    local points = {}
    if not (frame and frame.GetNumPoints) then return points end
    for index = 1, frame:GetNumPoints() do
        local p, rel, rp, x, y = frame:GetPoint(index)
        if p then points[#points + 1] = { p, rel, rp, x, y } end
    end
    return points
end

local function RestorePoints(frame, points)
    if not (frame and points and #points > 0) then return end
    frame:ClearAllPoints()
    for _, pt in ipairs(points) do
        frame:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
    end
end

local function MeasureLabel(label)
    if not label then return 64 end
    local w = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth() or 64
    return math.max(36, math.ceil(w))
end

local function LogoSize(record, view)
    local qg = view and view.records and view.records.questguide
    local refIcon = qg and qg.active and qg.icon
    if refIcon then
        local ref = math.max(refIcon:GetWidth() or 23, refIcon:GetHeight() or 23)
        return math.max(22, math.min(30, math.floor(ref * 1.06 + 0.5)))
    end
    local raw = math.max(record.icon:GetWidth() or 32, record.icon:GetHeight() or 32)
    return math.max(22, math.min(30, raw))
end

local function AddNearbyFrame(frame, top, bottom)
    local y = frame and frame:IsVisible() and frame:GetTop()
    if not y then return end
    local scale = frame:GetEffectiveScale()
    local frameTop = y * scale
    if frameTop >= bottom and frameTop - frame:GetHeight() * scale <= top then
        popupBounds[#popupBounds + 1] = frame
    end
end

function R:RefreshPopupBounds(view)
    if not (self.record and view and view.records) then return end
    local frame = self.record.frame
    local frameTop = frame:GetTop()
    if not frameTop then return end
    local scale = frame:GetEffectiveScale()
    local top = frameTop * scale
    local height = frame:GetHeight() * scale
    wipe(popupBounds)
    for _, component in pairs(view.records) do
        AddNearbyFrame(component.frame, top + height, top - height * 2)
    end
    if view.microMenu and view.microMenu.frame then
        AddNearbyFrame(view.microMenu.frame, top + height, top - height * 2)
    end
    local markers = _G.RurutiaSuite and _G.RurutiaSuite.RaidMarker
    if markers and markers.view and markers.view.bar then
        AddNearbyFrame(markers.view.bar, top + height, top - height * 2)
    end
    API:SetPopupBounds(self, popupBounds)
end

function R:ApplyLayout(view)
    local record = self.record
    if not (record and view) then return end
    local qg = view.records and view.records.questguide
    local hb = view.records and view.records.handbook
    local qgActive = qg and qg.active and qg.frame and qg.frame:IsVisible()
    local hbActive = hb and hb.active and hb.frame and hb.frame:IsVisible()
    local ref = (qgActive and qg) or (hbActive and hb) or nil

    if ref and ref.frame then
        local refH = ref.frame:GetHeight()
        if refH and refH > 0 and record.frame:GetHeight() ~= refH then
            record.frame:SetHeight(refH)
        end
    end
    if ref and ref.text and ref.text.GetFont then
        local fp, fs, ff = ref.text:GetFont()
        if fp and fs then record.text:SetFont(fp, fs, ff) end
    end

    local logo = LogoSize(record, view)
    API:Refresh(self, logo)
    local textWidth = MeasureLabel(record.text)
    local visualLogo = math.ceil(logo * 0.92)
    local width = math.max(77, visualLogo + textWidth + 10)
    record.frame:SetWidth(width)
    record.text:SetWidth(textWidth + 2)
    record.text:SetWordWrap(false)
    record.text:ClearAllPoints()
    record.text:SetPoint("RIGHT", record.frame, "RIGHT", -2, 0)
    record.text:SetJustifyH("RIGHT")

    if qgActive then
        if self.qgRecord ~= qg then
            if self.qgRecord and self.qgPoints then RestorePoints(self.qgRecord.frame, self.qgPoints) end
            self.qgRecord = qg
            self.qgPoints = SavePoints(qg.frame)
        end
        if self.originalPoints and #self.originalPoints > 0 then
            RestorePoints(qg.frame, self.originalPoints)
        elseif hbActive then
            qg.frame:ClearAllPoints()
            qg.frame:SetPoint("RIGHT", hb.frame, "LEFT", -6, 0)
        end
        record.frame:ClearAllPoints()
        record.frame:SetPoint("RIGHT", qg.frame, "LEFT", -10, 0)
    else
        if self.qgRecord and self.qgPoints then
            RestorePoints(self.qgRecord.frame, self.qgPoints)
            self.qgRecord, self.qgPoints = nil, nil
        end
        if hbActive then
            record.frame:ClearAllPoints()
            record.frame:SetPoint("RIGHT", hb.frame, "LEFT", -6, 0)
        elseif self.originalPoints and #self.originalPoints > 0 then
            RestorePoints(record.frame, self.originalPoints)
        end
    end
end

function R:Restore()
    local record = self.record
    if not record then return end
    self.record, self.view = nil, nil
    wipe(popupBounds)
    if self.font then self.font:Unsubscribe(self); self.font = nil end
    if record.frame:GetScript("OnClick") == self.click then
        record.frame:SetScript("OnClick", self.originalClick)
    end
    self.click, self.originalClick = nil, nil
    if self.qgRecord and self.qgPoints then
        RestorePoints(self.qgRecord.frame, self.qgPoints)
    end
    self.qgRecord, self.qgPoints = nil, nil
    if self.originalWidth then record.frame:SetWidth(self.originalWidth) end
    if self.originalHeight then record.frame:SetHeight(self.originalHeight) end
    if self.originalTextWidth then record.text:SetWidth(self.originalTextWidth) end
    if self.originalPoints then RestorePoints(record.frame, self.originalPoints) end
    if self.originalTextPoints then RestorePoints(record.text, self.originalTextPoints) end
    self.originalWidth, self.originalHeight, self.originalTextWidth, self.originalPoints, self.originalTextPoints = nil, nil, nil, nil, nil
    record.icon:SetShown(self.iconShown)
    record.text:SetText(self.originalText)
    self.iconShown, self.originalText = nil, nil
end

function R:Release()
    API:Detach(self)
end

function R:Sync(view)
    local suite = _G.RurutiaSuite
    view = view or suite and suite.TopBar and suite.TopBar.view
    local record = view and view.records and view.records.meetingstone
    if record and not watched[record] then
        watched[record] = true
        record.frame:HookScript("OnShow", function() R:Sync() end)
        record.frame:HookScript("OnHide", function() if R.record == record then R:Release() end end)
    end
    if not API:IsAvailable() or not record or not record.active or not record.frame:IsVisible() then
        self:Release()
        return
    end
    if self.record ~= record then
        self:Release()
        self.record, self.view = record, view
        self.iconShown, self.originalText = record.icon:IsShown(), record.text:GetText()
        self.originalWidth = record.frame:GetWidth()
        self.originalHeight = record.frame:GetHeight()
        self.originalTextWidth = record.text:GetWidth()
        self.originalPoints = SavePoints(record.frame)
        self.originalTextPoints = SavePoints(record.text)
        local attached = API:Attach(self, record.frame, LogoSize(record, view), record.text, function() R:Restore() end)
        if not attached then self:Restore(); return end
        self.font = suite and suite.Font
        if self.font then
            self.font:Subscribe(self, function(_, font, role, name, path)
                if role == "interface" then
                    font:ApplyFontString(record.text, path)
                    R:ApplyLayout(R.view)
                end
            end)
        end
    else
        self.view = view
    end
    if record.frame:GetScript("OnClick") ~= self.click then
        self.originalClick = record.frame:GetScript("OnClick")
        self.click = function(button, mouseButton, ...)
            if mouseButton == "LeftButton" then return API:Toggle() end
            if R.originalClick then return R.originalClick(button, mouseButton, ...) end
        end
        record.frame:SetScript("OnClick", self.click)
    end
    if watched[record] ~= "hover" then
        watched[record] = "hover"
        record.frame:HookScript("OnEnter", function()
            if R.record ~= record then return end
            R:RefreshPopupBounds(R.view)
            if R.view and R.view.HideTooltip then R.view:HideTooltip() end
            API:ShowPopup(R)
        end)
        record.frame:HookScript("OnLeave", function()
            if R.record == record then API:HidePopup(R) end
        end)
    end
    record.icon:Hide()
    self:ApplyLayout(view)
    self:RefreshPopupBounds(view)
end

function R:Initialize()
    events:UnregisterEvent("PLAYER_LOGIN")
    local suite = _G.RurutiaSuite
    local viewClass = suite and suite.TopBarViewClass
    if not viewClass or not viewClass.RefreshQuick or not viewClass.ShowComponent or not viewClass.HideAll then
        if C_AddOns.GetAddOnMetadata("RurutiaSuite", "Version") then events:RegisterEvent("ADDON_LOADED") end
        return
    end
    events:UnregisterEvent("ADDON_LOADED")
    if not self.hooked then
        self.hooked = true
        hooksecurefunc(viewClass, "RefreshQuick", function(view, key)
            if key == "meetingstone" or key == "questguide" or key == "handbook" then R:Sync(view) end
        end)
        hooksecurefunc(viewClass, "ShowComponent", function(view, key)
            if key == "meetingstone" or key == "questguide" or key == "handbook" then R:Sync(view) end
        end)
        hooksecurefunc(viewClass, "HideAll", function() R:Release() end)
    end
    if not self.unsubscribe then
        self.unsubscribe = API:Subscribe(function(status)
            if R.available ~= status.available then
                R.available = status.available
                R.lastText = status.text
                R:Sync()
            elseif R.record and R.lastText ~= status.text then
                R.lastText = status.text
                R:ApplyLayout(R.view)
                R:RefreshPopupBounds(R.view)
            end
        end)
    end
    self:Sync()
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then events:UnregisterEvent(event)
    elseif name ~= "RurutiaSuite" then return end
    R:Initialize()
end)
