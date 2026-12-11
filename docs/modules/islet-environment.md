---
owner_files:
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - scripts/playground.gd
  - scripts/island_playground.gd
  - scripts/environment/islet_graybox.gd
  - scripts/environment/islet_assets.gd
  - scripts/environment/water_settings.gd
  - scripts/environment/water_waves.gd
  - scripts/environment/water_reflection.gd
  - scripts/environment/driftwood.gd
  - scripts/environment/rigid_water_body.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - assets/shaders/environment/shore_rock.gdshader
  - assets/shaders/environment/islet_grass.gdshader
  - assets/shaders/environment/islet_sand.gdshader
  - scripts/environment/water_animate.gd
  - scripts/environment/water_ripples.gd
  - scripts/environment/water_spray.gd
  - scripts/environment/water_crown.gd
  - assets/shaders/environment/splash_sheet.gdshader
  - scripts/environment/ripple_wake.gd
  - assets/shaders/environment/ripple_field.gdshader
  - assets/shaders/environment/splash_crest.gdshaderinc
  - assets/shaders/environment/islet_water.gdshader
  - assets/shaders/environment/water_common.gdshaderinc
  - assets/shaders/environment/water_surface_height.gdshaderinc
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
- Caustics: The above-water pass reconstructs the refracted receiver's world position from scene depth. Slowly moving pools supply the main light variation. Warped cells add short strands and brighter junctions. The combined light modulates the visible sand, rock and plant colours before absorption and reflection. Bed depth and depth at both screen samples keep the light below the shoreline. The weather preset's `rain_intensity` softens the pools and dims the network on load and when switching with T.
- Rendering displaces the water mesh with three Gerstner waves from the water settings. Slime and rigid-body buoyancy sample the configured flat `water.level`. The CPU wave helper in `scripts/environment/water_waves.gd` is exercised by the wave test.
- Underwater pass: `scripts/gen/islet.gd::_add_underwater` parents one `underwater_post.gd` to the camera. Set `SLIME_NO_UNDERWATER=1` to skip it, which is how the above-water no-op is verified. The shader discards every fragment while the camera is at or above `water_level`, because the water shader already absorbs along its own path on those pixels.
- Underwater probe: `tools/probe_underwater.gd` captures `(4.0, -6.0)` from `y = -0.4` at pitch 0 and 50°, plus `y = 0.5` as the dry control.

- A half-resolution mirror camera renders the sky, palms and exposed shore on layer 2. The main camera keeps the original rock materials. Mirror-only rock instances share those meshes and clip at the waterline. Sand uses the same clip plane. The seabed, grass, water and underwater quad are excluded from the mirror.
- The gate estimates Fresnel at the top of the vertical field of view. With the current 28° field of view and `data/environment.json#water.planar_min_fresnel` set to 0.10, it runs at 35° pitch and sleeps at 50°. Submerging the camera also disables the mirror.
- In play, `data/environment.json#driftwood_xz` anchors a search for enough water to clear the log. The log uses `rigid_water_body.gd`, which accepts a cylinder, box or sphere collider. It samples submerged volume for lift and uses the projected area for downward entry drag. `data/environment.json#driftwood.relative_density` controls float depth, while `data/environment.json#driftwood.drag` damps motion. Review scenes omit the playable log.

### Island playground

Run the project with F5 or open `scenes/playground.tscn` with F6. Both reach the playable island. Use the on-screen controls to try different conditions without editing the scene.

| Key | Action |
|---|---|
| T | Switch between sunset and rain in place |
| 1 / 2 | Return to shore / drop the slime over water |
| 3 / 4 | Drop the log end-first / broadside at the same water station and lowest-point clearance |
| 5 | Launch a horizontal log across the water to show its wake |
| 6 | Cycle the slime through default, light, dense and sinking density ratios |
| 7 | Cycle follow, water test, shoreline and underwater cameras |
| E / Q | Swallow the nearest reachable ball / spit in the look direction |
| 8 | Repeat the same dry drop with the current cargo |
| R / F1 | Reset the island / toggle the controls |

