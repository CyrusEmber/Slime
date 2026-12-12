## Shared inputs

A released crown keeps its launch dimensions, direction and elapsed drift time. Forward+ uses a moving 256×256 grid of elevation, horizontal discharge and tracer mass. An asynchronous buffer holds 32 samples of elevation, velocity and breaking strength. The field receives up to four impulses per tick from spin launches and landings. For the fallback push profile the field receives the travel velocity in `shapes.yz` and the body speed in `footprints.x`. A speed of zero marks the free radial wave. Existing crossing and rigid footprint inputs keep their meanings.

## Integration order

- [x] 1. In `scripts/environment/water_crown.gd`, `water_spray.gd` and `assets/shaders/environment/splash_sheet.gdshader`, shape the bow and let the released rim travel as it falls. Verify lip travel and clearance in `tests/test_splash.gd`.
- [x] 2. Implement the wave profile in `assets/shaders/environment/ripple_field.gdshader` and the breaking surface in `islet_water.gdshader` against the shared inputs. Check the trail in a fixed camera.
- [x] 3. Wire both steps through `scripts/environment/water_ripples.gd`. Run the suite and compare steering and directional replays. Record the result in the islet module and round index.
- [x] 4. Couple the GPU field and moving waterline to the connected rim, released jets and droplet impacts. Keep the ambient waves and gameplay water level independent.
- [x] 5. Check uneven lift and separate landing events. Record the fixed-camera replays and moving-window observations in the water review.
- [x] 6. Keep mature crests on their original axes. Check the gradual bend and the different responses to sustained moderate and high speeds.
- [x] 7. Transport broken foam with the wake current. Compare the trail, directional wave bands and low mirror view at matching times and camera positions.
- [x] 8. Refine the particle curve and thin film. Verify that a braking jet releases its attached bead at the rendered tip. Compare motion and inspect the sampled rim in Blender.
- [x] 9. Match the lower film to the waterline. Carry the foam through the returning currents and check the direction of rotation, persistence after braking and continuity across window shifts.
- [x] 10. Compare the outgoing wave in a wide, six-second stop. Check the wider bow and the secondary spray on landing in a low view and a turn.
- [x] 11. Measure rotation at the waterline. Check side spray alongside a swimming bow, a straight control and the current after reversing a spin in place.
- [x] 12. Couple pitch and roll to the descending crest and rising film. Compare forward, backward and sideways rolls, then reverse the roll in place.
- [ ] 13. Promote the selected round and archive after visual acceptance.

## Earlier fixed-camera review

Use `tools/probe_wake.gd` with `--fixed-fps 60` and `steering`. Compare `screenshots/islet/bow_flow_base` with `bow_flow_06`. The camera at (4.23, 2.22, 0.90) m uses a 34° vertical field of view and a 1280 × 720 frame. Both sides of each replay sample every third tick at normal speed. The lower comparison uses a 25° field of view and a (0.40, 1.06, 3.72) m offset from the aim point.

| Check | Baseline | Pass 6 |
|---|---:|---:|
| Stop, lip X travel from tick 30 to 39 | −23.0 px | +41.7 px |
| Right turn, old lip X travel from tick 39 to 45 | −2.4 px | +23.3 px |
| Stop, peak sampled forward displacement | 63.8 mm | 59.1 mm |
| Stop, outgoing crest radius at 1 s | 1.31 m | 1.31 m |
| Stop, fixed path height at 2 s | −0.72 mm | +0.31 mm |

1. Separating launch reach from pressure stopped retraction. The lateral sheet became too low.
2. Aligning samples by passage time separated the wake arms. The wing still formed a flat triangle.
3. Shifting more water to the less loaded side connected the lateral fold. The surface reached its 64 mm encoding limit during release.
4. Reducing pressure as the outgoing wave built removed that peak. The lower view showed a fold crossing the cheek.
5. Lowering that fold and adding smaller spray kept the face clear. The wake behind the body still looked smooth.
6. Returning water now folds across the track and highlights follow breaking ridges. The old lip falls as the new one rises in the turn. The arc keeps a continuous leading rise and a short countersteer does not build a reverse sheet. A full reversal leaves the old wake behind. The highest tips remain more angular than in the reference.

The paired GIFs are in `screenshots/islet/bow_flow_review/`. The directional views also cover an oblique drop and a sideways exit. The static hero and beach views still miss the same five baseline targets for saturation, shadow hue, edge density, green share and sand share.

Rechecking the saved metrics with reference targets enabled also flags hue histogram distance and saturation delta. Hero measured 0.590 and 0.106, beach 0.426 and 0.124. The limits are 0.35 and 0.08 respectively. The review remains pending.

