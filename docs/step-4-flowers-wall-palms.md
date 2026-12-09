# Step 4 — Flowers, Terrace Wall, Palms

> Prerequisite: step 3 passes (grass dense, budget under control).
> Goal: flower clumps that read as clumps, a stone bank under the terrace lip, two
> palms casting soft shadows on the sand.

---

## 1. Files

```
scripts/gen/vegetation.gd        # add flower functions
assets/shaders/flower.gdshader
scripts/gen/terrace_wall.gd
scripts/gen/props.gd
scripts/gen/gen_scene.gd         # call sites (modify)
```

---

## 2. Flowers

### Geometry

Same cross-quad as grass, but 0.09 x 0.14 m, pivot at the stem base, and a
procedural petal mask in the shader (no textures).

```glsl
// 5 petals, discard outside the silhouette
vec2 uv = (UV - vec2(0.5, 0.55)) * vec2(2.0, 2.0);
float a = atan(uv.y, uv.x);
float r = length(uv);
float petals = 0.42 + 0.18 * cos(a * 5.0);
if (r > petals) discard;
```

Three materials sharing one shader: cool (`#b9a6ff`), warm (`#f2d9f0`), white
(`#f7f4e8`). Three MultiMesh nodes, one per hue. Do not use instance colors to pick
the hue — mixing three hues inside one MultiMesh produces muddy averages at distance.

### Clump distribution

```
for each of flower.cluster_count clusters:
  center = random point where grass_mask_at > 0.85
  for i in cluster_flower_count:
    r = cluster_radius_m * pow(randf(), 0.6)          // bias to center
    theta = randf() * TAU
    p = center + Vector2(cos, sin) * r
    density = 1.0 - smoothstep(0.55, 1.0, r / cluster_radius_m)
    if randf() > density * flower.density_high: continue
    if _n_flower.get_noise_2d(p.x * 0.15, p.z * 0.15) < flower.density_low: continue
    place at height_at(p) with yaw jitter
```

- The `pow(randf(), 0.6)` radial bias plus the `smoothstep` falloff is what makes a
  clump look like a clump. Uniform radial sampling gives a hard disk.
- Adding the 0.15-frequency noise rejection (`density_low`) breaks the disk into
  several lobes. This is the difference between "a bush of flowers" and "a stamp".
- `hue_spread_deg` only jitters the color *within* a hue family (±28°), never across.

### Constraints

- Flowers sit inside `grass_mask >= 0.7`. Never on the slope.
- Height 0.14–0.22 m, so they clear the grass (0.30 m blades, tips bent). If flowers
  sit below the grass line they vanish at a distance.
- Cap: `cluster_count * 900` instances total. Flowers are the most expensive
  overdraw in the scene because of `discard`; keep the screen-space footprint small.

---

## 3. Terrace wall

```
scripts/gen/terrace_wall.gd
func build(field: TerrainField, cfg: Dictionary, seed_value: int) -> Node3D
```

Algorithm:

```
run = field.cfg.grass_top_m / tan(radians(field.cfg.edge_slope_deg))
x from -20 to 20 step props.terrace_wall.spacing_m:
  ez = field.edge_z(x)
  for row in range(rows):
    z = ez + run * 0.52 + inset_m + row * spacing_m * 0.30
    stagger = (row % 2) * spacing_m * 0.5
    y = field.height_at(x + stagger, z) - sink_m + size * 0.5
    box = BoxMesh(size * 1.0, size * 0.62, size * 0.82)
    rotation.y = atan2(edge tangent) + randf_range(-yaw_jitter, +yaw_jitter)
    scale *= 1.0 + randf_range(-scale_jitter, +scale_jitter)
```

Rules:

- The stone row sits at ~52% of the run, not at the lip. At the lip it looks like
  a border; mid-slope it looks like a retaining wall holding the bank up.
- Rows go **down and outward** from the terrace, so course 2 is lower in Y and
  further into the sand. Course 0 is the upper, most visible one.
- `sink_m` is what kills floating stones. With `BoxMesh` and a jittered slope, 0.12 m
  is the minimum; 0.2 is safe.
- If the contour extraction feels like overkill: since `height_at` is analytic, the
  "contour" is just `edge_z(x)`. Do not build an iso-contour extractor.
- One `MultiMeshInstance3D` is not usable here (per-stone mesh size varies at
  compile time), so use one MeshInstance3D per stone. 40 m / 0.45 m x 2 rows ≈ 180
  stones. If that costs too much, switch to 3 fixed stone meshes and 3 MultiMeshes,
  and pick the mesh by size bucket.

---

## 4. Palms

```
scripts/gen/props.gd
func build_palms(field: TerrainField, cfg: Dictionary) -> Node3D
```

Per palm at `palm_pos[i]`:

```
trunk: CylinderMesh, top_radius 0.10, bottom_radius 0.18, height 4.2
       lean 6-12 deg away from the beach, so the crown overhangs the sand
fronds: 9 x custom ArrayMesh strip
        width 0.45 at base tapering to 0.05, length 2.4
        droop curve: y = -0.28 * t^2 over the length
        yaw = i * TAU / 9 + randf_range(-0.15, 0.15)
        pitch = -25 deg at the base, -55 deg at the tip
material: double-sided, brightness varies per frond (0.8-1.1) so the crown is not flat
```

Rules:

- Fronds are the only place a tapered strip mesh is worth writing by hand. Everything
  else stays primitive.
- Do not add a trunk texture. The shadow is what sells the palm, and the shadow comes
  from the frond silhouette, not the bark.
- `palm_pos` is authored in JSON, not scattered. Two palms, placed to frame the
  flower clump, per the reference.

### Rocks

```
props.rock_count rocks: SphereMesh radius 1, scale (0.6-1.4, 0.45-0.8, 0.6-1.4),
yaw random, placed on grass where mask > 0.5 or on the sand where mask < 0.2
sink 35% of the vertical radius into the ground
```

---

## 5. Acceptance

| Check | Method | Threshold |
| --- | --- | --- |
| Clumps read as clumps | Thumbnail 64 px | 2–3 distinct lobes, not one disk |
| Flowers not buried | Visual | Tops above the grass line |
| Wall holds the bank | Side view | No bare mesh cross-section visible |
| Salt-and-pepper at distance | Thumbnail | Flowers stay as color masses, not single pixels |
| Shadows | Visual on the sand | Palm shadow soft, stones have contact shadow |
| Frame cost | Frame time | Whole scene under 16 ms |

## 6. Common failures

| Symptom | Cause |
| --- | --- |
| Flower clump is a perfect circle | Missing the noise rejection layer, or uniform radial sampling |
| Flowers look like white noise | Petal size too small for the camera distance; raise the instance size before raising the count |
| Stones float | `sink_m` too low, or Y taken from a point offset from the stone center |
| Wall reads as a fence | Stones aligned to a straight line; add the `edge_z` wobble and the yaw jitter |
| Palm looks like a triangle | Fronds billboarded or flat; they need the droop curve and per-frond brightness |
