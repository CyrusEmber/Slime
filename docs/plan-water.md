# Water — Implementation Plan

> Scope: replace the single-layer alpha water plane with a tunable, physically-motivated water
> body: depth-graded absorption, view-dependent reflection, underwater rendering, buoyancy for the
> slime and a driftwood prop, and interaction ripples (entry splash, wakes, rain).
> Non-goals: FFT ocean, flow maps, underwater vegetation, creatures.

Executable spec. Every section that changes code names the file, the function, and the acceptance
check. Facts marked **[verified]** are backed by a source listed in §11. Facts marked **[probe]**
must be measured before relying on them.

---

## 1. Current state

| Fact | Location |
|---|---|
| Water is a 64×64 m `PlaneMesh`, 63 subdivisions, placed at `Vector3.ZERO` | `scripts/env/islet_graybox.gd:125-143` |
| Water level is **y = 0.0**. Bed heights are negative. Depth = `-height` | `assets/shaders/env/islet_water.gdshader:42` |
| Depth comes from a **baked 512×512 R32F height texture** built at scene build time | `scripts/env/islet_graybox.gd:130-135` |
| Shader is opaque-ish (`ALPHA = 1.0`, `blend_mix`), `cull_back`, `fog_disabled` | `islet_water.gdshader:3,83` |
| Refraction already uses `hint_screen_texture` with a depth-scaled offset | `islet_water.gdshader:54-56` |
| Three-step depth palette + per-channel `absorption` vec3 already exist | `islet_water.gdshader:9-14,62-65` |
| Caustic webbing is analytic (two crossing sine sets), not a texture | `islet_water.gdshader:31-37` |
| Foam = shoreline lip + eroded second arc + weak crest | `islet_water.gdshader:67-77` |
| Animation is `TIME`-driven, freeze mode pins `t = 1.75` | `islet_water.gdshader:41,48` |
| Slime is a `SoftBody3D`; per-point world transforms already sampled every physics frame | `scripts/slime_controller.gd:154-170` |
| Slime is reset when its centre drops below y = -5 | `scripts/gen/islet.gd:51` |
| Camera obstacle ray only tests the slime's `collision_mask`; water has no collider | `scripts/camera_follow.gd:85-92` |
| Environment: sky reflection source, no SSR, filmic tonemap, glow, depth fog 12–90 m | `scripts/render/islet_sunset.gd:22-39` |
| Review camera is fixed: 50° pitch, 9 m, 28° FOV, 10 named shots | `data/render.json:19-36` |
| Reef transect is calibrated: rows 24–294 = water, 297–321 = foam | `tools/measure_islet.py:56-68` |

Consequence: this is **extension, not rewrite**. Keep `bed_height`, the palette and the foam code;
add view-dependent terms around them.

---

## 2. Coordinate and unit contract

| Symbol | Meaning | Value |
|---|---|---|
| `water.level` | Water surface height (world Y) | `0.0` |
| `h` | Vertical water depth at a point = `level - bed_height` | ≥ 0 |
| `L` | Path length the view ray travels through water | ≥ 0 |
| `clarity_m` | Metres for 90% extinction of red light | 0.6–25 |
| `k` | Absorption coefficient vector, per metre | `vec3(1.0,0.62,0.50) * 2.3 / clarity_m` |
| `t` | Wave phase in seconds | injected, never `TIME` |

All lengths in metres, all angles in degrees in JSON and radians in code.

---

## 3. Data contract

Add one block to `data/env.json`. Nothing else in that file changes.

```json
"water": {
  "level": 0.0,
  "clarity_m": 6.0,
  "scatter": 0.55,
  "tint": "#1f6f6a",
  "deep_tint": "#0b2f4a",
  "absorption_ratio": [1.0, 0.62, 0.50],
  "refraction_m": 0.012,
  "reflection_strength": 1.0,
  "planar_min_fresnel": 0.10,
  "foam_width_m": 0.05,
  "foam_strength": 1.0,
  "caustic_strength": 0.55,
  "wave_amp_scale": 1.0,
  "wave_set": [
    { "dir_deg": 18.0, "len_m": 7.0, "amp_m": 0.030, "steep": 0.7 },
    { "dir_deg": -42.0, "len_m": 3.4, "amp_m": 0.016, "steep": 0.5 },
    { "dir_deg": 74.0, "len_m": 1.9, "amp_m": 0.008, "steep": 0.4 }
  ],
  "density": 0.62,
  "buoyancy_gain": 1.0,
  "drag": 1.8,
  "pressure": 0.15,
  "ripple": {
    "enabled": true,
    "extent_m": 16.0,
    "resolution": 256,
    "speed": 1.35,
    "damping": 0.985,
    "max_sources": 16
  },
  "rain": { "intensity": 0.0, "streak_speed": 1.0 }
}
```

