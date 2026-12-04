local A = _G.LycheeGroupForever
local UI = A.UI

function UI:GetContext()
    if not self.context then
        self.context = A.Appearance:CreateContext("main", {
            text = self.L,
            onRowRelease = function(row)
                if UI.Tooltip:IsOwned(row) then UI:HideTooltip(true) end
            end,
            onRowLeave = function(row)
                if UI.Tooltip:IsOwned(row) then UI:HideTooltip() end
            end,
        })
        self.Theme, self.C = self.context.Theme, self.context.C
    end
    return self.context
end

function UI:GetTheme(scope)
    if scope and scope ~= "main" then return A.Appearance:GetTheme(scope) end
    return self:GetContext().Theme
end

function UI.productMedia(file)
    return A.Media(file or "")
end

function UI.uiMedia(file)
    return A.UIMedia(file or "")
end

function UI:SetText(region, text)
    self:GetContext():SetText(region, text)
end

function UI:Element(target, id, scope, slots, template, key)
    return self:GetContext().C.Element(target, id, { scope = scope, slots = slots, template = template, key = key })
end
