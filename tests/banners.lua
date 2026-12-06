-- Run with: luajit tests/banners.lua
minetest = {get_modpath = function() return "." end}
local banners = dofile("banners.lua")
local data = dofile("map_data.lua")
local r = data.new_record("lv_1", {x = 0, z = 0}, 0, "overworld", {overworld = {-32, 127}})
assert(banners.toggle(r, {x = 5, y = 3, z = -7}, "#FF0000", "Home", data.contains) == "added")
assert(r.banners["5,3,-7"].colour == "#FF0000" and r.banners["5,3,-7"].name == "Home")
assert(banners.toggle(r, {x = 5, y = 3, z = -7}, "#FF0000", "Home", data.contains) == "removed", "again: unmarked")
assert(next(r.banners) == nil)
assert(banners.toggle(r, {x = 500, y = 3, z = 0}, "#FF0000", "", data.contains) == nil, "off the map")
print("banners tests passed")