## Hybrid motion review

The hybrid candidate supersedes the earlier sampled wake for Forward+. Compare `hydro_steer_base`, `hydro_low_base` and `hydro_dir_base` against the matching `_k` captures. Review files are in `screenshots/islet/hybrid_motion/`. The 12 s video samples every third physics tick and plays at 20 fps. The five steering paths have matching requested velocities, camera poses and capture times. Their maximum measured separation was 0.17 mm.

| Measured behavior | Earlier wake | Hybrid |
|---|---:|---:|
| Stop, lip X travel from tick 30 to 39 | +41.7 px | +54.6 px |
| Turn, old lip X travel from tick 39 to 45 | +23.3 px | +15.6 px |
| Stop, peak forward surface displacement | 59.1 mm | 51.0 mm |
| Stop, outer crest radius at 1 s | 1.31 m | 1.34 m |
| Stop, path height at 2 s | +0.31 mm | +0.17 mm |
| Gradual push, centre lip height at 600 ms | 112 mm | 84 mm |

1. The first contact force flattened the crest against the 64 mm display limit. Reducing it restored a distinct leading ridge. The display now compresses extremes above 40 mm while the solver retains full elevation.
2. The early rim covered too little of the near side. Deflecting flank flow and adjusting lift restored a visible tongue and separated the outward ridges. The first adjustment raised the tongue too far. Lowering the side lift and thinning the film kept the face clear.
3. The two main tips now return independently on landing. With an uneven incoming crest the isolated test observed two landing ticks and seven droplet returns. A live turning probe shifted the tile 143 times while sampling the rim. The final steering run returned finite measurements in all five actions.
4. The lower-speed push initially had prominent foam and a nearly submerged central lip. The last round reduced tracer highlights and lifted the central film with the measured pile-up. The short countersteer retains the moving bow and the complete reversal forms a new one.

The old lip travels less far during the sharp turn. Tips look more angular and the foam is more regular than in `ref/directional splash.png`. Concurrent work changed the slime material and west shore between captures. Compare water motion separately from those changes. The hero and beach views still miss the same seven baseline targets, including both reference deltas. Acceptance is pending.

## Steering and surface review

Compare the `surge_base` and `surge_final` captures for `steering`, `cruise`, `waterline`, `horizon` and `directional`. The paired 16 s replay, stills and measurements are in `screenshots/islet/surge_review/`. Requested velocities and sampled body positions matched for all seven swimming sequences. The captures used the same cameras, 1280 × 720 resolution and 60 Hz simulation on both builds.

| Check | Hybrid baseline | Revised |
|---|---:|---:|
| Active sheet birth ticks during 2 s of straight swimming | 1 | 1, 46, 87 |
| Tip of the growing sheet 0.25 s into a sharp turn | 36.4 cm | 10.7 cm |
| Tip of the falling sheet at the same time | 28.0 cm | 16.6 cm |
| Old lip X travel in the turn from tick 39 to 45 | +15.6 px | +14.8 px |
| Lip X travel after braking from tick 30 to 39 | +54.6 px | +62.7 px |
| Outgoing crest radius at tick 60 | 1.34 m | 1.34 m |
| Fixed path height at tick 120 | +0.17 mm | −0.09 mm |
| Gradual push, centre lip height at 600 ms | 83.5 mm | 57.7 mm |

The tip measurements describe the highest simulated rim point above its root. In the gradual bend the original sheet previously rotated by 51° between ticks 30 and 60. The new run released it along its initial axis and formed successive sheets. In the sharp turn the released heading stayed at −2.1° while the next significant tip grew from 1.5 cm at tick 42 to 38.1 cm at tick 51.

The first motion round separated the crests. The next two adjusted the returning currents and foam. The ambient round spread the wavelengths and directions, then the low view exposed sharp edges in the sky reflection. Projecting the reflected direction and filtering distant slopes softened those edges. A close inspection of the turning wake at tick 45 isolated square seams in the foam noise. Hashing shared corners with integer coordinates removed the seams without extra flow samples.

A moving-window run shifted the grid 143 times during 240 movement ticks. Isolated GPU timestamps were unavailable. Hero and beach still miss the same seven targets as the baseline for saturation, shadow hue, edge density, green share, sand share, hue histogram distance and saturation delta. Some high tips remain pointed compared with the reference. Visual acceptance is pending.

## Film and droplet review

The `film_review` round compares `surge_final` and `film_final` with matched 60 Hz inputs. All seven swimming clips have matching camera settings and sampled body positions. The last four seconds of the 18 s video replay the low-angle stop and the turn at half speed.

