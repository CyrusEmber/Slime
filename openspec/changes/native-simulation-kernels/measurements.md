# Native simulation measurements

## End-to-end physics interval

Hidden Windows Forward+ play_test on RTX 5070, 3840×2160, fixed 60 Hz, VSync off. Seed 2485, weather seed 5821, review hour 10, unchanged spawn. Warm up for 150 draws. Switch the five new kernels together in physics_frame, before timing. Retain the existing native activity queries in both paths. Use 1,200 consecutive physics intervals, one per draw. Alternate ABBA BAAB, reversing every 120 steps to balance periodic work. Each path has 600 samples. End the timer at process_frame.

| Path | Mean ms | Median ms | P95 ms |
| --- | ---: | ---: | ---: |
| Script reference | 4.229 | 4.064 | 5.615 |
| Native | 4.020 | 3.862 | 5.431 |

Mean reduction 0.209 ms (4.9%). The interval includes scripts, physics and other main-loop work. It does not measure Jolt or GPU execution separately. This is a stationary scene and an alternating comparison in one progressing world. Other densities, storms and frame workloads may differ.

## Attribution

Separate instrumented run, same setup, ABBA BAAB throughout. Parent and child rows overlap.

| Scope | Script ms | Native ms |
| --- | ---: | ---: |
| Weather | 0.553 | 0.383 |
| Moving surface updates within weather | 0.349 | 0.181 |
| Animals including wild groups, den, rabbit and drain rats | 0.771 | 0.750 |
| Moving pickup loop | 0.206 | 0.200 |
| Entire interval with timers | 4.022 | 3.838 |

The small pickup difference is within ordinary run-to-run variation. Most of the measured gain came from filtering settled receivers. No water probe, collision test or animation rate was reduced.

## Parity

- Alternated matched groups of eight species for 1,200 steps at 60 Hz with periodic threats. Actions, root, head, torso and every leg bone transform matched exactly. Group totals 561.369 ms script and 525.004 ms native. This isolated fixture has flat ground and no GPU work.
- The new build passed 15 named scenarios covering steering, gait, wildlife, foraging, weather history, pickup forces, survival, sleep and native queries. A first grouped run failed rock and live plant LOD checks. The standalone case, final grouped run and pre-change engine fallback passed. Cause not isolated.
- The previous binary ran meadow_motion, quadruped, floater_batch and survival_transactions without the new methods.

## Water follow-up

In a separate 600-frame native run, 535 detailed pickup calls handled 6,420 probe positions. Water query assembly took 0.046 ms per frame, asynchronous readback decoding 0.135 ms and acceptance 0.107 ms, averaging about 24 returned requests per frame. These span different execution phases and must not be added to the physics interval as projected savings.

Keep FFT, wave fields and shallow-water dispatch on the GPU. The next CPU candidates are decoding the 192-byte result records, computing normals, and matching generations and timestamps in CrestPreview. Preserve asynchronous completion, rejected stale results and centre-only queries.
