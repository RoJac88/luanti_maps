-- Maps: the record of each map id (map_data.lua), its picture, and getting the picture to players.
--
-- Pictures are versioned PNGs under <world>/lv_maps: Luanti can't send a media file twice under one name, so a
-- redraw that changes pixels writes the next version. The raw pixels are kept beside it, as Luanti can't read PNGs
-- back, so a redraw near a player starts from the picture as it is. Old versions are deleted at the next start, when
-- no client can still want them.
local core = minetest
local M = {}

function M.install(deps)
	local engine = deps.engine or core
	local storage, game, data, render = deps.storage, deps.game, deps.data, deps.render
	local ranges = game.ranges()
	local dir = engine.get_worldpath() .. "/lv_maps"
	engine.mkdir(dir)
	local queue = render.new_queue(engine, game)
	local api = {queue = queue, ranges = ranges}
	local cache = {}
	local listeners = {}
	-- Media: per file, "pending" or "ready"; per id, the file players see now.
	local media, shown = {}, {}
	-- Maps whose land failed to generate: not tried again for a while.
	local failed_at = {}

	local function safe(id) return (tostring(id):gsub("[^%w_%-]", "_")) end
	local function png_name(record) return string.format("lv_maps_map_%s_%d.png", safe(record.id), record.version) end
	local function raw_path(record) return dir .. "/lv_maps_map_" .. safe(record.id) .. ".raw" end

	function api.get(id)
		if not id or id == "" then return nil end
		local r = cache[id]
		if r == nil then
			r = engine.deserialize(storage:get_string("map/" .. id)) or false
			cache[id] = r
		end
		return r or nil
	end

	function api.put(record)
		record.transient = nil
		cache[record.id] = record
		storage:set_string("map/" .. record.id, engine.serialize(record))
	end

	function api.new_id()
		local seq = storage:get_int("next_id") + 1
		storage:set_int("next_id", seq)
		return "lv_" .. seq
	end

	-- Calls fn(record, what) when a map's picture ("picture") or markers ("markers") change.
	function api.on_change(fn) listeners[#listeners + 1] = fn end
	local function changed(record, what)
		for _, fn in ipairs(listeners) do fn(record, what) end
	end
	api.changed = changed

	-- Sends the current version's file, once per session; calls back when players have it.
	local function send(record, cb)
		local name = png_name(record)
		local state = media[name]
		if state == "ready" then
			shown[record.id] = name
			if cb then cb(name) end
			return name
		end
		if state == nil then
			media[name] = "pending"
			local function ready()
				if media[name] == "ready" then return end
				media[name] = "ready"
				local current = api.get(record.id)
				if current and png_name(current) == name then
					shown[record.id] = name
					changed(current, "picture")
				end
			end
			local ok = engine.dynamic_add_media({filepath = dir .. "/" .. name}, function() ready() end)
			if not ok then
				media[name] = nil
				return nil
			end
			-- No one online calls back: ready once the file is registered.
			engine.after(2, ready)
		end
		if cb then
			local waiting = shown[record.id]
			if waiting then cb(waiting) end
		end
		return shown[record.id]
	end

	local function publish(record, pixels)
		local raw = render.to_raw(pixels)
		record.version = record.version + 1
		engine.safe_file_write(raw_path(record), raw)
		engine.safe_file_write(dir .. "/" .. png_name(record), engine.encode_png(render.PIXELS, render.PIXELS, raw))
		record.native = nil
		api.put(record)
		send(record)
	end

	local function load_pixels(record)
		if record.version == 0 then return render.blank() end
		local f = io.open(raw_path(record), "rb")
		if not f then return render.blank() end
		local raw = f:read("*a")
		f:close()
		return render.from_raw(raw) or render.blank()
	end

	-- Draws a whole map, generating its land first. cb(record) when published (or not, if the land failed).
	function api.draw(record, cb)
		return queue.add({key = record.id, record = record, pixels = load_pixels(record), emerge = true,
			rect = {0, 0, render.PIXELS - 1, render.PIXELS - 1},
			done = function(job, n)
				if job.failed then
					failed_at[record.id] = engine.get_us_time()
					engine.log("warning", "[lv_maps] couldn't generate the land of map " .. record.id)
				elseif n > 0 or record.version == 0 then
					publish(record, job.pixels)
				end
				if cb then cb(record, not job.failed) end
			end})
	end

	-- Redraws the part of an unlocked map within `radius` nodes of x, z, from loaded land only.
	function api.redraw_near(record, x, z, radius)
		if record.locked or record.version == 0 then return false end
		local px0, py0, px1, py1 = render.rect_near(record.minp, record.maxp, x, z, radius)
		if not px0 then return false end
		return queue.add({key = record.id, record = record, pixels = load_pixels(record), rect = {px0, py0, px1, py1},
			done = function(job, n) if n > 0 then publish(record, job.pixels) end end})
	end

	-- Validators drop markers whose frame or banner is gone: fn(record) -> true if it changed the record. Run for a
	-- record at most every VALIDATE_SECONDS, when it is shown.
	local validators, validated = {}, {}
	local VALIDATE_SECONDS = 2
	function api.add_validator(fn) validators[#validators + 1] = fn end
	function api.validate(record)
		if record.transient then return end
		local now = engine.get_us_time()
		if validated[record.id] and now - validated[record.id] < VALIDATE_SECONDS * 1e6 then return end
		validated[record.id] = now
		local dirty = false
		for _, fn in ipairs(validators) do
			if fn(record) then dirty = true end
		end
		if dirty then
			api.put(record)
			changed(record, "markers")
		end
	end

	-- Gives `dst` (a new record, such as a locked copy) the picture `src` has now; drawn afresh if `src` has none.
	function api.copy_picture(src, dst)
		if src.version > 0 then
			dst.version = 0
			publish(dst, load_pixels(src))
		else
			api.put(dst)
			api.draw(dst)
		end
	end

	-- A new map at `pos`, saved and queued to draw.
	function api.create(pos, scale, dim, cb)
		local record = data.new_record(api.new_id(), pos, scale, dim or game.dimension(pos), ranges)
		api.put(record)
		api.draw(record, cb)
		return record
	end

	-- The record behind a stack: ours, or one read from a map the game drew (not saved until `adopt`).
	function api.for_stack(stack)
		local meta = stack:get_meta()
		local id = meta:get_string("mcl_maps:id")
		if id == "" then return nil end
		local record = api.get(id)
		if record then return record end
		local minp = engine.string_to_pos(meta:get_string("mcl_maps:minp"))
		local maxp = engine.string_to_pos(meta:get_string("mcl_maps:maxp"))
		if not minp or not maxp then return nil end
		local dim = meta:get_string("mcl_maps:dim")
		if dim == "" or tonumber(dim) then dim = game.dimension(minp) end
		record = data.adopt_record(id, minp, maxp, dim)
		record.locked = meta:get_int("mcl_maps:locked") == 1
		record.transient = true
		return record
	end

	-- Takes over a map the game drew: saved, and redrawn whole as ours the first time.
	function api.adopt(record)
		if not record.transient then return record end
		api.put(record)
		if not record.locked then api.draw(record) end
		return record
	end

	-- The texture players see for `record` now (cb(texture) once it's sent), or nil while it is drawn. A map the
	-- game drew shows the game's picture until we have drawn ours.
	function api.texture(record, cb)
		if record.version > 0 then return send(record, cb) end
		if record.native or record.transient then return deps.native_texture(record.id, cb) end
		local failed = failed_at[record.id]
		if not queue.pending(record.id) and (not failed or engine.get_us_time() - failed > 60e6) then api.draw(record) end
		return nil
	end

	-- The startup clean: versions older than their record's.
	local list = engine.get_dir_list(dir, false) or {}
	for _, file in ipairs(list) do
		local id, v = file:match("^lv_maps_map_(.+)_(%d+)%.png$")
		if id then
			local record = api.get(id)
			if not record or tonumber(v) < record.version then os.remove(dir .. "/" .. file) end
		end
	end

	engine.register_globalstep(function() queue.step() end)
	return api
end

return M
