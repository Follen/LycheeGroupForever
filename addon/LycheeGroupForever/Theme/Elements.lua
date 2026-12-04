local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local box = { root = "box" }
local text = { root = "text" }
local texture = { root = "texture" }
local panel = { root = "box", surface = "surface" }
local iconButton = { root = "roundedBox", label = "text", surface = "surface", fill = "surface", hover = "surface", icon = "texture" }

local main = {
    ["host.window"] = { scope = "host", slotKinds = panel },
    ["host.blocker"] = { scope = "host", slotKinds = box },
    ["host.closeButton"] = { scope = "host", slotKinds = iconButton },
    ["host.content"] = { scope = "host", slotKinds = box },
    ["host.logoButton"] = { scope = "host", slotKinds = box },
    ["host.logo"] = { scope = "host", slotKinds = texture },
    ["host.brandTitle"] = { scope = "host", slotKinds = text },
    ["host.navigation"] = { scope = "host", slotKinds = box },
    ["host.navigation.item"] = { scope = "host", template = true, slotKinds = { root = "box", label = "text", icon = "texture" } },
    ["host.resize"] = { scope = "host", slotKinds = { root = "box", icon = "texture" } },
    ["host.underline"] = { scope = "host", slotKinds = texture },
    ["modal"] = { scope = "host", template = true, slotKinds = { root = "box", surface = "surface", title = "text", content = "box", scrim = "box", scrimFill = "texture", close = "box", ["close/icon"] = "texture", ["close/label"] = "text", ["close/fill"] = "surface", ["close/hover"] = "surface" } },
    ["create.picker"] = { scope = "create", slotKinds = panel },
    ["minimap.entry"] = { scope = "minimap", slotKinds = { root = "box", background = "texture", icon = "texture" } },
    ["minimap.background"] = { scope = "minimap", slotKinds = texture },
    ["minimap.icon"] = { scope = "minimap", slotKinds = texture },
}

local floating = {
    ["floating.window"] = { scope = "floating", slotKinds = box },
    ["floating.button"] = { scope = "floating", slotKinds = box },
    ["floating.logoAnchor"] = { scope = "floating", slotKinds = box },
    ["floating.logo"] = { scope = "floating", slotKinds = texture },
    ["floating.count"] = { scope = "floating", slotKinds = text },
    ["floating.panel"] = { scope = "floating", slotKinds = { root = "box", background = "box", ["background/fill"] = "surface" } },
    ["floating.empty"] = { scope = "floating", slotKinds = text },
    ["floating.provider"] = { scope = "floating", template = true, slotKinds = { root = "box", surface = "surface", title = "text", detail = "text", dot = "texture", wait = "texture" } },
}

for id, definition in pairs(A:GetUI().ElementDefinitions or {}) do
    main[id] = definition
    floating[id] = definition
end

A.ElementDefaults = { main = main, floating = floating }
A.ThemeDefaults.appearance.main.elements = main
A.ThemeDefaults.appearance.floating.elements = floating
