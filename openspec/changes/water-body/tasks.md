# Tasks

## 1. Probes (blocking facts)

- [ ] 1.1 Print `get_point_transform` against `global_position` for vertex 0 and record whether the value is local or world space; write the answer into `design.md` → Risks. Verify with `python tests/run.py movement` still passing.
- [ ] 1.2 Check the slime material's transparency mode and record it; if alpha-blended, switch to opaque or `depth_prepass_alpha`. Verify the value appears in `design.md` → Risks and the slime still renders in the `hero` shot.
- [ ] 1.3 Confirm `project.godot` uses Jolt Physics and record it. Verify by reading the setting and writing it into `design.md` → Risks.
- [ ] 1.4 Capture a baseline and record `frame_ms` for `hero`, `beach` and `reef` with `python tools/round.py water_base final_islet hero beach reef`; record the three numbers in `design.md` → Risks.

## 2. Water body optics

- [ ] 2.1 Add the `water` block to `data/env.json` (design → Data contract) and load it into a single settings object read once at build time. Verify `python tools/round.py water_l0 final_islet beach` still produces a capture with no missing-key errors.
- [ ] 2.2 Add `scripts/env/water_waves.gd` with `offset`, `normal`, `surface_y`, `water_level`, `vertex_areas`, `vertex_normals`. Verify `tests/test_water_waves.gd` prints `wave_sum` and passes `python tests/run.py water_waves`.
- [ ] 2.3 Add `assets/shaders/env/water_common.gdshaderinc` mirroring the same Gerstner sums. Verify a shader probe of the same `(p,t)` agrees with the GDScript value within 1e-3.
- [ ] 2.4 Rewrite the shader render mode and uniforms, replace `TIME` with `water_phase`, add view-space path length `L`. Verify `python tools/round.py water_l final_islet reef beach` produces `water_depth_span ≥ 0.10` on the reef shot.
- [ ] 2.5 Add Beer absorption, `scatter` body colour and Fresnel mixing on top of `L`. Verify two captures at `clarity_m = 2.0` and `14.0` differ by more than 0.05 in mean luma over the reef water rows.
- [ ] 2.6 Add the custom screen-space reflection with sky fallback. Verify the reef shot has no black patch and `python tools/doc_drift.py` still prints `DOC_DRIFT none` after `docs/modules/islet-env.md` is updated with the new tunables table.

## 3. Underside and waves

- [ ] 3.1 Add depth-damped Gerstner vertex displacement with the 0.06 m amplitude ceiling. Verify the `beach` shot at `water_depth_span ≥ 0.10` and the wet-sand band boundary unchanged against `final_islet`.
- [ ] 3.2 Add the `FRONT_FACING == false` branch with the Snell's-window threshold and softened edge. Verify a debug capture at camera `y = -0.4`, pitch 0 shows a sky disc with a dark ring and no horizontal seam.
- [ ] 3.3 Move the foam threshold to `foam_width_m` and add `L`-based contact foam. Verify `foam_contrast ≥ 0.13` on the reef shot.
- [ ] 3.4 Record the new metrics and the shader change list in `docs/modules/islet-env.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.

## 4. Underwater view

- [ ] 4.1 Add `scripts/env/underwater_post.gd` with a spatial screen-quad pass reading depth, plus `L_under` in `water_common.gdshaderinc`. Verify a shot from below and a shot from above at the same XZ differ in mean saturation by more than 0.08.
- [ ] 4.2 Confirm the pass is a no-op above water. Verify two identical above-water captures with the pass enabled and disabled are byte-identical.
- [ ] 4.3 Add a vertical camera offset ramp when `camera.y < level + 0.5` (risk P4). Verify `python tests/run.py camera` passes.

## 5. Buoyancy

- [ ] 5.1 Cache per-vertex area weights and normals on the slime from `surface_get_arrays(0)`. Verify a one-off print of the weight sum matches the mesh surface area within 1%.
- [ ] 5.2 Add `_apply_water_forces()` using `apply_force`, density, drag and `pressure`. Verify the slime settles with roughly `density` of its volume submerged, within 10% after 5 s, in a new `tests/test_buoyancy.gd` reported by `python tests/run.py buoyancy`.
- [ ] 5.3 Verify frame-rate independence by running the same drop at normal and doubled physics rate; settling time and float height agree within 10%.
- [ ] 5.4 Add the entry-splash trigger when the centre crosses `level` downward with `|v_y| > 0.8`. Verify splashes appear only above the speed threshold.
- [ ] 5.5 Run the full suite and confirm movement, jump, bounce, landing, poke, push and camera are unchanged: `python tests/run.py` prints the same pass set as before this change.
- [ ] 5.6 Document buoyancy parameters in `docs/modules/slime.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.

## 6. Ripples and wake

- [ ] 6.1 Add the 256×256 ping-pong height field with texel-snapped origin and fixed 1/60 s stepping. Verify two repeat captures of the ripple debug output are byte-identical.
- [ ] 6.2 Wire the field into the water shader as a displacement and a derived normal. Verify the water surface shows the injected rings in a debug capture.
- [ ] 6.3 Implement the source-parameter table (radius, speed, wavelength, amplitude, lifetime, ring count). Verify two entries at one third and full speed produce a 3:1 peak amplitude ratio within 15%, reported by `tests/test_ripples.gd`.
- [ ] 6.4 Add the driftwood wake emitter at 0.1 s intervals above 0.15 m/s. Verify a V-shaped wake is visible in the `seabed_detail` capture.
- [ ] 6.5 Record the ripple tunables in `docs/modules/islet-env.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.

## 7. Driftwood

- [ ] 7.1 Add `log_mesh()` to the asset generator and spawn one log from `props.driftwood_xz`, gated behind `playable`. Verify no review capture contains the log.
- [ ] 7.2 Add five probe-point buoyancy and linear drag to `scripts/env/driftwood.gd`. Verify a drop from 0.3 m settles within 2 s, lists under 35° and drifts under 0.5 m over 10 s, reported by `tests/test_driftwood.gd`.
- [ ] 7.3 Document the prop in `docs/modules/islet-env.md`. Verify `python tools/doc_drift.py` prints `DOC_DRIFT none`.

## 8. Planar reflection

- [ ] 8.1 Add `scripts/env/water_reflection.gd` with a half-resolution SubViewport, mirrored camera and shader-side horizontal flip. Verify the reflection appears in a capture at 35° pitch.
- [ ] 8.2 Add the `water_clip_y` discard to terrain, seabed and rock shaders. Verify no bed geometry appears in the reflection texture.
- [ ] 8.3 Gate the tier on `planar_min_fresnel` computed from camera pitch. Verify the tier is off at 50° and on at 35°, and record the `frame_ms` difference for both.

## 9. Rain preset

- [ ] 9.1 Add the `rainy` block to `data/render.json` and a `weather` key selection in `islet_sunset.gd`. Verify the `beach` shot under `rainy` differs from `sunset` and the `sunset` capture is unchanged.
- [ ] 9.2 Add rain streaks and mist to `islet_post.gdshader`. Verify streaks are vertical and their alpha follows `intensity`.
- [ ] 9.3 Wire Poisson rain ripples at the configured intensity. Verify a zero-intensity capture matches a clear-weather capture byte for byte.

## Workflow follow-up

- Run `python tests/run.py`, `python tools/doc_drift.py` and a full ten-shot capture; paste the metric line.
- Archive the change with `openspec archive water-body` once the water spec is adopted into `openspec/specs/`.
