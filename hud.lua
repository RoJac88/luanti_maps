-- The held map, drawn on the HUD with its markers, the same in both games. The games' own map HUDs are idled (init.lua
-- makes mcl_maps.load_map_item return nil, all they look at).
--
-- Java's layouts: a map in the main hand with the offhand empty is shown large in the middle; with the offhand busy,
-- small to the right; a map in the offhand, small to the left. The picture dims with the light where the player
-- stands (VoxeLibre's rule). Markers: you, other players carrying a copy in the same dimension, item frames holding
-- it, banners marked on it, and an explorer map's structures.
local core = minetest
local M = {}

M.RATE = 0.1
M.CARRIED_RATE = 1
M.MAX_MARKERS = 32

-- position, scale; the image is aligned to its bottom centre.
M.LAYOUTS = {
	big = {position = {x = 0.5, y = 0.96}, scale = 2.5},
	right = {position = {x = 0.75, y = 0.8}, scale = 2},
	left = {position = {x = 0.25, y = 0.8}, scale = 2},
}

-- The HUD offset of map pixel px, py (fractional) for a layout. The image is mcl_maps' 140-pixel background with the
-- picture at 6, 6, aligned to its bottom centre.
function M.offset(layout, px, py)
	local s = layout.scale
	return {x = (-70 + 6 + px) * s, y = (-140 + 6 + py) * s}
end

-- Which layouts to show: main and off are booleans (a map in that hand), off_busy whether the offhand holds anything.
function M.layouts(main, off, off_busy)
	local list = {}
	if main then list.main = off_busy and "right" or "big" end
	if off then list.off = "left" end
	return list
end

-- The light overlay: none in full light, black as it gets darker.
function M.dim(light)
	local a = 255 - (light or 15) * 17
	if a <= 0 then return "" end
	return "^[colorize:black:" .. a
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, markers, game = deps.maps, deps.markers, deps.game
	local huds = {} -- player name -> {main = slot, off = slot}
	local carried = {} -- player name -> {id = true}

	local vars = rawget(_G, "mcl_vars")
	local hud_type = vars and vars.hud_type_field or "type"

	local function element(player, slot, key, def)
		local e = slot.elements[key]
		if not e then
			e = {id = player:hud_add(def), state = {}, kind = def[hud_type]}
			slot.elements[key] = e
			for k, v in pairs(def) do e.state[k] = v end
			return e
		end
		for k, v in pairs(def) do
			local old = e.state[k]
			local same = old == v
			if not same and type(v) == "table" and type(old) == "table" then
				same = old.x == v.x and old.y == v.y
			end
			if not same then
				player:hud_change(e.id, k, v)
				e.state[k] = v
			end
		end
		return e
	end

	local function hide(player, slot)
		for _, e in pairs(slot.elements) do
			if e.state.text ~= "blank.png" and e.state.text ~= "" then
				local blank = e.kind == "text" and "" or "blank.png"
				player:hud_change(e.id, "text", blank)
				e.state.text = blank
			end
		end
	end

	local function show(player, slot, layout_name, stack)
		local layout = M.LAYOUTS[layout_name]
		local record = maps.for_stack(stack)
		if not record then return hide(player, slot) end
		maps.validate(record)
		local pos = player:get_pos()
		local tex = maps.texture(record)
		local light = engine.get_node_light(vector.offset(pos, 0, 0.5, 0)) or 15
		local picture = "[combine:140x140:0,0=mcl_maps_map_background.png"
		if tex then picture = picture .. ":6,6=" .. markers.escape(tex) end
		element(player, slot, "map", {[hud_type] = "image", position = layout.position,
			alignment = {x = 0, y = -1}, offset = {x = 0, y = 0}, scale = {x = layout.scale, y = layout.scale},
			text = picture .. M.dim(light), z_index = 100})

		local name = player:get_player_name()
		local decorations = deps.decorations(stack)
		local unlimited = #decorations > 0
		local list = markers.static(record, decorations)
		local dim = game.dimension(pos)
		if dim == record.dim then
			for _, other in ipairs(engine.get_connected_players()) do
				local oname = other:get_player_name()
				if oname ~= name and carried[oname] and carried[oname][record.id] then
					local opos = other:get_pos()
					if game.dimension(opos) == record.dim then
						list[#list + 1] = markers.player(record, opos, other:get_look_horizontal(), "player", unlimited)
					end
				end
			end
			list[#list + 1] = markers.player(record, pos, player:get_look_horizontal(), "self", unlimited)
		end

		local mscale = layout.scale * markers.TEXTURE_SCALE
		local labels = 0
		for i = 1, M.MAX_MARKERS do
			local m = list[i]
			if m then
				element(player, slot, "m" .. i, {[hud_type] = "image", position = layout.position,
					alignment = {x = 0, y = 0}, offset = M.offset(layout, m.x, m.y),
					scale = {x = mscale, y = mscale}, text = m.texture, z_index = 101})
				if m.label then
					labels = labels + 1
					local off = M.offset(layout, m.x, m.y)
					element(player, slot, "l" .. labels, {[hud_type] = "text", position = layout.position,
						alignment = {x = 0, y = 1}, offset = {x = off.x, y = off.y + 5 * layout.scale},
						number = 0xFFFFFF, text = m.label, z_index = 102})
				end
			elseif slot.elements["m" .. i] then
				element(player, slot, "m" .. i, {text = "blank.png"})
			end
		end
		for i = labels + 1, M.MAX_MARKERS do
			if slot.elements["l" .. i] then element(player, slot, "l" .. i, {text = ""}) end
		end
	end

	local function update(player)
		local name = player:get_player_name()
		local h = huds[name]
		if not h then
			h = {main = {elements = {}}, off = {elements = {}}}
			huds[name] = h
		end
		local wield = player:get_wielded_item()
		local offhand = game.offhand(player)
		local main, off = game.is_filled_map(wield), game.is_filled_map(offhand)
		if main then game.swap_hand(player, wield) end
		local layouts = M.layouts(main, off, not offhand:is_empty())
		if layouts.main then show(player, h.main, layouts.main, wield) else hide(player, h.main) end
		if layouts.off then show(player, h.off, layouts.off, offhand) else hide(player, h.off) end
	end

	-- Which map ids each player carries anywhere (Java: a player shows on the maps they carry a copy of).
	local function scan_carried()
		for _, player in ipairs(engine.get_connected_players()) do
			local ids = {}
			local inv = player:get_inventory()
			for _, list in ipairs({"main", "offhand"}) do
				for _, stack in ipairs(inv:get_list(list) or {}) do
					if game.is_filled_map(stack) then
						local id = stack:get_meta():get_string("mcl_maps:id")
						if id ~= "" then ids[id] = true end
					end
				end
			end
			carried[player:get_player_name()] = ids
		end
	end

	engine.register_on_leaveplayer(function(player)
		huds[player:get_player_name()] = nil
		carried[player:get_player_name()] = nil
	end)

	local t, tc = 0, 0
	engine.register_globalstep(function(dtime)
		t, tc = t + dtime, tc + dtime
		if tc >= M.CARRIED_RATE then
			tc = 0
			scan_carried()
		end
		if t < M.RATE then return end
		t = 0
		for _, player in ipairs(engine.get_connected_players()) do update(player) end
	end)

	return {carried = function(name) return carried[name] or {} end, update = update, scan_carried = scan_carried}
end

return M