Rules:
- `clarity_m` is the only knob that moves water from dirty to clean. Do not add per-channel
  colours for absorption; derive them from `absorption_ratio / clarity_m`.
- `scatter = 0` → pure absorbing glass. `scatter = 1` → opaque suspended murk.
- `density` is the slime's density relative to water. `1.0` floats level with the surface,
  `> 1.0` sinks.

---

## 4. Module: `scripts/env/water_waves.gd` (new)

Single source of truth shared by GPU uniforms and CPU physics. GPU mirrors the same formulas in
`assets/shaders/env/water_common.gdshaderinc`; the two files must stay byte-comparable in structure.

```gdscript
class_name WaterWaves

# Sum of Gerstner waves. p is world XZ, t is phase seconds.
static func offset(cfg: Dictionary, p: Vector2, t: float) -> Vector3

# Analytic surface normal in world space (unit, +Y biased).
static func normal(cfg: Dictionary, p: Vector2, t: float) -> Vector3

# Height at a world XZ after undoing the horizontal displacement.
# Gerstner moves points sideways, so the visible surface above xz is not the
# wave evaluated at xz. Two fixed-point iterations are enough.
static func surface_y(cfg: Dictionary, xz: Vector2, t: float) -> float

static func water_level(cfg: Dictionary) -> float   # cfg.level

# Triangle-area weights for a mesh, normalised so sum(weights) == total area.
static func vertex_areas(mesh: Mesh) -> PackedFloat32Array

# Unit normals per vertex for a mesh surface 0.
static func vertex_normals(mesh: Mesh) -> PackedVector3Array
```

Gerstner, per wave `i`:

```
dir   = Vector2(cos(rad(dir_deg)), sin(rad(dir_deg)))
k     = TAU / len_m
c     = sqrt(9.81 / k)
f     = k * (dir.dot(p) - c * t)
a     = amp_m * steep / k
dx    += dir.x * a * cos(f)
dz    += dir.y * a * cos(f)
dy    += amp_m * sin(f)
```

`surface_y` iteration:

```
p = xz
repeat 2: p = xz - offset(cfg, p, t).xz
return offset(cfg, p, t).y
```

Acceptance: a GDScript test prints `wave_sum=<float>` and a shader probe of the same `(p,t)` differs
by < 1e-3. Add `tests/test_water_waves.gd`:
- three waves at `t=0`, `t=0.37`, `t=11.5`
- `surface_y` at the origin and at a point 5 m east
- `vertex_areas` sums to the mesh surface area reported by `Mesh.get_aabb` volume sanity (loose bound)

---

## 5. Module: `islet_water.gdshader`

### 5.1 Render mode

```glsl
render_mode blend_mix, cull_disabled, depth_draw_always, fog_disabled;
```

`cull_disabled` + `FRONT_FACING` gives the underside of the surface **[verified]**. Transparent
materials with `cull_disabled` need `depth_draw_always` to avoid front/back sorting artefacts
**[verified]**.

### 5.2 New uniforms

```glsl
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;
uniform sampler2D height_field : filter_linear, repeat_disable;   // ripple sim

uniform float water_level = 0.0;
uniform float water_phase = 1.75;         // replaces TIME
uniform float clarity_m = 6.0;
uniform vec3  absorption_ratio = vec3(1.0, 0.62, 0.50);
uniform float scatter = 0.55;
uniform vec4  tint : source_color = vec4(0.12, 0.44, 0.42, 1.0);
uniform vec4  deep_tint : source_color = vec4(0.043, 0.18, 0.29, 1.0);
uniform vec4  sky_reflection : source_color = vec4(0.62, 0.70, 0.72, 1.0);
uniform float reflection_strength = 1.0;
uniform float refraction_m = 0.012;
uniform float foam_width_m = 0.05;
uniform float caustic_strength = 0.55;
uniform bool  planar_enabled = false;
uniform bool  ripple_enabled = false;
uniform vec4  ripple_rect = vec4(-8.0, -8.0, 16.0, 16.0); // xz origin + extent
uniform vec3  wave_a = vec3(0.0);  // dir.x, dir.y, k
uniform vec3  wave_a2 = vec3(0.0); // amp*steep/k, amp, phase offset
// …repeat per wave (3 sets)
```

