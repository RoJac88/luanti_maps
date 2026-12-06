-- Run with: luajit tests/locate.lua
minetest = {get_modpath = function() return "." end}
local locate = dofile("locate.lua")

-- Level z mirrors ours.
local lx, lz = locate.to_level(10, 0)
assert(lx == 10 and lz == -1)
assert(select(2, locate.from_level(0, -1)) == 0)
-- Regions of 32 chunks: 512 blocks.
local rx, rz = locate.region_of(0, 0, 32)
assert(rx == 0 and rz == -1, rx .. "," .. rz)
rx, rz = locate.region_of(511, -512, 32)
assert(rx == 0 and rz == 0)
rx = locate.region_of(512, 0, 32)
assert(rx == 1)
-- The point asked for lies in its region.
for _, r in ipairs({{0, 0}, {-3, 2}, {5, -7}}) do
	local p = locate.region_point(r[1], r[2], 32)
	local qx, qz = locate.region_of(p.x, p.z, 32)
	assert(qx == r[1] and qz == r[2], "round trip " .. r[1] .. "," .. r[2])
end
assert(locate.rings(32, 3000) == 6 and locate.rings(80, 6000) == 5 and locate.rings(80, 100) == 1)

-- The locator: only kinds whose structure set the level generator has, asked region by region at range 0.
local asked
mcl_levelgen = {registered_structure_sets = {
	["mcl_levelgen:ocean_monuments"] = {placement = {spacing = 32, locator_test = function() end}},
	["mcl_levelgen:woodland_mansion"] = {placement = {}},
}}
mcl_biome_dispatch = {locate_structure_near = function(pos, ids, range, cb)
	asked = {pos = pos, ids = ids, range = range}
	cb({x = 100.4, y = -20, z = 300.7})
end}
local kinds = dofile("charting.lua").KINDS
assert(locate.new({levelgen = function() return false end}, kinds) == nil, "not where it doesn't place them")
local loc = locate.new({levelgen = function() return true end}, kinds)
assert(loc.kinds.ocean_temple and not loc.kinds.woodland_cabin and not loc.kinds.mineshaft)
local found
loc.find("ocean_temple", {x = 0, y = 0, z = 0}, 1, 0, function(p) found = p end)
assert(asked.range == 0 and asked.ids[1] == "mcl_levelgen:ocean_monument")
assert(locate.region_of(asked.pos.x, asked.pos.z, 32) == 1, "the region east")
assert(found.x == 100 and found.z == 300)
assert(loc.rings("ocean_temple", 3000) == 6)

print("locate tests passed")