The station location, drop heights and density choices are in `data/environment.json#playground`. The inspection cameras keep the ripple window on the water station. Returning to the follow camera centers it on the slime again. Use `python tests/run.py island_playground` to verify the entry and controls.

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
| `refraction_m` | scale of the refraction offset from the surface tilt and the underwater sightline | `edge_density` |
| `reflection_strength` | weight of the Fresnel reflection mix | `luma_p50` |
| `planar_min_fresnel` | Fresnel at which the planar tier is enabled | `frame_ms` |
| `foam_width_m` | shore lip width; the lip threshold is `foam_width_m * (0.28 + 0.28*noise)` | `foam_contrast` |
| `foam_strength` | foam opacity multiplier | `foam_contrast` |
| `caustic_strength` | light modulation on submerged geometry, with soft fades at the ends of the 0.045–1.2 m receiver depth range | `edge_density` |
| `wave_amp_scale` | global amplitude multiplier on `wave_set` | `water_depth_span` |
| `wave_set` | three entries of `dir_deg`, `len_m`, `amp_m`, `steep` | `water_depth_span` |
| `ripple` | `enabled`, `extent_m`, `resolution`, `speed`, `max_sources`; sub-key `wake`: `interval_s`, `min_speed_mps`, `radius_m`, `amplitude` | — |
| `rain` | `intensity` is the number of drop attempts per second across the field. Zero disables rain. | — |

Ripple implementation notes

- `water_ripples.gd` ages world-space sources in 1/60 s steps. One 256×256 SubViewport evaluates their current wave profiles on demand. The window follows `body_center()` and snaps to whole texels. Window motion leaves existing sources at their original world coordinates.
- The field stores fine ripples and broad slime crossing displacement in separate channels. Both bend the water normals and refraction per fragment. The playable water mesh samples the broad displacement every 0.20 m and fades it out over shallow ground.
- The fourth field channel stores the amount of breaking water from push waves. It gates small reflected highlights and foam fragments along the wave shoulders and in the vacated path. The bow contributes a raised water surface under its sheet, including while a released sheet drains.
- The lake evaluates the slopes of its three ambient waves per fragment. Smaller wind ripples vary along those slopes and fade toward shore. Surface tilt bends the reflection and the refracted view of submerged objects.
- Rigid entry uses the contact footprint to set ripple width, shape and strength. The slime uses twice the base impact strength within the 9 mm source cap. Its larger wake samples also work while wading. Crossings at or below 0.8 m/s stay quiet.
- The water mesh dips on entry and raises a low, widening crest that reaches farther along the horizontal velocity. Its outside face is steeper, and its inner shoulder catches reflected light. Fine ripples bend the reflection and focus the existing caustic highlights where the entry wave tilts the surface. The field marks short foam patches and the surface shader draws their narrow edges at full render resolution.
- The entry crown starts low and spreads outward. As its apron flattens, broad tongue bases taper into outward-leaning tips. Each sector's release time also drives a local notch below the departing beads. On oblique entry the upper sheet leans downstream from its waterline footprint. `splash_sheet.gdshader` reads the same ambient displacement and crossing field as the main surface and moves the skirt with the waterline. The sheet adds depth-checked refraction and scattered highlights along the roll and its waterline.
- Lip beads pool at the rim, then climb crooked necks that thin as they pinch. Chains can carry a second accumulated bead. The released bead keeps its rendered width and sheds a small satellite from each attached bead position. Fine sprays emerge in groups and follow low arcs close to the rim. Released stubs recoil before the crown fades. All droplets share the existing batch.
- After the crown folds down, two short uneven waves carry narrow patches of broken foam and low churn droplets near the body. The return wave and foam fade before the main crest, which continues to travel beyond two body radii.
- Exit briefly lifts the surface, then leaves a shallow ring. Crossings at 1.35 m/s or above raise an airborne sheet. On exit it pulls inward, drains toward the trailing side during sideways jumps and sheds five drops. These effects use the same lower-skin crossing event as entry.
- Half-submerged movement raises a curved sheet against the leading waterline in shallow and deep water. Speed drives its height and rapid motion or a sharp turn throws droplets off its shoulders. The wake stays in world space. Directional entry drains the rear crown first, while a jump out of the water retains a trailing sheet. Review forward motion against `ref/directional splash.png`.
- When the moving contact turns away or brakes, the previous sheet continues on its stored heading while the newly loaded side builds. During a sustained push three separations in the upper mesh let the underlying scene show through between the folds. Inspect `steering` mode in `tools/probe_wake.gd` for a stop, a right-angle turn, a gradual arc, a short countersteer and a reversal. Use `swell` for the fixed-rock and beach views.
- `ripple_wake.gd` samples horizontal motion while afloat. Older samples spread sideways and fade behind the body, forming the two arms of the wake.
- Rain uses exponentially distributed arrival intervals. The field ignores drops over land and prioritizes body ripples if it fills. The rainy preset feeds its configured rate into the same field. `data/environment.json#water.rain.intensity` can also request water-only rain and defaults to zero.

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