Three waves expanded into scalar uniforms keeps the shader readable and avoids arrays of structs.
`wave_set` length is fixed at 3; document that adding a fourth requires editing both files.

### 5.3 View-space reconstruction

```glsl
vec3 position_from_depth(vec2 uv, float d) {
    // Godot 4 Forward+ depth is already in [0,1] NDC-z; do NOT remap to [-1,1].
    vec4 view = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, d, 1.0);
    return view.xyz / view.w;
}
```

**[verified]** the `INV_PROJECTION_MATRIX` + perspective-divide form is the documented approach.
Read the depth with `textureLod(depth_tex, uv, 0.0)` — mip sampling corrupts depth **[verified]**.

Both `VERTEX` (fragment) and the reconstructed position are in **view space**. Compute the water
column length in view space:

```glsl
float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
vec3 scene_v  = position_from_depth(SCREEN_UV, scene_d);
float L = max(0.0, length(scene_v - VERTEX));
```

`VERTEX` is the fragment position in view space **[verified]**. This is the correction to the
earlier draft that mixed world and view space.

### 5.4 Absorption, scattering, Fresnel

```glsl
vec3  k    = absorption_ratio * (2.3 / clarity_m);
vec3  T    = exp(-k * L);
vec3  body = mix(tint.rgb, deep_tint.rgb, clamp(L / (2.0 * clarity_m), 0.0, 1.0));
vec3  col  = texture(screen_tex, refracted_uv).rgb * T
           + body * (1.0 - T) * scatter;

float F = 0.02 + 0.98 * pow(1.0 - clamp(dot(N, -normalize(VERTEX)), 0.0, 1.0), 5.0);
```

- The `screen_tex` sample replaces the old bed-only tint. Keep the existing refracted UV offset
  (`0.010 / (1 + 5h)`) — depth-scaled so shallow water distorts more.
- `F` is physical: F0 = 0.02 for water. At 50° pitch the frame centre sees ≈40° to the normal, so
  F ≈ 0.02; only when the camera is lowered does F climb **[derived]**.
- Final:
  ```glsl
  vec3 refl = reflection_color(SCREEN_UV, N, F);
  color = mix(col, refl, F * reflection_strength);
  ```

### 5.5 Reflection source, three tiers

```glsl
vec3 reflection_color(vec2 uv, vec3 n, float f) {
    if (planar_enabled) {
        vec2 ruv = vec2(1.0 - uv.x, uv.y) + n.xz * 0.02 * refraction_m / 0.012;
        return texture(reflect_tex, ruv).rgb;
    }
    vec3 ssr = screen_space_reflect(uv, n);
    if (any(isnan(ssr))) return sky_reflection.rgb;
    return mix(sky_reflection.rgb, ssr, 0.85);
}
```

`screen_space_reflect`: 12 steps, view-space ray from `VERTEX` along `reflect(N, V)`, step 0.25 m,
compare the sampled depth against the ray depth at each step, accept when the ray passes behind the
scene. Return `vec3(NAN)` on miss so the caller falls back to sky.

Custom SSR is required because **built-in SSR only reflects opaque geometry and does not apply to
shaders that read `hint_screen_texture` or `hint_depth_texture`** **[verified]**. The water surface
reads both, so the engine's SSR never covers it.

### 5.6 Underside (`FRONT_FACING == false`)

```glsl
if (!FRONT_FACING) {
    vec3 n = -normalize((VIEW_MATRIX * vec4(surface_normal, 0.0)).xyz);
    float cos_theta = clamp(dot(n, normalize(VERTEX)), 0.0, 1.0);
    if (cos_theta < 0.663) {          // cos(48.6°), water -> air total internal reflection
        ALBEDO = deep_tint.rgb;        // mirror of the water body
        SPECULAR = 0.0;
        ROUGHNESS = 0.05;
    } else {
        ALBEDO = sky_reflection.rgb;   // Snell's window
        SPECULAR = 0.0;
    }
    NORMAL = n;
    ALPHA = 1.0;
    return;
}
```

