# lv_maps: Explorer Maps

Explorer maps for VoxeLibre: ocean temples and woodland cabins found by charting the land
around a spot, each drawn as an ordinary `mcl_maps:filled_map` with the structure's icon
painted in. The HUD, copying and item frames work unchanged.

It started in [Living Villages](https://github.com/RoJac88/luanti-villages). With both mods
installed, a village's cartographer charts ocean temples from tier 3 and woodland cabins from
tier 4, and sells their maps in its trade window's Special tab. Without this mod the
cartographer sells no explorer maps.

## How it works

VoxeLibre places both structures as decorations that keep a spot only if the real terrain
passes, so they can't be listed from the seed. A chart finds them by:

* **Seen sites.** It wraps `mcl_structures.place_structure` and logs every placement.
* **Charting.** It walks the mapchunks around its centre, nearest first, and generates only
  the likely ones: deep ocean, or RoofedForest. It sorts chunks by a Lua copy of mapgen v7's
  terrain height and the biome there, one chunk at a time with a pause between.
* **Old land.** It scans land generated before the mod for nodes only that structure has.

Each site's map is drawn once and its PNG written under `<world>/mcl_maps`.

## API

The global `lv_maps`:

| Function | Does |
|----------|------|
| `lv_maps.enabled(kind)` | Whether `kind` (`"ocean_temple"`, `"woodland_cabin"`) can be charted in this world |
| `lv_maps.chart(kind, center)` | Starts the chart of `kind` around `center`, if not started |
| `lv_maps.available(center, kind, player)` | Maps that player can still buy, and why none |
| `lv_maps.take(center, kind, player)` | The map item to sell now and a function to call once sold, or nil |
| `lv_maps.adopt(text)` | Takes over charts that Living Villages saved before this mod existed |

A chart is named by its kind and centre: ask with the same centre each time.

## Commands and settings

* `/lv_maps_charts [start [x,z] | give]` (`debug` privilege): list charts, start both kinds
  around you, or get every drawn map of the nearest chart.
* `lv_maps_charting_pause`: seconds between the chunks a chart generates (default 2).

## Tests

```sh
for t in tests/*.lua; do luajit "$t"; done
```
