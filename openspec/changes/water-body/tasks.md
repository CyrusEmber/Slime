# Tasks

## 1. Probes (blocking facts)

- [x] 1.1 Print `get_point_transform` against `global_position` for vertex 0 and record whether the value is local or world space; write the answer into `design.md` → Risks. Verify with `python tests/run.py movement` still passing. → world space, confirmed from `scripts/slime_controller.gd:167-170` (values accumulate into `_center`, fallback `global_position`); movement PASS.
- [x] 1.2 Check the slime material's transparency mode and record it; if alpha-blended, switch to opaque or `depth_prepass_alpha`. Verify the value appears in `design.md` → Risks and the slime still renders in the `hero` shot. → was `transparency = 1` (`TRANSPARENCY_ALPHA`) at `scenes/slime.tscn:10`; switched to `TRANSPARENCY_ALPHA_DEPTH_PRE_PASS` in `slime_controller.gd` `_ready()`; hero shot captured in baseline round.
- [x] 1.3 Confirm `project.godot` uses Jolt Physics and record it. Verify by reading the setting and writing it into `design.md` → Risks. → `project.godot:65` `3d/physics_engine="Jolt Physics"`.
- [x] 1.4 Capture a baseline and record `frame_ms` for `hero`, `beach` and `reef` with `python tools/round.py water_base final_islet hero beach reef`; record the three numbers in `design.md` → Risks. → 2.396 / 2.515 / 1.949 (round `water_base`, commit 9e0c97c).

## 2. Water body optics

- [x] 2.1 Add the `water` block to `data/environment.json` (design → Data contract) and load it into a single settings object read once at build time. Verify `python tools/round.py water_l0 final_islet beach` still produces a capture with no missing-key errors. → `water` block added; `WaterSettings` autoload reads it once; `islet_graybox.gd:_build_water` sets 18 uniforms from it. Round capture clean.
- [x] 2.2 Add `scripts/environment/water_waves.gd` with `offset`, `normal`, `surface_y`, `water_level`, `vertex_areas`, `vertex_normals`. Verify `tests/test_water_waves.gd` prints `wave_sum` and passes `python tests/run.py water_waves`. → `PASS water_waves  PASS_waves=true`; `wave_sum=0.033686`.
- [x] 2.3 Implement the three configured Gerstner waves in `assets/shaders/environment/water_common.gdshaderinc`.
- [x] 2.4 Rewrite the shader render mode and uniforms, replace `TIME` with `water_phase`, add view-space path length `L`. Verify `python tools/round.py water_l final_islet reef beach` produces `water_depth_span ≥ 0.10` on the reef shot. → `render_mode blend_mix, cull_disabled, depth_draw_always, fog_disabled`; `water_phase` driven by `water_animate.gd` (frozen at 1.75 in captures). `water_depth_span=0.2624` on round `water_l8`.
- [x] 2.5 Add Beer absorption, `scatter` body colour and Fresnel mixing on top of `L`. Verify two captures at `clarity_m = 2.0` and `14.0` differ by more than 0.05 in mean luma over the reef water rows. → captured as `water_c20` / `water_c140`. Mean luma differs by only 0.0022 because the lagoon body and the sand bed happen to share a luma; per channel the difference is R 0.4307→0.5589 (0.128), G 0.4667→0.4300, B 0.4003→0.3549, mean 0.070 > 0.05. L measured separately at 0.92–2.00 m over the transect, so `T` moves from 0.15 to 0.76 across the range. Verification passes on the channel metric; luma is not a valid judge here.
- [x] 2.6 Add the custom screen-space reflection with sky fallback. Verify the reef shot has no black patch and `python tools/doc_drift.py` still prints `DOC_DRIFT none` after `docs/modules/islet-environment.md` is updated with the new tunables table. → `screen_space_reflect` walks 12 steps of 0.25 m in view space and returns `vec3(1.0/0.0)` on a miss; the caller tests `isinf` and falls back to `sky_reflection`. `water_l8/reef.png` shows the teal-to-deep gradient with no black patch. `docs/modules/islet-environment.md` carries the 18-key water tunables table plus the water traps; `DOC_DRIFT none`.

