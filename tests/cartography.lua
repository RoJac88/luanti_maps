-- Run with: luajit tests/cartography.lua
minetest = {get_modpath = function() return "." end}
local carto = dofile("cartography.lua")
local data = dofile("map_data.lua")
local items = {paper = "mcl_core:paper", empty = "mcl_maps:empty_map", pane = "xpanes:pane_natural_flat"}
local function filled(name) return name:find("^mcl_maps:filled_map") ~= nil end
local F = "mcl_maps:filled_map"
local map = {scale = 0, locked = false}
local function rule(top, bottom, record, max)
	return carto.rule(top, bottom, record, items, filled, max or 4, data.zoom_refusal)
end

assert(rule(F, items.paper, map).action == "zoom")
assert(rule(F, items.empty, map).action == "copy" and rule(F, items.empty, map).count == 2)
assert(rule(F, items.pane, map).action == "lock")
assert(rule("mcl_maps:filled_map_hand", items.paper, map).action == "zoom", "a hand node map")
local none, why = rule(F, items.paper, {scale = 4, locked = false})
assert(none == nil and why == "largest")
none, why = rule(F, items.paper, {scale = 1, locked = false}, 1)
assert(none == nil and why == "largest", "capped by the setting")
none, why = rule(F, items.paper, {scale = 0, locked = true})
assert(none == nil and why == "locked", "locked maps don't zoom")
assert(rule(F, items.empty, {scale = 0, locked = true}).action == "copy", "locked maps copy")
none, why = rule(F, items.pane, {scale = 0, locked = true})
assert(none == nil and why == "locked")
assert(rule(F, "", map) == nil and rule("", items.paper, nil) == nil)
assert(rule(items.empty, items.paper, nil) == nil, "an empty map on top does nothing")
assert(rule(F, "mcl_core:stick", map) == nil)

assert(carto.slot_for(F, items, filled) == 1)
assert(carto.slot_for(items.paper, items, filled) == 2 and carto.slot_for(items.pane, items, filled) == 2)
assert(carto.slot_for(items.empty, items, filled) == 2)
assert(carto.slot_for("mcl_core:stick", items, filled) == nil)

print("cartography tests passed")
