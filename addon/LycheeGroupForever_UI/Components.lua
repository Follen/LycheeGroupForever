local A = _G.LycheeGroupForever
local UI = A.UI
local clean = A.Platform.Compat.CleanValue
local World = A.Platform.WorldData
local Components = {}
UI.Components = Components

local roleFiles = { TANK = "role-tank", HEALER = "role-healer", DAMAGER = "role-dps" }
local factionFiles = { Alliance = "faction-alliance", Horde = "faction-horde" }
local categories = { [2] = "tower", [114] = "flag", [116] = "mountain", [118] = "pvp-battleground", [120] = "flag" }
local classAtlases = {}

function UI:SetRoleIcon(icon, role)
    local file = roleFiles[clean(role)]
    icon:SetTexture(file and self.productMedia(file .. ".tga"))
    icon:SetTexCoord(0, 1, 0, 1)
    return file ~= nil
end

function UI:SetFactionIcon(icon, member)
    local faction = member and (clean(member.faction) or clean(member.factionGroup) or clean(member.leaderFactionGroup))
    if type(faction) == "number" then faction = PLAYER_FACTION_GROUP and PLAYER_FACTION_GROUP[faction] end
    local file = factionFiles[faction]
    icon:SetTexture(file and self.uiMedia(file .. ".tga"))
    icon:SetShown(file ~= nil)
    return file ~= nil
end

function UI:SetCategoryIcon(icon, categoryID)
    local kind = categories[tonumber(clean(categoryID))] or "flag"
    local media = kind == "pvp-battleground" and self.uiMedia or self.productMedia
    icon:SetTexture(media(kind .. ".tga"))
    icon:SetTexCoord(0, 1, 0, 1)
end

function UI:SetActivityIcon(icon, activity)
    local iconFile = activity and clean(activity.icon or activity.iconFileID)
    if iconFile then self:GetContext():SetGameTexture(icon, iconFile)
    else self:SetCategoryIcon(icon, activity and activity.categoryID) end
end

function UI:ClassColor(class)
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = colors and colors[clean(class)]
    if color then return color.r, color.g, color.b end
    return unpack(self:GetTheme().text)
end

function Components.GetRole(member)
    if not member then return end
    local role = clean(member.assignedRole) or clean(member.role)
    if roleFiles[role] then return role end
end

function Components.GetSpec(member)
    if not member then return end
    local class = clean(member.class) or clean(member.classFile)
    local specID, specName = clean(member.specID), clean(member.specName)
    local _, name, icon = World.GetSpec(specID)
    if not icon and specName then _, name, icon = World.FindSpec(class, specName) end
    return specName or name, icon
end

function UI:SpecName(member)
    return Components.GetSpec(member)
end

function UI:SetMemberIcon(icon, member)
    local context = self:GetContext()
    local _, texture = Components.GetSpec(member)
    local class = member and (clean(member.class) or clean(member.classFile))
    local atlas
    if not texture and World.ClassIDs[class] then
        atlas = classAtlases[class]
        if atlas == nil then
            local candidate = "groupfinder-icon-class-" .. class:lower()
            atlas = C_Texture.GetAtlasInfo(candidate) and candidate or false
            classAtlases[class] = atlas
        end
    end
    if texture then context:SetGameTexture(icon, texture)
    elseif atlas then context:SetGameAtlas(icon, atlas)
    elseif not self:SetRoleIcon(icon, Components.GetRole(member)) then
        context:SetGameTexture(icon, "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    local mask = A:GetSetting("memberIconShape") == "circle" and self.uiMedia("member-circle-mask.tga")
        or context.Theme.media .. "icon-mask.tga"
    context:RoundIcon(icon, mask)
end

function UI:CreateRoleButton(parent, role, width, text, action)
    local C, theme = self:GetContext().C, self:GetTheme()
    local button = C.Button(parent, text, width, action)
    local icon = C.Icon(button, theme.roleButtonIconSize)
    icon:SetPoint("LEFT", theme.roleButtonInset, 0)
    self:SetRoleIcon(icon, role)
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", icon, "RIGHT", theme.roleButtonGap, 0)
    if not width then button:SetWidth(button.label:GetStringWidth() + theme.roleButtonReserve) end
    button.roleIcon = icon
    return button
end

function Components.Header(parent, text, x, y, width, alignment)
    return UI:GetContext().C.Header(parent, text, x, y, width, alignment)
end

function Components.CreateChip(parent, text, color)
    local context = UI:GetContext()
    local C = context.C
    local chip = CreateFrame("Frame", nil, parent)
    C.Panel(chip, "secondaryContainer", 8)
    chip.label = C.Text(chip, "", "font12", color or "text")
    chip.label:SetPoint("CENTER")
    function chip:SetLabel(value)
        context:SetText(self.label, value)
        self:LayoutFonts()
    end
    function chip:LayoutFonts()
        self:SetSize(math.ceil(self.label:GetStringWidth()) + 16, context:GetLineHeight("line18") + 4)
    end
    context.fontLayouts[chip] = true
    chip:SetLabel(text)
    return chip
end

function Components.BadgeColor(id)
    if id == "positive" or id == "recommended" then return "good" end
    if id == "caution" or id == "blocked" then return "warning" end
    return "muted"
end

function Components.CreateBadge(parent, id, label)
    return Components.CreateChip(parent, label, Components.BadgeColor(id))
end

function UI:BindTooltipArea(row, fraction, eligible, show)
    local area = CreateFrame("Frame", nil, row)
    area:SetPoint("TOPLEFT")
    area:SetPoint("BOTTOMLEFT")
    area:SetWidth(row:GetWidth() * fraction)
    row:HookScript("OnSizeChanged", function(_, width) area:SetWidth(width * fraction) end)
    area:SetScript("OnEnter", function()
        if eligible(row) then show(row, area) end
    end)
    area:SetScript("OnLeave", function()
        if self.Tooltip:IsOwned(area) then self:HideTooltip() end
    end)
    area:SetScript("OnHide", function()
        if self.Tooltip:IsOwned(area) then self:HideTooltip(true) end
    end)
    area:EnableMouse(false)
    area:EnableMouseMotion(true)
    row.tooltipArea = area
    return area
end
