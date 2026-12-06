-- What differs between VoxeLibre and Mineclonia, in one place. Everything else asks this table.
local core = minetest
local G = {}

local info = core.get_game_info and core.get_game_info() or {}
G.id = info.id or "mineclone2"
G.is_mineclonia = G.id == "mineclonia"

local function item_exists(name) return core.registered_items[name] ~= nil end

-- The real name of an item (an alias resolved: Mineclonia aliases xpanes:* to mcl_panes:*).
local function real(name)
	return core.registered_aliases[name] or name
end

function G.glass_pane()
	for _, name in ipairs({"mcl_panes:pane_natural_flat", "xpanes:pane_natural_flat"}) do
		if item_exists(name) then return real(name) end
	end
	return "mcl_panes:pane_natural_flat"
end

G.PAPER = "mcl_core:paper"
G.EMPTY_MAP = "mcl_maps:empty_map"
G.FILLED_MAP = "mcl_maps:filled_map"

function G.is_filled_map(stack)
	return not stack:is_empty() and core.get_item_group(stack:get_name(), "filled_map") > 0
end

-- The y range drawn in each dimension. Overworld: from below the deepest ocean floor to above most hills, two
-- mapchunks high. Nether: under the roof (VoxeLibre's choice; Java's Nether maps show only noise). End: the islands.
function G.ranges()
	local v = rawget(_G, "mcl_vars") or {}
	local water = tonumber(core.get_mapgen_setting("water_level")) or 0
	local ranges = {overworld = {math.max(v.mg_overworld_min or -62, water - 32), water + 127}}
	if v.mg_nether_min then
		ranges.nether = {v.mg_nether_min + 16, v.mg_nether_deco_max or (v.mg_nether_max or v.mg_nether_min + 128) - 16}
	end
	if v.mg_end_min then ranges["end"] = {v.mg_end_min + 48, v.mg_end_min + 127} end
	return ranges
end

-- The dimension of a position, as the games name it ("overworld", "nether", "end"; anything else is drawn as the
-- overworld).
function G.dimension(pos)
	local worlds = rawget(_G, "mcl_worlds")
	local dim = worlds and worlds.pos_to_dimension(pos) or "overworld"
	if dim ~= "nether" and dim ~= "end" then dim = "overworld" end
	return dim
end

-- A node reader for the renderer: node(x, y, z) -> key, param2, loaded. The key indexes `colour_of`.
function G.node_reader()
	if core.get_node_raw then
		local ignore = core.CONTENT_IGNORE
		return function(x, y, z)
			local cid, _, param2, ok = core.get_node_raw(x, y, z)
			return cid, param2, ok ~= false and cid ~= ignore
		end, true
	end
	return function(x, y, z)
		local node = core.get_node({x = x, y = y, z = z})
		return node.name, node.param2, node.name ~= "ignore"
	end, false
end

-- The colour table of the running game's mcl_maps, by node name, and a lookup by the reader's key.
local colours_by_name
function G.colours()
	if not colours_by_name then
		local file = io.open(core.get_modpath("mcl_maps") .. "/colors.json", "r")
		colours_by_name = file and core.parse_json(file:read("*all")) or {}
		if file then file:close() end
	end
	return colours_by_name
end

-- colour_of(key, param2) -> {r, g, b[, a]} or nil, and whether key is air.
function G.colour_lookup(by_cid)
	local names = G.colours()
	if not by_cid then
		return function(key, param2)
			local c = names[key]
			if c and type(c[1]) == "table" then c = c[(param2 or 0) + 1] or c[1] end
			return c
		end, function(key) return key == "air" end
	end
	local cache = {}
	local air = core.CONTENT_AIR
	return function(cid, param2)
		local c = cache[cid]
		if c == nil then
			c = names[core.get_name_from_content_id(cid)] or false
			cache[cid] = c
		end
		if not c then return nil end
		if type(c[1]) == "table" then return c[(param2 or 0) + 1] or c[1] end
		return c
	end, function(cid) return cid == air end
end

function G.offhand(player)
	local inv = player:get_inventory()
	if inv:get_size("offhand") < 1 then return ItemStack("") end
	return inv:get_stack("offhand", 1)
end

-- The hand node a held map is shown in (mcl_maps registers mcl_maps:filled_map_<hand id>), as both games swap it.
function G.swap_hand(player, wield)
	local hand = player:get_inventory():get_stack("hand", 1):get_definition()
	local def = wield:get_definition()
	if hand and def and hand._mcl_hand_id and hand._mcl_hand_id ~= def._mcl_hand_id then
		local name = "mcl_maps:filled_map_" .. hand._mcl_hand_id
		if item_exists(name) then
			wield:set_name(name)
			player:set_wielded_item(wield)
		end
	end
end

-- A banner's colour (#rrggbb) from the banner item it holds.
function G.banner_colour(pos)
	local banners = rawget(_G, "mcl_banners")
	if not banners or not banners.colors then return "#FFFFFF" end
	local stack = core.get_meta(pos):get_inventory():get_stack("banner", 1)
	local suffix = stack:is_empty() and "white" or stack:get_name():match("^mcl_banners:banner_item_(.+)$")
	for _, c in pairs(banners.colors) do
		-- VoxeLibre: {id, description, wool, "#rrggbb", ...}; Mineclonia: {color_key, rgb, ...}.
		if (c[1] or c.color_key) == suffix then return c[4] or c.rgb or "#FFFFFF" end
	end
	return "#FFFFFF"
end

function G.banner_name(pos)
	local meta = core.get_meta(pos)
	local stack = meta:get_inventory():get_stack("banner", 1)
	local name = not stack:is_empty() and stack:get_meta():get_string("name") or ""
	if name == "" then name = meta:get_string("name") end
	return name
end

G.BANNER_NODES = {"mcl_banners:standing_banner", "mcl_banners:hanging_banner"}

-- Says something on the action bar, or in chat without one.
function G.tell(player, text, colour)
	local title = rawget(_G, "mcl_title")
	if title then
		title.set(player, "actionbar", {text = text, color = colour or "gold", stay = 60})
	else
		core.chat_send_player(player:get_player_name(), text)
	end
end

-- Mineclonia's own level generator locates structures from the seed (mcl_biome_dispatch).
function G.levelgen()
	local vars, lg = rawget(_G, "mcl_vars"), rawget(_G, "mcl_levelgen")
	return rawget(_G, "mcl_biome_dispatch") ~= nil and lg ~= nil
		and ((vars and vars.enable_mcl_levelgen) or lg.enable_ersatz) and true or false
end

return G
