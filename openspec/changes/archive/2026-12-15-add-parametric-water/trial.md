# Island water trial · 2026-12-14

> Historical prototype only. The commands, measurements and status below describe the earlier build. They are not acceptance evidence for the [Crest source port](proposal.md).

Working tree based on c4a95e5. Godot 4.7.2 mono, Forward+, Vulkan, RTX 3060 Ti. This is a candidate for player review. The old FFT is available with `SLIME_BASELINE_FFT=1`. The new implementation uses the Crest 5 spectrum design with Godot compute shaders and the island contact solver. No Unity runtime is required.

## Reproduction

Use a fresh label for each run. Local evidence is under `screenshots/islet/<label>/`. The command examples use the project console executable on PATH.

```powershell
godot --path . --fixed-fps 60 --script res://tools/review_sea.gd -- trial_profiles
godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- trial_swell swell
python tools/review_shelf.py screenshots/islet/trial_swell/metrics.json
godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- trial_release release
godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- trial_hull hull
godot --path . --fixed-fps 60 --script res://tools/probe_wake.gd -- trial_river river
```

See [water controls and trial switches](../../../../docs/modules/water.md#sea-controls). The motion probes record camera pose, body positions, headings and sample ticks. Review photos and tuning runs are local and have not been promoted.

## Spectrum and appearance

- Control labels are sea0 and sea0_{swell,cruise,steering,release}. These use the previous GodotOceanWaves generator with the island solver after removing the third-party contact path. Both generators use seed 1234. Their random phases and original directional distributions differ.
- At the offshore sample, the original four-second trace spanned −55.23 to +59.55 mm. Lagoon in sea16_swell spanned −63.36 to +51.49 mm. Storm in sea1_storm spanned −299.09 to +303.38 mm. This sample demonstrates the removal of the ambient ceiling. It does not bound all phases or presets.
- In sea24_bands, the frozen phase is 1.75 s. Muting the shortest octave reduced the standard deviation of adjacent horizontal luminance differences from 2.06 to 1.38 on the central crop (8-bit). The 4–8 m isolated band turns with heading. No obvious tile seam was visible. Chop was subtle in this camera.
- sea0 → sea14 on the same hero and reef cameras. Hero median luminance 0.4460 → 0.4441, 64 draws in both. Reef water depth span 0.3019 → 0.2826 and foam contrast 0.1938 → 0.2132. The submerged reef is still readable. These are intermediate stills before the final local packing change.

## Interaction

- sea17_cruise, sea18bare_cruise and sea21_cruise isolate packing with spray, reflection strength and foam disabled (`SLIME_BARE_WAKE=1`). At tick 90 the raw maximum at the skin was 93.4 mm. The largest forward packed crest changed from 62.0 to 87.6 to 88.1 mm. These probe locations differ. Linear encoding alone failed release. The retained ±128 mm encoding preserves weak-wave emphasis and approaches linear displacement at high crests.
- sea21fine_cruise doubles the plane resolution on each axis (`SLIME_FINE_GRID=1`). At the normal gameplay angle the unassisted bow looked similar, so retain 320 cells. sea26sharp_cruise shifted vertices towards increasing height by at most 0.45 cell. The additional gradient fetches made little visible difference at ticks 60 and 90. The change was removed.
- With `SLIME_RADIAL=1`, sea25radial_cruise forces every sector to the same radius. Its tick-90 forward crest was 87.6 mm vs 88.1 mm with the measured contour. The circular and deformed cases look similar for this near-round swim. This does not establish an advantage under strong flattening.
- sea19_release passed. At tick 93 the stern rose 27.17 mm vs 22.17 mm in the control. Visible rim lift at tick 99 was 5.21 px vs 4.49 px. The gel offset settled to −3.41 mm by tick 180. sea19_steering covered braking, turns, arcs, taps and reversals. sea19_impact covered straight and oblique entry.
- sea19_hull uses a 1.26 × 0.26 × 0.58 m box with an offset centre of mass and an extra impulse at tick 100. The hull remained upright. Median and P95 query ages were three physics ticks. The support test keeps half volume submerged for 0°, 45° and 90°, with projected areas 0.731, 0.623 and 0.151 m². The probe is a test fixture. No playable boat was added.
- With `SLIME_CROSS_WAKE=1`, sea27active_hull crosses a swimmer and a loaded hull without contact. Minimum sampled centre separation was 1.90 m. At tick 200 the hull centre was 18.45 mm higher than in the solo sea22h_hull run. With `SLIME_PASSIVE_HULL=1`, sea27passive_hull omitted the hull boundary momentum. The swimmer's sampled lift changed by 3.30 mm at tick 120 and its centre height differed by 4.72 mm at tick 140. Keep the area-weighted force and long-term settling checks open.
- sea19_river sampled 1,365 dry headland cells with zero discharge and tracer. Peak lateral velocity was 0.521 m/s and peak downstream velocity 0.799 m/s. Check long-duration prop drift and tracer paths before accepting River.

## Shore, lighting and foam

- sea11_swell exported the east beach bed. In the separate 1D trial the resting surface stayed still, the tapered pulse reached 46.3 mm above mean level and drained in both fixed and shifting domains. Absolute balance residual including boundary exchange was below 2e−16 m². The sheltered pulse did not cross the first dry cell.
- sea22s_shelf used the experimental 2D wet front. The sampled transect reached 24.8 mm above mean level, including after recentering. At tick 410 there was no remaining above-shore column thicker than 1 mm. This transect does not establish full 2D conservation. Keep the trial opt-in until the offshore relaxation, boundary exchange and dry-cell budget are quantified.
- sea22_under and sea23_native cover the underwater, upward, above-water and crossing views. Underwater visibility is short. Reflection outside the transmission window falls back to deep tint when the ray misses the screen. The planar camera still mirrors about the mean level.
- sea22dark_cruise and sea22bay_cruise used reduced lighting in the probe. The luminous wake followed disturbed foam and the surrounding bay stayed dark. Both runs finished at (6.803, −0.044, −3.010) m. Check decay after stopping in a longer night replay.

## Serial viewport timing

sea23_control and sea23_native ran consecutively with the same camera. Each row uses 60 post-warmup frames. P95 and median cover the measured viewport. Texture bytes cover the renderer. These are not total GPU frame costs or isolated FFT timings.

| Profile | Median ms | P95 ms | Peak texture bytes |
| --- | ---: | ---: | ---: |
| Original island | 3.846 | 4.790 | 264271360 |
| Lake | 3.800 | 4.633 | 266376192 |
| Lagoon | 3.807 | 4.602 | 266376192 |
| Ocean | 3.874 | 4.628 | 266376192 |
| Storm | 3.871 | 4.759 | 266376192 |
| River | 3.879 | 4.525 | 266376704 |
| Bioluminescent Bay | 3.878 | 4.657 | 266376704 |

## Historical test results

The full verification run passed 20 Python tests and 50 of 54 gameplay cases during development. Homestead failed partial berry processing. The island cycle, phase three and phase two kiln cases failed the clay return. Separate c4a95e5 controls reproduced the zero berry progress and the return ending at z = 3.706 m. The isolated berry control also reported a shader include error. No thresholds were changed.

After later edits, fixed-step checks passed for sea_profile, water_waves, buoyancy, islet, water_entry, driftwood, ripples, splash, water_menu and island_playground. The separate sea_support check passed equal displacement, projected area and delayed-query handling. The analytic renderer launched.


## Native water comparison

Run `./run-slime.ps1` for native Lagoon or `./run-slime.ps1 -LegacyWater` for the retained GodotOceanWaves renderer and previous wake treatment. The switch applies to one launch. Both runs use the current island, shared interaction grid and light rig. The comparison does not recreate a historical checkout.

For matched captures set `SLIME_PLAY_WATER_REVIEW=1` and use `--fixed-fps 60` with `tools/review_sea.gd` and the cruise mode of `tools/probe_wake.gd`. Set `SLIME_BASELINE_FFT=1` only for the control. Local ocean runs were finalSeaold and finalSeanew. Swim runs were compare_old_cruise and nativeB_cruise. The paired edit is in `screenshots/islet/water_comparison/water.mp4`. Camera, sunlight and scripted movement match. Wave phases differ. Supplementary spray is hidden for the swim comparison.

Look for a readable bow crest, separated trails and continuous near-field highlights. The native surface filters slopes by footprint and displacement Jacobian, with more short-wave energy in Lagoon. Contact pressure moves the surface and shear concentrates the foam. At cruise tick 90 the forward crest measured 89.7 mm in the control and 91.1 mm in Lagoon. The larger visible change is the split behind the swimmer. Some foam edges still form regular bands. At release tick 93 the native wake measured 38.97 mm with 4.79 px of lift, then 44.74 mm and 5.35 px at tick 99.

Hero median luminance was 0.4437 with 64 draw calls. Reef foam contrast was 0.2132 and depth span was 0.2806. Player review is pending.
