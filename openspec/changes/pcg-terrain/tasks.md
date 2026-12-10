# Tasks

## 1. Material probe and islet baseline

- [ ] 1.1 Confirm that `ShaderMaterial.get_shader_parameter` returns a written value under `--headless`. Verify `python tests/run.py material_bus` prints the round-tripped value and passes.
- [ ] 1.2 Capture the islet before the wetness change with `godot --path . --script res://tools/shoot.gd -- islet_wet_base beach reef`. Keep those camera settings for task 6.5.

## 2. Capture plumbing

- [ ] 2.1 Add `--set islet|pcg` to `tools/shoot.gd` and `tools/round.py`, with `islet` as the default. The set selects the scene, presets, capture root and input files hashed into `meta.json`. For PCG, hash the terrain recipe and render config, plus the material config when the scene uses it. Forward the selected set during capture and use it to resolve evidence during promotion.
- [ ] 2.2 Add `--set` to the existing measure script. For PCG, merge image statistics with `frame_ms`, `draw_calls` and `primitives` from `render_metrics.json`. Require those counters for every captured shot and skip the reef transect and islet reference. Compare the islet output byte for byte using the same capture and reference options before and after the change.
- [ ] 2.3 Run `python tests/test_round.py`. Cover separate capture roots, same-label rejection in the PCG set, and a PCG metrics row that retains all three counters. Check that a missing counter fails the round and that PCG promotion reads the reviewed files from `screenshots/pcg`.

## 3. Height-field core

- [ ] 3.1 Add `scripts/pcg/height_field.gd` with `size_m`, `grid`, `data`, `seed`, `height_at` and tile coordinates for sampling. Verify `python tests/run.py terrain_fields` passes the determinism scenarios.
- [ ] 3.2 Add `fbm` and `ridged_mix` in `scripts/pcg/terrain_ops.gd`. Verify the FBM reference recompute and measure the share above the same unmodified FBM fixture's 90th-percentile height before and after the mix.
- [ ] 3.3 Add `domain_warp`. Verify the warped field changes interior sample heights and preserves histogram quartiles within 10%. Run `python tests/run.py terrain_fields`.
- [ ] 3.4 Add `terrace`. Verify the histogram shows accumulation at multiples of `step_m`; `python tests/run.py terrain_fields` passes.
- [ ] 3.5 Add `droplet_erosion` with the `radius`, `inertia`, `capacity`, `erode_rate`, `deposit_rate` and `evaporation` parameters. Verify mean absolute slope and the 99th percentile height both fall against the un-eroded field. Run `python tests/run.py terrain_fields` and record `unbaked_ms` at grid 512 and 0.5 droplets per cell in design risk P1.
- [ ] 3.6 Add `thermal_erosion` with `talus_deg` and `iterations`. Verify that interior neighbour slopes reach `talus_deg` plus tolerance or below on the cliff fixture. Run `python tests/run.py terrain_fields`.
- [ ] 3.7 Add `flow_accumulation`. Verify the maximum accumulated cell sits within one cell of the valley axis on a synthetic V-valley, and divide cells accumulate exactly one cell; `python tests/run.py terrain_fields` passes.
- [ ] 3.8 Add `spline_carve`. Verify a 1.0 m carve over a flat field drops the centreline by 1.0 m within 2% and leaves height at `width_m` within 5% of unchanged; `python tests/run.py terrain_fields` passes.
- [ ] 3.9 Verify JSON order by running terracing and carving in both orders on a fixture that produces different results. Build two neighbouring tiles independently and verify every shared height matches after synthesis, warp and erosion. Compare an isolated rebuild to the tile from the two-tile build.
- [ ] 3.10 If task 3.5 exceeds 5 s, add the bake described in design risk P1. Verify the same inputs reuse the bake, a same-seed recipe change misses it, and the result matches an uncached build of the changed recipe.

## 4. Derived fields

- [ ] 4.1 Add `slope_field`, `curvature_field` and `water_distance`, plus `sample_bilinear` on the height field. Verify slope agrees with a central-difference recompute within 1° and every value at every border cell is finite; `python tests/run.py terrain_fields` passes.

## 5. Terrain mesh

- [ ] 5.1 Add `scripts/pcg/terrain_gen.gd` building a faceted `ArrayMesh` (one normal per triangle, unshared vertices) plus a `HeightMapShape3D` scaled by the grid step. Verify `tests/test_terrain_fields.gd` asserts the collider height matches `height_at` within 0.02 m; `python tests/run.py terrain_fields` passes.
- [ ] 5.2 Add band colouring from `y` and slope with a three-group palette, and reject a fourth group. Verify `python tests/run.py terrain_fields` passes the band-index and hue-group scenarios.
- [ ] 5.3 Add `scripts/gen/pcg_islet.gd`, its script-only scene, a non-flat FBM recipe in `data/pcg.json` at grid 512, and separate `pcg_overview` and `pcg_detail` presets in `data/render.json`. Use the existing render rig and a fixed material. Capture `godot --path . --script res://tools/shoot.gd -- --set pcg pcg_base pcg_overview pcg_detail`. Run `python tools/measure_islet.py --set pcg screenshots/pcg/pcg_base screenshots/pcg/pcg_base/metrics.json` and record each shot's `frame_ms` and `edge_density`. If comparing grid sizes, hold the height function, footprint, cameras, resolution and material fixed. Use `python tools/round.py --set pcg pcg_facet pcg_base pcg_overview pcg_detail` with a fresh label per candidate. Record the grid size, accepted baseline label and verdict in design risk P3.
- [ ] 5.4 Add `assets/shaders/environment/pcg_terrain.gdshader` that steps band colour and applies grain while keeping the band index a function of height and slope. Run `python tools/round.py --set pcg pcg_terrain pcg_base pcg_overview pcg_detail`, substituting the chosen facet capture for `pcg_base` if the grid changed. Verify there are no missing-parameter errors and record `top8_hue_share` and `unique_colors_5bit`.

