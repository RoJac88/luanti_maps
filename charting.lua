-- Charting: finds the structures explorer maps lead to.
--
-- Two ways, by world:
-- * Mineclonia's own level generator (and its "ersatz" structures on Luanti's mapgens) places structures from the
--   seed, as Minecraft does, and can locate them without generating land (mcl_biome_dispatch). A chart walks the
--   structure's placement regions nearest first and asks each for its structure (`deps.locator`, locate.lua).
-- * Elsewhere (VoxeLibre, and Mineclonia's classic structures) structures are engine decorations that keep a spot
--   only if the real terrain passes, so they can't be listed from the seed. A structure is known once its land is
--   generated, and so:
--   - Seen sites. mcl_structures.place_structure is looked up on its table at each call, so a wrapper sees every
--     placement, whoever generated the land. Each is logged.
--   - Charts walk the chunks around their centre, nearest first, out to the kind's radius. Each chunk is
--     classified by noise alone (a Lua copy of mapgen v7's terrain height, and core.get_biome_data at that height,
--     against the biomes the structure is registered for); only likely ones are generated, one at a time, with a
--     pause between, and the wrapper catches what is placed. A chart never places a structure itself.
--   - Old land. A chunk generated before the mod was installed comes back from disk and fires nothing, so it is
--     scanned for nodes only that structure has (the two kinds that have a signature).
--   Measured on two seeds (2026-11-21): about 1 ocean chunk in 45 holds a temple, 1 RoofedForest chunk in 17 a
--   cabin; 84% and 92% of chunks classified were what they seemed.
--
-- As in Java, each structure is mapped once for the whole world: a site sold (`state.sold`) is never offered again,
-- and a chart keeps MAX_SITES unsold.
local core = minetest
local M = {}

-- Each kind: label, radius (blocks), still (what "still charting ..." names), map (the item's name), icon
-- (textures/lv_maps_icon_<icon>.png), colour (the item's markings), rule ("ocean": deep water; else the structure's
-- biomes), land (must be above sea level), biomes (when the structure registers none we can read), signature (old
-- land scan), levelgen (structure ids) and set (their structure set) for Mineclonia's level generator.
M.KINDS = {
	ocean_temple = {
		label = "ocean temple", radius = 3000, still = "the sea", map = "Ocean Explorer Map",
		icon = "ocean_temple", colour = "#3A5F9A", rule = "ocean",
		-- 589 to 600 of these in either schematic, and no other structure has them.
		signature = {nodes = {"mcl_ocean:prismarine", "mcl_ocean:prismarine_brick"}, min = 150},
		levelgen = {"mcl_levelgen:ocean_monument"}, set = "mcl_levelgen:ocean_monuments",
	},
	woodland_cabin = {
		label = "woodland cabin", radius = 6000, still = "the woods", map = "Woodland Explorer Map",
		icon = "woodland_cabin", colour = "#5E4A32", land = true, biomes = {"RoofedForest"},
		-- The cabin has 48 cobbled deepslate, the outpost 310 stripped dark oak (mcl_core: in VoxeLibre, mcl_trees:
		-- in Mineclonia), and each one wither skeleton head (the parrot's perch): the head tells it from a build.
		signature = {nodes = {"mcl_deepslate:deepslate_cobbled", "mcl_core:stripped_dark_oak",
			"mcl_trees:stripped_dark_oak"}, min = 24, marker = "mcl_heads:wither_skeleton"},
		levelgen = {"mcl_levelgen:woodland_mansion"}, set = "mcl_levelgen:woodland_mansion",
	},
	desert_temple = {
		label = "desert pyramid", radius = 3000, still = "the desert", map = "Desert Explorer Map",
		icon = "desert_pyramid", colour = "#B8954A", land = true, biomes = {"Desert"},
		levelgen = {"mcl_levelgen:desert_pyramid"}, set = "mcl_levelgen:desert_pyramids",
	},
	jungle_temple = {
		label = "jungle temple", radius = 3000, still = "the jungle", map = "Jungle Explorer Map",
		icon = "jungle_pyramid", colour = "#4A7A32", land = true, biomes = {"Jungle"},
		levelgen = {"mcl_levelgen:jungle_temple"}, set = "mcl_levelgen:jungle_temples",
	},
	witch_hut = {
		label = "swamp hut", radius = 3000, still = "the swamps", map = "Swamp Explorer Map",
		icon = "swamp_hut", colour = "#5A4A6A", biomes = {"Swampland", "Swampland_ocean", "Swampland_shore"},
		levelgen = {"mcl_levelgen:swamp_hut"}, set = "mcl_levelgen:swamp_huts",
	},
	warm_ocean_ruins = {
		label = "warm ocean ruin", radius = 3000, still = "the sea", map = "Ocean Ruins Explorer Map",
		icon = "ocean_ruins", colour = "#3A8A8A",
		levelgen = {"mcl_levelgen:ocean_ruin_warm"}, set = "mcl_levelgen:ocean_ruins",
	},
	mineshaft = {
		label = "mineshaft", radius = 2000, still = "the land", map = "Mineshaft Explorer Map",
		icon = "mineshaft", colour = "#7A6A50",
	},
	trial_chambers = {
		label = "trial chambers", radius = 3000, still = "the land", map = "Trial Explorer Map",
		icon = "trial_chambers", colour = "#B87040",
		levelgen = {"mcl_levelgen:trial_chambers"}, set = "mcl_levelgen:trial_chambers",
	},
}
M.ORDER = {"ocean_temple", "woodland_cabin", "desert_temple", "jungle_temple", "witch_hut", "warm_ocean_ruins",
	"mineshaft", "trial_chambers"}
M.MAX_SITES = 3
-- One structure seen twice (generated, then scanned) is one site.
M.SAME_SITE = 48
-- Signature nodes within this of each other are one structure.
M.CLUSTER = 24
-- Samples a side per chunk; a chunk is deep ocean if OCEAN_SHARE of them lie below sea
-- level - OCEAN_DEPTH, the structure's land if FOREST_SHARE are in its biomes.
M.SAMPLES = 4
M.OCEAN_SHARE, M.OCEAN_DEPTH = 12, 6
M.FOREST_SHARE = 8
-- Chunks classified a step, at most.
M.SLICE = 100
-- What is generated of a chunk (the ground and the structures on it), and what is scanned.
M.GEN_Y = {-32, 47}
M.SCAN_Y = {-32, 79}

local function key(pos)
	return math.floor(pos.x) .. "," .. math.floor(pos.y) .. "," .. math.floor(pos.z)
end
M.key = key

local function flat_distance(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end
M.flat_distance = flat_distance

-- Mapchunks are aligned so that block (0,0,0) sits in the middle of one.
function M.chunk_geometry(chunksize)
	local size = 16 * (chunksize or 5)
	return size, 16 * math.floor((chunksize or 5) / 2)
end

function M.chunk_of(x, z, size, offset)
	return math.floor((x + offset) / size), math.floor((z + offset) / size)
end

function M.chunk_min(cx, cz, size, offset)
	return cx * size - offset, cz * size - offset
end

-- Offsets {dx, dz} within r steps, nearest first (ties by dx, then dz), so a chart's
-- cursor means the same after a restart.
local offset_cache = {}
function M.offsets(r)
	if offset_cache[r] then return offset_cache[r] end
	local list = {}
	for dx = -r, r do
		for dz = -r, r do
			local d = dx * dx + dz * dz
			if d <= r * r then list[#list + 1] = {dx, dz, d} end
		end
	end
	table.sort(list, function(a, b)
		if a[3] ~= b[3] then return a[3] < b[3] end
		if a[1] ~= b[1] then return a[1] < b[1] end
		return a[2] < b[2]
	end)
	offset_cache[r] = list
	return list
end

function M.radius_chunks(kind, size)
	return math.ceil(M.KINDS[kind].radius / size)
end

-- MapgenV7::baseTerrainLevelAtPoint. `noise(name, x, z, persist)` is the 2D value of the
-- world's `mgv7_np_<name>` noise, with its persistence replaced when `persist` is given.
function M.base_level(noise, x, z)
	local hselect = math.max(0, math.min(1, noise("height_select", x, z)))
	local persist = noise("terrain_persist", x, z)
	local base = noise("terrain_base", x, z, persist)
	local alt = noise("terrain_alt", x, z, persist)
	if alt > base then return alt end
	return base * hselect + alt * (1 - hselect)
end

-- The biomes a kind's chunks are judged by: the structure's registered ones (env.biomes), else the kind's own. Nil:
-- any biome.
local function biome_set(kind, env)
	local list = env.biomes and env.biomes[kind] or M.KINDS[kind].biomes
	if not list then return nil end
	local set = {}
	for _, b in ipairs(list) do set[b] = true end
	return set
end

-- Whether chunk (cx, cz) is likely to hold `kind`'s land. env: size, offset, water_level,
-- level(x, z) (base_level), biome(x, y, z) (a biome name or nil), biomes (kind -> list, optional).
function M.likely(kind, cx, cz, env)
	local def = M.KINDS[kind]
	local biomes = def.rule ~= "ocean" and biome_set(kind, env)
	if def.rule ~= "ocean" and not biomes then return true end
	local x0, z0 = M.chunk_min(cx, cz, env.size, env.offset)
	local step = env.size / M.SAMPLES
	local hits = 0
	for i = 0, M.SAMPLES - 1 do
		for j = 0, M.SAMPLES - 1 do
			local x, z = math.floor(x0 + (i + 0.5) * step), math.floor(z0 + (j + 0.5) * step)
			local h = env.level(x, z)
			if def.rule == "ocean" then
				if h < env.water_level - M.OCEAN_DEPTH then hits = hits + 1 end
			elseif (not def.land or h > env.water_level + 1) and biomes[env.biome(x, math.floor(h), z)] then
				hits = hits + 1
			end
		end
	end
	return hits >= (def.rule == "ocean" and M.OCEAN_SHARE or M.FOREST_SHARE)
end

-- Structures among signature nodes: clusters of `positions` (each joins the first cluster
-- whose first node is within CLUSTER), those of at least `min`, and with a marker within
-- CLUSTER of their centre when the signature has one. Returns their centres.
function M.clusters(signature, positions, markers)
	local groups = {}
	for _, p in ipairs(positions) do
		local joined
		for _, g in ipairs(groups) do
			if math.abs(p.x - g.first.x) <= M.CLUSTER and math.abs(p.z - g.first.z) <= M.CLUSTER
				and math.abs(p.y - g.first.y) <= M.CLUSTER then
				g.n, g.x, g.y, g.z = g.n + 1, g.x + p.x, g.y + p.y, g.z + p.z
				joined = true
				break
			end
		end
		if not joined then groups[#groups + 1] = {first = p, n = 1, x = p.x, y = p.y, z = p.z} end
	end
	local centres = {}
	for _, g in ipairs(groups) do
		if g.n >= signature.min then
			local c = {x = math.floor(g.x / g.n + 0.5), y = math.floor(g.y / g.n + 0.5), z = math.floor(g.z / g.n + 0.5)}
			local marked = not signature.marker
			for _, m in ipairs(markers or {}) do
				if vector.distance(m, c) <= M.CLUSTER then marked = true break end
			end
			if marked then centres[#centres + 1] = c end
		end
	end
	return centres
end

-- A chart: one search for one kind around a centre.
function M.new_chart(kind, center)
	return {kind = kind, center = {x = center.x, y = center.y, z = center.z}, cursor = 0, sites = {}, done = false}
end

-- Sites sold anywhere, by site key (`sold`): Java maps a structure once per world.
function M.sold_count(chart, sold)
	local n = 0
	for _, site in ipairs(chart.sites) do
		if sold[key(site.pos)] then n = n + 1 end
	end
	return n
end

-- A chart keeps MAX_SITES unsold.
local function room(chart, sold)
	return M.MAX_SITES + M.sold_count(chart, sold or {})
end

function M.wants(chart, sold)
	return not chart.done and #chart.sites < room(chart, sold)
end

-- Adds a site the chart doesn't hold, within its radius, while it wants more. True if added.
function M.add_site(chart, pos, sold)
	if #chart.sites >= room(chart, sold) then return false end
	if flat_distance(pos, chart.center) > M.KINDS[chart.kind].radius then return false end
	for _, site in ipairs(chart.sites) do
		if vector.distance(site.pos, pos) <= M.SAME_SITE then return false end
	end
	chart.sites[#chart.sites + 1] = {pos = {x = pos.x, y = pos.y, z = pos.z}}
	table.sort(chart.sites, function(a, b) return flat_distance(a.pos, chart.center) < flat_distance(b.pos, chart.center) end)
	return true
end

-- The next chunk to generate: walks the cursor past unlikely chunks, at most `budget` of them.
-- Returns its index and chunk (the cursor stays before it until `passed`), or nil: out of
-- budget, or at the radius (the chart is then done).
function M.next_chunk(chart, env, budget)
	local list = M.offsets(M.radius_chunks(chart.kind, env.size))
	local ccx, ccz = M.chunk_of(chart.center.x, chart.center.z, env.size, env.offset)
	local i = chart.cursor
	for _ = 1, budget do
		i = i + 1
		local o = list[i]
		if not o then
			chart.cursor, chart.done = #list, true
			return nil
		end
		local cx, cz = ccx + o[1], ccz + o[2]
		if M.likely(chart.kind, cx, cz, env) then return i, cx, cz end
		chart.cursor = i
	end
	return nil
end

function M.passed(chart, index)
	if index > chart.cursor then chart.cursor = index end
end

-- The site to sell: the nearest drawn (`maps` by site key) and unsold. Returns the site, its map and how many such
-- there are; or nil, 0.
function M.choose(chart, sold, maps)
	local first, count = nil, 0
	for _, site in ipairs(chart.sites) do
		local k = key(site.pos)
		if maps[k] and not sold[k] then
			count = count + 1
			first = first or site
		end
	end
	if not first then return nil, 0 end
	return first, maps[key(first.pos)], count
end

function M.note_sold(sold, site)
	sold[key(site.pos)] = true
end

local function thousands(n)
	local s = tostring(n)
	while true do
		local t, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
		s = t
		if k == 0 then return s end
	end
end

-- Why there is no map to sell (chart nil: none started yet).
function M.reason(chart, sold, maps, kind)
	kind = kind or chart.kind
	local def = M.KINDS[kind]
	local still = "still charting " .. def.still
	if not chart then return still end
	if chart.done then
		for _, site in ipairs(chart.sites) do
			local k = key(site.pos)
			if not sold[k] and not maps[k] then return still end
		end
		local within = string.format("within %s blocks", thousands(def.radius))
		if #chart.sites == 0 then return string.format("knows of no %s %s", def.label, within) end
		return string.format("knows of no other %s %s", def.label, within)
	end
	return still
end

-- How far the search has got: steps passed of all within the radius.
function M.progress(chart, steps)
	return chart.cursor, #M.offsets(steps)
end

-- A line for the chat command. `maps`: drawn maps by site key; `steps`: the chart's radius in its steps.
function M.describe(chart, steps, maps, sold)
	local kind = M.KINDS[chart.kind]
	local passed, total = M.progress(chart, steps)
	local sites = {}
	for _, site in ipairs(chart.sites) do
		local k = key(site.pos)
		local note = ""
		if sold and sold[k] then note = ", sold"
		elseif maps and not maps[k] then note = ", not drawn yet" end
		sites[#sites + 1] = string.format("%s (%d away%s)", k, flat_distance(site.pos, chart.center), note)
	end
	local state = chart.done and (#chart.sites == 0 and string.format("none within %d", kind.radius) or "done")
		or (not M.wants(chart, sold) and "full" or string.format("searching, %d/%d", passed, total))
	return string.format("%s: %s; %s", kind.label, #sites > 0 and table.concat(sites, ", ") or "no sites", state)
end

-- Sites from saves before world-wide uniqueness: what any player bought counts as sold.
function M.migrate(state)
	state.sold = state.sold or {}
	for _, chart in pairs(state.charts) do
		for _, keys in pairs(chart.bought or {}) do
			for k in pairs(keys) do state.sold[k] = true end
		end
		chart.bought = nil
	end
	-- Maps drawn before maps were ours (explorer_map.lua's painted PNGs) are drawn again.
	for k, info in pairs(state.maps) do
		if not info.v then state.maps[k] = nil end
	end
end

-- The engine side --------------------------------------------------------------------

-- env for likely() from the running world: mapgen v7's noises, or nil on another mapgen.
local function world_env(engine, structures)
	if engine.get_mapgen_setting("mg_name") ~= "v7" then return nil end
	local size, offset = M.chunk_geometry(tonumber(engine.get_mapgen_setting("chunksize")))
	local params, fixed = {}, {}
	local function noise(name, x, z, persist)
		local np = params[name]
		if not np then
			np = engine.get_mapgen_setting_noiseparams("mgv7_np_" .. name)
			params[name] = np
		end
		if persist then
			local copy = {}
			for k, v in pairs(np) do copy[k] = v end
			copy.persistence, copy.persist = persist, persist
			return engine.get_perlin(copy):get_2d({x = x, y = z})
		end
		fixed[name] = fixed[name] or engine.get_perlin(np)
		return fixed[name]:get_2d({x = x, y = z})
	end
	local biomes = {}
	for name in pairs(M.KINDS) do
		local def = structures and structures.registered_structures and structures.registered_structures[name]
		if def and type(def.biomes) == "table" and #def.biomes > 0 then biomes[name] = def.biomes end
	end
	return {
		size = size, offset = offset, biomes = biomes,
		water_level = tonumber(engine.get_mapgen_setting("water_level")) or 0,
		level = function(x, z) return M.base_level(noise, x, z) end,
		biome = function(x, y, z)
			local data = engine.get_biome_data({x = x, y = y, z = z})
			return data and engine.get_biome_name(data.biome)
		end,
	}
end
M.world_env = world_env

-- deps: storage (a mod storage), structures (mcl_structures), engine (core), explorer (draw and item: explorer.lua),
-- locator (locate.lua's, in worlds where Mineclonia's level generator places structures). Returns the API (`api`
-- below), or nil where nothing can be charted.
function M.install(deps)
	local engine = deps.engine or core
	local structures = deps.structures
	local storage = deps.storage
	local locator = deps.locator
	local explorer = deps.explorer
	if not storage or not explorer then return nil end
	local kinds = {}
	if locator then
		for name in pairs(locator.kinds) do kinds[name] = true end
	else
		if not structures or not structures.place_structure then return nil end
		local mg = engine.get_mapgen_setting("mg_name")
		if mg == "singlenode" or mg == "flat" then return nil end
		for _, name in ipairs(M.ORDER) do
			if structures.registered_structures and structures.registered_structures[name]
				and not (structures.is_disabled and structures.is_disabled(name)) then
				kinds[name] = true
			end
		end
	end
	local function load(text)
		local state = engine.deserialize(text) or {}
		state.seen = state.seen or {}
		state.charts = state.charts or {}
		-- Drawn maps by site key, and the number for the next one's id.
		state.maps = state.maps or {}
		state.map_seq = state.map_seq or 0
		M.migrate(state)
		return state
	end
	local state = load(storage:get_string("charting"))
	local function save() storage:set_string("charting", engine.serialize(state)) end
	local env = not locator and world_env(engine, structures) or nil
	local size = env and env.size or M.chunk_geometry(tonumber(engine.get_mapgen_setting("chunksize")))
	-- A chart's radius in its steps: chunks, or placement regions.
	local function steps(chart)
		if locator then return locator.rings(chart.kind, M.KINDS[chart.kind].radius) end
		return M.radius_chunks(chart.kind, size)
	end

	local function offer(name, pos)
		for _, chart in pairs(state.charts) do
			if chart.kind == name and M.add_site(chart, pos, state.sold) then
				engine.log("action", string.format("[lv_maps] charted %s at %s for the chart around %s",
					M.KINDS[name].label, key(pos), key(chart.center)))
			end
		end
	end

	local function note_seen(name, pos)
		for _, seen in ipairs(state.seen) do
			if seen.name == name and vector.distance(seen.pos, pos) <= M.SAME_SITE then return end
		end
		state.seen[#state.seen + 1] = {name = name, pos = {x = pos.x, y = pos.y, z = pos.z}}
		offer(name, pos)
		save()
	end

	if not locator then
		local place = structures.place_structure
		structures.place_structure = function(pos, def, ...)
			local ok = place(pos, def, ...)
			if ok and def and kinds[def.name] then note_seen(def.name, pos) end
			return ok
		end
	end

	-- The chart of `name` around `center`, made (and the seen sites offered) at first need.
	local function chart_for(name, center)
		local id = name .. "@" .. key(center)
		local chart = state.charts[id]
		if not chart then
			chart = M.new_chart(name, center)
			-- Other mapgens chart only from seen sites: nothing to classify by.
			if not env and not locator then chart.done = true end
			state.charts[id] = chart
			for _, seen in ipairs(state.seen) do
				if seen.name == name then M.add_site(chart, seen.pos, state.sold) end
			end
			engine.log("action", string.format("[lv_maps] charting %ss around %s",
				M.KINDS[name].label, key(center)))
			save()
		end
		return chart
	end

	local function scan(name, minp, maxp)
		local signature = M.KINDS[name].signature
		if not signature then return end
		local positions = engine.find_nodes_in_area(minp, maxp, signature.nodes)
		if #positions < signature.min then return end
		local markers = signature.marker and engine.find_nodes_in_area(minp, maxp, {signature.marker}) or nil
		for _, centre in ipairs(M.clusters(signature, positions, markers)) do note_seen(name, centre) end
	end

	local PAUSE = tonumber(engine.settings:get("lv_maps_charting_pause")) or 2
	-- Locating runs beside a draw (one waits on land, the other on the level generator); generating chunks to search
	-- waits for the draw, as both use the emerge queue.
	local drawing, busy, wait = false, false, 0
	local turn = 0
	-- A site with no map yet and unsold, nearest charts first: {kind, pos}, or nil. One that
	-- failed to draw waits for a restart.
	local draw_failed = {}
	local function undrawn()
		local ids = {}
		for id in pairs(state.charts) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local chart = state.charts[id]
			for _, site in ipairs(chart.sites) do
				local k = key(site.pos)
				if not state.maps[k] and not state.sold[k] and not draw_failed[k] then return chart.kind, site.pos end
			end
		end
	end

	local function draw()
		if drawing then return end
		local kind, pos = undrawn()
		if not kind then return end
		drawing = true
		state.map_seq = state.map_seq + 1
		local k = key(pos)
		explorer.draw(engine, kind, pos, state.map_seq, function(info)
			if info then
				state.maps[k] = info
				engine.log("action", string.format("[lv_maps] drew the %s map of %s as %s",
					M.KINDS[kind].label, k, info.id))
			else
				draw_failed[k] = true
				engine.log("warning", "[lv_maps] couldn't generate the land to draw the map of " .. k)
			end
			save()
			drawing = false
			if not locator then wait = PAUSE end
		end)
	end

	-- Mineclonia's level generator: the next placement region asked for its structure.
	local function locate_step(chart)
		local list = M.offsets(steps(chart))
		local index = chart.cursor + 1
		local o = list[index]
		if not o then
			chart.cursor, chart.done = #list, true
			engine.log("action", "[lv_maps] charting finished: " .. M.describe(chart, steps(chart), nil, state.sold))
			save()
			return
		end
		busy = true
		locator.find(chart.kind, chart.center, o[1], o[2], function(pos)
			if pos then note_seen(chart.kind, pos) end
			M.passed(chart, index)
			save()
			busy, wait = false, 0
		end)
	end

	local function work()
		-- A site found is sold only once drawn.
		draw()
		if busy or (drawing and not locator) or (not env and not locator) then return end
		local ids = {}
		for id, chart in pairs(state.charts) do
			if M.wants(chart, state.sold) then ids[#ids + 1] = id end
		end
		if #ids == 0 then return end
		table.sort(ids)
		turn = turn % #ids + 1
		local chart = state.charts[ids[turn]]
		if locator then return locate_step(chart) end
		local index, cx, cz = M.next_chunk(chart, env, M.SLICE)
		if not index then
			if chart.done then
				engine.log("action", "[lv_maps] charting finished: " .. M.describe(chart, steps(chart), nil, state.sold))
			end
			save()
			return
		end
		busy = true
		local x0, z0 = M.chunk_min(cx, cz, env.size, env.offset)
		local minp = {x = x0, y = M.GEN_Y[1], z = z0}
		local maxp = {x = x0 + env.size - 1, y = M.GEN_Y[2], z = z0 + env.size - 1}
		local generated, failed = false, false
		engine.emerge_area(minp, maxp, function(_, action, remaining)
			if action == engine.EMERGE_GENERATED then generated = true end
			if action == engine.EMERGE_CANCELLED or action == engine.EMERGE_ERRORED then failed = true end
			if remaining > 0 then return end
			local function finish()
				if not failed then M.passed(chart, index) end
				save()
				busy, wait = false, PAUSE
			end
			if generated or failed then return finish() end
			-- Old land: load the rest of its height and scan it.
			local smin = {x = minp.x, y = M.SCAN_Y[1], z = minp.z}
			local smax = {x = maxp.x, y = M.SCAN_Y[2], z = maxp.z}
			engine.emerge_area(smin, smax, function(_, _, left)
				if left > 0 then return end
				scan(chart.kind, smin, smax)
				finish()
			end)
		end)
	end

	engine.register_globalstep(function(dtime)
		wait = wait - dtime
		if wait > 0 then return end
		wait = 0.5
		work()
	end)

	engine.register_chatcommand("lv_maps_charts", {
		params = "[start [<x>,<z>] | give]",
		description = "List the explorer map charts: sites found and how far each search has got"
			.. " (\"start\": chart every kind around you, or x,z;"
			.. " \"give\": every unsold drawn map of the chart nearest you)",
		privs = {debug = true},
		func = function(name, param)
			local verb, where = (param or ""):match("^%s*(%S*)%s*(.-)%s*$")
			if verb == "start" then
				local x, z = where:match("^(%-?%d+)%s*,%s*(%-?%d+)$")
				local center
				if x then
					center = {x = tonumber(x), y = 0, z = tonumber(z)}
				else
					local player = engine.get_player_by_name and engine.get_player_by_name(name)
					if not player then return false, "Give x,z, or run it in game." end
					center = vector.round(player:get_pos())
				end
				local started = {}
				for _, kind in ipairs(M.ORDER) do
					if kinds[kind] then
						chart_for(kind, center)
						started[#started + 1] = M.KINDS[kind].label .. "s"
					end
				end
				if #started == 0 then return false, "No structure explorer maps lead to is enabled." end
				local list = #started > 1 and table.concat(started, ", ", 1, #started - 1) .. " and " .. started[#started]
					or started[1]
				return true, string.format("Charting %s around %s.", list, key(center))
			elseif verb == "give" then
				local player = engine.get_player_by_name and engine.get_player_by_name(name)
				if not player then return false, "Run it in game." end
				local pos = player:get_pos()
				local best
				for _, chart in pairs(state.charts) do
					local d = flat_distance(chart.center, pos)
					if not best or d < best then best = d end
				end
				if not best then return false, "No charts yet." end
				local given = 0
				for _, chart in pairs(state.charts) do
					if flat_distance(chart.center, pos) == best then
						for _, site in ipairs(chart.sites) do
							local info = state.maps[key(site.pos)]
							if info and not state.sold[key(site.pos)] then
								local stack = explorer.item(info)
								local left = stack and player:get_inventory():add_item("main", stack)
								if left and left:is_empty() then given = given + 1 end
							end
						end
					end
				end
				return true, string.format("Gave %d explorer map(s).", given)
			elseif verb ~= "" then
				return false, "Unknown option: " .. verb
			end
			local ids = {}
			for id in pairs(state.charts) do ids[#ids + 1] = id end
			if #ids == 0 then return true, "No charts yet." end
			table.sort(ids)
			local lines = {}
			for _, id in ipairs(ids) do
				local chart = state.charts[id]
				lines[#lines + 1] = string.format("Around %s, %s", key(chart.center),
					M.describe(chart, steps(chart), state.maps, state.sold))
			end
			lines[#lines + 1] = string.format("%d structure(s) seen in all.", #state.seen)
			return true, table.concat(lines, "\n")
		end,
	})

	M.state = state

	-- The API (lv_maps in init.lua). A chart is named by its kind and centre: a caller asks
	-- with the same centre each time (Living Villages: its village's).
	local api = {}
	local function chart_at(center, kind)
		return state.charts[kind .. "@" .. key(center)]
	end
	-- Whether `kind` can be charted in this world.
	function api.enabled(kind)
		return kinds[kind] == true
	end
	-- Starts the chart of `kind` around `center`, if not started. True if there is one.
	function api.chart(kind, center)
		if not kinds[kind] then return false end
		chart_for(kind, center)
		return true
	end
	-- How many maps of `kind` around `center` can be sold, and why none. `name` (the buyer) is kept for callers:
	-- every buyer sees the same, as each structure is sold once.
	function api.available(center, kind, _name)
		if not kinds[kind] then return 0, "can't chart those here" end
		local chart = chart_at(center, kind)
		local _, _, count = M.choose(chart or {sites = {}}, state.sold, state.maps)
		if (count or 0) > 0 then return count end
		return 0, M.reason(chart, state.sold, state.maps, kind)
	end
	-- The map to sell `name` now, as an item, and a function noting the sale; or nil.
	function api.take(center, kind, name)
		local chart = chart_at(center, kind)
		if not chart then return nil end
		local site, info = M.choose(chart, state.sold, state.maps)
		if not site then return nil end
		local stack = explorer.item(info)
		if not stack then return nil end
		return stack, function()
			M.note_sold(state.sold, site)
			save()
			engine.log("action", string.format("[lv_maps] %s bought the %s map of %s",
				name, M.KINDS[kind].label, key(site.pos)))
		end
	end
	-- Takes over charts saved by another mod (Living Villages kept them before lv_maps), in
	-- this mod's format, while this world has none of its own. True if taken.
	function api.adopt(text)
		if next(state.charts) or #state.seen > 0 or next(state.maps) then return false end
		local adopted = load(text)
		if not next(adopted.charts) and #adopted.seen == 0 and not next(adopted.maps) and not next(adopted.sold) then
			return false
		end
		for k, v in pairs(adopted) do state[k] = v end
		save()
		return true
	end
	return api
end

return M
