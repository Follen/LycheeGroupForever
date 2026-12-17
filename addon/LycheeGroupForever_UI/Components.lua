local A = _G.LycheeGroupForever
local UI = A.UI
local clean = A.Platform.Compat.CleanValue
local World = A.Platform.WorldData
local Labels = A.ActivityLabels
local Components = {}
UI.Components = Components

local roleFiles = { TANK = "role-tank", HEALER = "role-healer", DAMAGER = "role-dps" }
local rolePaths = {
    TANK = A.Media("role-tank.tga"),
    HEALER = A.Media("role-healer.tga"),
    DAMAGER = A.Media("role-dps.tga"),
}
local factionPaths = {
    Alliance = A.UIMedia("faction-alliance.tga"),
    Horde = A.UIMedia("faction-horde.tga"),
}
local categoryPaths = {
    [2] = A.Media("mountain.tga"),
    [114] = A.Media("tower.tga"),
    [116] = A.Media("flag.tga"),
    [118] = A.UIMedia("pvp-battleground.tga"),
}
local circleMaskPath = A.UIMedia("member-circle-mask.tga")
local circleBorderPath = A.UIMedia("member-circle-border.tga")
local squareBorderPath = A.UIMedia("member-square-border.tga")
local squareMaskPath
local plusCategoryPath
local classIcons = {
    DRUID = 625999,
    HUNTER = 626000,
    MAGE = 626001,
    PALADIN = 626003,
    PRIEST = 626004,
    ROGUE = 626005,
    SHAMAN = 626006,
    WARLOCK = 626007,
    WARRIOR = 626008,
}

local function SquareMask(context)
    if not squareMaskPath then squareMaskPath = context.Theme.media .. "icon-mask.tga" end
    return squareMaskPath
end

function UI:GetMemberMaskPath(context, circle)
    return circle and circleMaskPath or SquareMask(context)
end

function UI:GetMemberBorderPath(context, circle)
    return circle and circleBorderPath or squareBorderPath
end

function UI:GetAvailableRoles()
    if type(UnitGetAvailableRoles) == "function" then
        local canTank, canHealer, canDPS = UnitGetAvailableRoles("player")
        canTank = clean(canTank) == true
        canHealer = clean(canHealer) == true
        canDPS = clean(canDPS) == true
        if canTank or canHealer or canDPS then
            return canTank, canHealer, canDPS
        end
    end
    return true, true, true
end

function UI:ResolveSoloRoles(group)
    local canTank, canHealer, canDPS = self:GetAvailableRoles()
    local native = group and group.GetRoles and group:GetRoles() or nil
    if group and group.isSandbox then
        local roles = {
            tank = canTank and native and native.tank == true or false,
            healer = canHealer and native and native.healer == true or false,
            dps = canDPS and native and native.dps == true or false,
        }
        if not (roles.tank or roles.healer or roles.dps) then
            if canDPS then roles.dps = true
            elseif canHealer then roles.healer = true
            elseif canTank then roles.tank = true end
        end
        return roles, canTank, canHealer, canDPS
    end
    local grouped = type(IsInGroup) == "function" and clean(IsInGroup(LE_PARTY_CATEGORY_HOME)) == true
    local nativeValid = native and ((canTank and native.tank == true) or (canHealer and native.healer == true) or (canDPS and native.dps == true))
    local roles
    if not grouped and nativeValid then
        roles = {
            tank = canTank and native.tank == true or false,
            healer = canHealer and native.healer == true or false,
            dps = canDPS and native.dps == true or false,
        }
    else
        roles = {
            tank = canTank and A:GetSetting("applyRoleTank") == true or false,
            healer = canHealer and A:GetSetting("applyRoleHealer") == true or false,
            dps = canDPS and A:GetSetting("applyRoleDps") == true or false,
        }
        if not (roles.tank or roles.healer or roles.dps) and nativeValid then
            roles.tank = canTank and native.tank == true or false
            roles.healer = canHealer and native.healer == true or false
            roles.dps = canDPS and native.dps == true or false
        end
    end
    if not (roles.tank or roles.healer or roles.dps) then
        if canDPS then roles.dps = true
        elseif canHealer then roles.healer = true
        elseif canTank then roles.tank = true end
    end
    return roles, canTank, canHealer, canDPS
end

