local function Frame(strata)
    local f = { strata = strata or "HIGH", level = 1, raises = 0 }
    function f:IsShown() return true end
    function f:SetFrameStrata(value) self.strata = value end
    function f:GetFrameStrata() return self.strata end
    function f:SetFrameLevel(value) self.level = value end
    function f:GetFrameLevel() return self.level end
    function f:SetToplevel(value) self.top = value end
    function f:Raise() self.raises = self.raises + 1 end
    function f:HookScript() end
    function f:Show() self.shows = (self.shows or 0) + 1 end
    return f
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry", "Platform/Compat", "Platform/WorldData", "Configuration", "FindPreferences", "Core")
    env.LycheeGroupForeverDB = { settings = { ["settings.windowStrata"] = "DIALOG" } }
    A.Loader = { MarkReady = function() return true end }
    local resizeHandle = Frame()
    A.UI = { Resize = { handle = resizeHandle } }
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
    eq(ui.frame.level, 1)
    eq(ui.frame.top, false)
    eq(resizeHandle.strata, "LOW")
    eq(resizeHandle.level, 21)
    local dialog, shade, content, tip = Frame(), Frame(), Frame(), Frame("TOOLTIP")
    dialog.scrim = Frame()
    ui.overlays:Register("dialog", dialog, { modal = true })
    ui.overlays:Register("drawer", shade, { content = content })
    ui.overlays:Register("tip", tip)
    for _, id in ipairs({ "dialog", "drawer", "tip" }) do ui.overlays:Show(id) end
    eq(dialog.strata, "LOW")
    local expected = {
        MEDIUM = { level = 20, top = true, raises = 1 },
        LOW = { level = 1, top = false, raises = 0 },
        HIGH = { level = 500, top = true, raises = 1 },
    }
    ui.current, ui.pageID = {}, "find"
    for _, value in ipairs({ "MEDIUM", "LOW", "HIGH" }) do
        local spec = expected[value]
        eq(A:SetSetting("windowStrata", value), true)
        eq(ui.frame.top, spec.top)
        eq(ui.frame.level, spec.level)
        for _, f in ipairs({ ui.frame, resizeHandle, ui.blocker, dialog, dialog.scrim, shade, content }) do
            eq(f.strata, value)
        end
        eq(resizeHandle.level, ui.frame.level + 20)
        eq(dialog.scrim.level, ui.frame.level + 60)
        eq(dialog.level, dialog.scrim.level + 1)
        eq(content.level, shade.level + 1)
        eq(ui.blocker.level, ui.frame.level + 100)
        eq(dialog.shows, 1)
        eq(tip.strata, "TOOLTIP")
        local beforeRaise = ui.frame.raises
        eq(ui:Open("find"), true)
        eq(ui.frame.raises - beforeRaise, spec.raises)
    end
    eq(A:SetSetting("windowStrata", "DIALOG"), false)
    eq(A:SetSetting("windowStrata", "LOW"), true)
    eq(env.LycheeGroupForeverDB.settings["settings.windowStrata"], "LOW")
    eq(A.Configuration:Reset({ "settings.windowStrata" }), true)
    eq(ui.frame.strata, "HIGH")
    eq(ui.frame.level, 500)
    eq(ui.frame.top, true)
    eq(resizeHandle.strata, "HIGH")
    eq(resizeHandle.level, 520)
end
