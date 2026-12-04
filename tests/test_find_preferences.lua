return function(eq, fixture)
    local env, load = fixture()
    local addon = load("Locale", "Core/Events", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences")
    local F, C, E = addon.FindPreferences, addon.Configuration, addon.Events
    eq(table.concat(F.categories, ","), "2,114,116,118,120")
    eq(F:InitialCategory(), "2")
    eq(F:NormalizeCategory(116), "116")
    eq(F:NormalizeCategory("999"), "2")
    eq(F:NormalizeCategory({}), "2")
    eq(env.LycheeGroupForeverDB, nil)
    eq(env.LycheeGroupForeverPrefsDB, nil)
    C:Bind()
    local base = F:Category("2")
    eq(base.minLevel, false)
    eq(base.maxLevel, false)
    eq(base.listingKind, "all")
    eq(base.sort, "default")
    eq(base.searchMode, "activity")
    eq(base.rolesMode, "any")
    eq(base.hideBlocked, false)
    eq(next(base.selectedActivities), nil)
    eq(next(base.selectedGroups), nil)
    eq(env.LycheeGroupForeverPrefsDB, nil)

    local filters = F:NormalizeFilters({
        minLevel = "50.75", maxLevel = "12", listingKind = "solo", tank = true, healer = "yes",
        dps = true, rolesMode = "all", sort = "leader", searchMode = "leader", friendsOnly = true,
        guildOnly = true, hideBlocked = true, recommendedOnly = true, bloodlust = true, sameClass = true,
        sameSpec = true, onlySelectedDungeons = true, rating = 123,
        selectedActivities = { ["827"] = true, [829] = false, [-1] = true, [2.5] = true },
        selectedGroups = { [813] = true, [0] = true, malformed = true, [817] = "true" },
    })
    eq(filters.minLevel, 12)
    eq(filters.maxLevel, 50)
    eq(filters.listingKind, "solo")
    eq(filters.rolesMode, "all")
    eq(filters.sort, "leader")
    eq(filters.searchMode, "leader")
    eq(filters.healer, false)
    for _, key in ipairs({ "tank", "dps", "friendsOnly", "guildOnly", "hideBlocked", "recommendedOnly",
        "bloodlust", "sameClass", "sameSpec", "onlySelectedDungeons" }) do
        eq(filters[key], true, key)
    end
    eq(filters.rating, nil)
    eq(filters.selectedActivities[827], true)
    eq(filters.selectedActivities[829], nil)
    eq(filters.selectedActivities[-1], nil)
    eq(filters.selectedActivities[2.5], nil)
    eq(filters.selectedGroups[813], true)
    eq(filters.selectedGroups[0], nil)
    eq(filters.selectedGroups.malformed, nil)
    eq(filters.selectedGroups[817], nil)
    eq(F:ValidateFilters(filters), true)
    eq(F:ValidateFilters({ listingKind = "other" }), false)
    eq(F:ValidateFilters({ rolesMode = "some" }), false)
    eq(F:ValidateFilters({ minLevel = 60, maxLevel = 5 }), false)
    eq(F:ValidateFilters({ minLevel = "50" }), false)
    eq(F:ValidateFilters({ sort = "other" }), false)
    eq(F:ValidateFilters({ searchMode = "other" }), false)
    eq(F:ValidateFilters({ selectedActivities = { [0] = true } }), false)
    eq(F:ValidateFilters({ selectedGroups = { [813] = false } }), false)
    eq(F:NormalizeFilters({ minLevel = 0, maxLevel = 1200 }).minLevel, 1)
    eq(F:NormalizeFilters({ minLevel = 0, maxLevel = 1200 }).maxLevel, 999)
    eq(F:NormalizeFilters({ minLevel = math.huge, maxLevel = 0 / 0 }).minLevel, false)
    eq(F:NormalizeFilters({ listingKind = "other", sort = "other" }).listingKind, "all")

    local events, last = 0
    E:On(E.CONFIGURATION_CHANGED, function(changes) events, last = events + 1, changes end)
    eq(F:SetFilters("2", { tank = true, selectedActivities = { [827] = true } }), true)
    eq(events, 1)
    eq(last["settings.find.categories.2"].storage, "character")
    eq(env.LycheeGroupForeverPrefsDB.schema, 1)
    eq(env.LycheeGroupForeverDB, nil)
    eq(F:Category("2").tank, true)
    eq(F:Category("114").tank, false)
    eq(F:Category("2").selectedActivities[827], true)
    local copy = F:Category("2")
    copy.selectedActivities[827] = false
    eq(F:Category("2").selectedActivities[827], true)
    eq(F:SetFilters("2", { tank = true }), true)
    eq(F:SetFilters("2", { madeUpField = true }), false)
    eq(events, 1)
    eq(F:SetCategory("114"), true)
    eq(F:InitialCategory(), "114")
    eq(C:SetSetting("rememberFilters", false), true)
    eq(F:InitialCategory(), "2")
    eq(F:Category("2").tank, false)
    eq(F:Category("2", true).tank, true)
    eq(F:SetCategory("116"), true)
    eq(F:SetFilters("2", { listingKind = "group" }), true)
    eq(F:InitialCategory(), "116")
    eq(F:Category("2").listingKind, "group")
    eq(last["settings.find.categories.2"].storage, "session")
    eq(C:SetSetting("rememberFilters", true), true)
    eq(F:InitialCategory(), "114")
    eq(F:Category("2").listingKind, "all")
    eq(F:ResetCategory("2"), true)
    eq(F:Category("2").tank, false)
    eq(env.LycheeGroupForeverPrefsDB.settings["settings.find.categories.2"], nil)
    eq(F:SetSort("oldest"), true)
    eq(F:Category("2").sort, "oldest")
    eq(F:Category("114").sort, "oldest")
    eq(F:SetSort("bogus"), false)
    eq(F:SetSort("default"), true)
    eq(F:Category("2").sort, "default")

    local otherEnv, otherLoad = fixture()
    otherEnv.LycheeGroupForeverPrefsDB = {
        schema = 1, settings = {
            ["settings.find.category"] = "invalid",
            ["settings.find.categories.2"] = { listingKind = "invalid" },
        },
    }
    local other = otherLoad("Locale", "Core/Events", "Platform/Compat", "Platform/WorldData",
        "Configuration", "FindPreferences")
    other.Configuration:Bind()
    eq(other.FindPreferences:InitialCategory(), "2")
    eq(other.FindPreferences:Category("2").listingKind, "all")
    eq(otherEnv.LycheeGroupForeverPrefsDB.settings["settings.find.category"], "invalid")
    eq(otherEnv.LycheeGroupForeverPrefsDB.settings["settings.find.categories.2"].listingKind, "invalid")
end
