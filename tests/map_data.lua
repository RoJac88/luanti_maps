-- Run with: luajit tests/map_data.lua
minetest = {get_modpath = function() return "." end}
local data = dofile("map_data.lua")
local RANGES = {overworld = {-32, 127}, nether = {-29050, -28950}}

-- Java's grid: the scale-0 map at 0,0 spans -64..63, a scale-3 one -64..959.
assert(data.size(0) == 128 and data.size(4) == 2048)
assert(data.centre(0, 0) == 0 and data.centre(63, 0) == 0 and data.centre(64, 0) == 128 and data.centre(-65, 0) == -128)
assert(data.centre(0, 3) == 448 and data.centre(959, 3) == 448 and data.centre(960, 3) == 1472)
local r = data.new_record("lv_1", {x = 10, y = 5, z = -70}, 0, "overworld", RANGES)
assert(r.cx == 0 and r.cz == -128)
assert(r.minp.x == -64 and r.maxp.x == 63 and r.minp.z == -192 and r.maxp.z == -65)
assert(r.minp.y == -32 and r.maxp.y == 127 and r.version == 0 and not r.locked)
local n = data.new_record("lv_2", {x = 0, z = 0}, 1, "nether", RANGES)
assert(n.minp.y == -29050 and n.maxp.x - n.minp.x + 1 == 256)
assert(data.new_record("x", {x = 0, z = 0}, 0, "void", RANGES).minp.y == -32, "unknown: the overworld's range")

-- Zoom: one scale out, on the cell holding the old centre; refused locked or at the cap.
local z = data.zoomed(r, "lv_3", RANGES)
assert(z.scale == 1 and z.cx == 64 and z.cz == -192 and z.id == "lv_3" and z.version == 0)
assert(data.zoom_refusal(r) == nil)
assert(data.zoom_refusal({scale = 4, locked = false}) == "largest")
assert(data.zoom_refusal({scale = 2, locked = false}, 2) == "largest", "the setting caps it")
assert(data.zoom_refusal({scale = 0, locked = true}) == "locked")
-- Every zoom keeps the old map inside the new one.
local cur = r
for i = 1, 4 do
	local nxt = data.zoomed(cur, "z" .. i, RANGES)
	assert(nxt.minp.x <= cur.minp.x and nxt.maxp.x >= cur.maxp.x and nxt.minp.z <= cur.minp.z and nxt.maxp.z >= cur.maxp.z)
	cur = nxt
end

-- Locking: a new id, the same area, banners kept, frames not, never native.
r.banners["1,2,3"] = {pos = {x = 1, y = 2, z = 3}}
r.frames["4,5,6"] = {pos = {x = 4, y = 5, z = 6}}
r.native = true
local l = data.locked_copy(r, "lv_9")
assert(l.id == "lv_9" and l.locked and l.cx == r.cx and l.source == "lv_1" and not l.native)
assert(l.banners["1,2,3"] and not next(l.frames))
assert(l.banners ~= r.banners, "its own table")

-- Maps the game drew: their area kept, the scale from their width.
local a = data.adopt_record("12_overworld_0_2_5", {x = -64, y = -32, z = -128}, {x = 191, y = 63, z = 127}, "overworld")
assert(a.scale == 1 and a.cx == 64 and a.cz == 0 and a.native and a.id == "12_overworld_0_2_5")
assert(data.native_scale({x = 0, z = 0}, {x = 127, z = 127}) == 0)
assert(data.native_scale({x = 0, z = 0}, {x = 4095, z = 0}) == 4, "clamped")

-- Projection: north at the top, a fraction between pixels.
local px, py = data.project(r, -64, -64)
assert(px == 0 and py == 0)
px, py = data.project(r, 0, -128)
assert(px == 64 and py == 64)
local big = data.new_record("b", {x = 0, z = 0}, 2, "overworld", RANGES)
px = data.project(big, big.minp.x + 6, 0)
assert(px == 1.5, "4 nodes a pixel")
assert(data.contains(r, -64, -192) and data.contains(r, 64, -64) and not data.contains(r, 65, -64))

-- The item meta, as the games read it.
local fields = {}
local meta = {set_string = function(_, k, v) fields[k] = v end, set_int = function(_, k, v) fields[k] = v end}
data.fill_meta(meta, z, function(p) return p.x .. "," .. p.y .. "," .. p.z end)
assert(fields["mcl_maps:id"] == "lv_3" and fields["mcl_maps:zoom"] == 2 and fields["mcl_maps:locked"] == 0)
assert(fields["mcl_maps:minp"] == "-64,-32,-320" and fields["mcl_maps:dim"] == "overworld")
assert(fields.description == "Map\nScaling at 1:2\n(Level 1/4)")
assert(data.description(l, "Ocean Explorer Map") == "Ocean Explorer Map\nScaling at 1:1\n(Level 0/4)\nLocked")

print("map_data tests passed")
