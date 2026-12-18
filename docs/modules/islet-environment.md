---
owner_files:
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - scripts/gen/island_course.gd
  - scripts/gen/island_outpost.gd
  - scripts/island_playground.gd
  - scripts/environment/islet_graybox.gd
  - scripts/environment/beach_parts.gd
  - scripts/environment/beach_patch.gd
  - scripts/environment/island_props.gd
  - scripts/environment/islet_assets.gd
  - scripts/gen/terrace_wall.gd
  - scripts/environment/islet_seabed.gd
  - assets/shaders/environment/shore_rock.gdshader
  - assets/shaders/environment/islet_grass.gdshader
  - assets/shaders/environment/islet_sand.gdshader
  - data/environment.json
---

# Islet environment (terrain, water, vegetation, props)

The Phase 3 course builds a 256 m² stilt village beyond the berry terrace. Eight houses and five patrols share the gate origin from `data/phase_three.json#outpost`. The apron stays 0.8 m deep. The deck footprint excludes scenery before batching and collision generation. Guards share an attack cooldown. An arrow or swinging club must contact the player inside the yard to deal damage. Leaving the yard cancels the encounter. Run `./verify.ps1 outpost guard_contact phase_three_loop survival_transactions` to check pursuit, damage, patrol recovery, progression and scenery clearance.

## 1. One-line role

Builds the island world: terrain height + colour bands, water, grass clumps, flowers, rocks, reef, palms, shore wall.

## 2. Entry and interface

- Orchestrator: `scripts/gen/islet.gd` — loads `data/environment.json` + `data/render.json`, builds the environment, then applies rendering settings.
- Terrain API: `height_at(x, z)` used by tests and spawn logic.
- Sand and vegetation use the scene's material library. See [Environment materials](materials.md) and [Procedural props](procedural-props.md).
- [Water, reflections and ripples](water.md) covers water settings, motion and probes.

### Island playground

Open `scenes/pcg_test.tscn` with F6 to inspect
the island from the first configured camera shot without spawning the slime.
Use 1–4 for inspection views and R to reload.

F5, F6 on `scenes/play_test.tscn` and `./run-slime.ps1` start the [survival game](inventory.md#island-survival) at the west terrace den. The island validates the catalog and builds the [PCG recipes](procedural-props.md#beach-recipes) directly. Open the GM panel with F3 for forms, anchor crawling, weather, HUD visibility and restart. Use [Water](water.md#ocean-regions) to travel, drive the boat and choose the global water preset. Click Restart twice to confirm.

The survival generator uses `beach_seed` for the terrain props and a separate random stream per habitat for ground cover. It scales coastal anchors around the island origin, reserves the outpost deck and ramp footprints and builds static contacts from the same placed rock and trunk meshes at LOD2. The demo displays [source meshes](procedural-props.md#survival-demo-source-meshes) at all distances. The collision proxies stay fixed. Verify with `./verify.ps1 island_playground slime_cargo survival_transactions phase_three_loop homestead`.

### Shore physics fixture

Only automated tests instantiate `tests/shore_fixture.gd`. These controls exercise the original meshes and colliders in that fixture.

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
| F1 | Toggle the controls |

### West terrace

The `island_cycle` test uses 9 in the shore fixture to exercise [forms](forms.md) and [inventory](inventory.md). This clears the test balls.

Hold W and Ctrl as water through the gap. Take clay with E, reverse through the gap and approach the kiln on the right. G fires one clay in 2.5 seconds. E collects the shell. B opens the inventory during play, Q releases an item and C eats matching food. Use F to change form. Run at the left wall as armored stone, sink offshore as either rigid form and float or dive as water. Further left, push the box, squeeze under the tunnel roof or try the ramp and step. Z toggles anchor crawling in water form. Hold Shift to roll while it is enabled. Use 0 for a fall above the den. The 9 shortcut returns to the den without restoring energy.

The main island doubles the original 7.3 by 5.5 m base radii before applying the western extension. The den stays fixed. The central lake shares the terrain mesh, collision and water bed. Its radii are 3.65 and 2.75 m and its central depth is 1.35 m at sea level. Use F3 > Water > Overview > Lake > Go to reach the bank. The isolated shore trials keep their original scale and terrain.

The west stretch, terrace origin and drop height live in `data/environment.json#west`. Run `./verify.ps1 island_cycle island_playground` for both sets of controls.

The station location, drop heights and density choices are in `data/environment.json#playground`. Use `python tests/run.py island_playground` to verify the entry and controls.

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