function UI:SaveSoloRoles(group, roles, note)
    local canTank, canHealer, canDPS = self:GetAvailableRoles()
    local chosen = {
        tank = canTank and roles and roles.tank == true or false,
        healer = canHealer and roles and roles.healer == true or false,
        dps = canDPS and roles and roles.dps == true or false,
    }
    if not (chosen.tank or chosen.healer or chosen.dps) then
        if canDPS then chosen.dps = true
        elseif canHealer then chosen.healer = true
        elseif canTank then chosen.tank = true end
    end
    if group and group.isSandbox then
        if type(note) == "string" then group.sandboxApplyNote = note end
        if group.SetRoles then group:SetRoles(chosen) end
        return chosen
    end
    A:SetSetting("applyRoleTank", chosen.tank)
    A:SetSetting("applyRoleHealer", chosen.healer)
    A:SetSetting("applyRoleDps", chosen.dps)
    if type(note) == "string" then A:SetSetting("applyNote", note) end
    if group and group.SetRoles then group:SetRoles(chosen) end
    return chosen
end

function UI:SetRoleIcon(icon, role)
    local path = rolePaths[clean(role)]
    if icon._lgfRolePath ~= path then
        icon._lgfRolePath = path
        icon:SetTexture(path)
        icon:SetTexCoord(0, 1, 0, 1)
    end
    return path ~= nil
end

function UI:SetFactionIcon(icon, member)
    local faction = member and (clean(member.faction) or clean(member.factionGroup) or clean(member.leaderFactionGroup))
    if type(faction) == "number" then faction = PLAYER_FACTION_GROUP and PLAYER_FACTION_GROUP[faction] end
    local path = factionPaths[faction]
    if icon._lgfFactionPath ~= path then
        icon._lgfFactionPath = path
        icon:SetTexture(path)
    end
    icon:SetShown(path ~= nil)
    return path ~= nil
end

function UI:SetCategoryIcon(icon, categoryID)
    local cid = tonumber(clean(categoryID))
    local path = categoryPaths[cid]
    if not path then
        if cid == 120 then
            if not plusCategoryPath then plusCategoryPath = self:GetContext().Theme.media .. "plus.tga" end
            path = plusCategoryPath
        else
            path = categoryPaths[116]
        end
    end
    if icon._lgfTex ~= path or icon._lgfWide ~= false then
        icon._lgfTex, icon._lgfWide, icon._lgfMask = path, false, nil
        icon:SetTexture(path)
        icon:SetTexCoord(0, 1, 0, 1)
    end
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
        local mask = SquareMask(context)
        local wideFlag = isWide == true
        if icon._lgfTex ~= art or icon._lgfWide ~= wideFlag then
            icon._lgfTex, icon._lgfWide = art, wideFlag
            if wideFlag then
                context:SetGameTexture(icon, art, 0.31, 0.69, 0.16, 0.84)
            else
                context:SetGameTexture(icon, art)
            end
        end
        if icon._lgfMask ~= mask then
            icon._lgfMask = mask
            context:RoundIcon(icon, mask)
        end
        return true
    end
    local iconFile = type(activity) == "table" and clean(activity.icon or activity.iconFileID)
    if iconFile then
        local mask = SquareMask(context)
        if icon._lgfTex ~= iconFile or icon._lgfWide ~= false then
            icon._lgfTex, icon._lgfWide = iconFile, false
            context:SetGameTexture(icon, iconFile)
        end
        if icon._lgfMask ~= mask then
            icon._lgfMask = mask
            context:RoundIcon(icon, mask)
        end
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

function UI:SetClassIcon(icon, class)
    local context = self:GetContext()
    local target = classIcons[clean(class)] or "Interface\\Icons\\INV_Misc_QuestionMark"
    local mask = SquareMask(context)
    if icon._lgfTex ~= target or icon._lgfIsRole ~= false then
        icon._lgfTex, icon._lgfIsRole = target, false
        icon:SetVertexColor(1, 1, 1, 1)
        context:SetGameTexture(icon, target)
    end
    if icon._lgfMask ~= mask then
        icon._lgfMask = mask
        context:RoundIcon(icon, mask)
    end
    return classIcons[clean(class)] ~= nil
end

