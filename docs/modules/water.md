---
owner_files:
  - scripts/environment/CrestIsland.cs
  - scripts/environment/water_settings.gd
  - scripts/environment/water_waves.gd
  - scripts/environment/water_reflection.gd
  - scripts/environment/driftwood.gd
  - scripts/environment/rigid_water_body.gd
  - assets/shaders/environment/water_clip.gdshaderinc
  - scripts/environment/water_animate.gd
  - scripts/environment/water_ripples.gd
  - scripts/environment/water_flow.gd
  - assets/shaders/environment/water_flow.glsl
  - scripts/environment/water_rim.gd
  - scripts/environment/water_spray.gd
  - scripts/environment/water_spin.gd
  - scripts/environment/water_crown.gd
  - assets/shaders/environment/splash_sheet.gdshader
  - assets/shaders/environment/splash_drop.gdshader
  - scripts/environment/ripple_wake.gd
  - assets/shaders/environment/ripple_field.gdshader
  - assets/shaders/environment/splash_crest.gdshaderinc
  - assets/shaders/environment/islet_water.gdshader
  - assets/shaders/environment/water_common.gdshaderinc
  - assets/shaders/environment/water_surface_height.gdshaderinc
  - scripts/environment/underwater_post.gd
---

# Water, reflections and ripples

The [island generator](islet-environment.md) creates the water and binds it to the camera and player.

F5 combines the island sunset, water material and transparency with GodotOceanWaves for ambient waves. The [native Crest addon](../../addons/crest/SLIME.md) supplies player displacement, surface normals and foam. Its sphere drives the entry ring and wake. F5 skips the separate sheet and airborne drops, including when the native addon is unavailable. Set `water.ripple.enabled` to `false` to skip player contact, rain ripples and prop wakes while keeping ambient waves. Rain and driftwood still use the island ripple field. Build `SlimeGame.csproj` with the .NET 10 SDK for native contact.

## Optional Crest comparisons

Set `SLIME_ISLAND_WATER=0` to try the full Crest ocean in the playable scene. Set `SLIME_LEGACY_FLANKS=1` on island water to test the older player flow. The native ocean receives the island bed and player sphere. It replaces the entire island water pass, including its wake and spray. PCG previews, headless checks and isolated shore trials retain island water.

Run `tools/probe_crest.gd` with `--fixed-fps 60`, a fresh label after `--` and optionally `cruise` or `shore`. The default uses gameplay density. The other two runs use the low-density control. Use `disabled` to turn off ripples in memory or `fallback` to simulate missing Crest. Both use the cruise trajectory. The probe checks that sheets and airborne drops stay off during gameplay.

For the fixed 1280×720 open-water view, the probe measures the far edge of the entry ring at ticks 78, 90 and 105. It samples every third column in x = 270–429, scans rows 310–373 for the strongest luminance rise relative to six pixels above and below, then takes the median peak. Native interaction must clear 0.13 in at least two frames. The disabled control must stay below that pass condition. The shore view contains rocks in that region and uses visual inspection.

## Island renderer

The [island material](../../assets/shaders/environment/islet_water.gdshader) handles water color, refraction, absorption and reflections. GodotOceanWaves supplies displacement and gradients. The shader samples the scene behind the surface and attenuates it by the distance through water. Increase `water.clarity_m` in `data/environment.json` for clearer water, or decrease it to hide submerged objects sooner. The current value is 0.885 m.