| Measurement | Previous | Revised |
|---|---:|---:|
| Largest rim turn at tick 18 | 102.7° | 34.1° |
| Largest rim turn at tick 24 | 100.8° | 31.8° |
| Largest rim turn at tick 30 | 119.4° | 50.3° |
| Rim bends over 65° at tick 30 | 5 | 0 |
| Old lip X travel during turn, ticks 39 to 45 | +14.8 px | +16.2 px |
| Lip X travel after braking, ticks 30 to 39 | +62.7 px | +63.2 px |
| Straight run, sheet birth ticks | 1, 46, 87 | 1, 46, 87 |

Blender measured the angle between consecutive segments of the upper edge at points above 7 cm. See `rim.json`. The metric includes the increased sampling around bends. It excludes the thin neck and bead beyond that edge. At tick 30 the revised sheet retains eight local peaks. The broad film sits lower and the extended jets carry the upper silhouette.

1. Smoothing alone left a sharp triangular shoulder. Sampling the lifted edge for the jet roots and separating the necks from the film gave each tip a rounded end. Restoring central support kept the low-speed push above the existing wading threshold.
2. The first drop shader made the edges uniformly bright. Weighting the highlights toward the sky and tapering the openings in the film softened the outline. The first opening was too wide, so the final pass limits it to the most strained part of the sheet.
3. Each jet now fills from its local head. It can lose fine spray before the larger end bead leaves. The initial contact burst is unchanged.

The mesh has more vertices. A 200-step headless construction probe repeated three times measured median per-run p50 times of 1.38 ms before and 1.43 ms after. Corresponding p95 times were 3.05 and 2.53 ms. These measure CPU mesh array construction only. The same seven static island targets remain out of range. The water is a visual approximation and the thin film can still look pointed as it drains. Visual acceptance is pending.

## Returning wake review

The `wash_review` replay pairs `wash_base` and `wash_final` at 60 Hz, sampling every third tick. All seven sequences matched in requested velocity and sampled body position. The first pass aligned the waterline with the film. Strong shoulder rotation then pulled the foam into long strands. Reducing the force and shortening the displacement memory left more space between patches. The last passes adjusted the highlights along the shear and widened the foot of the film.

| Measurement | Previous | Revised |
|---|---:|---:|
| Peak forward surface displacement | 50.91 mm | 52.43 mm |
| Old lip X travel during the turn, ticks 39 to 45 | +16.2 px | +16.2 px |
| Lip X travel after braking, ticks 30 to 39 | +63.2 px | +63.2 px |
| Outgoing crest radius at tick 60 | 1.34 m | 1.34 m |
| Straight run, sheet birth ticks | 1, 46, 87 | 1, 46, 87 |

In the straight swim the two banks had opposite peak curl at all 31 samples from tick 30 through 120. At a fixed point in the brake sequence the damped offset grew from 5.9 cm at tick 30 to 8.7 cm at tick 75 and fell to 5.6 cm at tick 120. A separate 240-tick bend moved the window 143 times. Across 215,100 samples at matched lake positions, the largest one-step offset change was 22.4 mm with a shift and 21.7 mm without one.

`WakeTurn.blend` contains a separate 120-tick run of the turn with a 5 × 4 m surface patch, film and droplets. It omits the player, broad swell and in-game optics. The low-angle change at the foot is subtle. The same seven static island targets remain out of range. Visual acceptance is pending.

## Wave persistence and spray review

`tide_review` compares `wash_final` with `tide_final`. The new wide stop view uses `tide_base_coast`, captured before the runtime edits on the `wash_review` build. All eight clips matched in camera settings, requested velocities and sampled body positions. The 22 s video begins with the first four seconds of the wide view. The measurements cover the full six seconds.

| Measurement | Previous | Revised |
|---|---:|---:|
| Highest forward crest 2 s after braking | 3.3 mm | 18.0 mm |
| Distance to that crest from the braking point | 3.41 m | 3.56 m |
| Last sample with a forward crest of at least 10 mm after braking | 1.10 s | 3.25 s |
| Surface area at or above 5 mm absolute displacement 2 s after braking | 0 m² | 17.05 m² |
| Straight swim, highest rim point above its root | 57.7 cm | 71.7 cm |
| Straight swim, mean free droplet count per sample | 16.6 | 37.7 |
| Old lip X travel during the turn, ticks 39 to 45 | +16.2 px | +15.4 px |

The wide view measures packed displacement before shoreline attenuation. The count includes free drops that may be hidden in the render. `tide_roll` reduced drag for slow currents, then `tide_front` raised the contrast of shallow crests and tapered the stored flow before sleep. `tide_fan` widened the shoulders and added spray at the two landing points. `tide_fold` varied the lifted edge and allowed high droplets to land under gravity. The turn in `WakeSpray.blend` is a separate 120-tick local water study with the same omissions as `WakeTurn.blend`.

