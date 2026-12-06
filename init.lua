-- lv_maps: maps as Minecraft Java has them, the same in VoxeLibre and Mineclonia, and explorer maps of structures.
--
-- The games' items stay (mcl_maps:filled_map, mcl_maps:empty_map); this mod draws them (on Java's grid, at scales 0
-- to 4), shows them in hand with their markers, in item frames, and runs the cartography table. The global `lv_maps`
-- is the explorer map API other mods use: Living Villages' cartographers sell these maps when this mod is installed.
local core = minetest
local modpath = core.get_modpath("lv_maps")
local S = core.get_translator and core.get_translator("lv_maps") or function(s) return s end

-- The map system, where the game has mcl_maps.
local system
if rawget(_G, "mcl_maps") and core.register_globalstep then
	local game = dofile(modpath .. "/game.lua")
	local data = dofile(modpath .. "/map_data.lua")
	local render = dofile(modpath .. "/render.lua")
	local markers = dofile(modpath .. "/markers.lua")

	local function decorations(stack)
		local list = core.deserialize(stack:get_meta():get_string("lv_maps:decorations"))
		return type(list) == "table" and list or {}
	end
	local function label(stack)
		local l = stack:get_meta():get_string("lv_maps:label")
		return l ~= "" and l or S("Map")
	end

	-- The games' own pictures, for maps they drew that we haven't redrawn.
	local native_load_map = mcl_maps.load_map
	local maps = dofile(modpath .. "/maps.lua").install({
		storage = core.get_mod_storage(), game = game, data = data, render = render,
		native_texture = function(id, cb) return native_load_map(id, cb) end,
	})
	-- Item frames (and anything else) asking for a picture by id get ours.
	function mcl_maps.load_map(id, cb)
		local record = maps.get(id)
		if record and (record.version > 0 or not record.native) then return maps.texture(record, cb) or false end
		return native_load_map(id, cb)
	end
	-- The games' map HUDs look only at this; nil idles them, and ours (hud.lua) takes over.
	function mcl_maps.load_map_item() return nil end

	local create = dofile(modpath .. "/create.lua").install({
		maps = maps, game = game, data = data, S = S, label = label,
		copy_picture = maps.copy_picture,
	})
	local cartography = dofile(modpath .. "/cartography.lua").install({
		maps = maps, create = create, game = game, data = data, S = S,
	})
	local frames = dofile(modpath .. "/frames.lua").install({
		maps = maps, markers = markers, game = game, decorations = decorations,
	})
	local banners = dofile(modpath .. "/banners.lua").install({maps = maps, game = game, data = data})
	local hud = dofile(modpath .. "/hud.lua").install({
		maps = maps, markers = markers, game = game, data = data, decorations = decorations,
	})
	system = {game = game, data = data, render = render, markers = markers, maps = maps, create = create,
		cartography = cartography, frames = frames, banners = banners, hud = hud, decorations = decorations, label = label, S = S}
end

local charting = dofile(modpath .. "/charting.lua")
local api
if system then
	local storage = core.get_mod_storage()
	local locator = dofile(modpath .. "/locate.lua").new(system.game, charting.KINDS)
	local explorer_module = dofile(modpath .. "/explorer.lua")
	local explorer = explorer_module.new({maps = system.maps, create = system.create, kinds = charting.KINDS})
	api = charting.install({storage = storage, structures = rawget(_G, "mcl_structures"), locator = locator,
		explorer = explorer})
	system.locator, system.explorer = locator, explorer
	system.treasure = dofile(modpath .. "/treasure.lua").install({
		maps = system.maps, create = system.create, game = system.game, storage = storage, locator = locator,
		explorer_module = explorer_module, S = S,
	})
end
if not api then
	core.log("warning", "[lv_maps] no explorer map charts: no structures they lead to in this world")
end

lv_maps = {
	-- The structures it charts, by name: {label, radius, signature}, and their order.
	KINDS = charting.KINDS,
	ORDER = charting.ORDER,
	-- The map system (nil without mcl_maps): its modules, for other parts of this mod.
	system = system,
}

-- Whether `kind` can be charted in this world.
function lv_maps.enabled(kind)
	return api ~= nil and api.enabled(kind)
end

-- Starts the chart of `kind` around `center`, if not started; the search and the maps go on
-- by themselves. A chart is named by kind and centre: ask with the same centre each time.
-- True if there is one.
function lv_maps.chart(kind, center)
	return api ~= nil and api.chart(kind, center)
end

-- How many maps of `kind` around `center` player `name` can still buy, and why none (a
-- short phrase, such as "still charting the sea").
function lv_maps.available(center, kind, name)
	if not api then return 0, "can't chart here" end
	return api.available(center, kind, name)
end

-- The map to sell `name` now (an mcl_maps:filled_map stack) and a function to call once
-- it is sold; or nil.
function lv_maps.take(center, kind, name)
	if not api then return nil end
	return api.take(center, kind, name)
end

-- Takes over charts serialized in this mod's format (Living Villages kept them before
-- lv_maps), while this world has none of its own. True if taken.
function lv_maps.adopt(text)
	return api ~= nil and api.adopt(text)
end
