---
owner_files:
  - data/materials.json
  - project.godot
  - scripts/materials/material_library.gd
  - scripts/materials/wetness_state.gd
  - assets/shaders/noise_2d.gdshaderinc
  - tests/test_material_wetness.gd
---

# Environment materials

## 1. One-line role

Own scene-local shader material instances and the world wetness read by responsive shaders.

## 2. Entry and interface

- `scripts/materials/material_library.gd` loads `data/materials.json` and resolves a shared ShaderMaterial by id.
- The playable island loads its sand and grass entries. PCG inspection loads sand plus the shared beach stone, bark, frond, sedge and shell materials. The island generator binds the linear relief atlas to `beach_stone` and a repeating grain map to `beach_bark`. The bark shader reads grain strength from vertex alpha. Fronds and sedge share the folded leaf shader with separate wetness settings. The detailed PCG beach supplies the sand shader with a local contact mask and its world bounds. The full-library test validates every entry.
- `scripts/materials/wetness_state.gd` publishes `world_wetness`, declared in `project.godot`. The islet applies its optional setting at scene entry.

## 3. Invariants

- Configured constants refer to declared float uniforms. Each material id resolves to one instance per scene library.
- Shared 2D value noise keeps two hash scales. Island sky and sand use `ISLET_HASH_SCALE`. Alpine sky, beach stone and post-processing use `DETAIL_HASH_SCALE`. Switching scales changes the pattern.
- CPU wetness persists across scene rebuilds. A finite input is clamped and counted when out of range. Non-finite input is counted and leaves the value intact.
- Responsive shaders use the same global wetness on their next draw. Local sand geometry and reflection uniforms belong to the islet. The rain preset and water drop rate have separate inputs.

## 4. Tunables

| Key | Units | Affected output |
|---|---|---|
| Optional `weather.wetness` in `data/environment.json` | 0–1 | Scene-start surface wetness |
| `roughness_dry`, `roughness_wet` | 0–1 | Prop roughness |
| `albedo_scale_dry`, `albedo_scale_wet` | 0–1 | Prop albedo luminance |
| `sand_darkening` | 0–1 | Exposed sand ROI luma |

## 5. How to verify

`python tests/run.py material_wetness`

## 6. Known traps

- Shader parameter readback can return a value written under an undeclared name.
- Original dry scenes can already miss full-frame thresholds. Record those misses alongside the dry migration and wet ROI evidence.
