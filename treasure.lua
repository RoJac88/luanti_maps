-- Buried treasure maps, as Java's: found in shipwreck map chests and ocean ruin chests, a scale-1 map with a red X
-- on the nearest buried treasure. Mineclonia only: VoxeLibre has no buried treasure.
--
-- The chest holds an unbound map (lv_maps:buried_treasure_map). It binds when first held, to the nearest buried
-- treasure (Java searches 50 chunks around the chest), or becomes an empty map if there is none, as Java's does.
-- * Mineclonia's level generator: buried treasure is a structure, located from the seed.
-- * Its classic structures: each shipwreck buries a chest and leaves a book naming the spot in one of its chests;
--   the book becomes a map bound to that spot, and the spot is remembered for ocean ruin maps.
-- Both loot generators carry a commented-out treasure map entry ("FIXME Treasure map"); this fills it in, at the
-- weight the game gave it: the classic tables are patched at load, the level generator's (kept out of reach in
-- mcl_levelgen) when mcl_loot first sees them.
local core = minetest
local M = {}

M.ITEM = "lv_maps:buried_treasure_map"
M.SCALE = 1
M.RANGE = 800 -- blocks, Java's 50 chunks
M.DEF = {map = "Buried Treasure Map", icon = "buried_treasure", colour = "#8A3A2A"}

-- Which treasure-map entry a loot group is missing, by the items it holds: "shipwreck_map" (paper, feathers, books,
-- a clock, a compass and an empty map), "ocean_ruins" (coal, wheat, gold nuggets, ... an enchanted golden apple), or
-- nil.
function M.fingerprint(group)
	local w = {}
	for _, item in ipairs(group.items or {}) do
		if item.itemstring then w[item.itemstring] = item.weight end
		if item.itemstring == M.ITEM then return nil end
	end
	if w["mcl_core:paper"] == 20 and w["mcl_mobitems:feather"] == 10 and w["mcl_maps:empty_map"] == 1
		and w["mcl_compass:compass"] == 1 then
		return "shipwreck_map"
	end
	if w["mcl_core:coal_lump"] == 25 and w["mcl_farming:wheat_item"] == 25 and w["mcl_core:gold_nugget"] == 25
		and w["mcl_core:apple_gold_enchanted"] == 2 then
		return "ocean_ruins"
	end
	return nil
end

-- The entries the games commented out.
M.ENTRIES = {
	shipwreck_map = {itemstring = M.ITEM, weight = 8, amount_min = 1, amount_max = 1},
	ocean_ruins = {itemstring = M.ITEM, weight = 20, amount_min = 1, amount_max = 1},
}

