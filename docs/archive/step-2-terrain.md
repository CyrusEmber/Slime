# Step 2 — Terrain Field + Blend Shader

> Prerequisite: step 1 runs (meadow.tscn opens, camera and light exist).
> Goal: a raised grass terrace, a slope, a beach, and a water line, with a soft
> sand/soil transition and no visible seam.

---

## 1. Files

```
scripts/gen/terrain_field.gd          # height math + mesh + collision
assets/shaders/terrain_blend.gdshader # sand/soil blend
scripts/gen/gen_scene.gd              # call site (modify)
```

Flat helpers, no base classes, no signals.

---

## 2. TerrainField API

```gdscript
class_name TerrainField
extends RefCounted

var cfg: Dictionary          # terrain + terrace blocks from scene_gen.json
var _n_edge: FastNoiseLite   # boundary wobble, freq 0.12
var _n_ground: FastNoiseLite # surface undulation, freq 0.30

func setup(config: Dictionary, seed_value: int) -> void
func edge_z(x: float) -> float        # terrace boundary curve in Z
func height_at(x: float, z: float) -> float
func grass_mask_at(x: float, z: float) -> float   # 1.0 grass, 0.0 sand
func build() -> Node3D                # MeshInstance3D + StaticBody3D
```

### Height function (this is the whole design)

```
grass_top = terrace.grass_top_m                 # default 1.10
run       = grass_top / tan(radians(terrace.edge_slope_deg))   # 38 deg -> 1.41 m
ez        = base_edge_z + 1.5 * _n_edge.get_noise_1d(x)        # base_edge_z = 1.5
t         = z - ez(x)

t <= 0            -> h = grass_top + 0.12 * _n_ground(x, z) * 0.5 + tiny undulation
0 < t < run       -> h = lerp(grass_top, 0.0, smoothstep(0, 1, t / run))
t >= run          -> h = -0.02 * (t - run) - 0.04 * _n_ground(x, z)
                     clamped to >= -0.9
```

Rules:

- `edge_slope_deg` must stay in 32–42. Below 30 the terrace reads as a gentle hill, not a bank.
- The boundary wobble amplitude (1.5 m) is what makes it look hand-shaped. Do not lower it below 0.8.
- Grass top gets a slow undulation only. No per-vertex noise, or the terrace edge turns into a fringe.

### Grass mask

```
m = 1.0                       when t < -0.2
m = smoothstep(run * 0.15, run * 0.35, t) inverted ...  -> 1 at t = -0.2, 0 at t = run * 0.35
m *= clamp(0.85 + 0.3 * _n_ground.get_noise_2d(x * 4, z * 4), 0, 1)   # speckle the edge
```

The mask is only used for scattering and for the shader blend. It must reach 0
before the slope bottom, otherwise grass grows out of vertical stone.

---

## 3. Mesh build

```
grid: 160 x 160 cells over 40 x 40 m      (0.25 m cells, 51k tris)
arrays: PRIMITIVE_TRIANGLES, positions + normals + vertex COLOR
COLOR.r = grass_mask_at(x, z)             (mask baked per vertex)
```

- Bake normals from the height function (finite difference), not from `SurfaceTool.generate_normals()`. Generated normals on a stepped surface produce a hard line at the terrace lip.
- Collision: `HeightMapShape3D` with `map_width = 161`, `map_depth = 161`,
  `map_data[z * 161 + x] = height_at(...)`. Do not use a trimesh collider; 51k tris is
  a wasted cost when a heightmap does the same job.
- Water: `PlaneMesh` 40 x 20 at `y = -0.35`, transparent material, `z >= ez + run` only.

## 4. Blend shader

```glsl
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 soil_color : source_color = vec3(0.31, 0.48, 0.14);
uniform vec3 sand_color : source_color = vec3(0.91, 0.85, 0.66);
uniform vec3 sand_wet_color : source_color = vec3(0.79, 0.72, 0.54);
uniform sampler2D noise_tex : repeat_enable;
uniform float blend_scale = 0.22;   // world units per noise tile
uniform float wet_z = 9.0;          // world z where sand becomes wet
```

Rules:

- Mask = `COLOR.r` (from vertex color) **times** a world-space noise sample.
  Vertex-only mask shows the 0.25 m grid; noise-only mask ignores the designed edge.
  Both, multiplied, gives an organic boundary that tracks the design.
- World-space sampling: `vec2 wuv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * blend_scale;`
  Never use `UV`, the mesh has none worth trusting.
- Wet sand: `wet = smoothstep(wet_z, wet_z + 2.5, world_z)` darkens and lowers roughness.
- Normal detail: perturb `NORMAL` with two `texture(noise_tex, wuv * k)` gradient taps
  at different frequencies (0.5 and 3.0 of `blend_scale`). No normal map asset.

---

## 5. Acceptance

| Check | Method | Threshold |
| --- | --- | --- |
| Terrace reads as a step | Screenshot side view | Bank visible, not a hill |
| No seam | Zoom 200% on the boundary | No hard line, no z-fighting |
| No grid artifacts | Zoom on flat sand | No 0.25 m squares |
| Grass does not grow on stone | Visual | Mask reaches 0 above the slope bottom |
| Collision matches visual | Walk the slime up the slope | No sinking, no floating |
| GPU cost | Frame time | Terrain mesh under 2 ms |

Reproduce:

```
E:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe --path . --resolution 1280x720 scenes/meadow.tscn
```

---

## 6. Common failures

| Symptom | Cause |
| --- | --- |
| Terrace lip has a bright/dark line | Normals generated from geometry instead of the height function |
| Sand looks tiled | Noise sampled in UV, or `blend_scale` too high |
| Boundary is a clean arc | Vertex mask used alone, noise multiplier missing |
| Whole slope is grass | Mask threshold placed past the slope bottom |
| Slime falls through | HeightMapShape3D scale not applied to the collider node |