function UI:SetMemberIcon(icon, member)
    local context = self:GetContext()
    local _, texture = Components.GetSpec(member)
    local class = member and (clean(member.class) or clean(member.classFile))
    local target = texture or (class and classIcons[class])
    local isRole = false
    if not target then
        local role = Components.GetRole(member)
        if role and rolePaths[role] then
            target = rolePaths[role]
            isRole = true
        else
            target = "Interface\\Icons\\INV_Misc_QuestionMark"
        end
    end
    local mask = self:GetMemberMaskPath(context, A:GetSetting("memberIconShape") == "circle")
    if icon._lgfTex ~= target or icon._lgfIsRole ~= isRole then
        icon._lgfTex, icon._lgfIsRole = target, isRole
        icon:SetVertexColor(1, 1, 1, 1)
        if isRole then
            icon:SetTexture(target)
            icon:SetTexCoord(0, 1, 0, 1)
        else
            context:SetGameTexture(icon, target)
        end
    end
    if icon._lgfMask ~= mask then
        icon._lgfMask = mask
        context:RoundIcon(icon, mask)
    end
end

Components.savedActivityRowHeight = 56

function Components.LayoutSavedActivity(C, row, left, action)
    local title, meta = row.title, row.meta
    title:ClearAllPoints()
    meta:ClearAllPoints()
    C.SetFont(title, "font14")
    C.SetFont(meta, "font12")
    title:SetSize(0, 20)
    title:SetWordWrap(false)
    title:SetJustifyH("LEFT")
    title:SetPoint("TOPLEFT", left, -8)
    title:SetPoint("RIGHT", action, "LEFT", -8, 0)
    meta:SetSize(0, 18)
    meta:SetWordWrap(false)
    meta:SetJustifyH("LEFT")
    meta:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    meta:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -4)
end

local lycheeChipBg = { 0.84, 0.24, 0.29, 0.22 }
local lycheeChipText = { 0.98, 0.48, 0.52, 1 }

function Components.CreateChip(parent, text, color, badgeId)
    local context = UI:GetContext()
    local C, theme = context.C, context.Theme
    local chip = CreateFrame("Frame", nil, parent)
    chip.bg = C.Panel(chip, "secondaryContainer", 8)
    chip.icon = C.Icon(chip, 16)
    chip.icon:SetPoint("LEFT", 7, 0)
    chip.icon:Hide()
    chip.label = C.Text(chip, "", "font12", color or "text")
    chip.label:SetPoint("CENTER")
    function chip:LayoutFonts()
        local textW = math.ceil(self.label:GetStringWidth())
        if self.hasIcon then
            self:SetSize(textW + 36, context:GetLineHeight("line18") + 6)
        else
            self:SetSize(textW + 16, context:GetLineHeight("line18") + 4)
        end
    end
    function chip:SetBadge(id, value)
        local isLychee = id == "lychee"
        self.hasIcon = isLychee
        if isLychee then
            if self.bg and self.bg.SetColor then self.bg:SetColor(lycheeChipBg) end
            if A.Media then self.icon:SetTexture(A.Media("lychee-logo.tga")) end
            self.icon:Show()
            self.label:ClearAllPoints()
            self.label:SetPoint("LEFT", self.icon, "RIGHT", 4, 0)
            context:Color(self.label, lycheeChipText)
        else
            if self.bg and self.bg.SetColor and theme.secondaryContainer then
                self.bg:SetColor(theme.secondaryContainer)
            end
            self.icon:Hide()
            self.label:ClearAllPoints()
            self.label:SetPoint("CENTER")
            context:Color(self.label, theme[Components.BadgeColor(id)] or theme.text)
        end
        context:SetText(self.label, value)
        self:LayoutFonts()
    end
    function chip:SetLabel(value)
        context:SetText(self.label, value)
        self:LayoutFonts()
    end
    context.fontLayouts[chip] = true
    if badgeId ~= nil then
        chip:SetBadge(badgeId, text)
    else
        chip:SetLabel(text)
    end
    return chip
end

function Components.BadgeColor(id)
    if id == "lychee" then return "brand" end
    if id == "positive" or id == "recommended" then return "good" end
    if id == "caution" or id == "blocked" then return "warning" end
    return "muted"
end

function Components.CreateBadge(parent, id, label)
    return Components.CreateChip(parent, label, Components.BadgeColor(id), id)
end