48.6° = `asin(1/1.333)`. The window edge is hard; soften with `smoothstep(0.640, 0.690, cos_theta)`
to avoid aliasing, and keep the edge slightly noisy using `sea_xz`.

### 5.7 Waves and ripples

- Replace `TIME` with `water_phase`.
- Vertex displacement: sum of Gerstner from `wave_*` uniforms, **damped by depth**:
  `amp *= smoothstep(0.05, 0.45, h)` — keep the existing shoreline damping. Without it the waterline
  drifts and the foam band and wet sand stop agreeing.
- Ripple contribution: sample `height_field` at `(sea_xz - ripple_rect.xy) / ripple_rect.zw`, add
  `0.15 * h_ripple` to the displacement and derive the tiny normal from `dFdx/dFdy` of the height
  sample.
- Amplitude ceiling: total still-water displacement must stay ≤ 0.06 m. Anything larger breaks the
  diorama scale and the flat silhouette the style contract asks for.

### 5.8 Foam, caustics

- Keep the existing lip + arc geometry. Change the threshold from a hard depth constant to
  `foam_width_m` scaled: `lip = 1.0 - smoothstep(0.0, foam_width_m * (1.0 + 0.3*shore_noise), h)`.
- Add **contact foam** from `L` rather than `h`: `1 - smoothstep(0.02, 0.10, L)` draws a white
  collar at any submerged geometry, not only the shore. Use `min(lip, contact)` so rock bases and
  the shoreline share one code path.
- Caustics stay analytic; multiply by `caustic_strength` and by
  `smoothstep(0.05, 0.25, h) * (1.0 - smoothstep(0.4, 1.2, h))` so deep water loses them.

### 5.9 Acceptance

- `reef` shot: `water_depth_span` stays ≥ 0.10, `foam_contrast` ≥ 0.13 (current 0.29 / 0.135).
- Two captures, `clarity_m = 2.0` and `clarity_m = 14.0`, must differ by > 0.05 absolute in mean
  luma over rows 24–294 of the reef transect.
- Underside: a debug capture with the camera placed at `y = -0.4` shows a sky disc and a dark ring.

---

## 6. Module: `scripts/env/water_reflection.gd` (new)

On-demand planar reflection.

```gdscript
extends Node
class_name WaterReflection

func setup(parent: Node3D, main_camera: Camera3D, settings: Dictionary) -> void
func set_enabled(on: bool) -> void        # toggles SubViewport.update_mode
func update(camera: Camera3D) -> void      # mirrors the camera before the viewport draw
```

Rules:
- `SubViewport` at **half** the window size (640×360), `own_world_3d = false`,
  `render_target_update_mode = UPDATE_ALWAYS` only while enabled.
- Reflection `Camera3D` gets its own `environment` copy (glow off, fog off) and a `cull_mask` that
  excludes the grass layer, the water layer itself, and the underwater fog quad.
- Mirroring: place the camera at `(x, 2*level - y, z)`, aim at the mirrored target, then **flip the
  texture horizontally in the shader** (`uv.x = 1 - uv.x`). Do not assign a mirrored basis to
  `Camera3D` — a reflection matrix has determinant −1 and flips triangle winding **[derived]**.
- There is **no oblique near-plane clipping** on `Camera3D`; the class only exposes `set_frustum`
  and `frustum_offset` **[verified]**. Exclude geometry below `water_level` from the reflection pass
  with the shared uniform `water_clip_y`: the terrain, seabed and rock shaders `discard` when
  `world_pos.y < water_clip_y && clip_enabled`.
- Enable when `max(F)` over the visible water band exceeds `planar_min_fresnel` (default 0.10).
  Approximate `max(F)` on the CPU from the camera pitch: `F ≈ 0.02 + 0.98·(1 - sin(pitch))^5`.
  At the default 50° pitch this is ≈0.03 → off. At ≤35° it crosses 0.10 → on.
- The frame budget is measured, not assumed: record `frame_ms` from the existing `shoot.gd` metric.

`tools/shoot.gd:64-68` already reports `frame_ms`, `draw_calls` and `primitives` per shot, so the
cost of the second pass is directly comparable between a capture with `planar_enabled = false` and
one with `true`.

---

## 7. Module: underwater view

The camera does follow the slime under the surface (`camera_follow.gd` only ray-tests the slime's
collision mask, and water has no collider). So a full-screen underwater pass is mandatory.