- Water bed: `islet_graybox.gd::_build_water` bakes a 512×512 R32F height texture and passes it as `bed_height`. The texture stores the analytic `height_at` value, which is negative below the waterline, so depth is `water_level - sample`, not `-sample`.
- The current Forward+ trial uses [GodotOceanWaves](../../addons/godot_ocean_waves/README.md) with three 256² cascades. `water_animate.gd` requests updates at 50 Hz and leaves cascade scheduling to the generator. The island samples displacement from the 32 m and 8 m layers and gradients from all three, including the 1.6 m layer. The existing spray material can sample the same displacement texture. The local ripple field, shoreline attenuation and 6 cm cap stay in place.
- Frozen captures start at 1.75 seconds. The sunset, horizon and swell probes allow time for all three cascade updates at each requested phase. Only the offline swell probe reads back FFT displacement to record `model_y_m`.
- Headless and `SLIME_ANALYTIC_WATER=1` runs use the previous analytic waves for checks and comparisons. `WaterSettings` reads `data/environment.json` once. `WaterWaves.spectrum` expands the three `wave_set` entries into twelve seeded components.
- Caustics: The above-water pass reconstructs the refracted receiver's world position from scene depth. Slowly moving pools supply the main light variation. Warped cells add short strands and brighter junctions. The combined light modulates the visible sand, rock and plant colours before absorption and reflection. Bed depth and depth at both screen samples keep the light below the shoreline. The weather preset's `rain_intensity` softens the pools and dims the network on load and when switching weather in the GM panel.
- On the analytic path, twelve Gerstner components displace the mesh and sheet roots. Twelve shorter gravity and capillary waves (1.8–48 cm) affect shading only. Four logarithmic wavenumber bands each sample three headings. A simplified Elfouhaily short-wave spectrum distributes a total slope variance of 0.0017532 at full strength before local gusts.
- In that model, moving gusts vary each train's strength by direction. Patches travelling along the longest short wave's heading modulate all twelve short slopes together, including their contribution to roughness. This variation fades as the pixel footprint grows. Wake gradients and foam remain independent. Slime and rigid-body buoyancy still sample the flat `water.level`.
- Underwater pass: `scripts/gen/islet.gd::_add_underwater` parents one `underwater_post.gd` to the camera. Set `SLIME_NO_UNDERWATER=1` to skip it, which is how the above-water no-op is verified. The shader discards every fragment while the camera is at or above `water_level`, because the water shader already absorbs along its own path on those pixels.
- Underwater probe: `tools/probe_underwater.gd` captures `(4.0, -6.0)` from `y = -0.4` at pitch 0 and 50°, plus `y = 0.5` as the dry control.

- A half-resolution mirror camera renders the sky, palms and exposed shore on layer 2. The main camera keeps the original rock materials. Mirror-only rock instances share those meshes and clip at the waterline. Sand uses the same clip plane. The seabed, grass, water and underwater quad are excluded from the mirror.
- The gate estimates Fresnel at the top of the vertical field of view. With the current 28° field of view and `data/environment.json#water.planar_min_fresnel` set to 0.10, it runs at 35° pitch and sleeps at 50°. Submerging the camera also disables the mirror.
- Above water, the shader averages the two Fresnel polarizations for an air-to-water index ratio of 1 to 1.333. The mirror or screen-space fallback supplies the reflection. Only foam retains the engine's additional sky reflection. The mirror filter widens as the water footprint of a pixel grows and slopes become unresolved.
- In play, `data/environment.json#driftwood_xz` anchors a search for enough water to clear the log. The log uses `rigid_water_body.gd`, which accepts a cylinder, box or sphere collider. It samples submerged volume for lift and uses the projected area for downward entry drag. `data/environment.json#driftwood.relative_density` controls float depth, while `data/environment.json#driftwood.drag` damps motion. Review scenes omit the playable log.
- Water render mode is `blend_mix, cull_disabled, depth_draw_always, fog_disabled`. `depth_draw_always` is required because `cull_disabled` gives the surface a back face.
- Water applies its own distance haze (`horizon_haze`, 14–62 m) because it opts out of scene fog.

## Water settings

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

## Ripples and motion

In F5, `CrestIsland.cs` publishes Crest’s animated displacement and foam arrays directly to the island shader. `crest_contact.gdshaderinc` blends adjacent cascades on the island plane. The Crest tiles stay hidden and its FFT is absent. The island field follows the player for rain and prop disturbances only.