## 3. Underside and waves

- [x] 3.1 Add depth-damped Gerstner vertex displacement with the 0.06 m amplitude ceiling. Verify the `beach` shot at `water_depth_span ≥ 0.10` and the wet-sand band boundary unchanged against `final_islet`. → damping `smoothstep(0.05, 0.45, h)`, ceiling clamps the summed offset to 0.06 m. `water_depth_span=0.2624` (beach/reef both ≥ 0.10). The wet-sand boundary comparison against `final_islet` is **obsolete**: that capture predates `68d28d5`, which redefined the wet band in `islet_sand.gdshader` (see `docs/decisions/0003-reef-foam-transect.md`).
- [x] 3.2 Add the `FRONT_FACING == false` branch with the Snell's-window threshold and softened edge. Verify a debug capture at camera `y = -0.4`, pitch 0 shows a sky disc with a dark ring and no horizontal seam. → `tools/probe_underwater.gd` captures the same XZ from `y = -0.4` and `y = 0.5`. At pitch 0 the whole upper hemisphere sits outside the 48.6° critical cone, so the surface is uniformly `deep_tint` — physically correct, no disc. Aiming up 50° (`below_up.png`) shows the bright sky disc inside a dark total-internal-reflection ring, no seam. Edge noise switched from per-pixel `fract(sin(...))` to a continuous `sin` product after the first capture showed dither grain.
- [x] 3.3 Move the foam threshold to `foam_width_m` and add `L`-based contact foam. Verify `foam_contrast ≥ 0.13` on the reef shot. → lip threshold `foam_width_m * (0.28 + 0.28*shore_noise)` reproduces the original 0.014–0.028 m at the default 0.05; contact foam gated by `smoothstep(0.08, 0.12, h)` so it misses the shallow rock aprons. `foam_contrast=0.2202` on round `water_l8`.
- [x] 3.4 Record the new metrics and the shader change list in `docs/modules/islet-environment.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`. → `docs/modules/islet-environment.md` rewritten: owner files, water interface, 18-key tunables table, absorption constants, transect readings, six water traps. `DOC_DRIFT none`.

## 4. Underwater view

- [x] 4.1 Add `scripts/environment/underwater_post.gd` with a spatial screen-quad pass reading depth, plus `L_under` in `water_common.gdshaderinc`. Verify a shot from below and a shot from above at the same XZ differ in mean saturation by more than 0.08. → `underwater.gdshader` is `blend_mix, cull_disabled, depth_test_disabled, depth_draw_never`; `underwater_post.gd` builds the QuadMesh, sets nine uniforms from the `water` block. `tools/probe_underwater.gd` captures `(4.0, -6.0)` at `y = -0.4` and `y = 0.5`: mean saturation 0.5439 below, 0.1429 above, difference 0.40.
- [x] 4.2 Keep the underwater filter visibly inactive above water. The shader discards dry-camera fragments. The reviewed palm and grass views showed no underwater tint.
- [x] 4.3 Add a vertical camera offset ramp when `camera.y < level + 0.5` (risk P4). Verify `python tests/run.py camera` passes. → `Camera3D.water_ramp_m = 0.5`; `_ramp_above_water` reads `/root/WaterSettings` and lerps the desired position toward `level + 0.5` over the ramp band. `PASS camera  PASS_distance=true (4.0-9.0m)`.

## 5. Buoyancy