### 7.1 File: `scripts/env/underwater_post.gd` (new)

- A `MeshInstance3D` with a `QuadMesh`, `extra_cull_margin` large, `cast_shadow = OFF`, parented to
  the camera, positioned 0.1 m in front, or a `MeshInstance3D` using a screen-space quad shader.
- Shader type **spatial** (not `canvas_item`) because it must read `hint_depth_texture`
  **[verified]**: `islet_post.gdshader` is a `canvas_item` shader and cannot read depth, so it keeps
  only the grade/vignette/dither job.

### 7.2 Absorption along the submerged segment

```glsl
// Clip the camera->surface segment to the part below water_level.
vec3 cam_v = VERTEX;                       // view-space fragment, but we need world for the plane
vec3 cam_w = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
vec3 w     = world_position_from_depth(...);  // same reconstruction as §5.3, then INV_VIEW_MATRIX
float denom = w.y - cam_w.y;
float t0 = 0.0;
if (cam_w.y >= water_level && w.y < water_level && abs(denom) > 1e-5)
    t0 = (water_level - cam_w.y) / denom;
float L_under = (w.y < water_level) ? length(w - (cam_w + (w - cam_w) * t0)) : 0.0;
```

This single function handles three cases with no branching on camera state:
camera above / camera below / camera half submerged. Put it in
`assets/shaders/env/water_common.gdshaderinc` and include it from both the water shader and this
pass, so the two never disagree.

### 7.3 Composite

```glsl
vec3 k = absorption_ratio * (2.3 / clarity_m);
vec3 T = exp(-k * L_under);
// Fog replaces what the water absorbed; the above-water part passes through.
color = mix(scene_color * T, deep_tint.rgb, 1.0 - T) ;
color = mix(color, fog_tint, 1.0 - exp(-underwater_fog_density * L_under));
```

- `underwater_fog_density` is separate from `clarity_m`: clarity is a look, fog density is an
  atmosphere. Default 0.35.
- When `L_under == 0` the pass is a no-op, so it can stay enabled at all times and costs one
  screen sample plus one depth fetch.

### 7.4 Above-water waterline split

For pixels where the camera is above water and the surface is below water, `L_under` is the segment
from the water entry point. No separate mask pass is needed — per-pixel `t0` already produces the
correct split when the camera is half submerged.

### 7.5 Acceptance

- Debug shot at `y = -0.4`, pitch 0°, looking horizontally: the water plane edge appears where the
  camera surfaces; no hard line across the seabed.
- A shot from above and a shot from below at the same XZ differ in mean saturation by > 0.08.

---

## 8. Module: slime buoyancy

### 8.1 Physics

Archimedes: `F = ρ_w g V_displaced`. A soft body changes shape, not volume, so `V_displaced` must be
recomputed from the **current** pose — a fixed sphere radius is wrong in two ways: the float height
is wrong, and a squashed slime does not displace more.

Discretise over the surface with the divergence theorem. For each vertex `i` with area weight `A_i`,
outward normal `n_i` and submerged height `h_i = max(0, level - y_i)`:

```
f_i = -ρ_w · g · A_i · h_i · n_i
```

`Σ f_i` equals the pressure integral over the wetted surface, which by the divergence theorem equals
`ρ_w g V_displaced`. No separate volume computation, and the force stays correct under arbitrary
deformation. The `-n_i` direction (not a constant up vector) also produces the lateral squeeze that
makes a squashed slime slide out of the water surface.

Weights: `A_i = (Σ areas of adjacent triangles) / 3`, computed once from
`mesh.surface_get_arrays(0)`. Normals: `surface_get_arrays(0)[Mesh.ARRAY_NORMAL]`, transformed by the
body basis at use time.

### 8.2 Code

In `scripts/slime_controller.gd`, extend `_sample_points()` (which already caches world points and
previous points, `:154-170`):

```gdscript
var _areas: PackedFloat32Array
var _normals: PackedVector3Array

func _apply_water_forces(delta: float) -> void:
    var cfg: Dictionary = WaterSettings.water        # loaded once in _ready
    if cfg.is_empty(): return
    var level := float(cfg["level"])
    var k := 9.81 * float(cfg["density"]) * float(cfg["buoyancy_gain"])
    var drag := float(cfg["drag"])
    var basis := global_basis
    for i in _points.size():
        var y := _points[i].y
        var h := level - y
        if h <= 0.0: continue
        var n := (basis * _normals[i]).normalized()
        var a := _areas[i]
        var vel := (_points[i] - _prev_points[i]) / delta
        var f := -n * (k * a * h)            # buoyancy, along -normal
        f -= vel * (drag * a * h)            # drag, per point
        apply_force(i, f)
```

