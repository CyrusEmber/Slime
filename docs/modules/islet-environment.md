---
owner_files:
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - scripts/environment/islet_graybox.gd
  - scripts/environment/water_settings.gd
  - scripts/environment/water_waves.gd
  - scripts/environment/water_reflection.gd
  - scripts/environment/driftwood.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - assets/shaders/environment/shore_rock.gdshader
  - scripts/environment/water_animate.gd
  - assets/shaders/environment/islet_water.gdshader
  - assets/shaders/environment/water_common.gdshaderinc
  - data/environment.json
---

# Islet environment (terrain, water, vegetation, props)

## 1. One-line role

Builds the island world: terrain height + colour bands, water, grass clumps, flowers, rocks, reef, palms, shore wall.

## 2. Entry and interface

- Orchestrator: `scripts/gen/islet.gd` — loads `data/environment.json` + `data/render.json`, builds the environment, then applies rendering settings.
- Terrain API: `height_at(x, z)` used by tests and spawn logic.
- Sand and grass use the scene's material library. See [Environment materials](materials.md) and [Procedural props](procedural-props.md).
- Water bed: `islet_graybox.gd::_build_water` bakes a 512×512 R32F height texture and passes it as `bed_height`. The texture stores the analytic `height_at` value, which is negative below the waterline, so depth is `water_level - sample`, not `-sample`.
- Water settings: `WaterSettings` autoload (`scripts/environment/water_settings.gd`) parses `data/environment.json` once and exposes the `water` dictionary. `_build_water` copies it into 18 shader uniforms and packs `wave_set` into `wave_a/a2`, `wave_b/b2`, `wave_c/c2` as `vec3(dir.x, dir.y, k)` and `vec3(amp*steep/k, amp, phase_speed)`.
- Water phase: `water_animate.gd` writes `water_phase` every frame when `animate_water` is true. Captures set `animate_water = false`, so `water_phase` stays at the shader default 1.75 and shots are deterministic.
- Physics and rendering use the three Gerstner waves from the water settings. Their implementations live in `scripts/environment/water_waves.gd` and `assets/shaders/environment/water_common.gdshaderinc`.
- Underwater pass: `scripts/gen/islet.gd::_add_underwater` parents one `underwater_post.gd` to the camera. Set `SLIME_NO_UNDERWATER=1` to skip it, which is how the above-water no-op is verified. The shader discards every fragment while the camera is at or above `water_level`, because the water shader already absorbs along its own path on those pixels.
- Underwater probe: `tools/probe_underwater.gd` captures `(4.0, -6.0)` from `y = -0.4` at pitch 0 and 50°, plus `y = 0.5` as the dry control.

- A half-resolution mirror camera renders the sky, palms and exposed shore on layer 2. The main camera keeps the original rock materials. Mirror-only rock instances share those meshes and clip at the waterline. Sand uses the same clip plane. The seabed, grass, water and underwater quad are excluded from the mirror.
- The gate estimates Fresnel at the top of the vertical field of view. With the current 28° field of view and `data/environment.json#water.planar_min_fresnel` set to 0.10, it runs at 35° pitch and sleeps at 50°. Submerging the camera also disables the mirror.
- In the playable scene, `data/environment.json#driftwood_xz` anchors a search outward for enough water to clear the log. Five probes along the 0.7 m log apply vertical lift and point-velocity drag at their offsets. `data/environment.json#driftwood.drag` sets the drag coefficient. Review scenes omit the log.

## 3. Invariants

- One normal per terrain face; vertices not shared; face normal written before commit (faceting is the look, not a bug).
- Vertex colour computed only from height and slope; transitions are 0.10–0.15 m `smoothstep`, never noise.
- Wet-sand band survives with water disabled (it is painted by height, not by the water plane).
- Palette hue-group count is fixed; colour variation only via lightness/saturation ramps.
- Water render mode is `blend_mix, cull_disabled, depth_draw_always, fog_disabled`. `depth_draw_always` is required because `cull_disabled` gives the surface a back face.
- Water applies its own distance haze (`horizon_haze`, 14–62 m) because it opts out of scene fog.

## 4. Tunables (data/environment.json)

| Key group | Controls | Metric affected |
|---|---|---|
| `sand_facet` | flat-shading strength on the sand | `edge_density` |
| `palm_xz`, `player_spawn_xz` | palm trunk and slime spawn position | — |
| `grass_patches` | clump centre, radii | `green_share`, `primitives` |
| `flower_groups_xz` | flower cluster centres | `green_share` |
| `land_stones_xz` | land stone positions | `edge_density` |
| `water` | see the water table below | `blue_share`, `water_depth_span`, `foam_contrast` |

Water block:

