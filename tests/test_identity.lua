return function(eq, fixture)
    local env, load = fixture()
    local regional, realmID, nativeChecks = true, 0, 0
    local secret = {}
    local units = {
        player = { "First", "Surname" }, party1 = { "First", "Different" },
        party2 = { "First Surname" }, party3 = { "Mono", "" }, party4 = { secret, "Surname" },
        target = { "Critter", "NPC" },
    }
    env.Constants = { CharacterNameSeparatorConsts = {
        CHARACTERNAME_SURNAME_SEPARATOR = " ", CHARACTERNAME_REALMNAME_SEPARATOR = "-",
    } }
    env.RegionalUniqueNamesEnabled = function() return regional end
    env.GetRealmID = function() return realmID end
    env.GetNormalizedRealmName = function() return "" end
    env.issecretvalue = function(value) return value == secret end
    env.UnitExists = function(unit) return units[unit] ~= nil end
    env.UnitIsPlayer = function(unit) return unit ~= "target" end
    env.UnitNameUnmodified = function(unit) return unpack(units[unit]) end
    env.NameUtil = { IsPlayerMe = function(name, surname)
        nativeChecks = nativeChecks + 1
        return name == units.player[1] and surname == units.player[2]
    end }
    local addon = load("Locale", "Platform/Compat", "Platform/Identity")
    local identity = addon.Platform.Identity

    eq(identity.GetSurnameSeparator(), " ")
    eq(identity.IsRegionalUniqueNames(), true)
    local first, surname = identity.SplitParts("  First   Surname  ")
    eq(first, "First")
    eq(surname, "Surname")
    local player = identity.FromUnit("player")
    eq(player.firstName, "First")
    eq(player.surname, "Surname")
    eq(identity.FormatDisplay(player), "First Surname")
    eq(identity.CanonicalKey(player), "First Surname")
    eq(identity.CanonicalKey(identity.FromUnit("party1")), "First Different")
    eq(identity.CanonicalKey(identity.FromUnit("party2")), "First Surname")
    eq(identity.CanonicalKey("First-Surname"), "First Surname")
    eq(identity.CanonicalKey("First Surname", ""), "First Surname")
    eq(identity.CanonicalKey("First Surname", "Different"), nil)
    eq(identity.CanonicalKey("First Surname-Realm"), nil)
    eq(identity.BuildWhisperTarget(player), "First-Surname")
    eq(identity.BuildWhisperTarget("First-Surname"), "First-Surname")
    eq(identity.BuildWhisperTarget("First Surname", ""), "First-Surname")
    eq(identity.IsCompleteIdentity(player), true)
    eq(identity.IsCompleteIdentity("First"), false)
    eq(identity.IsCompleteIdentity(identity.FromUnit("party3")), false)
    eq(identity.FormatDisplay(identity.FromUnit("party3")), "Mono")
    eq(identity.CanonicalKey("First"), nil)
    eq(identity.BuildWhisperTarget("First"), nil)
    eq(identity.IsPlayerMe("First Surname"), true)
    eq(identity.IsPlayerMe("First-Surname"), true)
    eq(identity.IsPlayerMe("First", "Different"), false)
    eq(identity.IsPlayerMe("First"), false)
    eq(nativeChecks, 2)
    eq(identity.FromUnit("missing"), nil)
    eq(identity.FromUnit("target"), nil)
    eq(identity.FromUnit("party4"), nil)
    eq(identity.FromUnit(secret), nil)
    eq(identity.ParseName(""), nil)
    eq(identity.ParseName("First-"), nil)
    eq(identity.ParseName("First\nSurname"), nil)
    eq(identity.ParseName("|Hsomething"), nil)
    eq(identity.ParseName("First", secret), nil)
    eq(identity.ParseName(secret), nil)
    eq(identity.ParseName({ firstName = secret }), nil)

    realmID = 3112
    eq(identity.CanonicalKey("First-Surname"), "First Surname")
    regional = false
    eq(identity.IsRegionalUniqueNames(), false)
    eq(identity.ParseName("First-Surname"), nil)
    eq(identity.CanonicalKey("First", ""), "First")
    eq(identity.CanonicalKey("First", "Surname"), "First Surname")
    eq(identity.BuildWhisperTarget("First Surname"), "First Surname")
    realmID = 0
    eq(identity.IsCompleteIdentity("First"), true)
    eq(identity.BuildWhisperTarget("First"), "First")
    eq(identity.CanonicalKey("First"), "First")
    eq(identity.IsPlayerMe("First"), false)

    local compat = addon.Platform.Compat
    eq(compat.IsSecret(secret), true)
    eq(compat.CleanValue(secret, true), true)
    eq(compat.CleanValue(false, true), false)
    local locked, whispered = true
    env.C_ChatInfo = { InChatMessagingLockdown = function() return locked end }
    env.ChatFrameUtil = { SendTell = function(name) whispered = name end }
    eq(compat.SendTell("First-Surname"), false)
    eq(whispered, nil)
    locked = false
    eq(compat.SendTell("First-Surname"), true)
    eq(whispered, "First-Surname")
    locked = secret
    eq(compat.InChatLockdown(), true)

    env.C_SpecializationInfo = {
        GetSpecializationInfo = function() return 32, secret, nil, 123, "TANK" end,
        GetInspectSpecialization = function() return secret end,
    }
    env.GetSpecializationInfoForSpecID = function(id) return id, "Protection", nil, 123, "TANK" end
    local id, name, _, icon, role = compat.GetSpecializationInfo(1)
    eq(id, 32)
    eq(name, nil)
    eq(icon, 123)
    eq(role, "TANK")
    eq(compat.GetSpecializationInfo(secret), nil)
    eq(compat.GetSpecializationInfo(0), nil)
    eq(compat.GetInspectSpecialization("party1"), nil)
    eq(compat.GetInspectSpecialization(nil), nil)
    eq(compat.GetSpecializationInfoByID(32), 32)
    eq(compat.GetSpecializationInfoByID("32"), nil)

    local requests = 0
    env.C_LFGInfo = { CanPlayerUsePremadeGroup = function() return false, "restricted" end }
    env.C_LFGList = {
        GetPremadeGroupFinderStyle = function() return 1 end,
        RequestAvailableActivities = function() requests = requests + 1 end,
    }
    env.Enum = { PremadeGroupFinderStyle = { Vanilla = 1 } }
    local canUse, denied = compat.CanUsePremadeGroup()
    eq(canUse, false)
    eq(denied, "restricted")
    eq(compat.IsVanillaStyle(), true)
    eq(compat.RequestAvailableActivities(), true)
    eq(requests, 1)

    env.C_Club = {
        GetGuildClubId = function() return 10 end,
        GetClubMembers = function() return { 1, secret, 3 } end,
        GetMemberInfo = function(club, member)
            eq(club, 10)
            if member == 1 then return { name = "First Surname", guid = secret } end
            return { name = secret }
        end,
    }
    eq(compat.GetGuildClubMembers(), nil)
    locked = false
    local guild = compat.GetGuildClubMembers()
    eq(#guild, 1)
    eq(guild[1].name, "First Surname")
    eq(guild[1].guid, nil)
    env.C_Club.GetGuildClubId = function() error("Clubs unavailable") end
    eq(compat.GetGuildClubMembers(), nil)

    env.LycheeGroupForever.GetSetting = function() return "zhTW" end
    addon:InitializeLocale()
    eq(addon:GetLocale(), "zhTW")
    eq(addon:T("notes"), "玩家紀錄")
    eq(addon:T("levelValue", 12), "12 級")
    eq(env.BINDING_NAME_LYCHEEGROUPFOREVER_TOGGLE, addon:T("bindingToggle"))
end
