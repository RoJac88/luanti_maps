-- Map data: a map's area on Java's grid, its record, and the rules for zooming, locking and copying.
--
-- As in Java, a map is an id: its copies share it, and with it the picture and the banner and frame markers. A
-- record per id (`new_record`) is kept by the engine side (maps.lua) in mod storage. What follows a stack instead
-- (structure markers of explorer maps) is on its item meta.
local M = {}

M.MAX_SCALE = 4
M.PIXELS = 128

-- Nodes a side at `scale` (0: 128, as Java's 1:1).
function M.size(scale)
	return M.PIXELS * 2 ^ scale
end

-- Java's grid: maps tile from -64, so the scale-0 map made at 0 spans -64 to 63, and a scale-3 one -64 to 959.
function M.centre(v, scale)
	local size = M.size(scale)
	return math.floor((v + 64) / size) * size + size / 2 - 64
end

-- y range drawn in a dimension. `ranges`: {overworld = {min, max}, nether = ..., end = ...}, from game.lua.
local function y_range(dim, ranges)
	local r = ranges[dim] or ranges.overworld
	return r[1], r[2]
end

-- The area of a map centred on cx, cz.
function M.bounds(cx, cz, scale, dim, ranges)
	local half = M.size(scale) / 2
	local miny, maxy = y_range(dim, ranges)
	return {x = cx - half, y = miny, z = cz - half}, {x = cx + half - 1, y = maxy, z = cz + half - 1}
end

-- A new map record at `pos` (scale 0 for a filled empty map).
function M.new_record(id, pos, scale, dim, ranges)
	local cx, cz = M.centre(pos.x, scale), M.centre(pos.z, scale)
	local minp, maxp = M.bounds(cx, cz, scale, dim, ranges)
	return {id = id, scale = scale, cx = cx, cz = cz, dim = dim, minp = minp, maxp = maxp,
		version = 0, locked = false, banners = {}, frames = {}}
end

-- The scale of a map the game drew, from its corners (its width: 128 nodes is Java's scale 0).
function M.native_scale(minp, maxp)
	local width = maxp.x - minp.x + 1
	local scale = math.floor(math.log(width / M.PIXELS) / math.log(2) + 0.5)
	return math.max(0, math.min(M.MAX_SCALE, scale))
end

-- A record for a map the game drew, keeping its id (so its copies follow) and its own area.
function M.adopt_record(id, minp, maxp, dim)
	local scale = M.native_scale(minp, maxp)
	return {id = id, scale = scale, cx = math.floor((minp.x + maxp.x + 1) / 2), cz = math.floor((minp.z + maxp.z + 1) / 2),
		dim = dim, minp = {x = minp.x, y = minp.y, z = minp.z}, maxp = {x = maxp.x, y = maxp.y, z = maxp.z},
		version = 0, locked = false, banners = {}, frames = {}, native = true}
end

-- Why `record` can't be zoomed out, or nil: locked, or at the largest scale (`max`, the setting).
function M.zoom_refusal(record, max)
	if record.locked then return "locked" end
	if record.scale >= math.min(max or M.MAX_SCALE, M.MAX_SCALE) then return "largest" end
	return nil
end

-- The record a zoom makes (Java: a new map, one scale out, on the grid cell holding the old centre).
function M.zoomed(record, id, ranges)
	local scale = record.scale + 1
	return M.new_record(id, {x = record.cx, z = record.cz}, scale, record.dim, ranges)
end

-- The record locking makes: Java's new locked map, the same area and picture.
function M.locked_copy(record, id)
	local copy = {}
	for k, v in pairs(record) do copy[k] = v end
	copy.id = id
	copy.locked = true
	copy.banners, copy.frames = {}, {}
	for k, b in pairs(record.banners or {}) do copy.banners[k] = b end
	copy.source = record.id
	copy.native = nil
	return copy
end

-- Fills the item meta the games read (`meta`: set_string, set_int) and our description lines.
-- `pos_to_string` formats corners as the games do.
function M.fill_meta(meta, record, pos_to_string, label)
	meta:set_string("mcl_maps:id", record.id)
	meta:set_int("mcl_maps:cx", record.cx)
	meta:set_int("mcl_maps:cz", record.cz)
	meta:set_string("mcl_maps:dim", record.dim)
	-- VoxeLibre's level: 1 is Java's scale 0.
	meta:set_int("mcl_maps:zoom", record.scale + 1)
	meta:set_string("mcl_maps:minp", pos_to_string(record.minp))
	meta:set_string("mcl_maps:maxp", pos_to_string(record.maxp))
	meta:set_int("mcl_maps:locked", record.locked and 1 or 0)
	meta:set_string("description", M.description(record, label))
end

-- Java's tooltip: the name, the scale and level, and "Locked".
function M.description(record, label)
	local lines = {label or "Map", string.format("Scaling at 1:%d", 2 ^ record.scale),
		string.format("(Level %d/%d)", record.scale, M.MAX_SCALE)}
	if record.locked then lines[#lines + 1] = "Locked" end
	return table.concat(lines, "\n")
end

-- The 0-based pixel a world x, z falls on, fractional (markers sit between pixels).
function M.project(record, x, z)
	local step = (record.maxp.x - record.minp.x + 1) / M.PIXELS
	return (x - record.minp.x) / step, (record.maxp.z + 1 - z) / step
end

-- Whether x, z lies on the map.
function M.contains(record, x, z)
	return x >= record.minp.x and x <= record.maxp.x + 1 and z >= record.minp.z and z <= record.maxp.z + 1
end

return M