Notes:
- Use `apply_force`, **not** `apply_central_impulse`. The class docs state that applying an impulse
  every frame produces a framerate-dependent force **[verified]**.
- `drag_coefficient` is "currently unused by Godot's default physics implementation" **[verified]** —
  do not rely on it.
- Set `pressure_coefficient` from `cfg["pressure"]` (default 0.15) so the body resists losing volume
  when compressed at the surface.
- Set `total_mass` from a new `mass` export and keep `target_speed` proportional to
  `pow(mass, -1/3)` so swimming does not become sluggish.

### 8.3 Float equilibrium

`V_sub / V = density`. With `density = 0.62` the slime rides with roughly 62% of its volume under
water. Document the mapping in the JSON comment block: `0.3` rides high, `1.0` floats level,
`> 1.0` sinks slowly.

### 8.4 **[probe]** before implementing

`get_point_transform` is documented as "the local translation of the point", but
`slime_controller.gd:167` treats it as world space and the follow camera works, so it is almost
certainly world space. Confirm with a one-line print (`print(i, get_point_transform(i), global_position)`)
before wiring buoyancy to it. If it turns out local, transform by `global_transform` at use time and
fix `body_center()` in the same commit.

Also **[probe]**: confirm `slime.tscn`'s material is **opaque**. If it is alpha-blended it writes no
depth, and then `L`, the contact foam and the SSR ray all fail around the slime. Switch the material
to opaque or to `depth_prepass_alpha`, not to alpha hash.

---

## 9. Module: interaction ripples

### 9.1 Split of responsibility

- **Gerstner (§4)** owns everything that floats: buoyancy, driftwood, camera-relative wave shape.
- **Ripple height field** owns sub-centimetre detail: entry splash, wakes, rain. It never feeds
  buoyancy — a 5 mm ripple does not change displacement measurably, and reading a GPU field back to
  the CPU would kill determinism and frame time.

### 9.2 Height field

- 256×256, 16 m extent, centred on the slime and snapped to whole texels so the field does not swim.
- Two `SubViewport`s, ping-pong. Each frame runs one wave-equation step at a fixed 1/60 s
  accumulated from `delta` (drop and re-accumulate, never change the step size — reproducibility).
- Step: `next = (l + r + u + d) * 0.5 - prev`, then multiply by `damping` (0.985).
- Injection: `field += gaussian(dist, r0) * amp` at a world XZ, converted to texel space.
- Output: the RGB channel stores height; the water shader samples it and derives a normal from
  `dFdx/dFdy`. Amplitude scale is set so a full-strength splash is ~4 mm on a 256-field.

Reference: the wave-equation ping-pong pattern is the standard interactive-water technique; Godot 4
supports both the `SubViewport` and the `RenderingDevice` compute variants **[verified]**.
Prefer `SubViewport` here: 256² is cheap and the compute variant costs far more setup for no visible
gain at this size.

### 9.3 Source parameters — must scale with object and impact

Every injection carries `{ x, z, radius_m, speed_mps }`:

| Quantity | Formula | Rationale |
|---|---|---|
| `r0` (ring start radius) | `0.6 * radius_m` | object footprint |
| expansion speed | `speed_mps * 0.5`, clamped to `0.2…3.0` | propagation follows impact energy |
| wavelength | `clamp(0.25 * radius_m, 0.05, 0.60)` m | dimensional analysis: larger body, longer wave |
| amplitude | `clamp(0.02 * speed_mps * pow(mass, 1/3), 0.0, 1.0)` | kinetic energy, not just speed |
| lifetime | `1.2 + 0.4 * radius_m` s | bigger body rings longer |
| ring count | `1 + clamp(amplitude * 2, 0, 2)` | strong splashes leave 2–3 concentric rings |

Emitters:
- **Slime entry**: trigger when the centre crosses `level` downward with `|v_y| > 0.8`; `radius_m` =
  slime radius, `speed_mps` = impact speed, `mass` = `total_mass`.
