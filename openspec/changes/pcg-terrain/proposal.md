# Proposal

## Why

The current terrain is a single hand-tuned ring profile (`scripts/environment/islet_graybox.gd`, `RINGS`, 96 segments). It produces exactly one landform: a small island. Every non-island shape — valley, ridge, plateau, river bank — requires editing the ring table by hand, and the ring table has no representation for erosion, drainage or terraces.

Two more gaps block reuse:

- Surface response is fused into each shader. `islet_sand.gdshader` decides wetness from height alone (`fragment()`, `1.0 - smoothstep(0.03, 0.17, y)`), and there is no shared control that could make terrain, grass and rocks respond to one weather state.
- Props are coordinate tables. `data/environment.json` carries `grass_patches`, `land_stones_xz` and `flower_groups_xz` as literal positions, so nothing can be regenerated for a new landform without retyping them.

## What Changes

- Add a height-field operator chain: FBM with ridged mix, domain warp, terracing, droplet erosion, thermal erosion, flow accumulation, spline carve, derived fields (slope, curvature, distance to water), biome classification.
- Add a faceted mesh builder over a height field: one normal per triangle, vertex colour from height bands and slope, fixed hue-group count.
- Add a material library plus a state bus: one material instance per id, one state dictionary (wetness, rain) that drives every registered material's response curve.
- Add a layout layer: deterministic Voronoi zones with roles, rectangular stamps packed inside their zones, and an exclusion matrix between roles. A stamp owns scatter rule ids and produces its contents by rule, never from a stored transform list.
- Add a density-driven scatterer: density terms multiply per point, then self-prune by minimum spacing, then batch into `MultiMeshInstance3D` with optional collision.
- Add a second scene built from these modules. Give the existing islet sand shader an optional wetness input that preserves its dry default.
- Add a PCG capture set for the new scene with its own camera presets and baseline.

## Capabilities

### New Capabilities

- `terrain-fields`: deterministic height-field composition and the derived fields every other module samples.
- `terrain-material`: shared material identity and state-driven surface response.
- `scatter`: zone and stamp layout, plus density-map placement of instanced meshes on a sampled surface.

### Modified Capabilities

- `verification-tools` gains separate islet and PCG capture sets with the same evidence workflow.

## Impact

- `data/pcg.json` (new): terrain operator parameters, layout zones and stamps, exclusion matrix, biome bands, scatter rules.
- `data/materials.json` (new): material ids, shader paths, response curves.
- `data/environment.json`, `scripts/environment/islet_graybox.gd` and `assets/shaders/environment/islet_sand.gdshader`: optional `wetness` input. The existing height term stays as a floor.
- `scripts/pcg/` (new): `height_field.gd`, `terrain_ops.gd`, `terrain_gen.gd`, `layout.gd`, `scatter.gd`, `mesh_batch.gd`.
- `scripts/materials/` (new): `material_library.gd`, `state_bus.gd`.
- `scripts/gen/pcg_islet.gd` (new): scene orchestrator, matching the `islet.gd` shape.
- `scenes/pcg_islet.tscn` (new): script-only scene, no hand-placed nodes.
- `tools/shoot.gd`, `tools/round.py` and `tools/measure_islet.py`: shared `--set` option with islet as the default.
- `data/render.json`: one extra shot list for the new scene.
- `docs/modules/pcg.md` and `docs/modules/materials.md` (new), registered in `owner_files`.
- Tests: `tests/test_terrain_fields.gd`, `tests/test_material_bus.gd`, `tests/test_scatter.gd`.