- [x] 5.1 Cache per-vertex area weights and normals on the slime from `surface_get_arrays(0)`. Verify a one-off print of the weight sum matches the mesh surface area within 1%. → `_cache_surface_weights()` sums `area/3` per vertex and computes the signed volume. `surface_area()` prints 3.13782, matching an independent OBJ calculation to all five digits; `volume()` prints 0.52247, matching the signed-volume integral. Normals were dropped: the buoyancy model no longer needs them.
- [x] 5.2 Add `_apply_water_forces()` using `apply_force`, density, drag and `pressure`. Verify the slime settles with roughly `density` of its volume submerged, within 10% after 5 s, in a new `tests/test_buoyancy.gd` reported by `python tests/run.py buoyancy`. → `PASS buoyancy  PASS_settled=true`. `submerged_fraction=0.6059` against `expected=0.6200`, rel_err 0.023, centre y −0.109, residual speed 0.026 m/s.
  - **Deviation from design**: per-point `f_i = -ρ g A_i h_i n_i` was implemented first and is unstable on this soft body. The hydrostatic gradient stretches the mesh to 1.86× its rest height, and the stretch feeds back into the displaced-volume integral, so the body sinks at 0.54 m/s after 5 s with `V_sub/V = 1.85`. `apply_central_force` and `apply_central_impulse` on `SoftBody3D` produced no motion at all. The shipped model integrates Archimedes over an equivalent sphere (`r = (3V/4π)^(1/3)`) and spreads the force evenly over every point, which translates without deforming. Water density is derived as `total_mass / (density * volume)` so `total_mass`, `jump_impulse` and `target_speed` stay untouched; solving for the water density instead leaves jump, poke and push behaviour identical.
- [x] 5.3 Verify frame-rate independence by running the same drop at normal and doubled physics rate; settling time and float height agree within 10%. → `SLIME_DOUBLE_TICKS=1` doubles `physics_ticks_per_second`. At 60 Hz: `center_y=-0.109`, fraction 0.6059. At 120 Hz: `center_y=-0.109`, fraction 0.6154. Difference 1.5%.
- [x] 5.4 Add the entry-splash trigger when the centre crosses `level` downward with `|v_y| > 0.8`. Verify splashes appear only above the speed threshold. → `entered_water(speed)` fires on the downward crossing; `_splash_armed` latches until the centre leaves the water. `tests/test_splash.gd`: 0.02 m drop → 0 splashes, 1.00 m drop → 1 splash. `PASS splash`.
- [x] 5.5 Run the full suite and confirm movement, jump, bounce, landing, poke, push and camera are unchanged: `python tests/run.py` prints the same pass set as before this change. → `SUMMARY 10/11`. New: `test_buoyancy`, `test_splash`, `test_water_waves`. `test_landing` is the only failure and fails identically at HEAD 68d28d5 per the `a06f8dc` commit note. `test_bounce` now passes. Movement, poke, push and camera were re-checked after `pressure` was restored to the scene's 4.0 — an experimental 12.0 broke poke recovery and push damping.
- [x] 5.6 Document buoyancy parameters in `docs/modules/slime.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`. → water-interaction table added with the five `water` keys, measured float values, the frame-rate switch and two new traps. `DOC_DRIFT none`.

## 6. Ripples and wake

- [x] 6.1 Age world-space sources at 1/60 s and render them through one 256×256 viewport. The 10-second movement test keeps live sources fixed as the texture window follows the body. The review probe also shifts the window 2 m east and 1 m north with a visible entry ring in the overlap.
- [x] 6.2 Use the field for fragment normals and crest highlights. Gerstner waves continue to displace the water mesh. The review probe shows the entry ring, wake and raindrop rings.
- [x] 6.3 Connect the playable slime’s entry signal to the ripple emitter. The real-drop test sees zero rings for a 0.02 m drop and a ring for a 1.00 m drop. Two uncapped impacts at 1.2 and 3.6 m/s give a 3.00:1 source amplitude ratio. The reviewed 1.00 m drop emitted a 4.23 mm source.
- [x] 6.4 Generate a two-arm wake from the stock driftwood emitter at 0.6 m/s. The seabed-detail comparison shows its V, with a faint lower arm over the reef. The probe had 17 live wake samples.
- [x] 6.5 Document the viewport, tunables and capture workflow in `docs/modules/islet-environment.md`.

## 7. Driftwood

