local UI = _G.LycheeGroupForever.UI

function UI:GetMotion()
    return self:GetContext().Motion
end

function UI:IsPresenceMoving()
    return self:GetMotion().phase ~= 1
end

function UI:RevealPage(container, parent, previousOrder, order)
    local motion, theme = self:GetMotion(), self:GetTheme()
    local direction = previousOrder and order < previousOrder and -1 or 1
    local distance = previousOrder and theme.windowPageMotionOffset or theme.windowFirstPageMotionOffset
    motion:Reveal(container, "TOPLEFT", parent, "TOPLEFT", 0, 0, direction * distance, 0, theme.windowPageMotionDuration)
end