### Island fallback and isolated probes

- `water_ripples.gd` advances once per 1/60 s contact step. A 256×256 SubViewport combines the moving water with crossing, rain and rigid-body waves. The 16 m window snaps to whole cells. The solver shifts its old cells by the same amount so the overlapping water stays fixed relative to the seabed.
- In Forward+, `water_flow.gd` and `water_flow.glsl` evolve surface elevation, horizontal discharge and a breaking-water tracer. The solver reconstructs the free surface with limited MUSCL slopes, uses HLL face fluxes and advances with two-stage Runge–Kutta. The bed limits the active depth up to `speed² / 9.81`. Dry cells exclude flow and a damped border absorbs outgoing waves. The broad ambient waves and flat gameplay buoyancy remain independent.
- Drag increases with current speed so the trailing wave travels farther than the breaking foam. The ripple shader amplifies low crests and smoothly limits the packed displacement to ±64 mm. The field sleeps 4.8 s after the last push or return. During its final 1.25 s it damps the stored state so restarting does not restore a faded wave.
- During swimming the [single-band adapter](../../addons/crest_dynamic_waves/README.md) drives the bow and short shoulder waves from the measured waterline. Local currents still carry rotation, braking, foam and spray impacts. The mesh, rim and support probes share the combined surface. Set `SLIME_LEGACY_BOW=1` for Crest detail only or `SLIME_LEGACY_FLANKS=1` for the original radial push and shoulder packets. The straight swim probe checks that the selected solver ran.
- The trailing current tracks contact velocity independently of bow pressure. Its response time depends on the contact radius and wave speed. As the slime slows, water carried along the sides overtakes it and converges behind it. Leaving the surface clears the stored motion.
- While the flow is active, the solver also samples 16 points around the contact and returns the mean height and first angular harmonic as one vector. At rest only this 16-byte sample is read back. A damped vertical offset and shear move the floating gel in the water shader. Grounded or detached bodies receive no offset. The solver never moves the collision mesh, camera or buoyancy plane.
- The field stores fine ripples and broad slime crossing displacement in separate channels. Both bend the water normals and refraction per fragment. The playable water mesh samples the broad displacement every 0.20 m and fades it out over shallow ground.
- The fourth channel encodes breaking water. The two currents curling behind the shoulders rotate in opposite directions. Convergence and rotation generate foam. The solver reinforces existing vortices with a bounded correction and carries the foam with the surface current.
- After each Runge–Kutta corrector the solver traces back through the completed current, accounting for any shift of the window. Two 256×256 RGBA16F textures (1 MiB in total) alternate as the source and destination for the damped displacement in metres, signed curl and compression. The shader uses the accumulated displacement for broad foam patches and recent velocity for fresh bubbles.
- In Forward+ the ripple field samples the radius and height of each of up to four attached or draining sheets at 25 angles. The lower edge flares out into a narrow rise on the surface. Support fades as the broad outgoing wave builds.
- The surface evaluates the slopes of all 24 components and fades them toward shore. Waves too short to resolve in a pixel contribute to roughness. The reflected view ray sets the offset into the planar mirror. Filtering at grazing angles softens the distant sky reflections.
- The water shader computes direct sunlight once in `light()`. Both mirror tiers use the same sun. Weather supplies half the key's angular diameter in radians and the existing overcast factor. Unresolved slope variance broadens the highlight and lowers its peak. Resolved waves and wakes orient the glints. Foam masks them and the key's shadow attenuates them.
- Weather also supplies the world-space direction towards the sun. When looking towards a low sun, the water reduces deep-water fill and reflects a warm band around the light. This fades under cloud and at steep viewing angles. The shader estimates local masking from the swell rise 0.20 m along the light ray.
- For the twelve swell components, `wave_shape.w` controls a zero-mean second harmonic shared by water displacement and splash sheet roots. Resolved curvature from the swell and the first short band concentrates finer ripples along ridges. Sharp highlights soften with pixel-scale normal variation and unresolved waves.
- Rigid entry uses the contact footprint to set ripple width, shape and strength. The slime uses twice the base impact strength within the 9 mm source cap. Its larger wake samples also work while wading. Crossings at or below 0.8 m/s stay quiet.
- The water mesh dips on entry and raises a low, widening crest that reaches farther along the horizontal velocity. Its outside face is steeper, and its inner shoulder catches reflected light. Fine ripples bend the reflection and focus the existing caustic highlights where the entry wave tilts the surface. The field marks short foam patches and the surface shader draws their narrow edges at full render resolution.
- The entry crown starts low and spreads outward. As its apron flattens, broad tongue bases taper into outward-leaning tips. Each sector's release time also drives a local notch below the departing beads. On oblique entry the upper sheet leans downstream from its waterline footprint. `splash_sheet.gdshader` reads the same ambient displacement and crossing field as the main surface and moves the skirt with the waterline. The sheet adds depth-checked refraction and scattered highlights along the roll and its waterline.
- Lip beads pool at the rim, then climb crooked necks that thin as they pinch. Chains can carry a second accumulated bead. The released bead keeps its rendered width and sheds a small satellite from each attached bead position. Fine sprays emerge in groups and follow low arcs close to the rim. Released stubs recoil before the crown fades. All droplets share the existing batch.
- `water_spray.gd` reuses the sheet mesh and drop transforms between simulation updates. Any change to spray geometry, including a reset or new emission between steps, must mark it dirty. The visible sheet still receives the current water phase and ripple parameters on every draw.
- After the crown folds down, two short uneven waves carry narrow patches of broken foam and low churn droplets near the body. The return wave and foam fade before the main crest, which continues to travel beyond two body radii.
- Exit briefly lifts the surface, then leaves a shallow ring. Crossings at 1.35 m/s or above raise an airborne sheet. On exit it pulls inward, drains toward the trailing side during sideways jumps and sheds five drops. These effects use the same lower-skin crossing event as entry.
- A partly immersed slime leaves small ripples at low speed and a low pressure ridge at intermediate speed. A developed crest keeps its heading in world space. It detaches as the contact loses support, including on gradual bends. Sustained fast flow can also overturn it as the distance travelled under load accumulates. Each new sheet starts low. Review its forward motion against `ref/directional splash.png`.
- A band of deformed skin points provides the contact centre, radius and speed into the water. A moving contact drives the leading and side currents. The solver reads back 32 small samples of crest height, velocity and breaking strength asynchronously. Turning sharply or losing contact invalidates earlier samples.
- When the centre is submerged, the height of the skin above the mean waterline controls bow lift, spread and spin spray. Full spray returns at 0.8 body radii of exposed height. The underlying current and the speed at which the bow follows the body still use the measured motion.
- A weighted fit of angular velocity on the same band removes translation and vertical bobbing. During fast rotation the bow relies more on the speed of the body centre. Yaw drives a tangential current around the contact. A sustained bend can also trigger side spray when the skin turns slowly.
- `water_spin.gd` models short sheets that sweep around the sides during yaw. When pitch or roll dominates, the descending side throws a wide, low splash first. As more skin passes the waterline the rising side draws up a taller film. Thin patches open, strands retract and released drops inherit the velocity of the falling edge. Each sheet keeps its launch direction in lake coordinates. Spin spray leaves 24 slots in the shared batch of 128 drops for other splashes.
- The solver takes two components of downward rim speed and one of yaw in a single word (three signed 10-bit values in units of 1/128 m/s). On the descending arc the squared downward speed drives outward momentum. Where the body pulls away faster than the wave, the current carries some of the impact forward. The simulated flux raises the crest without adding water.
- `water_rim.gd` connects 97 particles along the leading arc. The sampled flow changes local lift and drift. A quadratic B-spline rounds the visible edge and adds samples around tight bends. The shader uses the local strain to open and highlight the thinnest parts of the film. On release the rim falls under gravity and spreads. The two dominant tips land independently. Spin launches and sheet or droplet landings share a limit of four impulses per tick on the grid. This is a visual coupling and does not push the player.
- Once the bow develops, the two shoulders and two wings feed their own jets. Each one follows a neighbouring peak, sheds fine spray and then pinches off a larger droplet. The end bead and its detached drop share a position and diameter. `splash_drop.gdshader` bends the opaque scene inside a droplet and lets the transparent lake show through its centre.
- A faster swim lifts a wider band on each side of the bow. A hard landing of either tip sends a small fan of spray along its remaining momentum. Bow droplets follow their arcs back to the water and cannot generate more droplets. The 0.55 s cutoff still applies to entry and exit spray.
- `ripple_wake.gd` supplies rigid-body wakes. Without a rendering device the slime uses the sampled wake and push profiles. The steering probe requires actual GPU flow samples.
- Rain uses exponentially distributed arrival intervals. The field ignores drops over land and prioritizes body ripples if it fills. The rainy preset feeds its configured rate into the same field. `data/environment.json#water.rain.intensity` can also request water-only rain and defaults to zero.

