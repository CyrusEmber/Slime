---
owner_files:
  - data/materials.json
  - project.godot
  - scripts/materials/material_library.gd
  - scripts/materials/wetness_state.gd
  - assets/shaders/environment/prop_rock.gdshader
  - assets/shaders/environment/prop_crown.gdshader
  - tests/test_material_wetness.gd
---

# Environment materials

## 1. One-line role

Own scene-local shader material instances and the world wetness read by responsive shaders.

## 2. Entry and interface

- `scripts/materials/material_library.gd` loads `data/materials.json` and resolves a shared ShaderMaterial by id.
- The islet loads only its sand and grass entries. The full-library test validates every entry.
- `scripts/materials/wetness_state.gd` publishes `world_wetness`, declared in `project.godot`. The islet applies its optional setting at scene entry.

## 3. Invariants

- Configured constants refer to declared float uniforms. Each material id resolves to one instance per scene library.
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
