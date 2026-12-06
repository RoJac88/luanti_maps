-- lv_maps: explorer maps of structures found by generating land (charting.lua), drawn as
-- mcl_maps draws its own (explorer_map.lua). The global `lv_maps` is the API other mods use:
-- Living Villages' cartographers sell these maps when this mod is installed.
local core = minetest
local modpath = core.get_modpath("lv_maps")
local charting = dofile(modpath .. "/charting.lua")

local api = charting.install({storage = core.get_mod_storage(), structures = rawget(_G, "mcl_structures")})
if not api then
	core.log("warning", "[lv_maps] no explorer map charts: mcl_structures is missing or the mapgen has no structures")
end

lv_maps = {
	-- The structures it charts, by name: {label, radius, signature}, and their order.
	KINDS = charting.KINDS,
	ORDER = charting.ORDER,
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