| Key | Controls | Metric affected |
|---|---|---|
| `level` | water plane height, 0.0 | `foam_contrast` |
| `clarity_m` | Beer distance at which one channel drops to `e^-2.3`; the only absorption knob | `blue_share`, `sand_share` |
| `absorption_ratio` | per-channel absorption ratio, scaled by `2.3 / clarity_m` | `blue_share` |
| `scatter` | weight of the body colour replacing absorbed light | `saturation_mean` |
| `tint`, `deep_tint` | shallow and deep body colour | `blue_share` |
| `refraction_m` | screen-space refraction offset at zero depth | `edge_density` |
| `reflection_strength` | weight of the Fresnel reflection mix | `luma_p50` |
| `planar_min_fresnel` | Fresnel at which the planar tier is enabled | `frame_ms` |
| `foam_width_m` | shore lip width; the lip threshold is `foam_width_m * (0.28 + 0.28*noise)` | `foam_contrast` |
| `foam_strength` | foam opacity multiplier | `foam_contrast` |
| `caustic_strength` | analytic caustic gain on the 0.05–1.2 m depth band | `edge_density` |
| `wave_amp_scale` | global amplitude multiplier on `wave_set` | `water_depth_span` |
| `wave_set` | three entries of `dir_deg`, `len_m`, `amp_m`, `steep` | `water_depth_span` |
| `ripple` | `enabled`, `extent_m`, `resolution`, `speed`, `damping`, `max_sources`; sub-key `wake`: `interval_s`, `min_speed_mps`, `radius_m`, `amplitude` | — |
| `rain` | `intensity`, `streak_speed` | — |

Ripple implementation notes:
- Three `SubViewport`s ping-pong the wave equation (`next = (l+r+u+d)*0.5 - prev`) at a fixed 1/60 s step accumulated from `delta`. The spare viewport renders each step; the other two are `UPDATE_DISABLED` and frozen.
- Values are stored biased: `stored = h * 0.5 + 0.5` so `[-1, 1]` fits RGBA8 without clamping negatives to zero. Decode as `r * 2.0 - 1.0` wherever `height_field` is sampled.
- Normal perturbation runs in `fragment()`, not `vertex()`, because the mesh is 1 m per quad and cannot resolve sub-metre rings at the vertex stage.
- `ripple_binder.gd` calls `field.follow(target.xz)` each frame; the origin snaps to whole texels so the pattern does not swim relative to the seabed.
- `ripple_wake.gd` injects one source per `interval_s` while the tracked body moves faster than `min_speed_mps`.

Absorption currently resolves to `k = (2.60, 0.86, 0.62)` per metre. That matches the pre-rewrite shader's `absorption = vec3(2.6, 0.85, 0.62)`; keep it while the palette is calibrated against `final_islet`.

The depth-banded body palette (`lagoon`, `channel`, `offshore`) and the haze colour (`horizon_haze`) are shader defaults, not `environment.json` keys. They carry over from the pre-rewrite shader unchanged and are stepped by `h`, the local water depth, not by `L`.

Height-band table (terrain colour):

```
y <  -0.20         seabed sand   #8FA98F tinted blue
-0.20 .. 0.25      wet sand      #A87A50
 0.25 .. 0.45      dry sand      #F0DCB4
 0.45 .. 0.90      sand->grass   blend
 y > 0.90 slope<30 grass         #6E8F3C
 slope > 40        rock           #8A8578
```

## 5. How to verify

```
python tools/round.py <label> <baseline> islet_overview grass_detail reef
python tests/run.py
python tools/doc_drift.py
```

Pass line: all `docs/contract.md` metrics in range, `SUMMARY n/n`, `DOC_DRIFT none`.

Run `godot --path . --script res://tools/probe_planar.gd -- <fresh_label>` with Forward+ for matched 35° and 50° reef views. The probe checks the reflection mode and viewport size, records frame times and saves the mirror views for visual inspection of shoreline reflections and submerged geometry.

Reef transect readings come from `tools/measure_islet.py`: column band `140:189`, water rows `24:294`, foam rows `318:342`. The foam window was recalibrated in `docs/decisions/0003-reef-foam-transect.md`; reef baselines before that change are not comparable.

## 6. Known traps

- Smooth interpolated heightfield (old `terrain_field.gd` 320×320) gives guaranteed mush — flat faces are the point.
- Continuous 45k-instance sward reads as turf; the reference grows in clumps.
- `terrain_blend.gdshader` noise mixing breaks palette discipline — height bands only.
- `bed_height` stores negative values below the waterline. Negating the sample before subtracting from `water_level` makes `bed_h` clamp to 0 everywhere, which floods the frame with foam and kills wave damping. It is silent: no shader error, just a white sea.
- Godot 4 rejects `return` inside `fragment()`, and `PROJECTION_MATRIX` / `INV_PROJECTION_MATRIX` are not visible inside a user-defined helper function. Pass them as parameters or inline the reconstruction.
- `Vector3` has no `.xz` swizzle in GDScript; use `Vector2(v.x, v.z)`.
- `glsl` sampling in the vertex stage uses the **pre-displacement** position unless `xz` is refreshed after the offset is applied.
