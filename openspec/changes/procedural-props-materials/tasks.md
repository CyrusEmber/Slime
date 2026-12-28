# Tasks

## 1. Material library and weather

- [x] 1.0 Before changing the sand shader or material bindings, capture `godot --path . --script res://tools/shoot.gd -- islet_wet_original beach reef`. Record the source revision and config, weather preset, and the exposed-sand rectangle in the original `beach` frame. Measure both baseline shots and record any existing contract misses before tuning wetness.
- [x] 1.1 Implement `data/materials.json` and `scripts/materials/material_library.gd`. In `project.godot`, declare `world_wetness` and register `scripts/materials/wetness_state.gd` as an autoload. In `python tests/run.py material_wetness`, verify scene-local material identity, unknown ids, invalid values, and rejection of an undeclared or wrong-type shader uniform. Check configured constants on declared uniforms. Verify a scene can load valid requested entries while full-table validation reports an unused invalid entry. From default wetness, verify two successive writes of 1.4 leave wetness at 1.0 and increment the counter twice. Verify a non-finite write keeps the previous value and increments the counter. Check CPU state after freeing and rebuilding the scene library.
- [x] 1.2 After 1.0 and 1.1, wire sand to `world_wetness`, preserving its existing roughness and specular blends and local geometry and reflection uniforms. Apply optional `weather.wetness` at islet scene entry. Wire the grass and visible rock shaders to interpolate their configured endpoints and keep the islet grass endpoints equal. Check the configured response at ten wetness samples using the validated endpoints. Roughness and albedo must be non-increasing, grass and rock must be less rough at 1.0 than at 0.0, and rock must retain a smaller fraction of its dry roughness than grass at 0.5. In a controlled Forward+ view, compare dry and wet grass and rock under fixed lighting and instance inputs to verify the visible response. Rebuild the fixture at wetness 0.7 and compare its first rendered frame with the pre-rebuild view at 0.7.
- [x] 1.3 Add `--roi SHOT X0 Y0 X1 Y1` to `tools/measure_islet.py`. Test a known rectangular mean, rejection of invalid rectangles and unknown shots, and unchanged output without the option.
- [ ] 1.4 Review the outstanding `beach` and `reef` baseline misses below. Verify the dry shore band and a dry-to-wet luma drop >0.02 using the original ROI. Repeat the paired dry and wet captures if the baseline changes. Keep visual acceptance pending.

## 2. Procedural props and batches

- [x] 2.1 After 1.1, implement the `data/props.json` loader in `scripts/environment/prop_recipes.gd`, add the optional seed argument to `IsletAssets.grass_tuft` and generate two grass variants using the documented seed derivation. Add `scripts/environment/mesh_batch.gd` and wire `INSTANCE_CUSTOM.x` into grass vertex and fragment shading. In `python tests/run.py procedural_props`, load the documented JSON example, reject invalid recipes including fractional and over-limit counts, and verify distinct repeatable variants and shared Mesh references. Verify grouping, transforms, tint and custom-data values before MultiMesh upload. In a controlled Forward+ render with fixed mesh, material, camera and lighting, vary tint with custom x fixed, then compare x values 0 and 1 with tint fixed. Verify the same grass pixels change with tint and darken at x=1. Record the probe command and evidence for reruns.
- [x] 2.2 Generate two stone variants with a fresh RNG per call to `Props.make_shore_stone`. Add `Props.make_palm_parts(variant_seed)` and two palm variants. Merge the frond geometry in tree-local space, bake brightness into vertex colors, and add shared crown shading with disabled culling and backlighting. Test mesh repeatability, matched trunk and crown transforms and that the batch builder creates no physics shapes.
- [ ] 2.3 Capture the generated beach with and without grass, stone and palm batches from matched overview and detail views. Review placement and appearance. Record `draw_calls`, `primitives` and `frame_ms` for all four frames. Check the original isolated comparison limits (120 draw calls, 900,000 primitives) and compare the primitive increases to decide whether to test spatial batching.
- [ ] 2.4 Review the outstanding full-frame misses for the dry grass migration below. If the baseline changes, repeat `hero` and `grass_detail` at wetness 0.0 and verify patch grouping, placement, tint order, dry appearance and all applicable targets.

