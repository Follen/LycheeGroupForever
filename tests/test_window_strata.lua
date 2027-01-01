local function Frame(strata)
    local f = { strata = strata or "HIGH", level = 1 }
    function f:IsShown() return true end
    function f:SetFrameStrata(value) self.strata = value end
    function f:GetFrameStrata() return self.strata end
    function f:SetFrameLevel(value) self.level = value end
    function f:GetFrameLevel() return self.level end
    function f:SetToplevel(value) self.top = value end
    function f:HookScript() end
    function f:Show() self.shows = (self.shows or 0) + 1 end
    return f
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/WorldData", "Configuration", "FindPreferences", "Core")
    env.LycheeGroupForeverDB = { settings = { ["settings.windowStrata"] = "DIALOG" } }
    A.Loader = { MarkReady = function() return true end }
    A.UI = {}
    for _, name in ipairs({ "OverlayHost", "Host" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. name .. ".lua")), env)()
    end
    local ui = A.UI
    eq(A:GetSetting("windowStrata"), "HIGH")
    eq(A:SetSetting("windowStrata", "LOW"), true)
    eq(ui.frame, nil)
    ui.frame, ui.blocker = Frame(), Frame()
    ui.overlays = ui.OverlayHost:New(ui.frame, { IsHiding = function() return false end })
    ui:ApplyWindowStrata()
    eq(ui.frame.strata, "LOW")
    eq(ui.frame.top, false)
    local dialog, shade, content, tip = Frame(), Frame(), Frame(), Frame("TOOLTIP")
    dialog.scrim = Frame()
    ui.overlays:Register("dialog", dialog, { modal = true })
    ui.overlays:Register("drawer", shade, { content = content })
    ui.overlays:Register("tip", tip)
    for _, id in ipairs({ "dialog", "drawer", "tip" }) do ui.overlays:Show(id) end
    eq(dialog.strata, "LOW")
    for _, value in ipairs({ "MEDIUM", "LOW", "HIGH" }) do
        eq(A:SetSetting("windowStrata", value), true)
        eq(ui.frame.top, value == "HIGH")
        eq(ui.frame.level, value == "HIGH" and 500 or 1)
        for _, f in ipairs({ ui.frame, ui.blocker, dialog, dialog.scrim, shade, content }) do
            eq(f.strata, value)
        end
        eq(dialog.scrim.level, ui.frame.level + 60)
        eq(dialog.level, dialog.scrim.level + 1)
        eq(content.level, shade.level + 1)
        eq(ui.blocker.level, ui.frame.level + 100)
        eq(dialog.shows, 1)
        eq(tip.strata, "TOOLTIP")
    end
    eq(A:SetSetting("windowStrata", "DIALOG"), false)
    eq(A:SetSetting("windowStrata", "LOW"), true)
    eq(env.LycheeGroupForeverDB.settings["settings.windowStrata"], "LOW")
    eq(A.Configuration:Reset({ "settings.windowStrata" }), true)
    eq(ui.frame.strata, "HIGH")
    eq(ui.frame.level, 500)
    eq(ui.frame.top, true)
end
