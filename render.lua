-- Drawing maps: mcl_maps' picture (VoxeLibre's algorithm: colours from colors.json, alpha-blended down to the
-- first solid node, shaded by the height step from the west), for any area, as 128 by 128 pixels.
--
-- The pure part draws a rectangle of pixels into a buffer of 4-byte strings, so a redraw near a player touches only
-- that part. The engine part queues jobs and draws a few rows per server step, so a 2048-node map doesn't stall.
local core = minetest
local M = {}

M.PIXELS = 128
M.TRANSPARENT = string.char(0, 0, 0, 0)

local floor, max, min, char = math.floor, math.max, math.min, string.char

local function clamp(v)
	v = floor(v + 0.5)
	if v < 0 then return 0 elseif v > 255 then return 255 end
	return v
end

-- One column: colour and ground height, from maxy down. `node(x, y, z)` -> key, param2, loaded; `colour_of(key,
-- param2)` -> colour or nil; `is_air(key)`. Returns r, g, b, a, height, and false if it met unloaded land.
function M.column(node, colour_of, is_air, x, z, miny, maxy)
	local r, g, b, alpha = 0, 0, 0, 0
	local height
	local solid_under_air = -1
	for y = maxy, miny, -1 do
		local key, param2, loaded = node(x, y, z)
		if not loaded then return 0, 0, 0, 0, nil, false end
		if not is_air(key) then
			local colour = colour_of(key, param2)
			if colour then
				if solid_under_air == 0 then
					r, g, b, alpha, height = 0, 0, 0, 0, nil
					solid_under_air = 1
				end
				if alpha < 255 then
					local a = (colour[4] or 255) * (255 - alpha) / 255
					local f = a / 255
					r, g, b = r + f * colour[1], g + f * colour[2], b + f * colour[3]
					alpha = alpha + a
				end
				if alpha > 140 and not height then height = y end
				if alpha >= 250 and solid_under_air > 0 then
					return r, g, b, 255, height, true
				end
			end
		elseif solid_under_air == -1 then
			solid_under_air = 0
		end
	end
	return r, g, b, alpha, height, true
end

-- The node a pixel samples: its top-left (west, north) node, as mcl_maps samples.
function M.sample_pos(minp, maxp, px, py)
	local step = (maxp.x - minp.x + 1) / M.PIXELS
	return minp.x + px * step, maxp.z - py * step
end

-- Draws pixels px0..px1, py0..py1 (0-based, inclusive) into `pixels` (index py * 128 + px + 1). A column that meets
-- unloaded land keeps its old pixel. Shading needs the height west of px0, so that column is sampled too.
-- Returns how many pixels changed.
function M.draw_rect(pixels, node, colour_of, is_air, minp, maxp, px0, py0, px1, py1)
	local changed = 0
	for py = py0, py1 do
		local last_height
		if px0 > 0 then
			local wx, wz = M.sample_pos(minp, maxp, px0 - 1, py)
			last_height = select(5, M.column(node, colour_of, is_air, wx, wz, minp.y, maxp.y))
		end
		for px = px0, px1 do
			local x, z = M.sample_pos(minp, maxp, px, py)
			local r, g, b, a, height, loaded = M.column(node, colour_of, is_air, x, z, minp.y, maxp.y)
			if loaded then
				if a >= 255 and last_height and height then
					local d = max(-48, min((height - last_height) * 8, 48))
					r, g, b = r + d, g + d, b + d
				end
				local p = char(clamp(r), clamp(g), clamp(b), clamp(a))
				local i = py * M.PIXELS + px + 1
				if pixels[i] ~= p then
					pixels[i] = p
					changed = changed + 1
				end
			end
			last_height = height
		end
	end
	return changed
end

function M.blank()
	local pixels = {}
	for i = 1, M.PIXELS * M.PIXELS do pixels[i] = M.TRANSPARENT end
	return pixels
end

-- Pixels from a raw RGBA string, and back.
function M.from_raw(raw)
	if not raw or #raw ~= M.PIXELS * M.PIXELS * 4 then return nil end
	local pixels = {}
	for i = 1, M.PIXELS * M.PIXELS do pixels[i] = raw:sub(i * 4 - 3, i * 4) end
	return pixels
end

function M.to_raw(pixels)
	return table.concat(pixels)
end

-- The pixel rectangle within `radius` nodes of x, z, clipped to the map; nil if none of it is on the map.
function M.rect_near(minp, maxp, x, z, radius)
	local step = (maxp.x - minp.x + 1) / M.PIXELS
	local px0 = floor((x - radius - minp.x) / step)
	local px1 = floor((x + radius - minp.x) / step)
	local py0 = floor((maxp.z - (z + radius)) / step)
	local py1 = floor((maxp.z - (z - radius)) / step)
	px0, py0 = max(0, px0), max(0, py0)
	px1, py1 = min(M.PIXELS - 1, px1), min(M.PIXELS - 1, py1)
	if px0 > px1 or py0 > py1 then return nil end
	return px0, py0, px1, py1
end

-- The engine side ---------------------------------------------------------------------------------------------

-- A queue of drawing jobs. job = {record, pixels, rect = {px0, py0, px1, py1}, emerge = bool, done = cb(job,
-- changed)}. Full draws generate the land first (twice, as mcl_maps does, so structures the first pass triggered are
-- placed); redraws read only what is loaded.
function M.new_queue(engine, game, budget_ms)
	engine = engine or core
	local q = {jobs = {}, busy = {}}
	local budget = (budget_ms or 8) / 1000
	local node, by_cid = game.node_reader()
	local colour_of, is_air = game.colour_lookup(by_cid)

	function q.add(job)
		if q.busy[job.key] then return false end
		q.busy[job.key] = true
		job.row = job.rect[2]
		job.changed = 0
		if job.emerge then
			job.waiting = true
			local m = job.record
			local function failed(action) return action == engine.EMERGE_CANCELLED or action == engine.EMERGE_ERRORED end
			local bad = false
			engine.emerge_area(m.minp, m.maxp, function(_, action, remaining)
				if failed(action) then bad = true end
				if remaining > 0 then return end
				engine.emerge_area(m.minp, m.maxp, function(_, action2, left)
					if failed(action2) then bad = true end
					if left > 0 then return end
					job.waiting = false
					job.failed = bad
				end)
			end)
		end
		q.jobs[#q.jobs + 1] = job
		return true
	end

	function q.step()
		local start = os.clock()
		local i = 1
		while i <= #q.jobs do
			local job = q.jobs[i]
			if job.waiting then
				i = i + 1
			else
				local r = job.rect
				local m = job.record
				while job.row <= r[4] and not job.failed do
					job.changed = job.changed + M.draw_rect(job.pixels, node, colour_of, is_air, m.minp, m.maxp,
						r[1], job.row, r[3], job.row)
					job.row = job.row + 1
					if job.row <= r[4] and os.clock() - start > budget then return end
				end
				table.remove(q.jobs, i)
				q.busy[job.key] = nil
				job.done(job, job.changed)
				if os.clock() - start > budget then return end
			end
		end
	end

	function q.pending(key) return q.busy[key] == true end
	return q
end

return M
