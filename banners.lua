-- Banner markers, as Java's: using a map on a placed banner marks it on that map (all its copies), in the banner's
-- colour and with its name; using it again removes the mark. A banner broken loses its mark when next checked.
local core = minetest
local M = {}

function M.key(pos)
	return pos.x .. "," .. pos.y .. "," .. pos.z
end

-- Toggles the mark of a banner at `pos` on `record`: "added", "removed", or nil (not on the map).
function M.toggle(record, pos, colour, name, contains)
	if not contains(record, pos.x, pos.z) then return nil end
	local k = M.key(pos)
	if record.banners[k] then
		record.banners[k] = nil
		return "removed"
	end
	record.banners[k] = {pos = {x = pos.x, y = pos.y, z = pos.z}, colour = colour, name = name or ""}
	return "added"
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, game, data = deps.maps, deps.game, deps.data
	local is_banner = {}
	for _, name in ipairs(game.BANNER_NODES) do is_banner[name] = true end

	maps.add_validator(function(record)
		local dirty = false
		for k, b in pairs(record.banners or {}) do
			local node = engine.get_node_or_nil(b.pos)
			if node and not is_banner[node.name] then
				record.banners[k] = nil
				dirty = true
			end
		end
		return dirty
	end)

	for name in pairs(is_banner) do
		local ndef = engine.registered_nodes[name]
		if ndef then
			local orig = ndef.on_rightclick
			engine.override_item(name, {on_rightclick = function(pos, node, clicker, itemstack, pointed)
				if clicker and clicker:is_player() and game.is_filled_map(itemstack) then
					local record = maps.for_stack(itemstack)
					if record and record.dim == game.dimension(pos) then
						if record.transient then maps.adopt(record) end
						local done = M.toggle(record, pos, game.banner_colour(pos), game.banner_name(pos), data.contains)
						if done then
							maps.put(record)
							maps.changed(record, "markers")
						end
					end
					return itemstack
				end
				if orig then return orig(pos, node, clicker, itemstack, pointed) end
				return itemstack
			end})
		end
	end
	return true
end

return M
