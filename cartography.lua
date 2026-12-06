-- The cartography table, as Java's: a map on top and, below it, paper (zoom out), an empty map (two copies) or a glass
-- pane (lock). Both games' tables open this one: VoxeLibre's own and Mineclonia's, which has no window.
--
-- The output previews the result. The new map a zoom or a lock makes is created only when the output is taken.
local core = minetest
local M = {}

M.FORMNAME = "lv_maps:cartography_table"
M.IN, M.OUT = "lv_maps_carto_in", "lv_maps_carto_out"

-- What the table does with `top` and `bottom` (item names; `top_map` the top's record or nil): {action, count} or
-- nil, and why not when it can't (for the window). `items`: paper, empty map, glass pane names; `is_filled(name)`;
-- `max_scale`.
function M.rule(top, bottom, top_map, items, is_filled, max_scale, zoom_refusal)
	if top == "" or not is_filled(top) or not top_map then return nil end
	if bottom == items.paper then
		local why = zoom_refusal(top_map, max_scale)
		if why then return nil, why end
		return {action = "zoom", count = 1}
	elseif bottom == items.empty then
		return {action = "copy", count = 2}
	elseif bottom == items.pane then
		if top_map.locked then return nil, "locked" end
		return {action = "lock", count = 1}
	end
	return nil
end

-- Which slot an item may go in: 1 (a filled map), 2 (paper, empty map, glass pane) or nil.
function M.slot_for(name, items, is_filled)
	if is_filled(name) then return 1 end
	if name == items.paper or name == items.empty or name == items.pane then return 2 end
	return nil
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, create, game, data = deps.maps, deps.create, deps.game, deps.data
	local S = deps.S or function(s) return s end
	local F = engine.formspec_escape
	local items = {paper = game.PAPER, empty = game.EMPTY_MAP, pane = game.glass_pane()}
	local function is_filled(name) return engine.get_item_group(name, "filled_map") > 0 end
	local pending = {} -- player name -> function making the previewed map
	local open = {}

	local function slot_bg(x, y, w, h)
		local fs = rawget(_G, "mcl_formspec")
		if fs and fs.get_itemslot_bg_v4 then return fs.get_itemslot_bg_v4(x, y, w, h) end
		return ""
	end
	local function label_colour(text)
		local fs = rawget(_G, "mcl_formspec")
		return fs and fs.label_color and engine.colorize(fs.label_color, text) or text
	end

	local function preview(action, tex, why)
		local parts = {"image[5.125,0.5;4,4;mcl_maps_map_background.png]"}
		local function pic(x, y, s)
			if tex then parts[#parts + 1] = string.format("image[%g,%g;%g,%g;%s]", x, y, s, s, F(tex)) end
		end
		if action == "zoom" then
			pic(6.125, 1.5, 2)
		elseif action == "copy" then
			parts = {"image[6.125,0.5;3,3;mcl_maps_map_background.png]",
				"image[5.125,1.5;3,3;mcl_maps_map_background.png]"}
			pic(6.375, 0.75, 2.5)
			pic(5.375, 1.75, 2.5)
		else
			pic(5.375, 0.75, 3.5)
		end
		if action == "lock" then parts[#parts + 1] = "label[5.4,4.2;" .. F(S("Locked")) .. "]" end
		if why == "locked" then
			parts[#parts + 1] = "label[5.4,4.2;" .. F(S("This map is locked")) .. "]"
		elseif why == "largest" then
			parts[#parts + 1] = "label[5.4,4.2;" .. F(S("This map can't be zoomed out further")) .. "]"
		end
		return table.concat(parts)
	end

	local function refresh(player)
		local name = player:get_player_name()
		local inv = player:get_inventory()
		local top, bottom = inv:get_stack(M.IN, 1), inv:get_stack(M.IN, 2)
		local record = not top:is_empty() and is_filled(top:get_name()) and maps.for_stack(top) or nil
		local rule, why = M.rule(top:get_name(), bottom:get_name(), record, items, is_filled, create.max_scale,
			data.zoom_refusal)
		pending[name] = nil
		local out = ItemStack("")
		if rule then
			if rule.action == "copy" then
				out = ItemStack(top)
				out:set_count(2)
			else
				local stack, make = (rule.action == "zoom" and create.plan_zoom or create.plan_lock)(top)
				if stack then
					out, pending[name] = stack, make
				end
			end
		end
		inv:set_stack(M.OUT, 1, out)
		local tex = record and maps.texture(record)
		local fs = table.concat({
			"formspec_version[4]",
			"size[11.75,10.425]",
			"label[0.375,0.375;", F(label_colour(S("Cartography Table"))), "]",
			slot_bg(1, 0.75, 1, 1),
			"list[current_player;", M.IN, ";1,0.75;1,1;0]",
			"image[1,2;1,1;mcl_anvils_inventory_cross.png]",
			slot_bg(1, 3.25, 1, 1),
			"list[current_player;", M.IN, ";1,3.25;1,1;1]",
			"image[2.7,2;2,1;mcl_anvils_inventory_arrow.png]",
			record and preview(rule and rule.action, tex, why) or "",
			slot_bg(9.75, 2, 1, 1),
			"list[current_player;", M.OUT, ";9.75,2;1,1;]",
			"label[0.375,4.7;", F(label_colour(S("Inventory"))), "]",
			slot_bg(0.375, 5.1, 9, 3),
			"list[current_player;main;0.375,5.1;9,3;9]",
			slot_bg(0.375, 9.05, 9, 1),
			"list[current_player;main;0.375,9.05;9,1;]",
			"listring[current_player;", M.OUT, "]",
			"listring[current_player;main]",
			"listring[current_player;", M.IN, "]",
			"listring[current_player;main]",
		})
		engine.show_formspec(name, M.FORMNAME, fs)
	end

	-- Gives back what is left in the table.
	local function give_back(player)
		local inv = player:get_inventory()
		for i = 1, inv:get_size(M.IN) do
			local stack = inv:get_stack(M.IN, i)
			if not stack:is_empty() then
				local left = inv:add_item("main", stack)
				if not left:is_empty() then engine.add_item(player:get_pos(), left) end
			end
		end
		inv:set_list(M.IN, {})
		inv:set_list(M.OUT, {})
		pending[player:get_player_name()] = nil
	end

	-- The output was taken: the map made, the inputs used.
	local function taken(player)
		local name = player:get_player_name()
		local make = pending[name]
		pending[name] = nil
		if make then make() end
		local inv = player:get_inventory()
		for i = 1, 2 do
			local stack = inv:get_stack(M.IN, i)
			stack:take_item(1)
			inv:set_stack(M.IN, i, stack)
		end
		refresh(player)
	end

	engine.register_on_joinplayer(function(player)
		local inv = player:get_inventory()
		inv:set_size(M.IN, 2)
		inv:set_size(M.OUT, 1)
		give_back(player)
	end)
	engine.register_on_leaveplayer(function(player)
		give_back(player)
		open[player:get_player_name()] = nil
	end)

	engine.register_allow_player_inventory_action(function(player, action, inv, info)
		if not open[player:get_player_name()] then
			if (info.to_list == M.IN or info.to_list == M.OUT or info.listname == M.IN or info.listname == M.OUT) then
				return 0
			end
			return
		end
		if action == "move" then
			if info.to_list == M.OUT then return 0 end
			if info.from_list == M.OUT then
				-- All of the output at once, and only into an empty slot or onto the same maps.
				local out = inv:get_stack(M.OUT, 1)
				local dest = inv:get_stack(info.to_list, info.to_index)
				if info.count ~= out:get_count() then return 0 end
				if not dest:is_empty() and not dest:item_fits(out) then return 0 end
				return info.count
			end
			if info.to_list == M.IN then
				local stack = inv:get_stack(info.from_list, info.from_index)
				local want = M.slot_for(stack:get_name(), items, is_filled)
				if want ~= info.to_index then return 0 end
				if want == 1 then return 1 end
				return info.count
			end
		elseif action == "put" and (info.listname == M.IN or info.listname == M.OUT) then
			return 0
		elseif action == "take" and info.listname == M.OUT then
			return info.stack:get_count() == inv:get_stack(M.OUT, 1):get_count() and info.stack:get_count() or 0
		end
	end)

	engine.register_on_player_inventory_action(function(player, action, _, info)
		if not open[player:get_player_name()] then return end
		if action == "move" then
			if info.from_list == M.OUT then
				taken(player)
			elseif info.to_list == M.IN or info.from_list == M.IN then
				refresh(player)
			end
		elseif action == "take" then
			if info.listname == M.OUT then taken(player)
			elseif info.listname == M.IN then refresh(player) end
		end
	end)

	engine.register_on_player_receive_fields(function(player, formname, fields)
		if formname ~= M.FORMNAME then return end
		if fields.quit then
			give_back(player)
			open[player:get_player_name()] = nil
		end
		return true
	end)

	local function on_rightclick(_, _, player, itemstack)
		if player and player:is_player() and not player:get_player_control().sneak then
			open[player:get_player_name()] = true
			refresh(player)
		end
		return itemstack
	end
	if engine.registered_nodes["mcl_cartography_table:cartography_table"] then
		engine.override_item("mcl_cartography_table:cartography_table", {
			on_rightclick = on_rightclick,
			_tt_help = S("Used to copy, lock, and zoom out maps"),
		})
	end
	return {refresh = refresh}
end

return M