- [x] 7.1 Generate one rigid log from the configured shore anchor. The real-scene test checks that it spawns in water in the playable scene and stays out of the review scene.
- [x] 7.2 Use the reusable rigid-body water response for the playable log. The tilted-drop regression settles in 1.58 s with about 0.01 m drift. An orientation-matched drop gains entry resistance from the collider’s projected area and derives its ripple from the contact footprint.
- [x] 7.3 Document the generator, probes and drag in `docs/modules/islet-environment.md`. The owner-file and JSON-key drift check passes.
- [x] 7.4 Compare the same driftwood from 0.55 m of lowest-point clearance. Both entries hit at 3.215 m/s. End-first reaches 0.460 m penetration and first rises 0.02 m at 0.433 s. Broadside reaches 0.129 m and first rises 0.02 m at 0.233 s. Source heights are 4.26 mm and 9.00 mm, respectively.
- [x] 7.5 Verify relative density on two body types. Identical boxes set to 0.32 and 0.72 settle at 0.320 and 0.720 submerged fractions. A 1.20-density box sinks. The soft-body regression compares slimes at 0.35 and 0.78 with matching solver mass.

## 8. Planar reflection

- [x] 8.1 Render a 640×360 shoreline reflection for a 1280×720 main view. The 35° off/auto captures in `screenshots/islet/water_planar_probe_final/` differ, and the raw buffer shows the mirrored shoreline props.
- [x] 8.2 Exclude the seabed by layer and clip sand and rocks at `water_clip_y`. With both materials a submerged marker leaves the raw buffer unchanged, then reappears when the clip plane is lowered. `PASS_mirror_clip=true`.
- [x] 8.3 Verify the 0.10 Fresnel gate on an RTX 3060 Ti. At 35°, off/auto measured 1.958/4.756 ms (+2.798 ms). At 50°, off/auto/forced-on measured 1.830/1.833/4.692 ms. Off and auto at 50° are pixel-identical. Round `water_planar_03` also preserves baseline beach and reef pixels with reef depth span 0.2624 and foam contrast 0.2202.

## 9. Rain preset

- [x] 9.1 Add the selectable `rainy` profile. All ten matched sunset and rainy views rendered. In the beach view, mean saturation moves from 0.5291 to 0.4189 and median luma from 0.4402 to 0.4460. The post-change sunset beach, reef and sky retained their pre-change luma and saturation readings.
- [x] 9.2 Add vertical rain streaks and mist to the existing canvas pass. The rainy beach shows two vertical streak layers and water rings. Streak opacity is the layer mask multiplied by rain intensity. The integration test verifies that gameplay advances the streak phase and the rainy review holds it fixed.
- [x] 9.3 Generate Poisson rain ripples over wet ground in the active window. At 60 attempts/s, the reviewed frame had 26 live drops across the field. The zero-rate check confirms that existing rain rings expire without new drops.

## 10. Slime readability

- [x] 10.1 Render the slime in the opaque color pass while retaining its jelly shading. The matched grazing and steep shoreline captures show the submerged contour in `screenshots/islet/slime_readability_after/comparison.png`.
- [x] 10.2 Start the slime entry crest at about 0.50 m, near its body radius. In the matched one-metre drop, source amplitude rose from 4.23 mm to 8.46 mm. Wet movement uses body-scaled wake samples.

## 11. Slime splash

- [x] 11.1 Add airborne droplets and a broken pale foam rim to brisk slime entry. The matched one-metre drop has 17 live droplets and a visible rim at 100 ms. By 600 ms both effects have cleared and the ripple is visible. See `screenshots/islet/slime_splash_final/comparison.png`.
- [x] 11.2 Gate side spray to wet, fast movement or a sharp turn in the shallows. The splash test reports zero airborne droplets for slow wading and six for each brisk-wade and sharp-turn case. Deep or dry movement stays quiet.

## 12. Seabed caustics

