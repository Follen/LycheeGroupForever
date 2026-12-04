local A = _G.LycheeGroupForever
local UI = A.UI
local clean = A.Platform.Compat.CleanValue
local World = A.Platform.WorldData
local Labels = A.ActivityLabels
local Components = {}
UI.Components = Components

local roleFiles = { TANK = "role-tank", HEALER = "role-healer", DAMAGER = "role-dps" }
local factionFiles = { Alliance = "faction-alliance", Horde = "faction-horde" }
local categories = { [2] = "mountain", [114] = "tower", [116] = "flag", [118] = "pvp-battleground", [120] = "plus" }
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
    local path
    if kind == "plus" then
        path = self:GetContext().Theme.media .. "plus.tga"
    elseif kind == "pvp-battleground" then
        path = self.uiMedia(kind .. ".tga")
    else
        path = self.productMedia(kind .. ".tga")
    end
    icon:SetTexture(path)
    icon:SetTexCoord(0, 1, 0, 1)
end

function UI:SetActivityIcon(icon, activity)
    local context = self:GetContext()
    local art, isWide
    if type(activity) == "table" and activity.art then
        art, isWide = activity.art, activity.wide == true
    else
        art, isWide = Labels.ActivityArt(activity)
    end
    if art then
        if isWide then
            context:SetGameTexture(icon, art, 0.22, 0.78, 0.06, 0.94)
        else
            context:SetGameTexture(icon, art)
        end
        context:RoundIcon(icon, context.Theme.media .. "icon-mask.tga")
        return true
    end
    local iconFile = type(activity) == "table" and clean(activity.icon or activity.iconFileID)
    if iconFile then
        context:SetGameTexture(icon, iconFile)
        context:RoundIcon(icon, context.Theme.media .. "icon-mask.tga")
        return true
    end
    self:SetCategoryIcon(icon, type(activity) == "table" and activity.categoryID or nil)
    return false
end

function UI:ClassColor(class)
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = colors and colors[clean(class)]
    if color then return color.r, color.g, color.b end
    return unpack(self:GetTheme().text)
end

function UI:StatusColor(status)
    local T = self:GetTheme()
    if status == "invited" or status == "inviteaccepted" then return T.good end
    if status == "applied" or status == "pending" then return T.warning end
    if status == "declined" or status == "offline" or status == "declined_delisted" or status == "failed" then
        return T.accent
    end
    return T.muted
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
    if texture then
        context:SetGameTexture(icon, texture)
    elseif atlas then
        context:SetGameAtlas(icon, atlas)
    elseif not self:SetRoleIcon(icon, Components.GetRole(member)) then
        context:SetGameTexture(icon, "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    local mask = A:GetSetting("memberIconShape") == "circle" and self.uiMedia("member-circle-mask.tga")
        or context.Theme.media .. "icon-mask.tga"
    context:RoundIcon(icon, mask)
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
