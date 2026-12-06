# Agent guide

`lv_maps` is a Luanti mod for VoxeLibre (game id `mineclone2`) and Mineclonia: maps as Minecraft Java has them (grid,
scales, copies sharing a map, locking, the cartography table, markers, item frames) and explorer maps of structures.
It keeps the games' items (`mcl_maps:empty_map`, `mcl_maps:filled_map`) and takes over drawing and showing them.
Living Villages (`living_villages`, github.com/RoJac88/luanti-villages) lists it as an optional dependency: its
cartographers sell explorer maps only when it is installed.

## Code map

| File | Role |
|------|------|
| `init.lua` | Wires the modules; wraps `mcl_maps.load_map` (our pictures by id) and idles the games' map HUDs (`mcl_maps.load_map_item` returns nil); defines the global API `lv_maps` (`enabled`, `chart`, `available`, `take`, `adopt`, and `system`, the modules) |
| `game.lua` | Everything that differs between the two games: item names, y ranges per dimension, node reading, colours, offhand, hand nodes, banners, whether Mineclonia's level generator places structures |
| `map_data.lua` | Pure: Java's grid, map records (one per id), zoom/lock rules, item meta, projection |
| `render.lua` | Pure renderer (VoxeLibre's picture, by rectangles) and the engine job queue that draws a few rows a step |
| `maps.lua` | Records in mod storage (`map/<id>`), versioned PNGs and raw pixels under `<world>/lv_maps`, sending them, drawing and redrawing, validators that drop stale markers |
| `create.lua` | The empty map's use, copy and zoom recipes, zoom/lock (planned, then made), redraw near holders |
| `markers.lua` | Pure: marker positions, facings, Java's off-map dots, textures, `[combine` for framed maps |
| `hud.lua` | Our map HUD: layouts, markers, other players carrying a copy |
| `cartography.lua` | The cartography table window for both games (own inventory lists) |
| `frames.lua` | Maps in item frames (wraps the frame entity's `set_item`), frame markers, VoxeLibre's quarter turns |
| `banners.lua` | Banner markers (wraps the banner nodes' `on_rightclick`) |
| `charting.lua` | Explorer map kinds; charts found by classifying and generating chunks (classic mapgens) or by `locate.lua`; world-wide sold sites. State in mod storage under `charting`; `/lv_maps_charts` |
| `locate.lua` | Mineclonia's level generator: walks a structure set's placement regions with `mcl_biome_dispatch.locate_structure_near` |
| `explorer.lua` | Explorer map items: scale 2, decorations on the item meta |
| `treasure.lua` | Buried treasure maps (Mineclonia): loot entries, binding when held |
| `tools/make_textures.py` | Draws `textures/` (arrows in 4 base angles, dots, banner flag, structure icons) |

## Testing

Pure Lua tests, with the engine stubbed:

```sh
for t in tests/*.lua; do luajit "$t"; done
```

In the engine, a headless server with a probe mod in `worldmods` works for both games (`luanti --server --world
<dir> --gameid mineclone2|mineclonia`); a stand-in player with a detached inventory can drive the HUD, cartography
and frame code. Calling every mod's callbacks with a stand-in player can upset other mods: call ours only.

## Conventions

* Tabs, lines up to about 120 columns.
* Engine-free logic as plain module functions, tested directly; the engine side takes an
  `engine` table (default `core`), so tests can stub it.
* Logs start with `[lv_maps]`.
* Positions read back from storage are plain tables: make vectors (`vector.new`) before handing them to the games.
