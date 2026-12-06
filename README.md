# lv_maps: Maps

Maps as Minecraft Java has them, the same in VoxeLibre and Mineclonia, with explorer maps of structures.

The games' own items stay (`mcl_maps:empty_map`, `mcl_maps:filled_map`), so loot, trades, crafting and inventories
work as before. This mod draws them, shows them and runs the cartography table:

* **Java's grid and scales.** An empty map used makes a 128-block map aligned as Java aligns them (the one made at
  0,0 spans -64 to 63). Zooming out gives scales 1 to 4, up to 2048 blocks. Maps are drawn whole at once (no reveal
  by exploring), so a large map generates all its land; `lv_maps_max_scale` caps it.
* **Copies share a map.** As in Java, a map is an id: copies share the picture and the markers.
* **Unlocked maps redraw** around whoever holds them as the land changes. Locked maps never change.
* **Cartography table** (both games): paper zooms out (a new map), an empty map makes two copies, a glass pane locks
  (a new locked map). Crafting also copies (a map and up to 8 empty maps) and zooms (a map in 8 paper).
* **In hand**: large in the middle with the offhand free, small at the side otherwise, or in the offhand. It dims in
  the dark.
* **Markers**, 16 facings: you (white), other players carrying a copy (blue), item frames holding the map (green),
  banners marked with the map (the banner's colour and name: use the map on a banner, again to unmark), and an
  explorer map's structure. Off the map, players show as dots at the edge, as Java's.
* **Item frames**: the map fills the frame, with frames, banners and structures marked (not players). Right-click
  turns it 90 degrees.
* **Explorer maps**: ocean, woodland, desert, jungle, swamp, warm ocean ruins, mineshaft and trial chambers, each
  where the world makes that structure, at Java's scale 2 with the structure marked. Each structure is mapped once
  for the whole world, as in Java.
* **Buried treasure maps** (Mineclonia): in shipwreck and ocean ruin chests; they bind to the nearest buried
  treasure when first held.

Maps the games drew before this mod keep their picture until redrawn; explorer maps sold before keep their
painted-in icon.

## Explorer maps and Living Villages

With [Living Villages](https://github.com/RoJac88/luanti-villages) installed, a village's cartographer charts ocean
temples from tier 3 and woodland cabins from tier 4, and sells their maps in its trade window's Special tab.

Structures are found two ways:

* **Mineclonia's own level generator** (and its structures on Luanti's mapgens) places them from the seed. A chart
  asks each placement region around its centre for its structure, nearest first, without generating land.
* **Elsewhere** they are engine decorations that keep a spot only if the real terrain passes, so they can't be listed
  from the seed. A chart walks the mapchunks around its centre, nearest first, and generates only those likely to hold
  the structure (by a Lua copy of mapgen v7's terrain height and the biomes the structure is registered for). A
  wrapper on `mcl_structures.place_structure` logs every placement, and land generated before the mod is scanned for
  nodes only ocean temples and woodland cabins have.

## API

The global `lv_maps`:

| Function | Does |
|----------|------|
| `lv_maps.enabled(kind)` | Whether `kind` can be charted in this world (`lv_maps.ORDER` lists them) |
| `lv_maps.chart(kind, center)` | Starts the chart of `kind` around `center`, if not started |
| `lv_maps.available(center, kind, player)` | Maps that can still be sold, and why none |
| `lv_maps.take(center, kind, player)` | The map item to sell now and a function to call once sold, or nil |
| `lv_maps.adopt(text)` | Takes over charts that Living Villages saved before this mod existed |

A chart is named by its kind and centre: ask with the same centre each time.

## Commands and settings

* `/lv_maps_charts [start [x,z] | give]` (`debug` privilege): list charts, start every kind around you, or get every
  unsold drawn map of the nearest chart.
* `lv_maps_max_scale`: the largest scale a map zooms out to (0 to 4, default 4).
* `lv_maps_redraw_interval`: seconds between redraws of a held map (default 5).
* `lv_maps_charting_pause`: seconds between the chunks a chart generates (default 2).

## Tests

```sh
for t in tests/*.lua; do luajit "$t"; done
```

`python3 tools/make_textures.py` redraws the marker textures.