## 3. Docs and validation

- [x] 3.1 Add `docs/modules/procedural-props.md` and `docs/modules/materials.md` with owner files and verification commands. List the new config files, scripts and shaders in their module owners. Check the proposal's changed-file list against these entries and the islet and render-rig owners because doc drift checks only declared paths. Link the new modules in `AGENTS.md`.
- [x] 3.2 Run `openspec validate procedural-props-materials --strict`, `python tests/run.py` and `python tools/doc_drift.py`.

## Verification evidence

- Original dry control `islet_wet_original`, worktree based on `dd26cbb`, sunset preset, environment SHA-256 prefix `f5713012`, render SHA-256 prefix `e31a3316`. Beach ROI `877 474 927 518` at 1280×720. Original `sand_share` is 0.0817 for `beach` and 0.1281 for `reef` (minimum 0.20).
- Forward+ fixture `godot --path . --script res://tools/probe_props.gd -- props_forward_01`. On the dry grass silhouette, mean luma was 0.42569 at baseline, 0.40198 with tint reduced, and 0.41354 at custom x=1. At wetness 1.0, grass and stone went from 0.42569 to 0.38865 and from 0.51085 to 0.45356, respectively. At wetness 0.7 the pre-rebuild and first post-rebuild frames had a measured channel delta of zero.
- Dry grass migration `islet_grass_batch` versus `islet_wet_original`. Grass placement and rendered appearance matched in `hero` and `grass_detail`. Draw calls stayed at 74 and 57, and primitives at 383098 and 303851. The visual round is pending because the original and migrated shots miss the same full-frame targets.
- Dry sand migration `islet_wet_dry_01` matched the original dry `beach` and `reef` appearance, including the height-based shore band. Wet candidate `islet_wet_01` at `sand_darkening = 0.36` put `beach.luma_p50` at 0.4195 (minimum 0.42). The revised `islet_wet_02` at 0.28 (materials SHA-256 prefix `8de36d4f`) gives `beach.luma_p50` 0.4261 and `reef.luma_p50` 0.4843. The fixed beach ROI reads 0.5955 (original dry), 0.5955 (migrated dry), 0.5540 (wet). The 0.0415 drop exceeds 0.02. The wet light response makes the terrain's radial facets more visible. The reef transects pass at 0.2624 depth span and 0.2210 foam contrast. The temporary weather override was removed.
- The wet and dry sand rounds stay pending for baseline repair. The table lists the misses of the revised wet candidate and the corresponding dry controls. All three captures have an individual `roi.json` with the full measurements.

| Shot | Metric | Target | Original dry | Migrated dry | Wet |
|---|---|---|---:|---:|---:|
| beach | saturation_mean | 0.30–0.45 | 0.5291 | 0.5291 | 0.4972 |
| beach | shadow_hue_deg | 190–260 | 135.75 | 135.75 | 133.34 |
| beach | edge_density | 0.04–0.10 | 0.02449 | 0.02449 | 0.02407 |
| beach | green_share | 0.20–0.40 | 0.1317 | 0.1317 | 0.1323 |
| beach | sand_share | 0.20–0.45 | 0.0817 | 0.0817 | 0.1479 |
| reef | saturation_mean | 0.30–0.45 | 0.4581 | 0.4581 | 0.4532 |
| reef | shadow_hue_deg | 190–260 | 186.48 | 186.48 | 186.45 |
| reef | edge_density | 0.04–0.10 | 0.00761 | 0.00761 | 0.00749 |
| reef | green_share | 0.20–0.40 | 0.1066 | 0.1066 | 0.1066 |
| reef | sand_share | 0.20–0.45 | 0.1281 | 0.1281 | 0.1297 |

The Forward+ fixture above isolates material and instance responses. The paired whole-beach comparison in 2.3 remains pending.

The full headless suite passed 19/19 on the final parameters. The ROI and round-tool checks passed. Both OpenSpec changes validated in strict mode and doc drift reported none.
