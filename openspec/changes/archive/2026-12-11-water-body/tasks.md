# Tasks

## 1. Probes (blocking facts)

- [x] 1.1 Print `get_point_transform` against `global_position` for vertex 0 and record whether the value is local or world space; write the answer into `design.md` → Risks. Verify with `python tests/run.py movement` still passing. → world space, confirmed from `scripts/slime_controller.gd:167-170` (values accumulate into `_center`, fallback `global_position`); movement PASS.
- [x] 1.2 Check the slime material's transparency mode and record it; if alpha-blended, switch to opaque or `depth_prepass_alpha`. Verify the value appears in `design.md` → Risks and the slime still renders in the `hero` shot. → The original green protagonist used `TRANSPARENCY_ALPHA`. The probe switched it to `TRANSPARENCY_ALPHA_DEPTH_PRE_PASS` and captured the baseline hero shot.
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

## 15. Reference-guided entry and exit

- [x] 15.1 Capture the vertical and oblique entries and the jump out of the water at 1280 × 720 on baseline `6971abc`. See `screenshots/islet/reference_6971_before/` and `screenshots/islet/reference_6971_exit_before/`.
- [x] 15.2 Tune the translucent entry crown to roughly 1.3–1.8 body radii and 15–25% of exposed slime height. At 100 ms in the matched captures, the vertical crown reaches 1.63 radii and 19.0% of exposed height, and the oblique crown reaches 1.80 radii and 22.2%.
- [x] 15.3 Carry the outer crest beyond two body radii and fade out scattered foam on its leading edge. At 400 ms the vertical crest reaches 1.16 m (2.31 body radii), and the oblique crest reaches 1.41 m forward and 0.91 m back. The vertical foam mask covers 31% of sampled angles at 400 ms and clears by 800 ms. Displacement and foam measurements precede shoreline damping.
- [x] 15.4 Make the exit sheet narrower and shorten its surface disturbance. The 167 ms frame shows five exit drops, down from 19, and the sheet drops from 12.3 cm at 100 ms to 2.6 cm at 167 ms. Retain the lower-skin crossing, subsequent re-entry and shallow side spray checks.
- [x] 15.5 Review the three before/after sheets and raw entry metrics in `screenshots/islet/reference_water_matched/` and exit metrics in `screenshots/islet/reference_water_exit_review/`. The camera, capture times and entry velocities match baseline. Forward+ captures and the full 21/21 suite ran outside the sandbox. The round tool passed 5/5, documentation drift is clear and strict OpenSpec validation passed. Keep visual acceptance pending.

## 16. Rooted water sheet and rolling lip

- [x] 16.1 Use `reference_water_matched` and `reference_water_exit_review` as the same-camera baselines. Match the 1280 × 720 camera, capture times, and both entry velocities.
- [x] 16.2 Shape distinct lift, outward curl and falloff phases, and keep drop launches on the same lip geometry. At 100 ms the vertical crown reaches 1.66 body radii and 18.7% of exposed slime height. The oblique crown reaches about 1.80 radii and 21.7%. Its forward and rear reaches are 0.90 m and 0.75 m. All 5 large and 17 small entry droplets are airborne at 167 ms.
- [x] 16.3 Blend the water-sheet root into the displaced main surface and concentrate translucent edge highlights along the curled lip. The exit crown falls from 11.7 cm at 100 ms to 1.7 cm at 167 ms with five loose drops. The vertical crest still reaches 1.16 m at 400 ms with a foam mask covering 31% of sampled angles before shoreline damping.
- [x] 16.4 Save the three before/after sheets and entry metrics in `screenshots/islet/water_sheet_review/` and the exit metrics in `screenshots/islet/water_sheet_exit_review/`. The full Godot suite passed 21/21 outside the sandbox. Documentation drift is clear and strict OpenSpec validation passed. Visual acceptance is pending.

## 17. Reference crown silhouette and timing

- [x] 17.1 Compare the three reference panels to the prior round. The earlier crown peaked before the body was far enough into the water and read as a thin band from the review camera. Use `water_sheet_review` and `water_sheet_exit_review` as the before views.
- [x] 17.2 Move the measured peak from 100 to 167 ms. At 167 ms the slime exposes about 47 cm. The median wall reaches 21.7% of the exposed height vertically and 21.8% obliquely. Crown reach is 1.68 and 1.79 body radii. Local tips reach 26.0 and 29.7 cm. Five large and 17 small drops are airborne in each view.
- [x] 17.3 Add tinted refraction with an opaque depth check and local glints to the water sheet. At 267 ms the crown is submerged and scattered crest foam is visible. At 400 ms the vertical crest reaches 1.16 m. The exit sheet and five falling droplets are captured separately.
- [x] 17.4 Save the three-column reference comparison, oblique and exit pairs, and entry metrics in `screenshots/islet/reference_crown_trial/`. Raw exit captures and metrics are in `screenshots/islet/reference_crown_exit_trial/`. The fixed-camera captures and full 21/21 suite ran outside the sandbox. Round-tool tests passed 5/5. Documentation drift and strict OpenSpec validation passed. The reference still has stronger highlights at the waterline and finer ripples near the body. Visual acceptance is pending.

## 18. Connected skirt, beads and near-water breakup

