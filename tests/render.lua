-- Run with: luajit tests/render.lua
minetest = {get_modpath = function() return "." end}
local render = dofile("render.lua")
local data = dofile("map_data.lua")
local RANGES = {overworld = {-32, 127}}

local colours = {
	grass = {{100, 200, 50}, {90, 180, 40}},
	water = {0, 0, 255, 128},
	sand = {220, 210, 160},
}
local function colour_of(key, param2)
	local c = colours[key]
	if c and type(c[1]) == "table" then c = c[(param2 or 0) + 1] or c[1] end
	return c
end
local function is_air(key) return key == "air" end
-- Grass at y 10 in the west half, water to y 0 over sand in the east; unloaded beyond x 1000.
local function node(x, y, z)
	if x >= 1000 then return "ignore", 0, false end
	if x < 0 then
		if y == 10 then return "grass", 1, true end
		return y < 10 and "stone" or "air", 0, true
	end
	if y <= 0 and y > -5 then return "water", 0, true end
	if y == -5 then return "sand", 0, true end
	return "air", 0, true
end
local function rgba(p) return p:byte(1), p:byte(2), p:byte(3), p:byte(4) end

local r = data.new_record("m", {x = 0, z = 0}, 0, "overworld", RANGES) -- -64..63
local pixels = render.blank()
assert(#pixels == 128 * 128 and pixels[1] == render.TRANSPARENT)
local n = render.draw_rect(pixels, node, colour_of, is_air, r.minp, r.maxp, 0, 0, 127, 127)
assert(n == 128 * 128)
local cr, cg, cb, ca = rgba(pixels[1 + 10])
assert(cr == 90 and cg == 180 and ca == 255, "grass by param2, opaque")
cr, cg, cb, ca = rgba(pixels[1 + 120])
assert(cb > cr and ca == 255 and cr > 0, "water over sand")
-- Drawn again: nothing changes.
assert(render.draw_rect(pixels, node, colour_of, is_air, r.minp, r.maxp, 0, 0, 127, 127) == 0)

-- Shading: a step up from the west is lighter, also when only that column is redrawn.
local top = 5
local function step(x, y, z)
	local h = x < 0 and 5 or top
	if y == h then return "sand", 0, true end
	return "air", 0, true
end
pixels = render.blank()
render.draw_rect(pixels, step, colour_of, is_air, r.minp, r.maxp, 0, 0, 127, 127)
local flat = pixels[1 + 64]
top = 9
assert(render.draw_rect(pixels, step, colour_of, is_air, r.minp, r.maxp, 64, 0, 64, 0) == 1, "only that pixel")
assert(pixels[1 + 64]:byte(1) > flat:byte(1), "west height read from outside the rectangle")
assert(pixels[1 + 65] == flat, "outside the rectangle untouched")

-- Unloaded land keeps the old pixel.
local far = data.new_record("f", {x = 1000, z = 0}, 0, "overworld", RANGES) -- 960..1087
pixels = render.blank()
pixels[1] = string.char(1, 2, 3, 255)
render.draw_rect(pixels, node, colour_of, is_air, far.minp, far.maxp, 0, 0, 127, 0)
assert(pixels[1] ~= string.char(1, 2, 3, 255), "x 960 is loaded")
assert(pixels[1 + 50] == render.TRANSPARENT, "x 1010 is not: kept")

-- Sampling: the pixel's west, north node; 4 nodes a pixel at scale 2.
local big = data.new_record("b", {x = 0, z = 0}, 2, "overworld", RANGES)
local sx, sz = render.sample_pos(big.minp, big.maxp, 1, 1)
assert(sx == big.minp.x + 4 and sz == big.maxp.z - 4)

-- Rectangles near a player, clipped.
local x0, y0, x1, y1 = render.rect_near(r.minp, r.maxp, 0, 0, 16)
assert(x0 == 48 and x1 == 80 and y0 == 47 and y1 == 79, table.concat({x0, y0, x1, y1}, ","))
x0, y0, x1, y1 = render.rect_near(r.minp, r.maxp, -64, 63, 128)
assert(x0 == 0 and y0 == 0 and x1 == 127 and y1 == 127)
assert(render.rect_near(r.minp, r.maxp, 1000, 0, 128) == nil)

-- Raw round trip.
pixels[7] = string.char(9, 8, 7, 6)
local back = render.from_raw(render.to_raw(pixels))
assert(back[7] == pixels[7] and #back == #pixels)
assert(render.from_raw("short") == nil)

-- The queue: full draws wait for the land, twice; work is spread over steps.
local emerges = {}
local engine = {
	EMERGE_CANCELLED = 0, EMERGE_ERRORED = 1, EMERGE_GENERATED = 3,
	emerge_area = function(a, b, cb) emerges[#emerges + 1] = cb end,
}
local game = {node_reader = function() return node, false end,
	colour_lookup = function() return colour_of, is_air end}
local q = render.new_queue(engine, game, 1000)
local done
assert(q.add({key = "m", record = r, pixels = render.blank(), emerge = true, rect = {0, 0, 127, 127},
	done = function(job, changed) done = {job = job, changed = changed} end}))
assert(not q.add({key = "m", record = r, pixels = render.blank(), rect = {0, 0, 1, 1}, done = function() end}),
	"one job a map at a time")
q.step()
assert(not done and #emerges == 1, "waiting for the land")
emerges[1](nil, engine.EMERGE_GENERATED, 0)
assert(#emerges == 2)
q.step()
assert(not done, "the second pass")
emerges[2](nil, engine.EMERGE_GENERATED, 0)
q.step()
assert(done and done.changed == 128 * 128 and not done.job.failed and not q.pending("m"))
-- A failed emerge: done, marked failed, nothing drawn.
done = nil
q.add({key = "m", record = r, pixels = render.blank(), emerge = true, rect = {0, 0, 127, 127},
	done = function(job, changed) done = {job = job, changed = changed} end})
emerges[3](nil, engine.EMERGE_CANCELLED, 0)
emerges[4](nil, engine.EMERGE_GENERATED, 0)
q.step()
assert(done.job.failed and done.changed == 0)
-- A tight budget spreads rows over steps.
local slow = render.new_queue(engine, game, 0)
done = nil
slow.add({key = "s", record = r, pixels = render.blank(), rect = {0, 0, 127, 3}, done = function() done = true end})
for _ = 1, 3 do slow.step() end
assert(not done, "a row a step")
slow.step()
assert(done)

print("render tests passed")
