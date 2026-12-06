-- Maps in item frames, as Java's: the picture fills the frame with its frames, banners and structures marked (not
-- players); the frame marks itself (a green arrow) on every copy of the map; and right-clicking turns the map 90
-- degrees. Mineclonia's frames already turn maps by 90; VoxeLibre's swap the item out, so this turns them instead.
local core = minetest
local M = {}

function M.key(pos)
	return pos.x .. "," .. pos.y .. "," .. pos.z
end

function M.install(deps)
	local engine = deps.engine or core
	local maps, markers, game = deps.maps, deps.markers, deps.game
	local entity = engine.registered_entities["mcl_itemframes:item"]
	local frames_api = rawget(_G, "mcl_itemframes")
	if not entity or not frames_api then return nil end

	local function map_id(stack)
		if not game.is_filled_map(stack) then return nil end
		local id = stack:get_meta():get_string("mcl_maps:id")
		return id ~= "" and id or nil
	end

	local function frame_stack(pos)
		local meta = engine.get_meta(pos)
		return meta:get_inventory():get_stack("main", 1)
	end

	-- Records a frame holding `record` (Java's frame marker); true if new or moved.
	local function note_frame(record, pos, dir)
		local k = M.key(pos)
		local old = record.frames[k]
		if old and old.dir and dir and old.dir.x == dir.x and old.dir.y == dir.y and old.dir.z == dir.z then return false end
		if record.transient then maps.adopt(record) end
		record.frames[k] = {pos = {x = pos.x, y = pos.y, z = pos.z}, dir = dir and {x = dir.x, y = dir.y, z = dir.z}}
		maps.put(record)
		return true
	end

	-- Frames gone, or no longer holding this map, lose their marker. Unloaded ones keep it, as in Java.
	maps.add_validator(function(record)
		local dirty = false
		for k, f in pairs(record.frames or {}) do
			local node = engine.get_node_or_nil(f.pos)
			if node then
				if engine.get_item_group(node.name, "itemframe") <= 0 or map_id(frame_stack(f.pos)) ~= record.id then
					record.frames[k] = nil
					dirty = true
				end
			end
		end
		return dirty
	end)

	local function rotation_of(pos)
		-- Mineclonia keeps its own (applied after set_item); VoxeLibre's are ours.
		if game.is_mineclonia then return 0 end
		return engine.get_meta(pos):get_int("lv_maps:rotation") % 4
	end

	local orig_set_item = entity.set_item
	function entity.set_item(self, itemstack, pos)
		local id = itemstack and itemstack.get_name and map_id(itemstack)
		if not id then return orig_set_item(self, itemstack, pos) end
		if pos then self._itemframe_pos = pos else pos = self._itemframe_pos end
		local node = engine.get_node(pos)
		local ndef = engine.registered_nodes[node.name]
		if not ndef or not ndef._mcl_itemframe then
			self.object:remove()
			return
		end
		local def = frames_api.registered_itemframes[ndef._mcl_itemframe] or {}
		self._item = itemstack:get_name()
		self._stack = itemstack
		self._map_id = id
		local dir = engine.wallmounted_to_dir(node.param2)
		self.object:set_pos(vector.add(pos, vector.multiply(dir, 0.42)))
		local rot = vector.dir_to_rotation(dir)
		rot.z = rot.z + rotation_of(pos) * math.pi / 2
		self.object:set_rotation(rot)

		local record = maps.for_stack(itemstack)
		if not record then return end
		if note_frame(record, pos, dir) then maps.changed(record, "markers") end
		local function apply(base)
			if not self.object:get_pos() then return end
			local list = markers.static(record, deps.decorations(itemstack), M.key(pos))
			local tex = base and markers.combine(base, list) or "mcl_maps_map_background.png"
			local props = {visual = "upright_sprite", visual_size = {x = 1, y = 1}, textures = {tex},
				collide_with_objects = false}
			for k, v in pairs(def.object_properties or {}) do props[k] = v end
			self.object:set_properties(props)
		end
		local base = maps.texture(record)
		apply(base)
	end

	-- A changed picture or set of markers refreshes every loaded frame holding the map.
	maps.on_change(function(record)
		for _, f in pairs(record.frames or {}) do
			-- Stored positions are plain tables; Mineclonia's frames want vectors.
			local pos = vector.new(f.pos.x, f.pos.y, f.pos.z)
			if engine.get_node_or_nil(pos) then frames_api.update_entity(pos) end
		end
	end)

	-- VoxeLibre: right-clicking a framed map turns it a quarter, as Java does, instead of swapping it out.
	if not game.is_mineclonia then
		for _, name in ipairs(frames_api.registered_nodes or {}) do
			local ndef = engine.registered_nodes[name]
			if ndef then
				local orig = ndef.on_rightclick
				engine.override_item(name, {on_rightclick = function(pos, node, clicker, itemstack, pointed)
					if map_id(frame_stack(pos)) and clicker and clicker:is_player() then
						local pname = clicker:get_player_name()
						if engine.is_protected(pos, pname) then
							engine.record_protection_violation(pos, pname)
							return itemstack
						end
						local meta = engine.get_meta(pos)
						meta:set_int("lv_maps:rotation", (meta:get_int("lv_maps:rotation") + 1) % 4)
						frames_api.update_entity(pos)
						return itemstack
					end
					return orig(pos, node, clicker, itemstack, pointed)
				end})
			end
		end
	end
	return {note_frame = note_frame}
end

return M
