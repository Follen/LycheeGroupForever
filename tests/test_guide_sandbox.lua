local function Test(eq, Fixture)
    local env, Load = Fixture()
    local locale = "zhCN"
    env.GetLocale = function() return locale end
    Load("Locale", "Core/Events", "Core/Registry", "Platform/Compat")

    local guidePrivate = {}
    setfenv(assert(loadfile("addon/LycheeGroupForever_Guide/Locale.lua")), env)("LycheeGroupForever_Guide", guidePrivate)
    setfenv(assert(loadfile("addon/LycheeGroupForever_Guide/Sandbox.lua")), env)("LycheeGroupForever_Guide", guidePrivate)

    local copyKeys = {
        "search", "searchRow", "searchConfirm",
        "filter", "filterPick", "filterDone",
        "applyToggle", "applyDouble", "applySubmit", "applyTracker",
        "notesMark", "notesNav", "notesPreview",
        "createNav", "publish", "invite",
    }
    local singleKeys = {
        "welcomeTitle", "welcomeBody", "start", "skip", "skipStep", "prev", "next", "finish",
        "doneTitle", "doneBody", "doneTips", "doneStart", "demoBanner",
    }
    for _, loc in ipairs({ "zhCN", "enUS" }) do
        locale = loc
        env.LycheeGroupForever.GetLocale = function() return loc end
        for _, key in ipairs(singleKeys) do
            local value = guidePrivate.Text(key)
            eq(type(value), "string", loc .. " key " .. key)
            eq(value ~= key, true, loc .. " localized " .. key)
        end
        for _, key in ipairs(copyKeys) do
            local title = guidePrivate.Text(key .. "Title")
            local body = guidePrivate.Text(key .. "Body")
            eq(title ~= (key .. "Title"), true, loc .. " title for " .. key)
            eq(body ~= (key .. "Body"), true, loc .. " body for " .. key)
        end
    end

    locale = "zhCN"
    env.LycheeGroupForever.GetLocale = function() return "zhCN" end
    local actions = {}
    local sandbox = guidePrivate.Sandbox:New(nil, function(action)
        actions[#actions + 1] = action
    end)
    eq(sandbox.isGuideSandbox, true)
    eq(#sandbox:GetResultsView().rows, 4, "4 initial demo rows")
    eq(sandbox:GetResultsView().rows[1].leaderKey, "苏野 六十", "localized leaderKey matches leaderName")
    eq(#sandbox:GetCategories(), 2)
    eq(#sandbox:GetActivities(2), 4)

    sandbox:SetFilters({ healer = true })
    eq(#sandbox:GetResultsView().rows, 3, "healer filter narrows 4 rows to 3")
    eq(actions[#actions], "roleFilter")

    sandbox:SetFilters({ healer = false, lycheeOnly = true })
    eq(#sandbox:GetResultsView().rows, 2, "lycheeOnly filters to 2 demo rows")
    eq(actions[#actions], "lycheeOnly")

    sandbox:SetFilters({ lycheeOnly = false, friendsOnly = true })
    eq(#sandbox:GetResultsView().rows, 2, "friendsOnly matches bnet + char friend rows")

    sandbox:SetFilters({ friendsOnly = false, guildOnly = true })
    eq(#sandbox:GetResultsView().rows, 1, "guildOnly matches 1 guild raid row")

    sandbox:SetFilters({ guildOnly = false })
    eq(#sandbox:GetResultsView().rows, 4)

    sandbox:SetFilters({ minMembers = 3, maxMembers = 4 })
    eq(#sandbox:GetResultsView().rows, 2, "member range includes both limits")
    eq(sandbox:GetResult(90001).numMembers, 3)
    eq(sandbox:GetResult(90004).numMembers, 4)
    sandbox:SetFilters({ maxMembers = 3 })
    eq(#sandbox:GetResultsView().rows, 1, "matching minimum and maximum selects an exact count")

    sandbox:SetFilters({ minMembers = false, maxMembers = false, includedClasses = { MAGE = true, HUNTER = true } })
    eq(#sandbox:GetResultsView().rows, 3, "included classes are alternatives and include non-leaders")
    eq(sandbox:GetResult(90002), nil)
    sandbox:SetFilters({ includedClasses = { PALADIN = true } })
    eq(#sandbox:GetResultsView().rows, 1, "known leader class matches without a demo roster")
    eq(sandbox:GetResult(90002).leaderClass, "PALADIN")

    sandbox:SetFilters({ includedClasses = {}, sameClassRole = true })
    eq(#sandbox:GetResultsView().rows, 2, "same class plus role excludes both demo mage DPS groups")
    eq(sandbox:GetResult(90001), nil)
    eq(sandbox:GetResult(90004), nil)
    sandbox:SetFilters({ sameClassRole = false })
    eq(#sandbox:GetResultsView().rows, 4, "advanced filters leave the default lesson intact when cleared")

    eq(sandbox:ApplyToResult(90001, "Guide-Party-1", "苏野 六十"), true)
    eq(sandbox:GetActiveApplicationCount(), 1)
    eq(sandbox:GetApplicationForGUID("Guide-Party-1").status, "applied")
    eq(actions[#actions], "apply")

    eq(#sandbox:GetContactsView("applications").keys, 1)
    eq(sandbox:ReportResult(), false)
    eq(sandbox:ReplyContact("苏野 六十", "你好"), true)
    eq(sandbox:GetContact("苏野 六十").messages[1].text, "你好")
    eq(sandbox:CancelApplication("Guide-Party-1"), true)
    eq(#sandbox:GetContactsView("applications").keys, 0)
    eq(sandbox:GetActiveApplicationCount(), 0)
    eq(actions[#actions], "cancelApp")

    local notes = sandbox:GetNotesSandbox()
    eq(notes.isGuideSandbox, true)
    eq(#notes:List(), 2, "2 seeded sandbox notes")
    eq(#notes:List({ query = "防战" }), 1)

    local saved = notes:Save({ name = "苏野 六十", nameKey = "苏野 六十", classFile = "WARRIOR" }, { note = "测试笔记" })
    eq(saved ~= nil, true)
    eq(saved.rating, "none")
    eq(actions[#actions], "noteSaved")
    eq(sandbox:GetResult(90001).noteType, "neutral", "saving note updates Find row mark live")
    eq(sandbox:GetResult(90001).noteReason, "测试笔记")

    eq(notes:Remove("苏野 六十"), true)
    eq(sandbox:GetResult(90001).noteType, nil)
    eq(sandbox:GetResult(90001).noteReason, nil)

    eq(sandbox:GetListing(), nil)
    eq(#sandbox:GetApplicants(), 0)
    eq(sandbox:Publish({ activityIDs = sandbox:GetSandboxActivities() }), true)
    eq(sandbox:GetListing() ~= nil, true)
    eq(#sandbox:GetApplicants(), 2, "publishing spawns 2 demo applicants")
    eq(actions[#actions], "publish")
    env.GetTime = function() return 1 end
    eq(sandbox:ReplyWhisper("guide-app-1", "demo only"), true)
    eq(sandbox:GetIncomingView().byKey["guide-app-1"].lastText, "demo only")

    eq(sandbox:InviteApplicant("guide-app-1"), true)
    eq(sandbox:GetApplicants()[1].status, "invited")
    eq(actions[#actions], "invite")

    eq(sandbox:RemoveListing(), true)
    eq(sandbox:GetListing(), nil)
    eq(#sandbox:GetApplicants(), 0)

    local providerHistory = {}
    local shownMode
    local hostFrame = {
        GetWidth = function() return 980 end,
        GetHeight = function() return 700 end,
        HookScript = function() end,
    }
    local fakeUI = {
        frame = hostFrame,
        pageID = "notes",
        IsOpen = function() return true end,
        SetGuideProviders = function(self, grp, nts)
            self.guideGroup = grp
            self.guideNotes = nts
            providerHistory[#providerHistory + 1] = { group = grp, notes = nts }
        end,
        SetWindowSize = function() end,
        LayoutPage = function() end,
    }
    local fakeEvents = {
        On = function() end,
        OffOwner = function() end,
        Emit = function() end,
        CONFIGURATION_CHANGED = "cfg",
    }
    local lifecyclePrivate = {
        Text = function(k) return tostring(k) end,
        Sandbox = guidePrivate.Sandbox,
        View = {
            New = function()
                return {
                    ctx = { SetFont = function() end },
                    ShowWelcome = function(self) self.mode = "welcome"; shownMode = "welcome" end,
                    ShowStep = function(self) self.mode = "step"; shownMode = "step" end,
                    ShowComplete = function(self) self.mode = "complete"; shownMode = "complete" end,
                    Hide = function(self) self.mode = nil; shownMode = nil end,
                    LayoutWelcome = function() end,
                    LayoutComplete = function() end,
                }
            end,
        },
    }
    local guideEnv = setmetatable({
        InCombatLockdown = function() return false end,
        CreateFrame = function()
            return {
                SetScript = function() end,
                RegisterEvent = function() end,
                UnregisterAllEvents = function() end,
            }
        end,
        C_Timer = { NewTimer = function() return { Cancel = function() end } end },
        UISpecialFrames = {},
    }, { __index = _G })
    guideEnv._G = guideEnv
    guideEnv.LycheeGroupForever = {
        Events = fakeEvents,
        Fonts = { GetPath = function() return "font" end, GetScale = function() return 1 end },
        Registry = {
            GetService = function() return nil end,
            RegisterSlashCommand = function() end,
        },
        Loader = { MarkReady = function(_, _, mod) lifecyclePrivate.module = mod end },
        EnsureModule = function() return nil end,
        GetLocale = function() return "zhCN" end,
        GetSetting = function() return false end,
        SetSetting = function() end,
        Print = function() end,
        Open = function(_, page) fakeUI.pageID = page; return true end,
        UI = fakeUI,
        Platform = env.LycheeGroupForever.Platform,
    }
    local guideChunk = assert(loadfile("addon/LycheeGroupForever_Guide/Guide.lua"))
    setfenv(guideChunk, guideEnv)
    guideChunk("LycheeGroupForever_Guide", lifecyclePrivate)
    local guide = assert(lifecyclePrivate.module, "Guide module registered")

    eq(guide:Open(), true)
    eq(shownMode, "welcome")
    guide:Start()
    local firstSandbox = guide.sandbox
    eq(firstSandbox ~= nil, true)
    eq(guide.returnPage, "notes")
    eq(fakeUI.pageID, "find")
    eq(guide.index, 1)

    guide:Start()
    eq(guide.sandbox, firstSandbox, "reentrant Guide:Start must not overwrite active sandbox")
    eq(guide.returnPage, "notes", "reentrant Guide:Start must preserve pre-guide returnPage")
    eq(#providerHistory, 1, "reentrant Guide:Start must not rebind host providers")

    firstSandbox:SetFilters({ minMembers = 8, maxMembers = 8, includedClasses = { MAGE = true }, sameClassRole = true })
    eq(#firstSandbox:GetResultsView().rows, 0)
    guide:Move(1)
    eq(guide.index, 2)
    eq(#firstSandbox:GetResultsView().rows, 4, "new lesson restores demo results after advanced filters")

    guide:Stop()
    eq(guide.active, nil)
    eq(guide.sandbox, nil)
    eq(fakeUI.guideGroup, nil)
    eq(fakeUI.guideNotes, nil)
    eq(fakeUI.activeGuide, nil)
    eq(fakeUI.pageID, "notes", "Guide:Stop restores pre-guide page")
end

return Test