In a separate 22.5 s moving-window test, continuous correction after braking kept the body oscillating above the wake threshold. Releasing control after braking let the field settle. Across 416 shifts the peak free droplet count was 91 of 128. The distant wave stayed below its pre-restart height during the first quarter second after motion resumed. See `restart.json`. The field can now remain active 2.4 s longer after the last push or return. Some tall jets still look pointed at a low viewing angle. Both island views retain the same seven missed targets. Visual acceptance is pending.

## Spin and swim review

`spin_review` supersedes `twist_review` after a separate character display edit changed the project hash. The fixed island views were recaptured. The 16 s video opens with two swims at 2 m/s on the revised build. The paired comparisons use `twist_base_spin` and the previous `tide_final` runs against `twist_motion`. See `motion.json` for matched inputs and camera settings across eleven runs.

| 60 Hz measurement | Straight | Swim with yaw | Swim with roll |
|---|---:|---:|---:|
| Free drops at tick 48 | 17 | 32 | 32 |
| Mean free drops from rotation, ticks 30–60 | 0 | 15.8 | 16.1 |
| Samples with a bow over 10 cm, a side sheet and spin drops | 0/11 | 11/11 | 11/11 |

Counts include hidden droplets. The two rotating swims stayed within 6 mm of the straight path in the horizontal plane. In place, peak free drops rose from 0 to 26. After the reversal command at tick 41, the first negative samples were tick 51 for body rotation, 72 for tangential discharge and 93 for damped foam displacement.

The first sheets in `twist_fan` stretched into flat triangles. `twist_flow` added tangential flow. `twist_bank` let the foot slide with that flow and moved the side spray clear of the bow. `twist_motion` widened the spread during a roll. In a separate 1,580-tick run with 416 window shifts, the peak was 96 of 128 drops and the field slept at tick 1,400 after its last input at tick 1,113.

`SwimSpin.blend` replays 120 ticks of deformed skin, local water and spray. The study uses simplified colours and omits terrain, ambient swell and in-game optics. See `geometry.json` for the file hash. Both island views retain the same seven missed targets as `tide_review`. Visual acceptance is pending.

The evidence hashes verified against the capture. The project hash then changed during separate work on `assets/models/make_beach.py`. The water sources were unchanged. Capture fresh island views before promotion.

## Rolling waterline review

`roll_review` compares `dip_control` and `roll_motion`. Beach assets changed during the first pass. The control was recaptured with the same beach and the five water runtime files from `f6feb4f` in a separate copy. The 14 runs across roll, spin, steering and coast matched in camera settings, requested motion and sampled body positions. The video opens with the in-place reversal and ends with three half-speed views.

| Mean peak on the descending side | Previous | Revised |
|---|---:|---:|
| Forward roll at 2 m/s | 67.6 mm | 96.1 mm |
| Backward roll at 2 m/s | 8.7 mm | 14.4 mm |
| Sideways roll at 2 m/s | 41.1 mm | 59.4 mm |
| In place before reversal | <0.1 mm | 22.8 mm |
| In place after reversal, opposite bank | <0.1 mm | 11.1 mm |

These are five-ray averages on the raw solver grid before height packing and shading. The swimming windows span ticks 30–60. The in-place windows span ticks 21–39 and 69–84. All three swims showed overlapping impact and peeling sheets with a bow above 10 cm and detached spin drops at all 11 samples. A high strain reading identifies a potential opening. Occluded spray and fading film may be hard to see.

`dip_pressure` raised a crest during the in-place roll but dug a trough behind a fast backward roll. `dip_sheets` staggered low spray and lifted film. `dip_spread` softened the sharp film edges. `dip_carry` restored forward motion to the receding impact. The final pass increased this carry, rounded the lifted lobes and kept newly shed drops on the lip for their first frame.

The longer in-place run in `settling.json` applied 4.6 rad/s for three seconds in each direction. It produced 24 low splashes and 23 raised sheets, peaking at 33 free drops. The last input was tick 390. The field slept at tick 677 and all spray cleared.

`RollSurface.blend` contains 120 editable ticks of forward roll on a local 5 × 4 m water patch. Colours approximate the body, water and breaking tracer. The study omits terrain, ambient swell and in-game optics. See `geometry.json` for its hash and `motion.json` for the sampled traces. Both fixed island views have the same seven missed targets as the control. Separate course and form edits changed the project hash after capture. Refresh the views before promotion. Visual acceptance is pending.