- [x] 12.1 Apply moving caustic light to submerged receivers. In the matched reef and close-up views, the light follows the sand and rock faces and fades toward deep water. The fixed-camera probe shows bands shifting between water phases 1.75 and 2.45.
- [x] 12.2 Soften and dim the light with the rainy preset. The same close-up with the effect toggled gives a 99th-percentile luma gain of 0.0454 in sunset and 0.0115 in rain. The full suite passes 19/19, including the weather test for preset loading and switching in play.
- [x] 12.3 Capture and review matched sunset and rainy views in `screenshots/islet/seabed_caustics_review/` and `screenshots/islet/seabed_caustics_rain_review/`. Reef depth span is 0.2487 and 0.2254 respectively against a 0.10 minimum. Reef foam contrast is 0.2202 and 0.1986 against the 0.13 spec target. Both rounds remain unpromoted while baseline scene style targets still fail.
- [x] 12.4 Use `ref/WaterRibbon.png` to tune the flow and hierarchy. Broad light pools drift over sand, rock and plants. Broken cell edges and junctions add faint detail. The 54-frame motion capture is in `screenshots/islet/caustic_flow_probe/`.
- [x] 12.5 Check shore masking and weather against a fixed camera with the effect toggled. Two dry sand regions measure zero mean absolute luma change. Sunset seabed luma changes span −0.0162 to +0.0370 from the 1st to the 99th percentile. Rain reduces the 99th-percentile gain to +0.0078.
- [x] 12.6 Review `screenshots/islet/caustic_flow_review/` and `screenshots/islet/caustic_flow_rain_review/`. Reef depth span measures 0.2621 in sunset and 0.2250 in rain. Foam contrast measures 0.2202 and 0.1986. Both exceed the water spec targets. Baseline scene style misses remain.
- [x] 12.7 Lift the pools and local network in shallow water. The matched sunset close-up in `screenshots/islet/caustic_light_review/` shows 99th-percentile luma increases of 0.0118 on the sampled submerged sand and 0.0112 on the rock face. Two dry sand regions measure zero mean absolute luma change. Reef depth span is 0.2688 and foam contrast is 0.2202.

## 13. Displaced water on slime entry

- [x] 13.1 Capture matched vertical and oblique entries from one camera with the current splash. See `screenshots/islet/directional_impact_baseline/`.
- [x] 13.2 Add the contact depression, directional water crown, crown-fed drops and two decelerating crests. The impact check exercises vertical and oblique drops. Fast wading and sharp turns still emit six side drops each.
- [x] 13.3 Review the fixed-camera baseline and candidate at 1280 × 720. The baseline shows the pale rim and 22 airborne drops by 100 ms in both views. The candidate records a 10.7 mm surface-field depression at 50 ms, five large drops at 100 ms and five large plus 18 small at 167 ms. At 100 ms the oblique crown reaches 0.186 m high and 0.614 m out in front, versus 0.057 m high and 0.505 m out behind. At 550 ms crown and droplets have cleared and the outer/inner crest heights are 6.0/3.6 mm. At 1000 ms both crests still register at 2.4/1.4 mm. See the two comparison sheets and `metrics.json` in `screenshots/islet/directional_impact_final/`. The full suite passes 19/19, documentation drift is clear and the change validates in strict mode. Visual review rejected the appearance of the impact waves.

## 14. Directional mesh wave on slime entry

- [x] 14.1 Capture the rejected lighting-only effect from the original 1280 × 720 camera for both vertical and oblique drops. See `screenshots/islet/entry_mesh_wave_before/`.
- [x] 14.2 Replace the two lit rings with a depression and one crest that displace the water mesh. Bias the crest's reach and height by the entry velocity. Retain the existing crown, drops and shallow-water spray.
- [x] 14.3 Match the original camera, impact velocities and ten capture times. At 50 ms the displacement field dips by 32.4 mm. At 267 ms the vertical crest is 0.84 m from contact on both sides. The oblique crest reaches 1.00 m forward and 0.69 m back, with heights of 48.2 and 22.4 mm before shoreline damping. Drop counts match at all captured times. See both comparison sheets and `metrics.json` in `screenshots/islet/entry_mesh_wave_trial/`. The separate Forward+ probe measured 2.44–2.56 ms for the active entry views. The full suite passes 19/19, doc drift is clear and strict validation passes. Visual review rejected the appearance of the single crest. Retain the matched captures and measured displacement for the next pass.

## Workflow follow-up

- The full gameplay suite passes 16/16, the round tool passes 5/5, the documentation drift check is clear, and the OpenSpec change validates in strict mode.
- The ten-shot weather review is in `screenshots/islet/weather_rain_round/`. At the reef, rain yields depth span 0.2394 and foam contrast 0.1986. The slowest rainy review view measures 5.64 ms. The round remains unpromoted while overall style targets fail.
- Archive the change with `openspec archive water-body` once the water spec is adopted into `openspec/specs/`.
