-- Making maps: an empty map used makes a scale-0 map on Java's grid; crafting copies a map onto up to 8 empty maps
-- or zooms it out with 8 paper; and unlocked maps redraw near whoever holds them.
local core = minetest
local M = {}

M.REDRAW_RADIUS = 128

-- What a crafting grid does, from the names in it: "copy" (one filled map and 1 to 8 empty maps; n is the number of
-- empty maps), "zoom" (one filled map and 8 paper), or nil. `is_filled(name)`.
function M.craft_kind(names, is_filled, paper, empty)
	local filled, paper_n, empty_n, other = 0, 0, 0, 0
	for _, name in ipairs(names) do
		if name ~= "" then
			if is_filled(name) then filled = filled + 1
			elseif name == paper then paper_n = paper_n + 1
			elseif name == empty then empty_n = empty_n + 1
			else other = other + 1 end
		end
	end
	if filled ~= 1 or other > 0 then return nil end
	if paper_n == 8 and empty_n == 0 then return "zoom" end
	if paper_n == 0 and empty_n >= 1 and empty_n <= 8 then return "copy", empty_n end
	return nil
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, game, data = deps.maps, deps.game, deps.data
	local S = deps.S or function(s) return s end
	local max_scale = tonumber(engine.settings:get("lv_maps_max_scale")) or data.MAX_SCALE
	local api = {max_scale = max_scale}

	-- A filled map item for `record`, with the label it should carry.
	function api.item(record, label, count)
		local stack = ItemStack(game.FILLED_MAP .. " " .. (count or 1))
		data.fill_meta(stack:get_meta(), record, engine.pos_to_string, label)
		return stack
	end

	local function result_stack(stack, record)
		local out = ItemStack(stack)
		out:set_name(game.FILLED_MAP)
		out:set_count(1)
		data.fill_meta(out:get_meta(), record, engine.pos_to_string, deps.label(out))
		return out
	end

	-- A zoom of the map on `stack`, not yet made: the stack it gives and a function making it (saving the new map
	-- and drawing it). Or nil and why not. Java's zoom is a new map, one scale out.
	function api.plan_zoom(stack)
		local record = maps.for_stack(stack)
		if not record then return nil, "not a map" end
		local why = data.zoom_refusal(record, max_scale)
		if why then return nil, why end
		local zoomed = data.zoomed(record, maps.new_id(), maps.ranges)
		return result_stack(stack, zoomed), function()
			maps.put(zoomed)
			maps.draw(zoomed)
		end
	end

	-- Locking the map on `stack`, not yet done: the stack and a function doing it. Java makes a new locked map with
	-- the same picture. Nil if locked already.
	function api.plan_lock(stack)
		local record = maps.for_stack(stack)
		if not record then return nil, "not a map" end
		if record.locked then return nil, "locked" end
		local copy = data.locked_copy(record, maps.new_id())
		return result_stack(stack, copy), function()
			if record.transient then maps.put(record) end
			deps.copy_picture(record, copy)
		end
	end

	function api.zoom(stack)
		local out, make = api.plan_zoom(stack)
		if not out then return nil, make end
		make()
		return out
	end

	function api.lock(stack)
		local out, make = api.plan_lock(stack)
		if not out then return nil, make end
		make()
		return out
	end

	local function fill(itemstack, placer, pointed_thing)
		local util = rawget(_G, "mcl_util")
		if util and util.call_on_rightclick then
			local new_stack = util.call_on_rightclick(itemstack, placer, pointed_thing)
			if new_stack then return new_stack end
		end
		if not placer or not placer:is_player() then return itemstack end
		if not engine.settings:get_bool("enable_real_maps", true) then return itemstack end
		game.tell(placer, S("It may take a moment for the map to be ready."))
		local pos = placer:get_pos()
		local record = maps.create(pos, 0, game.dimension(pos), function(_, ok)
			if ok and placer:is_valid() then game.tell(placer, S("The new map is now ready."), "green") end
		end)
		local map = api.item(record)
		itemstack:take_item()
		if itemstack:is_empty() then return map end
		local inv = placer:get_inventory()
		if inv:room_for_item("main", map) then inv:add_item("main", map) else engine.add_item(pos, map) end
		return itemstack
	end
	engine.override_item(game.EMPTY_MAP, {on_place = fill, on_secondary_use = fill})

	-- Java's copies: a filled map and up to 8 empty maps. The games register 1 + 1; their on_craft copies the meta.
	for n = 2, 8 do
		local recipe = {"group:filled_map"}
		for _ = 1, n do recipe[#recipe + 1] = game.EMPTY_MAP end
		engine.register_craft({type = "shapeless", output = game.FILLED_MAP .. " " .. (n + 1), recipe = recipe})
	end
	-- Zooming with 8 paper around the map.
	engine.register_craft({
		output = game.FILLED_MAP,
		recipe = {
			{game.PAPER, game.PAPER, game.PAPER},
			{game.PAPER, "group:filled_map", game.PAPER},
			{game.PAPER, game.PAPER, game.PAPER},
		},
	})

	local function grid_kind(grid)
		local names = {}
		for i, stack in ipairs(grid) do names[i] = stack:get_name() end
		return M.craft_kind(names, function(name) return engine.get_item_group(name, "filled_map") > 0 end,
			game.PAPER, game.EMPTY_MAP)
	end
	local function filled_in(grid)
		for _, stack in ipairs(grid) do
			if game.is_filled_map(stack) then return stack end
		end
	end

	engine.register_craft_predict(function(itemstack, _, grid)
		if itemstack:get_name() ~= game.FILLED_MAP then return end
		if grid_kind(grid) ~= "zoom" then return end
		local record = maps.for_stack(filled_in(grid))
		if not record or data.zoom_refusal(record, max_scale) then return ItemStack("") end
		local preview = ItemStack(filled_in(grid))
		preview:set_name(game.FILLED_MAP)
		preview:set_count(1)
		local shown = {}
		for k, v in pairs(record) do shown[k] = v end
		shown.scale = record.scale + 1
		preview:get_meta():set_string("description", data.description(shown, deps.label(preview)))
		return preview
	end)
	engine.register_on_craft(function(itemstack, _, grid)
		if itemstack:get_name() ~= game.FILLED_MAP then return end
		if grid_kind(grid) ~= "zoom" then return end
		local out = api.zoom(filled_in(grid))
		return out or ItemStack(filled_in(grid))
	end)

	-- Redraws unlocked maps near their holders, as Java's maps fill in while held.
	local interval = tonumber(engine.settings:get("lv_maps_redraw_interval")) or 5
	local t = 0
	engine.register_globalstep(function(dtime)
		t = t + dtime
		if t < interval then return end
		t = 0
		for _, player in ipairs(engine.get_connected_players()) do
			local pos = player:get_pos()
			for _, stack in ipairs({player:get_wielded_item(), game.offhand(player)}) do
				if game.is_filled_map(stack) then
					local record = maps.for_stack(stack)
					if record and not record.locked and record.dim == game.dimension(pos) then
						if record.transient then
							maps.adopt(record)
						elseif record.version > 0 then
							maps.redraw_near(record, pos.x, pos.z, M.REDRAW_RADIUS)
						end
					end
				end
			end
		end
	end)

	return api
end

return M
