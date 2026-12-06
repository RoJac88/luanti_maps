-- Locating structures in worlds where Mineclonia's level generator places them from the seed (its own generator on
-- "singlenode", or its "ersatz" structures on Luanti's mapgens).
--
-- A structure set places at most one structure per region of `spacing` chunks. A chart walks the regions around its
-- centre, nearest first, and asks each for its structure with mcl_biome_dispatch.locate_structure_near at range 0
-- (that region only), so structures already mapped can be skipped, as Java's explorer maps skip them. No land is
-- generated: the level generator answers from the seed.
local core = minetest
local M = {}

-- Level coordinates mirror z: level z = -z - 1 (mcl_biome_dispatch's conversion).
function M.to_level(x, z) return x, -z - 1 end
function M.from_level(x, z) return x, -z - 1 end

-- The region holding a position (in chunks of 16, regions of `spacing` chunks).
function M.region_of(x, z, spacing)
	local lx, lz = M.to_level(x, z)
	return math.floor(math.floor(lx / 16) / spacing), math.floor(math.floor(lz / 16) / spacing)
end

-- A position inside region (rx, rz): its middle chunk's middle.
function M.region_point(rx, rz, spacing)
	local half = math.floor(spacing / 2)
	local lx = (rx * spacing + half) * 16 + 8
	local lz = (rz * spacing + half) * 16 + 8
	local x, z = M.from_level(lx, lz)
	return {x = x, y = 0, z = z}
end

-- How many rings of regions cover `radius` blocks.
function M.rings(spacing, radius)
	return math.max(1, math.ceil(radius / (spacing * 16)))
end

-- The locator for charting.lua, or nil where the level generator doesn't place structures. `kinds`: charting.KINDS.
function M.new(game, kinds, engine)
	engine = engine or core
	if not game.levelgen() then return nil end
	local lg, dispatch = rawget(_G, "mcl_levelgen"), rawget(_G, "mcl_biome_dispatch")
	local sets = lg.registered_structure_sets or {}
	local locator = {kinds = {}, spacing = {}}
	for name, def in pairs(kinds) do
		local set = def.set and sets[def.set]
		if set and set.placement and set.placement.spacing and set.placement.locator_test then
			locator.kinds[name] = true
			locator.spacing[name] = set.placement.spacing
		end
	end
	if not next(locator.kinds) then return nil end

	function locator.rings(kind, radius)
		return M.rings(locator.spacing[kind], radius)
	end

	-- Asks region (dx, dz) from the centre's for `kind`'s structure: cb(pos or nil).
	function locator.find(kind, center, dx, dz, cb)
		local spacing = locator.spacing[kind]
		local rx, rz = M.region_of(center.x, center.z, spacing)
		local point = M.region_point(rx + dx, rz + dz, spacing)
		dispatch.locate_structure_near(point, kinds[kind].levelgen, 0, function(v)
			cb(v and {x = math.floor(v.x), y = math.floor(v.y), z = math.floor(v.z)} or nil)
		end)
	end

	-- The nearest structure of `ids` to `pos` within `range` regions, for buried treasure maps: cb(pos or nil).
	function locator.nearest(pos, ids, range, cb)
		dispatch.locate_structure_near(pos, ids, range, function(v)
			cb(v and {x = math.floor(v.x), y = math.floor(v.y), z = math.floor(v.z)} or nil)
		end)
	end
	return locator
end

return M
