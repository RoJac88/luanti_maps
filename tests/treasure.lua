-- Run with: luajit tests/treasure.lua
minetest = {get_modpath = function() return "." end}
local treasure = dofile("treasure.lua")

-- The shipwreck map chest and ocean ruin tables, as both games' generators define them.
local shipwreck = {
	{stacks_min = 3, stacks_max = 3, items = {
		{itemstring = "mcl_core:paper", weight = 20}, {itemstring = "mcl_mobitems:feather", weight = 10},
		{itemstring = "mcl_books:book", weight = 5}, {itemstring = "mcl_clock:clock", weight = 1},
		{itemstring = "mcl_compass:compass", weight = 1}, {itemstring = "mcl_maps:empty_map", weight = 1},
	}},
	{stacks_min = 1, stacks_max = 1, items = {{nothing = true, weight = 5}, {itemstring = "mcl_armor:coast"}}},
}
local ruins = {{stacks_min = 2, stacks_max = 4, items = {
	{itemstring = "mcl_core:coal_lump", weight = 25}, {itemstring = "mcl_farming:wheat_item", weight = 25},
	{itemstring = "mcl_core:gold_nugget", weight = 25}, {itemstring = "mcl_core:apple_gold_enchanted", weight = 2},
}}}
assert(treasure.fingerprint(shipwreck[1]) == "shipwreck_map" and treasure.fingerprint(shipwreck[2]) == nil)
assert(treasure.fingerprint(ruins[1]) == "ocean_ruins")
assert(treasure.patch(shipwreck))
local last = shipwreck[1].items[#shipwreck[1].items]
assert(last.itemstring == treasure.ITEM and last.weight == 8)
assert(#shipwreck[2].items == 2, "the other group untouched")
assert(not treasure.patch(shipwreck), "once")
assert(treasure.patch(ruins) and ruins[1].items[5].weight == 20)
assert(not treasure.patch({{items = {{itemstring = "mcl_core:dirt", weight = 1}}}}))

-- The book a classic shipwreck leaves.
local t = treasure.book_target("There is a treasure at \n(-120,-3,455)")
assert(t.x == -120 and t.y == -3 and t.z == 455)
assert(treasure.book_target("A poem") == nil)

-- The nearest remembered spot in range.
local spots = {{x = 0, y = 0, z = 900}, {x = 300, y = 0, z = 0}, {x = -200, y = 0, z = 0}}
assert(treasure.nearest(spots, {x = 0, y = 0, z = 0}, 800).x == -200)
assert(treasure.nearest(spots, {x = 2000, y = 0, z = 0}, 800) == nil)

print("treasure tests passed")
