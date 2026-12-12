---
owner_files:
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - scripts/gen/island_course.gd
  - scripts/island_playground.gd
  - scripts/environment/islet_graybox.gd
  - scripts/environment/beach_parts.gd
  - scripts/environment/beach_patch.gd
  - scripts/environment/islet_assets.gd
  - scripts/gen/terrace_wall.gd
  - scripts/environment/islet_seabed.gd
  - assets/shaders/environment/shore_rock.gdshader
  - assets/shaders/environment/islet_grass.gdshader
  - assets/shaders/environment/islet_sand.gdshader
  - data/environment.json
---

# Islet environment (terrain, water, vegetation, props)

## 1. One-line role

Builds the island world: terrain height + colour bands, water, grass clumps, flowers, rocks, reef, palms, shore wall.

## 2. Entry and interface

- Orchestrator: `scripts/gen/islet.gd` — loads `data/environment.json` + `data/render.json`, builds the environment, then applies rendering settings.
- Terrain API: `height_at(x, z)` used by tests and spawn logic.
- Sand and grass use the scene's material library. See [Environment materials](materials.md) and [Procedural props](procedural-props.md).
- [Water, reflections and ripples](water.md) covers water settings, motion and probes.

### Island playground

Open `scenes/pcg_test.tscn` with F6 or run `./run-slime.ps1 -Pcg` to inspect
the island from the first configured camera shot without spawning the slime.
Both entries use `scripts/gen/islet.gd` and the same environment settings.

Run the project with F5 or open `scenes/play_test.tscn` with F6. Both reach the playable island. Use the on-screen controls to try different conditions without editing the scene.

| Key | Action |
|---|---|
| T | Switch between sunset and rain in place |
| 1 / 2 | Return to shore / drop the slime over water |
| 3 / 4 | Drop the log end-first / broadside at the same water station and lowest-point clearance |
| 5 | Launch a horizontal log across the water to show its wake |
| 6 | Cycle the slime through default, light, dense and sinking density ratios |
| 7 | Cycle follow, water test, shoreline and underwater cameras |
| E / Q | Swallow the nearest reachable ball / spit in the look direction |
| 8 | Repeat the same dry drop with the current cargo |
| 9 | Start the west terrace route or return to its den with inventory intact |
| P | Start [Phase 3A survival](inventory.md#island-survival) on the same west terrace from the shore |
| R / F1 | Reset the island / toggle the controls |

### West terrace

Press 9 to switch from shoreline ball trials to the [forms](forms.md) and [inventory](inventory.md) on the same island. This clears the test balls. R resets the island and returns to shoreline trials. T and F1 work in both modes.

Hold W and Ctrl as water through the gap. Take clay with E, reverse through the gap and approach the kiln on the right. G fires one clay in 2.5 seconds. E collects the shell. Tab pauses for inventory, Q releases an item and C eats matching food. Use F to change form. Run at the left wall as armored stone, sink offshore as either rigid form and float or dive as water. Further left, push the box, squeeze under the tunnel roof or try the ramp and step. B toggles anchor crawling in water form. Hold Shift to roll while it is enabled. Use 0 for a fall above the den. The 9 shortcut returns to the den without restoring energy.

The west stretch, terrace origin and drop height live in `data/environment.json#west`. Run `./verify.ps1 island_cycle island_playground` for both sets of controls.

The station location, drop heights and density choices are in `data/environment.json#playground`. The inspection cameras keep the ripple window on the water station. Returning to the follow camera centers it on the slime again. Use `python tests/run.py island_playground` to verify the entry and controls.

## 3. Invariants

- One normal per terrain face; vertices not shared; face normal written before commit (faceting is the look, not a bug).
- Vertex colour computed only from height and slope; transitions are 0.10–0.15 m `smoothstep`, never noise.
- Wet-sand band survives with water disabled (it is painted by height, not by the water plane).
- Palette hue-group count is fixed; colour variation only via lightness/saturation ramps.

## 4. Tunables (data/environment.json)

| Key group | Controls | Metric affected |
|---|---|---|
| `sand_facet` | flat-shading strength on the sand | `edge_density` |
| `palm_xz`, `player_spawn_xz` | palm trunk and slime spawn position | — |
| `grass_patches` | clump centre, radii | `green_share`, `primitives` |
| `flower_groups_xz` | flower cluster centres | `green_share` |
| `land_stones_xz` | land stone positions | `edge_density` |
| `water` | [water settings](water.md#water-settings) | `blue_share`, `water_depth_span`, `foam_contrast` |

Height-band table (terrain colour):

```
y <  -0.20         seabed sand   #8FA98F tinted blue
-0.20 .. 0.25      wet sand      #A87A50
 0.25 .. 0.45      dry sand      #F0DCB4
 0.45 .. 0.90      sand->grass   blend
 y > 0.90 slope<30 grass         #6E8F3C
 slope > 40        rock           #8A8578
```

## 5. How to verify

```
python tools/round.py <label> <baseline> islet_overview grass_detail reef
./verify.ps1
```

Pass line: all `docs/contract.md` metrics in range, `SUMMARY n/n`, `DOC_DRIFT none`.

## 6. Known traps

- Smooth interpolated heightfield (old `terrain_field.gd` 320×320) gives guaranteed mush — flat faces are the point.
- Continuous 45k-instance sward reads as turf; the reference grows in clumps.
- `terrain_blend.gdshader` noise mixing breaks palette discipline — height bands only.
