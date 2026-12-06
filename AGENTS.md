# Agent guide

`lv_maps` is a Luanti mod for VoxeLibre (game id `mineclone2`): explorer maps of structures
found by charting the land. Living Villages (`living_villages`, github.com/RoJac88/luanti-villages)
lists it as an optional dependency: its cartographers sell these maps only when it is
installed. Plans: Mineclonia support, and more of Minecraft Java's map features.

## Code map

| File | Role |
|------|------|
| `init.lua` | Installs charting and defines the global API `lv_maps` (`enabled`, `chart`, `available`, `take`, `adopt`). Where nothing can be charted (no `mcl_structures`, singlenode or flat mapgen), the API stays and says so |
| `charting.lua` | Finds ocean temples and woodland cabins. Logs every placement (wraps `mcl_structures.place_structure`). A chart of one kind around a centre generates likely chunks nearest first, out to the kind's radius, until it holds `MAX_SITES` (plus the most any player bought). Chunks are sorted by a Lua copy of mapgen v7's terrain height and `core.get_biome_data`. Land generated before the mod is scanned for signature nodes. Draws each site's map (`explorer_map.lua`) before searching on. State in mod storage under `charting`; `/lv_maps_charts` |
| `explorer_map.lua` | A site's map: generates the land, draws it as `mcl_maps` does (its renderer is local) at level 2 with the structure's icon painted in, writes the PNG under `mcl_maps`' naming with an id of ours, and makes a locked `mcl_maps:filled_map` for it |

## Testing

Pure Lua tests, with the engine stubbed:

```sh
for t in tests/*.lua; do luajit "$t"; done
```

## Conventions

* Tabs, lines up to about 120 columns.
* Engine-free logic as plain module functions, tested directly; the engine side takes an
  `engine` table (default `core`), so tests can stub it.
* Logs start with `[lv_maps]`.
