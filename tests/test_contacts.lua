return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Core/Registry")
    local host = {}
    A.UI = host
    A.Loader = { MarkReady = function() return true end }
    for _, name in ipairs({ "Host", "OverlayHost", "Contacts" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. name .. ".lua")), env)()
    end
    local order, menu, modal = "", true, true
    host.overlays = host.OverlayHost:New({}, {})
    function host.overlays:HasModal() return modal end
    function host.overlays:CloseTop()
        if modal then modal = false; order = order .. "modal"; return true end
    end
    function host:GetContext() return { IsMenuOpen = function() return menu end } end
    function host:CloseMenu() menu = false; order = order .. "menu" end
    function host:Hide() order = order .. "host" end
    function host:RefreshWindowSize() end
    host.dockWidth = 352
    host.dock = { Close = function() order = order .. "dock" end }
    host.contactProvider = { Detach = function(_, owner) eq(owner, host.dock) end }
    for i = 1, 4 do host:HandleEscape() end
    eq(order, "modalmenudockhost")
    eq(host.dockWidth, nil)
end
