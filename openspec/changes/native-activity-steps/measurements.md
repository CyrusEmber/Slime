# Native activity steps

Hidden Windows Forward+ play_test, RTX 5070, 3840 × 2160, fixed 60 Hz, VSync off. Seed 2485, weather seed 5821, hour 10, stationary spawn at (-218.05, 0.60, 83.03). Warm up for 150 draws. Keep the existing native water query, steering, IK, buoyancy and weather paths on. Change only the three new switches before the physics timer starts.

## Timed scopes

Temporary in-memory wrappers, 1,200 consecutive steps. Alternate ABBA BAAB, reversing every 120 steps. Each path has 600 samples. Use the original inline pickup loop as reference. Total calls across both paths were 79,200 LOD decisions, 1,200 ordered pickup passes, 3,600 nearby queries and 2,750 gait updates.

| Scope | Reference mean µs | Native mean µs | Saved µs | Reference / native P95 µs |
| --- | ---: | ---: | ---: | ---: |
| ActorLOD.begin | 180.93 | 150.59 | 30.34 | 339 / 262 |
| Pickup pass including nearby queries | 258.02 | 252.09 | 5.93 | 409 / 395 |
| QuadrupedGait.advance | 96.10 | 56.12 | 39.97 | 170 / 99 |

Pickup movement alone averaged 212.21 vs 206.18 µs. Nearby selection averaged 45.82 vs 45.91 µs. This is a small pickup difference within ordinary variation. The three scopes together saved 76.24 µs on average. The instrumented physics interval averaged 3.897 vs 3.807 ms. Timings include script/native boundary overhead. The script path shares the rate-cache helper and the branch that selects the backend.

## Physics interval with local timers removed

1,920 steps from physics_frame to process_frame, one step per draw. Each combination gets 240 samples. Bits 1, 2 and 4 enable actor scheduling, pickups and gait respectively. Repeat [0,7,2,5,4,3,6,1] XOR a block mask that runs from 0 to 7 and back, changing every 120 steps. These are interleaved samples of a progressing world. The all-off row uses the shipped fallback including the pickup helper.

| Mask | Mean ms | Median ms | P95 ms |
| --- | ---: | ---: | ---: |
| 0 | 3.812 | 3.512 | 5.606 |
| 1 | 3.747 | 3.470 | 5.343 |
| 2 | 3.777 | 3.504 | 5.257 |
| 3 | 3.808 | 3.642 | 5.361 |
| 4 | 3.817 | 3.503 | 5.370 |
| 5 | 3.747 | 3.434 | 5.301 |
| 6 | 3.762 | 3.547 | 5.287 |
| 7 | 3.701 | 3.457 | 5.226 |

All three on vs off saved 0.110 ms on the mean and 0.055 ms on the median. Individual whole-interval contrasts vary and can change sign. Use timed scopes for attribution. This interval includes gameplay and other main-loop work. It does not isolate Jolt or measure GPU time. Camera, density and interrupt rates affect the result.

## Verification

- Native build passed all 17 checks in `./verify.ps1 actor_lod activity_runtime physics_batch quadruped meadow_motion meadow_animals meadow_hunt meadow_clearance foraging floater_batch floater_sleep survival_transactions phase_two_inventory settlement_life guard_contact outpost background_simulation`. Set `SLIME_REQUIRE_ACTIVITY_STEPS=1` for the native assertions. The reference run with the three new switches disabled passed actor_lod, quadruped, floater_batch, floater_sleep and meadow_motion.
- Compared 360 schedule inputs with visibility changes, skipped and repeated ticks, urgency and all three modes. Compared 180 gait steps per species with varying deltas, slopes, turns, hops and releases. The test checks exact equality of body and bone transforms, support, yaw and foot anchors. The pickup test covers clip and depth, contact and distance ties, registration, rest and special items.
- Temporary board `渲染/20261227-220142-原生调度拾取与步态` contains the original workspace and the updated build. Each version has eight 4K frames and a 120-frame video at 30 fps. The logged positions and the central 2100 × 1400 crops matched in all pairs. The largest full-frame mean absolute channel difference was 0.0513 on a 0–255 scale. Paired seeks at 0.10, 0.25 and 0.70 seconds into each segment matched visually. A wall briefly obscures the fox during the sweep. Use the continuous gait test for motion parity.