Run `godot --path . --script res://tools/probe_wake.gd -- <fresh_label>` to review 0.6 m/s driftwood, a real slime drop at several splash ages, window recentering, rain on/off and the partly submerged slime viewed from two angles. The probe uses the configured wake settings. The rain view uses 60 drop attempts per second to make the rings easy to inspect.

Run `godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- <fresh_label> impact` for matched vertical and oblique 1 m drops. The probe holds the camera and wave phase fixed and captures ten times from 17 ms to 1 s after entry. It records crown reach and height, skirt spread, attached beads and detached small drops within 15 cm of the lip. The profiles cover mesh displacement, fine waves and outer foam-mask coverage before shoreline damping.

For reference comparisons and paired slow replay, use `impact-replay` on both builds and follow [Splash motion](../playbook.md#splash-motion).

Use `contact` in place of `impact` to compare a 1 m drop and a jump out of the water at matched lower-skin crossings. The capture records the crown, drops and surface profile through the first 600 ms.

Use `directional` for an oblique drop, a sideways jump from rest in water, and a sustained half-submerged push. The push probe steps the live player wake and samples the body's position and the heights of the bow sheet on both sides.

Run `python tests/run.py water_entry buoyancy driftwood` for the matched drops and density checks. To capture the matched drops over the seabed, run `godot --path . --script res://tests/test_water_entry.gd -- <fresh_label>` with Forward+.

Reef transect readings come from `tools/measure_islet.py`: column band `140:189`, water rows `24:294`, foam rows `318:342`. The foam window was recalibrated in `docs/decisions/0003-reef-foam-transect.md`; reef baselines before that change are not comparable.

## 6. Known traps

- Smooth interpolated heightfield (old `terrain_field.gd` 320×320) gives guaranteed mush — flat faces are the point.
- Continuous 45k-instance sward reads as turf; the reference grows in clumps.
- `terrain_blend.gdshader` noise mixing breaks palette discipline — height bands only.
- `bed_height` stores negative values below the waterline. Negating the sample before subtracting from `water_level` makes `bed_h` clamp to 0 everywhere, which floods the frame with foam and kills wave damping. It is silent: no shader error, just a white sea.
- Godot 4 rejects `return` inside `fragment()`, and `PROJECTION_MATRIX` / `INV_PROJECTION_MATRIX` are not visible inside a user-defined helper function. Pass them as parameters or inline the reconstruction.
- `Vector3` has no `.xz` swizzle in GDScript; use `Vector2(v.x, v.z)`.
- `glsl` sampling in the vertex stage uses the **pre-displacement** position unless `xz` is refreshed after the offset is applied.
