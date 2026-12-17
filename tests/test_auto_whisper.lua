return function(eq, fixture)
    local env, _, group = fixture()
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/WhisperTemplates.lua")), env)("Group", group)
    local T = group.WhisperTemplates
    eq(T.Render(T.Compile("{等级职业} / {信息}"), "", "", "old", "", "60 Mage"), "60 Mage / old")
    eq(T.Render(T.Compile("{活动}{职责}{信息}{装等}{职责}"), "A", "奶", "60", "58"), "A奶6058奶")
    eq(T.TruncateUTF8(string.rep("a", 253) .. "奶", 255), string.rep("a", 253))
    eq(#T.Render(T.Compile(string.rep("奶", 100))), 255)
    eq(T.Render(T.Compile("[荔枝组队] 你好")), "你好")
    local now, sent, timer, combat, locked, full = 0, {}, nil, false, false, false
    local config = {}
    for _, kind in ipairs({ "find", "solo", "recAsk", "recFull", "selfReply" }) do
        config[kind .. "On"], config[kind .. "Tpl"] = true, kind .. " {活动}"
    end
    env.GetTime = function() return now end
    env.InCombatLockdown = function() return combat end
    env.GetNumGroupMembers = function() return full and 5 or 1 end
    env.UnitLevel = function() return 60 end
    env.UnitClass = function() return "Mage" end
    env.C_Timer = { NewTimer = function(delay, fn)
        eq(timer, nil, "only one pending timer")
        timer = { delay = delay, run = fn, Cancel = function() timer = nil end }
        return timer
    end }
    local listing = { mode = "recruit", activityID = 1, activityName = "A", listingEpoch = 1 }
    local threads = {}
    local function Sent(_, key, text) sent[#sent + 1] = key .. text; return true end
    env.LycheeGroupForever = {
        Platform = { Compat = { InChatLockdown = function() return locked end, CleanValue = function(x) return x end },
            WorldData = { GetPlayerItemLevel = function() return 58 end } },
        GetSetting = function() return config end, T = function(_, key) return key end,
    }
    group.Listing = { GetView = function() return listing end, CanManage = function() return true end }
    group.Catalog = { GetActivity = function() return { maxNumPlayers = 5 } end }
    group.Apply = { GetApplicantIndex = function() return {} end }
    group.WhisperMonitor = { Sender = function(_, key) return threads[key] end, ReplySender = Sent, ReplyContact = Sent }
    group.GetRoles = function() return { dps = true } end
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/AutoWhisper.lua")), env)("Group", group)
    local auto = group.AutoWhisper
    auto:Configure(config)
    threads.X, threads.Y = { key = "X" }, { key = "Y" }
    auto:Incoming("X")
    eq(timer.delay, 2)
    auto:Incoming("Y")
    auto:Cancel("Y")
    now = 2
    local run = timer.run
    timer = nil
    run()
    eq(sent[1], "XrecAsk A")
    eq(timer, nil)
    now = 45
    auto:Incoming("X")
    eq(timer, nil, "one ask per listing")
    auto:Incoming("Y")
    threads.Y.ilvl, threads.Y.role = 60, "TANK"
    auto:Incoming("Y")
    eq(timer, nil)
    full = true
    auto:Incoming("Y")
    eq(sent[2], "YrecFull A")
    listing.mode, listing.listingEpoch = "self", 2
    auto:Incoming("Y")
    eq(#sent, 2, "cooldown spans listings")
    now = 76
    combat = true
    auto:Incoming("Y")
    combat, locked = false, true
    auto:Incoming("Y")
    eq(#sent, 2)
    locked = false
    threads.Y.manual = true
    auto:Incoming("Y")
    eq(#sent, 2, "manual reply suppresses automatic replies")
    threads.Y.manual = nil
    auto:Incoming("Y")
    eq(sent[3], "YselfReply A")
    local contact = { key = "Z", messageCount = 0, activityName = "B" }
    auto:Find(contact)
    eq(sent[4], "Zfind B")
    auto:Solo(contact)
    eq(#sent, 4)
    now = 108
    auto:Solo(contact)
    eq(sent[5], "Zsolo B")
    local soloContact = { key = "S", isSolo = true, messageCount = 0, activityName = "C" }
    auto:Find(soloContact)
    eq(sent[6], "Ssolo C")
    auto:Solo(soloContact)
    eq(#sent, 6)
    listing.mode, full = "recruit", false
    auto:Incoming("X")
    auto:CancelAll()
    eq(timer, nil)
    auto:Incoming("X")
    config.recAskOn = false
    auto:Configure(config)
    eq(timer, nil)
end
