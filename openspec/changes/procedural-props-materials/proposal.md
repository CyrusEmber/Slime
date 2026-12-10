# Procedural props and shared environment materials

## Why

The islet already generates grass, rocks and palms in code. Grass uses MultiMesh, while rocks and palm parts are created as individual nodes. PCG needs reusable Mesh variants and shared materials so it can fill new terrain without creating a Mesh and a material for every placement.

## What Changes

- Generate a small, seeded set of grass, stone and tree Mesh variants from recipes. Reuse the existing generators where possible.
- Batch instances by Mesh variant and material. Carry tint and shader inputs as instance data.
- Add a shared material library, session-wide wetness and an islet sand wetness check.
- Let `pcg-terrain` supply placements and opt-in collision. Verify the two changes together in the PCG views.

## Capabilities

### New Capabilities

- `procedural-props` defines repeatable prop variants and batched rendering.
- `environment-materials` defines shared material identity, weather response and late creation.

## Impact

- `data/props.json` defines prop recipes and the materials used by their parts.
- `data/materials.json` defines material ids, shaders and local uniform constants, including dry and wet endpoints. `data/environment.json` accepts optional `weather.wetness` for the islet.
- `scripts/gen/props.gd` adds a mesh-only palm variant builder. `scripts/environment/islet_assets.gd` adds a seed argument to the existing grass generator. `scripts/environment/prop_recipes.gd` loads recipes and reuses generated meshes.
- `scripts/environment/mesh_batch.gd` builds shared batches. `scripts/environment/islet_graybox.gd` uses it for existing grass patches and assigns the scene's sand material. `scripts/gen/islet.gd` applies the optional wetness setting at scene entry.
- `scripts/materials/material_library.gd` owns scene material lookup. `scripts/materials/wetness_state.gd` owns the session's surface wetness. `project.godot` registers the `WetnessState` autoload and declares the `world_wetness` shader global.
- `assets/shaders/environment/islet_sand.gdshader` adds wetness-driven albedo darkening. `assets/shaders/environment/islet_grass.gdshader` applies wetness endpoints and instance darkening. Add `assets/shaders/environment/prop_rock.gdshader` for PCG rock and palm trunks and `assets/shaders/environment/prop_crown.gdshader` for palm crowns.
- `tools/measure_islet.py` adds optional rectangle sampling for the wet-sand comparison.
- `tests/test_material_wetness.gd`, `tests/test_procedural_props.gd` and `tests/test_measure_islet.py` cover material configuration, wetness state, recipe validation, batch inputs and ROI measurement. `tools/probe_props.gd` captures the visible wetness and instance-data effects in Forward+.
- Module docs record ownership of the generators, batch builder, shaders and measurement tool.
- `pcg-terrain` consumes these assets through its scene generator. Terrain, zoning and scatter placement stay in that change.
