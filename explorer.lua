-- Explorer maps: a map of ours at Java's scale 2 (512 blocks) holding the site, with the structure marked as an icon
-- (a decoration on the item, as Java's map_decorations component: it follows the stack through copies and zooms).
-- Not locked, so they zoom out, copy and redraw like any map.
local core = minetest
local M = {}

M.SCALE = 2

-- The item meta of an explorer map, besides the map's own: label, decorations, tinted markings.
function M.decorate(meta, def, pos)
	meta:set_string("lv_maps:label", def.map)
	meta:set_string("lv_maps:decorations", core.serialize({{pos = {x = pos.x, y = pos.y, z = pos.z}, icon = def.icon}}))
	meta:set_string("inventory_image",
		"mcl_maps_map_filled.png^(mcl_maps_map_filled_markings.png^[multiply:" .. def.colour .. ")")
end

-- deps: maps, create (create.lua's api), kinds (charting.KINDS, or any {map, icon, colour} by kind).
function M.new(deps)
	local maps, create, kinds = deps.maps, deps.create, deps.kinds
	local explorer = {}

	-- Draws the map of a site; cb(info) once drawn ({id, kind, pos, v}), or cb(nil) if its land failed.
	function explorer.draw(_, kind, pos, _, cb)
		maps.create(pos, M.SCALE, "overworld", function(record, ok)
			cb(ok and {id = record.id, kind = kind, pos = {x = pos.x, y = pos.y, z = pos.z}, v = 2} or nil)
		end)
	end

	-- The item for a drawn map (`info`), or nil if its record is gone.
	function explorer.item(info)
		local record = maps.get(info.id)
		local def = kinds[info.kind]
		if not record or not def then return nil end
		local stack = create.item(record, def.map)
		M.decorate(stack:get_meta(), def, info.pos)
		return stack
	end

	return explorer
end

return M