## 6. Materials

- [ ] 6.1 Add `data/materials.json` and `scripts/materials/material_library.gd` with one instance per id and an error on an unknown id. Verify `python tests/run.py material_bus` passes the identity and unknown-id scenarios.
- [ ] 6.2 Add `scripts/materials/state_bus.gd` holding state values, clamping them, and reporting out-of-range writes. Verify `python tests/run.py material_bus` passes the clamping and no-change-no-write scenarios.
- [ ] 6.3 Add the response table and per-surface curves. Verify roughness is non-increasing and albedo luminance is non-increasing across a ten-step `wetness` sweep, and rock roughness falls below grass roughness at `wetness` 0.5; `python tests/run.py material_bus` passes.
- [ ] 6.4 Make state re-apply on material creation so a scene built wet boots wet. Verify `python tests/run.py material_bus` passes the reload scenario.
- [ ] 6.5 Pass a `wetness` value from the islet generator's environment config to `islet_sand.gdshader`, defaulting to 0.0. Keep the existing height term as a floor and darken sand as wetness rises above that floor. Use `python tools/round.py --set islet islet_wet islet_wet_base beach reef` with wetness 1.0 for the candidate. Record the coordinates and mean luma of the same visible dry-sand region in both beach frames and require a decrease greater than 0.02. Restore the default after the capture and run `python tests/run.py`.

## 7. Scatter

- [ ] 7.1 Add `scripts/pcg/scatter.gd` with density terms `noise`, `slope`, `height`, `circle` and `water_distance`, multiplied and clamped. Verify `python tests/run.py scatter` passes the zero-term and count-ratio scenarios.
- [ ] 7.2 Add minimum-spacing pruning on a spatial hash. Verify every pairwise XZ distance is at least `min_spacing_m` for a 500-instance rule, and the pruned count is at least 40% of the unpruned count; `python tests/run.py scatter` passes.
- [ ] 7.3 Add surface placement with `sink_m` and `align_to_normal`. Verify placed height matches `height_at` minus `sink_m` within 0.01 m, and a 0.5 alignment on a 30° slope lands halfway; `python tests/run.py scatter` passes.
- [ ] 7.4 Add rule validation before any instance is created. Verify a missing asset aborts the build with the rule id and creates no instances; `python tests/run.py scatter` passes.
- [ ] 7.5 Add `scripts/pcg/mesh_batch.gd` emitting one `MultiMeshInstance3D` per asset and material group, with opt-in collision. Wire unmasked scatter into the PCG scene and verify `python tools/round.py --set pcg pcg_scatter pcg_terrain pcg_overview pcg_detail` keeps `draw_calls` within 120 and `primitives` within 900k.

## 8. Layout: zones and stamps

- [ ] 8.1 Add `voronoi_zones` to `scripts/pcg/layout.gd`: deterministic cell labels from `hash(world_seed, cell_x, cell_y)`, one role per zone. Verify `python tests/run.py scatter` passes the every-cell-labelled, repeat-determinism and zone-count scenarios.
- [ ] 8.2 Add stamp packing with a free-cell bitmap, greedy area-descending insertion and a seeded shuffle within an area band. Verify accepted footprints stay inside their allowed zones and are separated by at least `min_gap_m`.
- [ ] 8.3 Add the `max_slope_deg` and `max_count` rejection paths, reporting the stamp id on rejection. Verify a stamp crossing 25° terrain with `max_slope_deg` 20 is rejected and `max_count` 3 yields at most three; `python tests/run.py scatter` passes.
- [ ] 8.4 Add the exclusion matrix lookup using the documented `landmark`–`landmark` entry and role list as the test fixture. Verify every accepted landmark pair is at least the paired distance apart and an otherwise eligible unpaired `fill`–`landmark` pair at 5 m is accepted.
- [ ] 8.5 Apply the stamp mask to each owned rule before spacing and store only the rule ids. Verify that halving density roughly halves the count on the test fixture and leaves stamp data unchanged. Test two candidates near a stamp edge that would conflict if both were eligible, and check same-rule spacing across two stamps. Run `python tests/run.py scatter`.
- [ ] 8.6 Add stamp-level validation for unknown rule ids, unknown zone roles and unknown exclusion roles. Verify a stamp naming a missing rule reports the stamp id and creates no geometry; `python tests/run.py scatter` passes.

## 9. Scene assembly

- [ ] 9.1 Connect materials, zones and stamps to the PCG scene using `data/pcg.json`. Keep the preset transforms from the PCG baseline.
- [ ] 9.2 Run `python tools/round.py --set pcg pcg_scene pcg_scatter pcg_overview pcg_detail`. Review the before/after frames, record all applicable targets from `docs/contract.md` for both shots, and run `python tests/run.py`. Promote the reviewed round with `python tools/round.py --set pcg pcg_scene --promote` once accepted.

## 10. Docs and validation

- [ ] 10.1 Add `docs/modules/pcg.md` and `docs/modules/materials.md` with `owner_files`, invariants, tunables and traps. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.
- [ ] 10.2 Update the `AGENTS.md` document map with the two new module docs. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.
- [ ] 10.3 Verify the whole change: `openspec validate pcg-terrain --strict`, `python tests/run.py`, `python tools/doc_drift.py`.
