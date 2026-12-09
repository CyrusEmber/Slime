# Step 3 — Grass Field

> Prerequisite: step 2 passes (terrain, blend, collision).
> Goal: dense meadow grass on the terrace, thinning into the sand, readable at
> thumbnail size, under budget.

---

## 1. Files

```
scripts/gen/vegetation.gd          # grass + flower MultiMesh (flowers are step 4)
assets/shaders/grass.gdshader
scripts/gen/gen_scene.gd           # call site (modify)
```

## 2. Blade mesh

One reusable blade = 2 crossed quads, 8 verts, 4 tris.

```
plane size: 0.10 x blade_len_m (default 0.30)
second plane: same, rotated 90 deg around Y
pivot at the base (bottom edge at y = 0), so instance scaling grows upward
```

Do not taper the quad in geometry. Taper in the shader with `UV.x` so the mesh stays
8 verts. A tapered quad plus an alpha scissor edge gives the blade silhouette.

## 3. Scatter

```
field = TerrainField (same instance used by the terrain, not a copy)
budget = perf.grass_budget            (default 20000)
area   = X in [-20, 20], Z in [-20, 20]

jittered grid:
  cell = sqrt(grass_area / budget) * 1.35
  for each cell:
    p = cell center + random offset within cell * 0.9
    if field.grass_mask_at(p.x, p.z) < randf(): continue
    y = field.height_at(p.x, p.z)
    transform = yaw(random 0..TAU) * scale(1, 0.82..1.18, 1) + position(p.x, y, p.z)
```

- `scatter_in_sand` (default 40): separately place N blades where
  `0.0 < grass_mask < 0.25`, height scale 0.6–0.9. These are the strays that kill
  the "mowed lawn" read.
- Instance color: `Color(randf_range(0.85, 1.15), randf_range(0.92, 1.08), randf_range(0.85, 1.10))`
  multiplied against the palette in the shader. Needs `multimesh.use_colors = true`.
- Reject any instance whose `height_at` lands on the steep part of the slope
  (`0 < t < run * 0.5`) — grass on a near-vertical face looks like hair.

## 4. Shader

```glsl
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;

uniform vec3 base_color : source_color = vec3(0.36, 0.56, 0.16);
uniform vec3 tip_color  : source_color = vec3(0.58, 0.79, 0.25);
uniform float sss_amount = 0.35;
uniform vec2 wind_dir = vec2(1.0, 0.35);
uniform float wind_strength = 0.06;
uniform sampler2D noise_tex : repeat_enable;
uniform float alpha_feather = 0.12;
```

Rules:

- **Alpha**: compute a blade width from `UV.x` and discard with
  `ALPHA_SCISSOR_THRESHOLD = 0.5`. Feather the cutoff with
  `ALPHA = smoothstep(0.5 - alpha_feather, 0.5 + alpha_feather, width)`.
  Never use `render_mode blend_mix` here — 20k alpha-blended quads destroy sorting
  and halve the fill rate win of the depth prepass.
- **Premultiplied color**: multiply `ALBEDO` by `ALPHA` at the end if you keep any
  blended mode. In scissor mode it is not needed, but the white-fringe check still
  applies — a bright `ALBEDO` at the cutoff reads as a white edge.
- **Tip gradient**: `ALBEDO = mix(base_color, tip_color, UV.y) * INSTANCE_CUSTOM.rgb`.
- **Wind**: displace `VERTEX.xz` before the model transform:
  `float w = sin(TIME * 1.6 + wpos.x * 0.8 + wpos.z * 0.6) * wind_strength * UV.y;`
  Scale by `UV.y` so roots stay put. Add a second octave at 0.37 frequency for the
  "not a metronome" look.
- **Backlight**: `BACKLIGHT = tip_color * sss_amount * max(dot(NORMAL, -VIEW), 0.0);`
  Godot multiplies this by incoming light, so keep `sss_amount` at 0.25–0.45.
  Above 0.5 the meadow glows at midday.

## 5. Budget and LOD

| Knob | Default | Rule |
| --- | --- | --- |
| `perf.grass_budget` | 20000 | Cut first when frame time > 16 ms |
| `perf.lod_m` | 25 | Beyond this, hide grass; the terrain shader darkens to a grass tint |
| `perf.update_frames` | 3 | Roll instance updates across frames |

Because instances are static, there is no per-frame update cost. Use
`MultiMesh.set_visible_instance_count()` for the LOD switch instead of rebuilding:
sort instances by distance once at build time, then shrink the visible count with
camera distance. Rebuilding a 20k MultiMesh costs more than the draw.

## 6. Acceptance

| Check | Method | Threshold |
| --- | --- | --- |
| Coverage | Metric `grass_coverage` | 55–70% |
| No mowed edge | Visual at the sand boundary | Strays visible, boundary ragged |
| No white fringe | 200% zoom on blade edges | `white_edge_ratio` < 0.5% |
| Wind reads | 2 s capture | Motion visible, tips only |
| Density holds at distance | Thumbnail 64 px | Meadow still reads green, not speckled |
| Frame cost | Frame time with grass on/off | Under 8 ms |

## 7. Common failures

| Symptom | Cause |
| --- | --- |
| Grass looks like a solid block | Blades too wide, density too high, no color variance |
| Flickering at distance | Alpha blend instead of scissor, or no depth prepass |
| Grass floats at the terrace lip | Instance Y taken from `height_at` without the slope rejection |
| Everything glows | `sss_amount` over 0.5, or `BACKLIGHT` not scaled by light |
| Uniform lawn | Grid without the 0.9-cell jitter, or instance color disabled |
