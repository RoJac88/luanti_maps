-- Run with: lua tests/init.lua
-- Without mcl_structures nothing is charted, and the API says so instead of failing.
local logged = {}
minetest = {
	get_modpath = function() return "." end,
	get_mod_storage = function() return {get_string = function() return "" end, set_string = function() end} end,
	log = function(level, line) logged[#logged + 1] = level .. " " .. line end,
}
dofile("init.lua")
assert(logged[1]:find("^warning %[lv_maps%] no explorer map charts"))
assert(lv_maps.KINDS.ocean_temple and lv_maps.ORDER[1] == "ocean_temple")
assert(not lv_maps.enabled("ocean_temple"))
assert(not lv_maps.chart("ocean_temple", {x = 0, y = 0, z = 0}))
local n, why = lv_maps.available({x = 0, y = 0, z = 0}, "ocean_temple", "p")
assert(n == 0 and why == "can't chart here")
assert(lv_maps.take({x = 0, y = 0, z = 0}, "ocean_temple", "p") == nil)
assert(not lv_maps.adopt("anything"))
print("init tests passed")
