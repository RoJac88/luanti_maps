-- Markers: where each sits on a map, which way it points and how it looks. Pure.
--
-- Java's rules: 16 facings; a player off the map shows as a dot at the edge, large within 320 map pixels of the
-- centre, beyond that a small dot on explorer maps ("unlimited tracking") and nothing on others. Players aren't
-- shown on a map in an item frame.
local data = dofile((minetest and minetest.get_modpath and minetest.get_modpath("lv_maps") or ".") .. "/map_data.lua")
local M = {}

M.COLOURS = {
	self = "#FFFFFF",
	player = "#4C7CFF",
	frame = "#3FCC3F",
}
-- Marker textures are at twice a map pixel (tools/make_textures.py).
M.TEXTURE_SCALE = 0.5
M.OFF_MAP_RANGE = 320

-- Facing 0..15, counterclockwise from north, from a yaw (radians, Luanti's: 0 north, counterclockwise).
function M.facing(yaw)
	return math.floor((yaw or 0) / (2 * math.pi) * 16 + 0.5) % 16
end

-- The yaw a horizontal direction points along (Luanti's vector.dir_to_yaw).
function M.dir_yaw(dx, dz)
	return math.atan2(-dx, dz)
end

-- The arrow texture for a facing, tinted.
function M.arrow(facing, colour)
	local tex = "lv_maps_arrow_" .. (facing % 4) .. ".png"
	local quarter = math.floor(facing / 4) * 90
	if quarter > 0 then tex = tex .. "^[transformR" .. quarter end
	if colour and colour ~= "#FFFFFF" then tex = tex .. "^[multiply:" .. colour end
	return tex
end

function M.dot(large, colour)
	local tex = large and "lv_maps_dot_large.png" or "lv_maps_dot_small.png"
	if colour and colour ~= "#FFFFFF" then tex = tex .. "^[multiply:" .. colour end
	return tex
end

-- A player's marker on `record`: {x, y (map pixels, fractional), texture} or nil when hidden. `kind`: "self" or
-- "player"; `unlimited`: explorer maps track players at any distance.
function M.player(record, pos, yaw, kind, unlimited)
	local colour = M.COLOURS[kind] or M.COLOURS.player
	local px, py = data.project(record, pos.x, pos.z)
	local size = data.PIXELS
	if px >= 0 and px <= size and py >= 0 and py <= size then
		return {x = px, y = py, texture = M.arrow(M.facing(yaw), colour)}
	end
	-- From the centre in map pixels, as Java measures.
	local fx, fy = px - size / 2, py - size / 2
	local large = math.abs(fx) < M.OFF_MAP_RANGE and math.abs(fy) < M.OFF_MAP_RANGE
	if not large and not unlimited then return nil end
	local cx = math.max(0, math.min(size, px))
	local cy = math.max(0, math.min(size, py))
	return {x = cx, y = cy, texture = M.dot(large, colour)}
end

-- A frame's marker: the frame's position, pointing the way the frame faces (`dir`: the wall's direction from it,
-- as core.wallmounted_to_dir gives). Nil off the map.
function M.frame(record, frame)
	if not data.contains(record, frame.pos.x, frame.pos.z) then return nil end
	local px, py = data.project(record, frame.pos.x + 0.5, frame.pos.z + 0.5)
	local facing = 0
	local d = frame.dir
	if d and (d.x ~= 0 or d.z ~= 0) then facing = M.facing(M.dir_yaw(-d.x, -d.z)) end
	return {x = px, y = py, texture = M.arrow(facing, M.COLOURS.frame)}
end

-- A banner's marker: its flag in its colour, and its name below. Nil off the map.
function M.banner(record, banner)
	if not data.contains(record, banner.pos.x, banner.pos.z) then return nil end
	local px, py = data.project(record, banner.pos.x + 0.5, banner.pos.z + 0.5)
	local tex = "lv_maps_banner.png"
	if banner.colour then tex = tex .. "^[multiply:" .. banner.colour end
	return {x = px, y = py, texture = tex, label = banner.name ~= "" and banner.name or nil}
end

-- A structure's icon (explorer maps): {pos, icon}. Nil off the map.
function M.structure(record, decoration)
	if not data.contains(record, decoration.pos.x, decoration.pos.z) then return nil end
	local px, py = data.project(record, decoration.pos.x + 0.5, decoration.pos.z + 0.5)
	return {x = px, y = py, texture = "lv_maps_icon_" .. decoration.icon .. ".png"}
end

-- The markers that don't move: frames, banners and the stack's structures (`decorations`). `skip_frame`: the
-- position key of the frame the map hangs in, if any. Sorted so the result is stable.
function M.static(record, decorations, skip_frame)
	local list = {}
	local keys = {}
	for k in pairs(record.frames or {}) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do
		if k ~= skip_frame then list[#list + 1] = M.frame(record, record.frames[k]) end
	end
	keys = {}
	for k in pairs(record.banners or {}) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do list[#list + 1] = M.banner(record, record.banners[k]) end
	for _, d in ipairs(decorations or {}) do list[#list + 1] = M.structure(record, d) end
	return list
end

-- Escapes a texture for use inside [combine.
function M.escape(tex)
	return (tex:gsub("[\\%^:]", function(c) return "\\" .. c end))
end

-- A framed map's texture: the picture doubled to 256 so 16-pixel markers cover 8 map pixels, with the static
-- markers blitted centred.
function M.combine(base, list)
	local parts = {"[combine:256x256:0,0=" .. M.escape(base .. "^[resize:256x256")}
	for _, m in ipairs(list) do
		local x = math.floor(m.x * 2 + 0.5) - 8
		local y = math.floor(m.y * 2 + 0.5) - 8
		x, y = math.max(-8, math.min(248, x)), math.max(-8, math.min(248, y))
		parts[#parts + 1] = string.format("%d,%d=%s", x, y, M.escape(m.texture))
	end
	return table.concat(parts, ":")
end

return M
