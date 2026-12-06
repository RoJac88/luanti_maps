-- Run with: luajit tests/markers.lua
minetest = {get_modpath = function() return "." end}
local markers = dofile("markers.lua")
local data = dofile("map_data.lua")
local RANGES = {overworld = {-32, 127}}
local r = data.new_record("lv_1", {x = 0, z = 0}, 0, "overworld", RANGES) -- -64..63

-- Facings: 16, counterclockwise from north.
assert(markers.facing(0) == 0 and markers.facing(math.pi / 2) == 4 and markers.facing(math.pi) == 8)
assert(markers.facing(-math.pi / 8) == 15 and markers.facing(2 * math.pi) == 0)
assert(markers.facing(math.pi / 8 * 0.49) == 0 and markers.facing(math.pi / 8 * 0.51) == 1)
assert(markers.arrow(0) == "lv_maps_arrow_0.png")
assert(markers.arrow(5, "#FFFFFF") == "lv_maps_arrow_1.png^[transformR90")
assert(markers.arrow(11, "#3FCC3F") == "lv_maps_arrow_3.png^[transformR180^[multiply:#3FCC3F")
-- A wall to the south: the frame faces north.
assert(markers.facing(markers.dir_yaw(0, 1)) == 0)
assert(markers.facing(markers.dir_yaw(-1, 0)) == 4, "west is counterclockwise of north")

-- Players: an arrow on the map, a large dot at the edge within 320 map pixels, then a small dot on explorer maps only.
local m = markers.player(r, {x = 0, y = 0, z = 0}, 0, "self")
assert(m.x == 64 and m.y == 64 and m.texture == "lv_maps_arrow_0.png")
m = markers.player(r, {x = 0, y = 0, z = 0}, 0, "player")
assert(m.texture:find("multiply:" .. markers.COLOURS.player, 1, true))
m = markers.player(r, {x = 200, y = 0, z = 0}, 0, "self")
assert(m.x == 128 and m.y == 64 and m.texture == "lv_maps_dot_large.png", "clamped to the east edge")
assert(markers.player(r, {x = 0, y = 0, z = 1000}, 0, "self") == nil, "beyond 320 pixels: gone")
m = markers.player(r, {x = 0, y = 0, z = 1000}, 0, "self", true)
assert(m and m.y == 0 and m.texture == "lv_maps_dot_small.png", "explorer maps keep a small dot")
local big = data.new_record("b", {x = 0, z = 0}, 2, "overworld", RANGES)
assert(markers.player(big, {x = 0, y = 0, z = 1000}, 0, "self").texture == "lv_maps_dot_large.png", "scales with the map")

-- Frames, banners, structures: on the map only.
m = markers.frame(r, {pos = {x = 10, y = 3, z = 10}, dir = {x = 0, y = 0, z = 1}})
assert(m.x == 74.5 and m.y == 53.5 and m.texture == "lv_maps_arrow_0.png^[transformR180^[multiply:" .. markers.COLOURS.frame, "a wall to the north: it faces south")
assert(markers.frame(r, {pos = {x = 100, y = 3, z = 10}}) == nil)
m = markers.banner(r, {pos = {x = 0, y = 0, z = 0}, colour = "#FF0000", name = "Home"})
assert(m.texture == "lv_maps_banner.png^[multiply:#FF0000" and m.label == "Home")
assert(markers.banner(r, {pos = {x = 0, y = 0, z = 0}, name = ""}).label == nil)
assert(markers.structure(r, {pos = {x = 0, y = 0, z = 0}, icon = "ocean_temple"}).texture == "lv_maps_icon_ocean_temple.png")
r.frames = {["10,3,10"] = {pos = {x = 10, y = 3, z = 10}}, ["-5,3,10"] = {pos = {x = -5, y = 3, z = 10}}}
r.banners = {a = {pos = {x = 1, y = 0, z = 1}, name = ""}}
local list = markers.static(r, {{pos = {x = 2, y = 0, z = 2}, icon = "mineshaft"}})
assert(#list == 4 and list[1].x == 59.5, "frames sorted by key first")
assert(#markers.static(r, {}, "10,3,10") == 2, "not the frame it hangs in")

-- [combine for framed maps: escaped, doubled, centred, clamped.
assert(markers.escape("a.png^[multiply:#FF0000") == "a.png\\^[multiply\\:#FF0000")
local c = markers.combine("lv_maps_map_lv_1_3.png", {{x = 64, y = 64, texture = "x.png^[transformR90"}, {x = 130, y = -9, texture = "y.png"}})
assert(c == "[combine:256x256:0,0=lv_maps_map_lv_1_3.png\\^[resize\\:256x256:120,120=x.png\\^[transformR90:248,-8=y.png", c)

print("markers tests passed")