Absorption currently resolves to `k = (2.60, 0.86, 0.62)` per metre. That matches the pre-rewrite shader's `absorption = vec3(2.6, 0.85, 0.62)`; keep it while the palette is calibrated against `final_islet`.

The depth-banded body palette (`lagoon`, `channel`, `offshore`) and the haze colour (`horizon_haze`) are shader defaults, not `environment.json` keys. They carry over from the pre-rewrite shader unchanged and are stepped by `h`, the local water depth, not by `L`.

## How to verify

Run `godot --path . --script res://tools/probe_planar.gd -- <fresh_label>` with Forward+ for matched 35° and 50° reef views. The probe checks the reflection mode and viewport size, records frame times and saves the mirror views for visual inspection of shoreline reflections and submerged geometry.

Run `godot --path . --script res://tools/probe_wake.gd -- <fresh_label>` to review 0.6 m/s driftwood, a real slime drop at several splash ages, window recentering, rain on/off and the partly submerged slime viewed from two angles. The probe uses the configured wake settings. The rain view uses 60 drop attempts per second to make the rings easy to inspect.

Run `godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- <fresh_label> impact` for matched vertical and oblique 1 m drops. The probe holds the camera and wave phase fixed and captures ten times from 17 ms to 1 s after entry. It records crown reach and height, skirt spread, attached beads and detached small drops within 15 cm of the lip. The profiles cover mesh displacement, fine waves and outer foam-mask coverage before shoreline damping.

