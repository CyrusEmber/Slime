# Split actor LOD measurements

## Fixed camera
Hidden Windows Forward+ play_test, RTX 5070, 3840×2160, fixed 60 Hz, VSync off. Seed 2485, weather seed 5821, review hour 10, initial player at approximately (-218.05, 0.60, 83.03). After 150 draws, collect 600 samples from SceneTree.physics_frame to process_frame, one physics step per draw. Times are wall-clock milliseconds for the physics interval, including gameplay. They exclude the dragon's render processing and are not a Jolt-only or GPU measurement.

| Build | Mean | Median | P95 |
| --- | ---: | ---: | ---: |
| Original first run | 4.581 | 4.193 | 6.509 |
| Original repeat (v2) | 4.285 | 4.005 | 5.835 |
| Split (v3) | 3.835 | 3.582 | 5.330 |

Using the faster baseline, mean fell by 0.449 ms (10.5%), median by 0.423 ms, P95 by 0.505 ms. At the end 46 people and 4 meadow animals were dormant. Visibility, the number of nearby agents and interrupts affect savings. Runs are not frame-paired. The repeat changed only the subsequent guard review camera. The timings preceded the final mill pair opt-in to active scheduling and minor type and preload cleanup.

## Policy cross-check
A temporary in-memory switch ran the original ActorLOD.begin (A) or split policy (B) with the same updated owner loops. Same scene settings, 90 draws of warmup, ABBA BAAB, 24 settling draws then 90 samples per block. Each policy had 360 samples.

| Policy | Mean | Median | P95 | Dormant at block ends |
| --- | ---: | ---: | ---: | ---: |
| A | 5.394 | 5.211 | 7.592 | 0 |
| B | 4.513 | 4.295 | 6.193 | 48–52 |

The scene kept progressing and the first block was slower. Treat this as directional evidence. The policy test is not another independent build comparison.

## Visual review
Temporary board `渲染/20261227-203234-角色双LOD`. v2 and v3 move the review camera after timing. A guard who paused while distant resumes at a different patrol position. Timers continue and missed movement is intentionally discarded. Dragon shots use explicit seeking. The mainland_dragon test separately verifies hidden progress, visible resumption and landing.

v4 and v5 compare the original and new scheduling policies with the guard in close view from startup. At ticks 0, 6, 12, 18 and 24, guard positions and animation playback times matched across both runs, including the clip loop. Position samples at ticks 6 and 42 matched for each of the four subjects. Use v2/v3 for fox visuals because a wall blocks its close-up in v4/v5. Both pairs were discovered through the temporary gallery and checked at matching video timestamps (120 frames, 4 seconds each).
