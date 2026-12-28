# Proposal — withdrawn 2026-12-26

The valley and mainland generators supersede this proposal. These historical tasks and scenarios were never accepted as a package. See the [remaining design questions](../../../../docs/design/world/pcg.md#地形与分布待验证).

## Why

The current terrain is a single hand-tuned ring profile (`scripts/environment/islet_graybox.gd`, `RINGS`, 96 segments). It produces exactly one landform: a small island. Every non-island shape — valley, ridge, plateau, river bank — requires editing the ring table by hand, and the ring table has no representation for erosion, drainage or terraces.

The current islet uses coordinate tables for grass patches, stones and flowers. Terrain-aware placement lets the same scatter rules regenerate on different landforms.

## What Changes

- Add a height-field operator chain: FBM with ridged mix, domain warp, terracing, droplet erosion, thermal erosion, flow accumulation, spline carve, derived fields (slope, curvature, distance to water), biome classification.
- Add a faceted mesh builder over a height field: one normal per triangle, vertex colour from height bands and slope, fixed hue-group count.
- Add a layout layer: deterministic Voronoi zones with roles, rectangular stamps packed inside their zones, and an exclusion matrix between roles. A stamp owns scatter rule ids and produces its contents by rule, never from a stored transform list.
- Add a density-driven scatterer that multiplies density terms, prunes by spacing and generates optional collision.
- Add a terrain preset under the existing PCG entry that hands surviving placements to the prop batch builder and uses shared materials from [`procedural-props-materials`](../../procedural-props-materials/proposal.md).
- Add a PCG capture set for the terrain preset with its own camera presets and baseline.

## Capabilities

### New Capabilities

- `terrain-fields`: deterministic height-field composition and the derived fields every other module samples.
- `scatter`: zone and stamp layout, plus density-map placement of instanced meshes on a sampled surface.

### Modified Capabilities

- `verification-tools` gains separate islet and PCG capture sets with the same evidence workflow.

## Impact

- `data/pcg.json` (new): terrain operator parameters, layout zones and stamps, exclusion matrix, biome bands, scatter rules.
- `scripts/pcg/` (new): `height_field.gd`, `terrain_ops.gd`, `terrain_gen.gd`, `layout.gd`, `scatter.gd`.
- `scripts/gen/pcg_islet.gd` (new): scene orchestrator, matching the `islet.gd` shape.
- `scenes/pcg_test.tscn` (existing) selects the new generator through a JSON preset. Keep the two generated entries.
- `tools/shoot.gd`, `tools/round.py` and `tools/measure_islet.py`: shared `--set` option with islet as the default.
- `data/render.json`: one extra shot list for the terrain preset.
- `docs/modules/pcg.md` (new) records the PCG owner files.
- Tests: `tests/test_terrain_fields.gd`, `tests/test_scatter.gd`.