For reference comparisons and paired slow replay, use `impact-replay` on both builds and follow [Splash motion](../playbook.md#splash-motion).

Use `sunset` at 60 Hz for a 25° view from 0.65 m above the water, looking just past the key light. The probe requires the planar mirror, saves a PNG at phase 1.75 and records two seconds of motion every third tick. Compare the same regions away from the direct highlight and check distant reflections in motion.

Use `contact` in place of `impact` to compare a 1 m drop and a jump out of the water at matched lower-skin crossings. The capture records the crown, drops and surface profile through the first 600 ms.

Use `directional` for an oblique drop, a sideways jump from rest in water, and a sustained half-submerged push. The push probe steps the live player wake and samples the body's position and the heights of the bow sheet on both sides.

With the same fixed 60 Hz command, use `steering` for braking, a sharp turn, a gradual bend, a brief countersteer and a reversal. Use `cruise` for two seconds of continuous swimming, `waterline` for a lower view of braking, `horizon` for distant reflections and `swell` for the fixed rock and beach. Use a fresh label for each mode. Compare the same ticks and camera on both builds. The motion probes record every third tick. `birth_tick` identifies a sheet by age. `tip_m` and `old_tip_m` measure the highest simulated rim point above its root before shading, excluding the extra height of the thin jets and attached beads. The pixel coordinates track the forward lip.

In the stop, turn and cruise captures, `trail_offset_m` measures damped displacement at a fixed world position. Individual particles can travel farther. `peak_spin_per_s` records the strongest signed curl in two bands on either side of the path along +X. Use the straight cruise to check that the currents turn in opposite directions. Only the review probe reads this texture back.

Use `release` at 60 Hz to swim with the water form in open water and release `move_right` after tick 62. The form coasts under its usual drag. Use `dense` for a controlled hard stop at 0.90 relative density. Both check for a crest at the stern, lift, rebound and settling. The probe measures `visible_lift_px` from the projected physical silhouette to the rendered upper rim, positive upwards. Lift and rebound must each appear in two consecutive captures.

`gel_mm` and `support_mm` store the X tilt at the sampling radius, centre lift and Z tilt in millimetres. For `release`, `dense`, `cruise` and `stop`, `stern_mm` starts at the rear contact and runs backwards. `flank_fine_mm` and `flank_broad_mm` run along +Z from the track one metre behind the centre. All three profiles use one grid cell per sample.

Use `coast` with the same 60 Hz command for a six-second wide view. Braking starts after tick 30. The probe samples the forward profile out to 6.75 m and counts cells with at least 5 mm of absolute displacement in `area_over_5mm_m2`. Both measurements use the packed surface before shoreline attenuation and exclude the ambient swell. Check for a travelling crest two seconds after braking and a settled field by the last frame.

Run `godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- <fresh_label> spin` in Forward+ for two seconds each of straight swimming, swimming with yaw, swimming with roll and reversing a spin in place. Both `spin` and `roll` use the open-water track and fail on bed contact. Only the probe applies a controlled torque. Check for extra side spray alongside the bow in both rotating swims and none in the straight control. For the reversal, the probe averages tangential discharge (`swirl_discharge_m2_s`) and damped foam displacement (`swirl_offset_m`) at 32 points around the body, 1.1 contact radii from the centre. The current changes sign before the accumulated offset.

Use `roll` in place of `spin` for forward and backward rolls, a sideways roll while swimming and a reversal in place. Check that the bow survives both strokes, the lower splash spreads first and the raised film breaks up as it falls. The probe averages five radial crest maxima in each of two fixed sectors. `down_crest_mm` and `up_crest_mm` refer to the initial descending and rising sides, so their roles swap on reversal. They measure solver height before packing, shallow-water attenuation and ambient waves. `opening_strands` counts stretched columns above 5 cm before shading.

Run `./verify.ps1 splash ripples water_entry water_waves buoyancy driftwood` for the crest, wave, crossing and density checks. To capture the matched drops over the seabed, run `godot --path . --script res://tests/test_water_entry.gd -- <fresh_label>` with Forward+.

Reef transect readings come from `tools/measure_islet.py`: column band `140:189`, water rows `24:294`, foam rows `318:342`. The foam window was recalibrated in `docs/decisions/0003-reef-foam-transect.md`; reef baselines before that change are not comparable.

## Known traps

- `bed_height` stores negative values below the waterline. Negating the sample before subtracting from `water_level` makes `bed_h` clamp to 0 everywhere, which floods the frame with foam and kills wave damping. It is silent: no shader error, just a white sea.
- Godot 4 rejects `return` inside `fragment()`, and `PROJECTION_MATRIX` / `INV_PROJECTION_MATRIX` are not visible inside a user-defined helper function. Pass them as parameters or inline the reconstruction.
- `Vector3` has no `.xz` swizzle in GDScript; use `Vector2(v.x, v.z)`.
- `glsl` sampling in the vertex stage uses the **pre-displacement** position unless `xz` is refreshed after the offset is applied.