-- Adds the treasure map entry to every group of a multi-loot table that is missing it. True if any was.
function M.patch(table_def)
	local patched = false
	for _, group in ipairs(table_def or {}) do
		local which = type(group) == "table" and M.fingerprint(group)
		if which then
			group.items[#group.items + 1] = M.ENTRIES[which]
			patched = true
		end
	end
	return patched
end

-- The spot a shipwreck's treasure book names ("There is a treasure at \n(x,y,z)").
function M.book_target(text)
	local x, y, z = (text or ""):match("treasure at%s*%((%-?%d+),(%-?%d+),(%-?%d+)%)")
	if not x then return nil end
	return {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
end

-- The nearest of `spots` to `pos` within `range`, or nil.
function M.nearest(spots, pos, range)
	local best, bd
	for _, s in ipairs(spots) do
		local d = math.sqrt((s.x - pos.x) ^ 2 + (s.z - pos.z) ^ 2)
		if d <= range and (not bd or d < bd) then best, bd = s, d end
	end
	return best
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, create, game, storage, locator = deps.maps, deps.create, deps.game, deps.storage, deps.locator
	local explorer = deps.explorer_module
	local S = deps.S or function(s) return s end
	local structures = rawget(_G, "mcl_structures")
	local lg = rawget(_G, "mcl_levelgen")
	local lg_treasure = locator and lg and lg.registered_structures and lg.registered_structures["mcl_levelgen:buried_treasure"]
	local shipwreck = structures and structures.registered_structures and structures.registered_structures.shipwreck
	local classic = game.is_mineclonia and shipwreck and not lg_treasure
	if not lg_treasure and not classic then return nil end

	local spots = engine.deserialize(storage:get_string("treasure")) or {}
	local function save() storage:set_string("treasure", engine.serialize(spots)) end

	engine.register_craftitem(":" .. M.ITEM, {
		description = S("Buried Treasure Map"),
		_tt_help = S("Hold it to see where the treasure is buried."),
		inventory_image = "mcl_maps_map_filled.png^(mcl_maps_map_filled_markings.png^[multiply:" .. M.DEF.colour .. ")",
		stack_max = 1,
		groups = {not_in_creative_inventory = 1},
	})

	-- The filled map bound to `target`.
	local function bound(target)
		local record = maps.create(target, M.SCALE, "overworld")
		local stack = create.item(record, S(M.DEF.map))
		explorer.decorate(stack:get_meta(), M.DEF, target)
		return stack
	end

	-- Binds an unbound map in a player's hand (`list`, `index`).
	local binding = {}
	local function bind(player, list, index, stack)
		local name = player:get_player_name()
		if binding[name] then return end
		local pos = player:get_pos()
		local function finish(target)
			binding[name] = nil
			if not player:is_valid() then return end
			local inv = player:get_inventory()
			if inv:get_stack(list, index):get_name() ~= M.ITEM then return end
			inv:set_stack(list, index, target and bound(target) or ItemStack(game.EMPTY_MAP))
		end
		local given = engine.string_to_pos(stack:get_meta():get_string("lv_maps:target"))
		if given then return finish(given) end
		if lg_treasure then
			binding[name] = true
			locator.nearest(pos, {"mcl_levelgen:buried_treasure"}, math.ceil(M.RANGE / 16), finish)
		else
			finish(M.nearest(spots, pos, M.RANGE))
		end
	end

	local t = 0
	engine.register_globalstep(function(dtime)
		t = t + dtime
		if t < 0.5 then return end
		t = 0
		for _, player in ipairs(engine.get_connected_players()) do
			local inv = player:get_inventory()
			local index = player:get_wield_index()
			local wield = inv:get_stack("main", index)
			if wield:get_name() == M.ITEM then bind(player, "main", index, wield) end
			if inv:get_size("offhand") > 0 then
				local off = inv:get_stack("offhand", 1)
				if off:get_name() == M.ITEM then bind(player, "offhand", 1, off) end
			end
		end
	end)

	-- Loot: the classic tables now, the level generator's when first used.
	if structures and structures.registered_structures then
		for _, name in ipairs({"shipwreck", "cold_ocean_ruins", "warm_ocean_ruins"}) do
			local def = structures.registered_structures[name]
			for _, tbl in pairs(def and def.loot or {}) do M.patch(tbl) end
		end
	end
	local loot = rawget(_G, "mcl_loot")
	if lg_treasure and loot and loot.get_multi_loot then
		local seen = setmetatable({}, {__mode = "k"})
		local orig = loot.get_multi_loot
		loot.get_multi_loot = function(tbl, pr)
			if type(tbl) == "table" and not seen[tbl] then
				seen[tbl] = true
				M.patch(tbl)
			end
			return orig(tbl, pr)
		end
	end

	-- Classic shipwrecks: the buried chest remembered, the book naming it made a map.
	if classic and shipwreck.after_place then
		local orig = shipwreck.after_place
		shipwreck.after_place = function(p, def, pr, ...)
			local r = orig(p, def, pr, ...)
			local chests = engine.find_nodes_in_area(vector.offset(p, -8, -8, -8), vector.offset(p, 8, 8, 8),
				{"mcl_chests:chest_small"})
			for _, cpos in ipairs(chests) do
				local inv = engine.get_meta(cpos):get_inventory()
				for i = 1, inv:get_size("main") do
					local stack = inv:get_stack("main", i)
					if stack:get_name() == "mcl_books:written_book" then
						local target = M.book_target(stack:get_meta():get_string("text"))
						if target then
							spots[#spots + 1] = target
							save()
							local map = ItemStack(M.ITEM)
							map:get_meta():set_string("lv_maps:target", engine.pos_to_string(target))
							inv:set_stack("main", i, map)
						end
					end
				end
			end
			return r
		end
	end
	return {bind = bind, spots = spots}
end

return M
