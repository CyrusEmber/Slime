---
owner_files:
  - data/props.json
  - scripts/environment/prop_recipes.gd
  - scripts/environment/mesh_batch.gd
  - tests/test_procedural_props.gd
  - tools/probe_props.gd
---

# Procedural props

## 1. One-line role

Build reusable grass, shore stone and palm variants and group prop placements into render batches.

## 2. Entry and interface

- `scripts/environment/prop_recipes.gd` loads `data/props.json` with the scene's material library. `get_parts` returns the cached meshes and material ids selected by the placement seed.
- `scripts/environment/mesh_batch.gd` groups placement dictionaries with `asset`, `seed`, `transform` and optional `tint` and `custom_data`. The caller attaches the resulting batches. The islet uses the same writer for each existing grass patch.

## 3. Invariants

- Geometry seeds depend on recipe id, recipe seed and variant index. Placement scans reuse the same variant meshes within one build.
- One batch per populated mesh part and material pair. Trunk and crown share the placement transform. Physics and collision belong to the placement caller.

## 4. Tunables

| Key | Units | Affected output |
|---|---|---|
| `seed`, `variant_count` | Integer seed and 1–16 variants | Distinct, repeatable geometry |
| `blades` | 1–64 per grass tuft | Grass density and primitives |
| Grass `INSTANCE_CUSTOM.x` | 0–1 | Up to 15% albedo scale reduction before lighting |

## 5. How to verify

`python tests/run.py procedural_props`

For rendered tint, darkening and wetness, use `godot --path . --script res://tools/probe_props.gd -- <fresh_label>`.

## 6. Known traps

- Headless MultiMesh instance getters return dummy data. Inspect prepared arrays in headless and shader effects in Forward+.
- A visible MultiMesh may submit all its instances, including those outside the camera's frustum.