- **Driftwood wake**: one weak injection per 0.1 s at the body position while `speed > 0.15 m/s`.
  Accumulating rings along the path produces a V-shaped wake with no dedicated wake code.
- **Rain**: Poisson arrival, `intensity` per second over the ripple rect; each drop injects
  `radius_m = 0.05`, `speed_mps = 1.0`.

### 9.4 Acceptance

- Two splashes, one at `speed = 1.0` and one at `speed = 3.0`, produce peak field amplitudes in a
  3:1 ratio (±15%).
- A driftwood moving at 0.6 m/s leaves a visible V in the `seabed_detail` capture.
- Repeat capture with identical phase produces identical `water_ripple` debug image (byte compare).

---

## 10. Module: driftwood and rain

### 10.1 Driftwood (`scripts/env/driftwood.gd`, new)

- `RigidBody3D`, low-poly log from `IsletAssets` (new generator function `log_mesh()`), 0.7 m long,
  0.09 m radius, mass 0.4 kg, `gravity_scale = 1`.
- Buoyancy: 5 probe points along the local Z axis, each `apply_force(f, offset)` with the same
  `-n A h` rule as §8.1, using a unit-area approximation (probes stand in for surface area). This
  gives natural roll and pitch, which a single central impulse cannot.
- Drag: linear, `-velocity * drag * submerged_fraction`.
- Spawn rule: one log, generated from JSON (`props.driftwood_xz`), not placed by hand. It must not
  exist in the review captures — gate it behind `playable` so stills stay reproducible.
- Acceptance: dropped from 0.3 m above the surface it settles within 2 s, lists less than 35° from
  horizontal, and stays within 0.5 m of its spawn point over 10 s of still water.

### 10.2 Rain

- **Streaks**: add to `islet_post.gdshader` (canvas pass, no depth needed). Two layers of vertical
  UV-stretched hashed noise, speed ratio 1 : 1.7, alpha `intensity * 0.25`. Vertical, not slanted —
  the reference has near-vertical rain.
- **Mist**: `intensity * 0.12` desaturation plus a lift of the fog colour.
- **Lighting**: a `rainy` block in `data/render.json` (§3 sibling of `sunset`) lowering
  `key_energy` to 1.1, raising `fill_sky_share` to 0.85, `saturation` to 0.92, and pulling
  `white_point` to 2.0. Water palette stays in `env.json`; only light and grade move.
- **Ripples**: §9.3.
- Rain is a preset, not a toggle on the sunset rig: `islet_sunset.gd` reads
  `settings["sunset"]` (`scripts/render/islet_sunset.gd:19`); add a parallel `settings["weather"]`
  key selection.

---

## 11. Source summary

