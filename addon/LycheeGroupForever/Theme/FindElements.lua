local addonName, private = ...
local A = _G.LycheeGroupForever or {}
_G.LycheeGroupForever = A
local main = A.ElementDefaults.main
local panel = { root = "box", surface = "surface" }
main["find.surface"] = { scope = "find", slotKinds = panel }
main["find.filterPanel"] = { scope = "find", slotKinds = panel }
main["find.picker"] = { scope = "find", slotKinds = panel }
