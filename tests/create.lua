-- Run with: luajit tests/create.lua
minetest = {get_modpath = function() return "." end}
local create = dofile("create.lua")
local hud = dofile("hud.lua")
local function filled(name) return name:find("^mcl_maps:filled_map") ~= nil end
local P, E, F = "mcl_core:paper", "mcl_maps:empty_map", "mcl_maps:filled_map"
local function kind(names) return create.craft_kind(names, filled, P, E) end

assert(kind({F, E}) == "copy")
local k, n = kind({F, E, E, E, E, E, E, E, E})
assert(k == "copy" and n == 8)
assert(kind({P, P, P, P, F, P, P, P, P}) == "zoom")
assert(kind({P, P, P, P, "mcl_maps:filled_map_hand", P, P, P, P}) == "zoom", "a map held in a hand node")
assert(kind({P, P, P, "", F, P, P, P, P}) == nil, "7 paper")
assert(kind({F, F, E}) == nil, "two maps")
assert(kind({F, E, P}) == nil, "mixed")
assert(kind({F, "mcl_core:stick"}) == nil)
assert(kind({F}) == nil)

-- HUD: layouts by hands, offsets, light.
local l = hud.layouts(true, false, false)
assert(l.main == "big" and not l.off)
l = hud.layouts(true, false, true)
assert(l.main == "right", "offhand busy: small")
l = hud.layouts(true, true, true)
assert(l.main == "right" and l.off == "left")
l = hud.layouts(false, true, true)
assert(not l.main and l.off == "left")
local o = hud.offset({scale = 2}, 0, 0)
assert(o.x == -128 and o.y == -268)
o = hud.offset({scale = 2}, 128, 128)
assert(o.x == 128 and o.y == -12)
assert(hud.dim(15) == "" and hud.dim(0) == "^[colorize:black:255" and hud.dim(10) == "^[colorize:black:85")

print("create tests passed")