| Source | What it establishes | Used by |
|---|---|---|
| [`doc/classes/SoftBody3D.xml`](https://raw.githubusercontent.com/godotengine/godot/master/doc/classes/SoftBody3D.xml) | `apply_force(point, force)` and `apply_central_force` exist; per-frame impulses are framerate-dependent; `drag_coefficient` unused by default physics; `pressure_coefficient`; `get_point_transform` | §8 |
| [`doc/classes/Camera3D.xml`](https://raw.githubusercontent.com/godotengine/godot/master/doc/classes/Camera3D.xml) | Has `environment`, `compositor`, `cull_mask`; projection limited to `set_frustum`/`frustum_offset`; **no** custom projection setter, **no** oblique clip plane | §6 |
| [`environment_and_post_processing.rst`](https://raw.githubusercontent.com/godotengine/godot-docs/master/tutorials/3d/environment_and_post_processing.rst) | SSR "only work for reflecting opaque geometry … also applies to shaders that use `hint_screen_texture` or `hint_depth_texture`"; Half Size option exists | §5.5 |
| [Spatial shader reference](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html) | `cull_disabled`, `FRONT_FACING`, `VERTEX` is view space in fragment | §5.1, §5.3 |
| [Screen-reading shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html) | Godot 4 replaced `DEPTH_TEXTURE` with `uniform sampler2D : hint_depth_texture`; `textureLod(..., 0.0)` required | §5.3 |
| [Advanced post-processing](https://docs.godotengine.org/en/latest/tutorials/shaders/advanced_postprocessing.html) | `INV_PROJECTION_MATRIX` → perspective divide → `INV_VIEW_MATRIX` reconstruction; depth is used directly, not remapped | §5.3, §7.2 |
| [Using a SubViewport as a texture](https://docs.godotengine.org/en/stable/tutorials/shaders/using_viewport_as_texture.html) | SubViewport output usable as a shader uniform | §6 |
| [Godot 4.6 release notes](https://godotengine.org/releases/4.6/) | SSR overhaul announced; **no** statement about transparent-material support. The "4.6 fixes transparent SSR" claim is rejected. | §5.5 |
| [Proposal #7274](https://github.com/godotengine/godot-proposals/discussions/7274) | SSR not applying to transparent materials is a known, still-open limitation | §5.5 |
| [godotshaders: transparent water + SSR](https://godotshaders.com/shader/transparent-water-shader-supporting-ssr/) | Prior art for a hand-written screen-space reflection in a transparent water shader | §5.5 |

Confidence: **[verified]** = read in the engine's own XML or docs RST. **[derived]** = follows from
verified facts by formula, but not stated anywhere. Nothing in this plan relies on a blog summary.

---

## 12. Implementation order

One round per step. Each step ends with `python tests/run.py`, a pasted metric line, and
`python tools/doc_drift.py`.

| # | Label | Work | Acceptance |
|---|---|---|---|
| 0 | — | **[probe]** `get_point_transform` space, slime material opacity, physics engine, baseline `frame_ms` for `hero` / `beach` / `reef` | four facts written into §13 |
| 1 | `water_l` | §3 data block, §4 `water_waves.gd`, §5.1–5.4 shader (L, Beer, Fresnel, sky+SSR), `water_phase` uniform | two `clarity_m` captures differ > 0.05 mean luma on the reef transect; `water_depth_span` ≥ 0.10 |
| 2 | `water_under` | §5.6 underside, §5.7 waves, §7 underwater pass | debug shot at `y = -0.4` shows the window edge; no line across the seabed |
| 3 | `water_buoy` | §8 buoyancy, entry splash trigger | slime floats at ≈`density` of its volume submerged; splashes scale with impact speed |
| 4 | `water_ripple` | §9 height field, driftwood wake | 3:1 amplitude ratio test; V-shaped wake in `seabed_detail` |
| 5 | `water_props` | §10.1 driftwood | ±0.5 m drift over 10 s; list < 35° |
| 6 | `water_refl` | §6 on-demand planar reflection, `water_clip_y` discards | `frame_ms` delta recorded; reflection visible at ≤35° pitch, off at 50° |
| 7 | `water_rain` | §10.2 streaks, mist, `rainy` lighting preset | rain preset applied to `beach` and `reef`; sunset preset unchanged |

Rules that apply to every step, from `AGENTS.md`:
1. Never edit nodes in `.tscn` files; scenes come from generator scripts reading JSON.
2. Never hand-place objects to fix a frame.
3. Never change more than two parameter groups per round.
4. Never report done before metrics are printed.
5. Never pass a metric by lowering resolution or editing thresholds in check scripts.

---

## 13. Open probes and risks

| # | Risk | Mitigation |
|---|---|---|
| P1 | `get_point_transform` may be local space | print once; if local, fix `body_center()` and buoyancy in the same commit |
| P2 | Slime material may be alpha-blended | switch to opaque or `depth_prepass_alpha`; alpha hash is not acceptable |
| P3 | Project may still use GodotPhysics3D rather than Jolt | check `project.godot`; soft-body quality and `apply_force` behaviour differ |
| P4 | `shapecast`/ray on the follow camera ignores water, so the camera submerges abruptly | add a vertical offset ramp when `camera.y < level + 0.5`; keep the pass enabled as a safety net |
| P5 | Reflection pass may push `frame_ms` past the acceptable band | measure; if unacceptable, drop to quarter resolution or restrict to `planar_min_fresnel ≥ 0.2` |
| P6 | Ripple field scrolled by the slime can swim relative to the seabed | snap the rect origin to a whole multiple of the texel size |
| P7 | `wave_set` fixed at three waves in the shader | document it; a fourth wave means editing both `water_waves.gd` and the uniforms in lockstep |
| P8 | The reef transect calibration breaks if the camera moves | do not touch `data/render.json` camera keys; add new shots only |

Measured facts go here once P1–P4 are answered:
```
point_transform_space = <…>
slime_material        = <…>
physics_engine        = <…>
frame_ms hero/beach/reef = <…> / <…> / <…>
```