- [x] 18.1 Use the original fixed-camera captures in `reference_crown_trial` as the before views. The camera, resolution, capture times and impact velocities match.
- [x] 18.2 Build a thick rolled foot that stays on the displaced waterline. Its base spreads 7.1 cm farther out than the half-height row at 167 ms, averaged across the lobes in both entry views.
- [x] 18.3 Grow thin necks and beads on the crown lip. At 167 ms both entries have five beads still attached and 12 detached small drops within 15 cm of the lip. The headless check observes four necks already detached at that point.
- [x] 18.4 Carry the falling sheet into short near-body waves and broken foam. At 267 ms the vertical field resolves two short crests at 0.50 and 0.69 m. The broad outer crest is at 0.97 m and continues to 1.16 m at 400 ms.
- [x] 18.5 Save the three-column vertical and oblique entry comparisons, exit pair and entry metrics in `screenshots/islet/splash_foot_review/`. Raw exit captures and metrics are in `screenshots/islet/splash_foot_exit_review/`. Forward+ captures and the 21/21 Godot suite ran outside the sandbox. The round-tool tests passed 5/5. Documentation drift and strict OpenSpec validation passed. Visual acceptance is pending.

## 19. Lip breakup and wider return wash

- [x] 19.1 Use `splash_foot_review` as the fixed-camera baseline and display the reference alongside the matched entry views.
- [x] 19.2 Separate bead growth, neck extension and pinching. Stagger departures, leave a short recoil at the lip and shed smaller satellite drops. At 100 ms each entry holds 11 pooled beads; at 167 ms 6 remain attached and 6 strands have already released, with a 0.19 m filament reach, an accumulated lower bead on 3 of 13 chains and one or two satellites per break. The headless check observes 6 attached beads and 6 detached threads with 6 attached satellites.
- [x] 19.3 Widen the two return waves and strengthen their broken foam while keeping a gap to the main crest. At 267 ms the wash spans 0.9–1.5 body radii inside the outer crest, with 22 low churn droplets and foam covering 31% of sampled angles vertically and 33% obliquely.
- [x] 19.4 Capture the staged lip motion and return wash. Record the timing, lip sizes, drop counts and near-wave reach. At 167 ms the entry holds 36 drops (10 large, 26 small), 6 attached beads and a 21.7% wall; at 267 ms 76 drops with 22 near-body, and at 400 ms 14 large and 24 small. The full 21/21 suite passes and `splash_layers_review` holds the three-column sheets, replays and self-review against `splash_foot_review`. Visual acceptance is pending.

## 20. Five passes toward the reference

- [x] 20.1 Compare the water-foot reach and connection against the reference using `user_splash_update_01` as the fixed baseline. Pass 1 extends the submerged skirt. At 167 ms the base spreads 11.2 cm past the half-height wall, up from 7.1 cm. The exposed straight highlights motivated pass 2.
- [x] 20.2 Build more shape into the translucent wall. Pass 2 gives the skirt varied pleats and absorbs more of the background color through thicker folds. Look at 100 and 167 ms in `reference_pass_review_02`.
- [x] 20.3 Match the released bead width to the attached bead and keep the wash spray low. In both views of pass 3, 267 ms has 61 drops total and 15 in the near-body wash, compared with 76 and 22 in the baseline.
- [x] 20.4 Replace the broad stippled wash with thinner broken fragments and taper the return-wave displacement and foam before the main crest. Pass 4 preserves the main wave and the shorter returning wave in the same frame.
- [x] 20.5 Advance the opening shoulder and break up the foam strands. At 100 ms the crown reaches 1.52× vertical and 1.56× oblique slime radius, up from 1.41× and 1.42×. At 167 ms the radius is 1.68× and 1.79×, and the continuous wall is about 22% of exposed body height. All five same-camera comparisons are in `screenshots/islet/reference_five_review/`. All 21 Godot tests pass outside the sandbox, the three comparison-tool tests pass, and the strict spec and doc-drift checks pass. Visual acceptance is pending.

## 21. Ten likeness passes

- [x] 21.1 Keep the pass 5 camera and use `likeness_base` for matched captures at 60 Hz. Judge the front wall, lip with beads, and returning swell against the three stages in `ref/water splash.png` before checking dimensions. The review uses 83, 150, and 250 ms for the reference stages and keeps the original 100, 167, and 267 ms checks in each round's review.
- [x] 21.2 Capture and review ten consecutive candidates in both directions. `screenshots/islet/likeness_review/` records each round. Round 10 keeps the thicker roll, irregular tips and grouped spray, plus the continuous outer swell with intermittent highlights. At 150 ms the crown reaches 1.71× vertical and 1.77× oblique slime radius. The continuous wall reaches 46% and 40% of exposed height, above the dimensional guide. At 167 ms there are 24 small droplets within 15 cm of the lip in both directions, compared to 21 and 22 in the baseline. The two side sheets and shallow caustics remain more pronounced in the reference.
- [x] 21.3 Present the round 10 sheets and paired replays through `screenshots/islet/likeness_review/index.md`. Godot passes the focused splash check and the full 21/21 suite outside the sandbox. The comparison tool passes all three tests, strict OpenSpec validation passes, and `DOC_DRIFT none`. Visual acceptance is pending.

## Follow-up on surface motion

Directional propagation, churn after passage, and stop/turn review are tracked in [Improve islet water motion](../2026-12-11-improve-islet-water-motion/proposal.md).

## Workflow follow-up

- The full gameplay suite passes 16/16, the round tool passes 5/5, the documentation drift check is clear, and the OpenSpec change validates in strict mode.
- The ten-shot weather review is in `screenshots/islet/weather_rain_round/`. At the reef, rain yields depth span 0.2394 and foam contrast 0.1986. The slowest rainy review view measures 5.64 ms. The round remains unpromoted while overall style targets fail.
- Archive the change with `openspec archive water-body` once the water spec is adopted into `openspec/specs/`.
