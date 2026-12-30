# Water performance history

For comparable runs, start with the [original measurements](#2026-12-21--original-measurements) and [saved runs](#2026-12-21--saved-runs). See the separate [far refraction comparison](far-refraction.md) for GPU timings underwater.

- [Field updates](#2026-12-28--field-pipeline-specialization-and-held-frame-fetch) · [Grid synchronization](#2026-12-22--distant-grid-synchronization-and-open-water-drift) · [Remote buoyancy](#2026-12-22--single-centre-remote-buoyancy)
- [Visibility](#2026-12-22--water-visibility-and-shallow-tiles) · [Underwater rendering](#2026-12-22--deep-underwater-surface-variant) · [GPU stages](#2026-12-21--shallow-water-gpu-stages) · [Repeat measurements](#repeat-measurements)

## 2026-12-28 · Field pipeline specialization and held-frame fetch

The [three-weather comparison](../optimization-history.md#已接入的水体-gpu-优化) records 1,200 interleaved frames and 66 separate GPU output comparisons. The [4K regression route](../performance-budget.md) tracks water submission time separately from the surface draw and checks the five specialized pipelines at startup.

## 2026-12-22 · Distant grid synchronization and open-water drift

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_water_schedule.gd -- fresh_label --local` and repeat with a fresh label and `--deep` in place of `--local`. The [island check](baselines/20261222-schedule-grid.json) held the display grid on 12 of 24 moving frames. In the matched capture `screenshots/review/20261222-230415-water-grid`, the sampling parameters changed on 72 of 72 held distant frames before the fix and zero afterward. All ten screenshot pairs passed. The capture demonstrates the state mismatch without establishing a visible jump. At 2560 × 1440 the hidden shallow control and scheduled runs averaged 2.282 and 1.624 ms of water compute. Viewport means were 4.573 and 4.644 ms. This comparison measures scheduling with full versus local buoyancy.

The [deep drift check](baselines/20261222-grid-drift.json) moved the live log once to the open-water fixture and let it drift for two 30-second windows after warmup. The far window returned 150 single-centre samples over 1,800 ticks. With the camera pointing away, 1,443 ticks qualified for slow hidden drift. Nine uninterrupted intervals met the 120-tick target within three ticks. Motion can promote the log to a faster tier, so arrivals during transitions are excluded from the interval check. The log travelled 4.09 m and 2.14 m respectively. The maximum drop below mean sea level was 0.35 m. Approach restored all 12 detailed probes within eight ticks.

## 2026-12-22 · Single-centre remote buoyancy

Run `python tools/capture.py --fixed-fps 60 --script res://tools/profile_buoyancy_points.gd -- fresh_label`. The [paired run](baselines/20261222-probes-center-damped.json) used Godot 4.7.2 custom debug, i7-11700, RTX 3060 Ti and 2560 × 1440. Four alternating blocks per layout gave 120 force ticks at 60 Hz and 60 replies at 30 Hz per count. Both paths disable hull injection. The control registers 12 force probes and a centre, each with two normal offsets. The candidate uses one centre, no offsets, central drag and angular damping. Each reply was checked for 7,488 or 192 bytes per body. The fixture holds both layouts at y = −0.45 m because a trough left centre 42 dry at −0.24 m. This isolates submerged cost and excludes collision integration.

| Bodies | Force and registration p50, ms/tick, 12 → 1 | Decode p50, ms/reply, 12 → 1 | Accept p50, ms/reply, 12 → 1 | GPU water mean, ms/frame, 12 → 1 |
|---:|---:|---:|---:|---:|
| 1 | 0.197 → 0.089 | 0.129 → 0.032 | 0.115 → 0.019 | 2.561 → 2.585 |
| 16 | 2.063 → 0.436 | 1.560 → 0.129 | 1.495 → 0.136 | 2.586 → 2.686 |
| 64 | 8.284 → 1.536 | 5.984 → 0.394 | 6.054 → 0.459 | 2.837 → 2.537 |

The final GPU query stayed around 0.023–0.026 ms. CPU callbacks run at different rates. The [live island check](baselines/20261222-schedule-center-damped.json) with `check_water_schedule.gd -- fresh_label --local` verified 120 single-centre replies over 240 hidden shallow ticks, at most four ticks old. Full submissions dropped from 240 to 120 with four publications in both runs. Mean water compute fell from 4.404 to 3.402 ms, but p95 rose from 6.483 to 7.138 ms and viewport mean rose from 8.914 to 9.660 ms. Timing varied considerably. These data establish a CPU saving without establishing an overall GPU gain. The distant view submitted 30 times per second and all 12 probes returned at close range.

In `screenshots/review/20261222-213000-center-drift`, the matched six-second island run compared the previous shallow 12-point mode with the centre. Peak angular speed fell from 10.98 rad/s in the undamped centre trial to 2.54 rad/s with damping. Maximum horizontal separation from the original reached 52.45 cm and mean absolute vertical separation was 1.37 cm. The two hidden and two distant shots passed. All six close shots exceeded the 1% criterion, with 3.49–7.64% of pixels differing by more than 4/255 in at least one channel. The changed trajectory remains visible on return. Visual acceptance is pending.

## 2026-12-22 · Four versus twelve buoyancy points (historical)

The earlier version of `profile_buoyancy_points.gd` measured the four-point trial. The fixture resets cylinder poses and velocities each tick, disables collisions, and applies forces at 60 Hz. Both layouts use the same local path, one centre query, 30 Hz observations and 60 Hz island solver submissions without hull injection. The four positions match the original weighted centre and second moments. Each observation reads three positions per query, so one body samples 39 or 15 positions and reads back 7,488 or 2,880 bytes. The comparison isolates point count and excludes drift accuracy, collision integration and changes in observation frequency.

The i7-11700 and RTX 3060 Ti ran Godot 4.7.2 custom in a debug build at 2560 × 1440. Each cell uses the median of three runs ([first](baselines/20261222-probes-first.json), [repeat](baselines/20261222-probes-repeat.json), [verified](baselines/20261222-probes-verified.json)). Each layout and body count used four alternating blocks with 16 warmup and 30 measured frames per block. The final run also checked immersion, active local support and rejected replies.

| Bodies | CPU force and request registration p50, ms per tick, 12 → 4 | CPU reply decoding p50, ms per refresh, 12 → 4 | CPU reply acceptance p50, ms per refresh, 12 → 4 | GPU water compute mean, ms per frame, 12 → 4 |
|---:|---:|---:|---:|---:|
| 1 | 0.211 → 0.137 | 0.115 → 0.054 | 0.093 → 0.043 | 2.438 → 2.423 |
| 16 | 1.875 → 1.036 | 1.142 → 0.459 | 1.131 → 0.478 | 2.507 → 2.502 |
| 64 | 6.308 → 2.767 | 3.490 → 1.253 | 3.698 → 1.321 | 2.501 → 2.513 |

CPU intervals occur on different callbacks and at different rates. Do not add them as frame time. With 64 bodies, the force loop fell by 54–57% in the paired runs. With 16 it varied from 32–62%. The final GPU query dispatch stayed around 0.022–0.024 ms. The total includes both incident and final queries and showed no repeatable GPU gain. These timings support optimizing CPU cost for groups of passive objects. They do not establish that a four-point model matches twelve-point motion.

## 2026-12-22 · Remote buoyancy

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_water_schedule.gd -- fresh_label --local`. The camera points above the horizon at the kingdom gate to ensure no water is in view. The ordinary gate camera could see potential water at 38.82 m in this workspace. Do not apply hidden-view savings to that camera. Both paths publish at 1 Hz. Four alternating batches of 60 frames each on an RTX 3060 Ti at 1920 × 1080 produced these [measurements](baselines/20261222-schedule-localpatch.json).

| Hidden view | Full buoyancy | Cached local buoyancy |
|---|---:|---:|
| Full ocean submissions over 240 frames | 240 | 132 |
| Water compute mean (ms) | 2.180 | 1.634 |
| Water compute p95 (ms) | 2.435 | 2.604 |
| Main viewport mean (ms) | 3.015 | 3.007 |

Remote observations were at most four physics ticks old. The 130 m view submitted 30 times per second. The sleep, wake and camera return checks passed. Keeping shallow steps on their own clock avoids a single catch-up frame. The 20 Hz trial was rejected for increased drift and peak cost.

In the six-second comparison `screenshots/review/20261222-192440-water-buoyancy`, the full-rate control and candidate used the same camera and seed. Maximum horizontal separation was 1.45 cm and mean absolute height difference was 2.96 mm. The four hidden and far shots met the image limits. All six close-up shots exceeded the 1% changed-pixel criterion, with 1.46–3.51% of pixels changing by more than 4/255 in a channel. The log and refracted features continued on slightly different trajectories after the camera cut. Visual acceptance is pending.

## 2026-12-22 · Hidden surface at 5 Hz

At the kingdom gate with live driftwood, each mode contributed four 36-frame windows at fixed 60 fps on an RTX 3060 Ti, 1920 × 1080. The [15 Hz and 5 Hz comparison](baselines/20261222-schedule-pair5.json) changed only the hidden publication interval. The [full-rate control](baselines/20261222-schedule-hidden5.json) uses the default `tools/check_water_schedule.gd` run. Compare means within each run because publications are periodic.

| Paired modes | Publications | Mean publication ms | Mean water compute ms | Water compute p95 ms | Mean viewport ms |
|---|---:|---:|---:|---:|---:|
| 15 → 5 Hz | 36 → 12 | 0.031 → 0.009 | 2.314 → 2.249 | 2.746 → 2.710 | 5.877 → 5.879 |
| Full rate → 5 Hz | 144 → 12 | 0.122 → 0.009 | 2.502 → 2.239 | 3.181 → 2.749 | 5.901 → 5.972 |

Each mode retained 144 solver submissions. Maximum driftwood sample age was two physics ticks. The separate idle deadline prevents a 200 ms physics backlog. The camera cut and close approach restored full presentation on the next frame. The distant view at 130 m retained 30 Hz. The 12 matched gate-to-beach shots in `screenshots/review/20261222-180824-hidden-water` measured zero mean absolute RGB difference at capture precision.

## 2026-12-22 · Inland presentation and wet edges

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_water_schedule.gd -- fresh_label`. On the RTX 3060 Ti at 1920 × 1080, four alternating batches per mode sampled 120 frames each at the gate, 14:00, seed 2485. Compare means because the scheduler changes work between frames. Both runs kept all 120 simulation submissions for floating driftwood, with maximum observation age two physics ticks. The sampled windows included 28 texture publications in scheduled mode.

| GPU interval, mean ms | [Run 1](baselines/20261222-schedule-wood.json) | [Run 2](baselines/20261222-schedule-final.json) |
|---|---:|---:|
| Water compute, full → scheduled | 2.476 → 2.256 | 2.483 → 2.280 |
| Viewport including visibility checks | 5.786 → 5.878 | 5.889 → 5.907 |
| Sum of measured intervals | 8.262 → 8.133 | 8.372 → 8.187 |

The sum estimates the net GPU change and excludes gaps between the intervals. Both paths use the same wet sand material. Through 15 matched far-view and return frames, maximum mean RGB error was 0.0053/255. The camera resumed full presentation on the first near frame. See 环境 → 水体 · 王国到海岸 for the approach test.

The GPU wet edge fixture exercises three slopes and four phases. At slope 0.35 and phase zero the half-cell second-difference RMS went from 0.231 to 0.031 cells. Maximum RMS across all new cases was 0.038 cells or less. The widest 10–90% transition was 2.542 cells and maximum absolute mean offset was 0.011 cells. See 环境 → 浅水 · 湿沙边缘平滑 for the separate shoreline comparison.

## 2026-12-22 · Compact beach work lists

The [starting run](baselines/20261222-water-above-02.json) and [final run](baselines/20261222-water-above-compact-final.json) sampled the same three views at 1920 × 1080 on an RTX 3060 Ti. Both held the sun at 14:00, seed 2485 and mirror off. Each view alternated four 30-frame batches per draw mode after settling. The water estimate adds the median compute interval to the difference of viewport draw medians. GPU timestamps showed no overlap between the two intervals. Block counts are end-of-view snapshots.

| View | All compute p50 (ms) | Estimated water p50 (ms) | Physics groups out of 16,384 | Display groups out of 16,384 |
|---|---:|---:|---:|---:|
| Kingdom gate | 2.810 → 2.506 | 2.990 → 2.704 | 12,769 | 6,651 |
| Beach | 3.013 → 2.736 | 5.470 → 5.161 | 12,841 | 6,723 |
| Open sea | 2.840 → 2.549 | 5.998 → 5.689 | 12,842 | 6,724 |

Run `python tools/capture.py --fixed-fps 60 --script res://tools/profile_shallow_tiles.gd -- fresh_label` to isolate the scheduler. The [paired run](baselines/20261222-dispatch-02.json) alternated six batches of 30 GPU timestamps per mode. Both used the same incident-wave filtering. The beach median fell from 1.036 to 0.855 ms, p95 from 1.087 to 0.926 ms. Full water compute fell from 2.688 to 2.464 ms. The [substep trace](baselines/20261222-grid-transition.json) shows the incident input at 0.081 ms. The two lists and dry history add 192 KiB plus 32 bytes of dispatch arguments. Counters are read back only by diagnostics.

On the test plateau the solver retired all 256 dry groups, reactivated all 256 when flooded and retired them after resetting to dry. Fourteen views in `screenshots/review/20261222-165134-shallow-coverage` include shoreline, distance changes, submersion and return. Maximum mean absolute RGB difference was 0.00030/255 with at most 0.002% of pixels exceeding 4/255 in a channel. The baseline reuses the previous water visibility capture.

## 2026-12-22 · Water visibility and shallow tiles

All timings below use the RTX 3060 Ti at 1920 × 1080. The last two viewport comparisons use different camera angles. Their deltas cannot be added to the separate compute intervals.

| Paired GPU measurements | Median ms | p95 ms |
|---|---:|---:|
| [Beach solver](baselines/20261222-grid-alternating.json) | 1.098 → 1.033 | 1.767 → 1.290 |
| [River solver and flow](baselines/20261222-grid-alternating.json) | 0.263 → 0.254 | 0.273 → 0.261 |
| [All water compute](baselines/20261222-grid-alternating.json) | 2.838 → 2.794 | 3.696 → 3.436 |
| [Sky coverage, open water](baselines/20261222-cover-final-open.json) | 5.977 → 5.813 | 7.675 → 7.211 |
| [Sky coverage, player in view](baselines/20261222-cover-final-player.json) | 4.866 → 4.434 | 5.959 → 5.455 |

Shallow timings alternate the dense and tiled pipelines via specialization constant 1, with six batches of 30 GPU timestamps per mode after settling. Activity uses 160 KiB across both grids. The sky comparison alternates the same submerged shader with the coverage check disabled and enabled. Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_underwater_shafts.gd -- fresh_label --coverage` and add `--player` with a fresh label.

The [uncached geometry trial](baselines/20261222-geo-trial.json) rejected 55 of 109 patches on average. GPU median fell 0.027 ms and CPU median rose 0.072 ms. With conservative caching, [turning above water](baselines/20261222-geo-final.json) measured 5.306 ms full, 5.285 ms frustum, 5.300 ms projected detail, 5.298 ms combined. The combined CPU selection p95 rose from 31 to 155 µs. [Underwater](baselines/20261222-geo-deep.json) the combined GPU median rose from 5.720 to 5.887 ms. Both experiments remain in `tools/profile_water_geometry.gd` only. Use a fresh label and optional `--deep` through capture.py at fixed 60 Hz. These experiments collapse indices within fixed-size ranges and retain the original boundary vertices.

The final game uses shallow tiles and sky coverage. The 14 matched shots in `screenshots/review/20261222-160026-water-visibility` include the beach, camera sweep, dive and return. Maximum mean absolute RGB error was 0.00327/255 and the largest fraction above 4/255 in any channel was 0.0217%.

## 2026-12-22 · Deep underwater surface variant

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_underwater_shafts.gd -- fresh_label --specialization`. Add `--player` with a new label for the upward view with a visible optical input. Each run alternates six batches per shader, skipping 12 settling frames and measuring 20 frames per batch. The viewport includes the scene and three sun shafts. Both views use 1920 × 1080 on an RTX 3060 Ti at a camera depth of 3.6 m. Compare within each row because the camera angles and GPU load differ.

| View | General p50 → deep p50 (ms) | General p95 → deep p95 (ms) |
|---|---:|---:|
| [Open water](baselines/20261222-deep-constant-open.json) | 6.467 → 5.873 | 7.352 → 7.026 |
| [Open water repeat](baselines/20261222-deep-verify-open.json) | 7.658 → 6.785 | 10.036 → 9.392 |
| [Player](baselines/20261222-deep-constant-player.json) | 5.255 → 4.892 | 7.231 → 6.752 |
| [Player repeat](baselines/20261222-deep-verify-player.json) | 5.271 → 4.914 | 8.747 → 8.530 |

The deep variant keeps both optical traces. A separate test crossed the cutoff twice with the player visible, sampling 40 matched frames between 1.45 and 2.55 m. At most one pixel per frame exceeded a channel error of 4/255. The eight review stills under `screenshots/review/20261222-153607-underwater-specialization` passed the same visual bounds. Initial shader compilation cost is outside the steady-state timing window.

## 2026-12-22 · Looking up from 3.6 m underwater

Run `python tools/capture.py --fixed-fps 60 --script res://tools/check_underwater_shafts.gd -- fresh_label --passes`. The island camera looks up at the underside of the waves at 14:00 with three shafts enabled. Each of eight modes contributes four batches of 30 viewport GPU times after nine settling frames per switch. Order reverses between batches. Simulation stays active. Each named omission removes one draw or feature from the full view. Differences overlap and depend on the camera.

| RTX 3060 Ti, 1920 × 1080, median ms | [Before 1](baselines/20261222-draws-before.json) | [Before 2](baselines/20261222-draws-before2.json) | [After 1](baselines/20261222-draws-cascade.json) | [After 2](baselines/20261222-draws-after.json) |
|---|---:|---:|---:|---:|
| Full viewport | 7.619 | 7.693 | 6.878 | 6.563 |
| Surface excluded | 3.350 | 3.330 | 3.300 | 3.285 |
| Fullscreen volume excluded | 7.162 | 6.805 | 6.061 | 6.048 |
| Water surface, volume and meniscus excluded | 2.450 | 2.443 | 2.427 | 2.422 |
| Full viewport p95 | 18.517 | 9.128 | 8.531 | 7.466 |

The first baseline showed spikes even with all water draws excluded. The median reduction across the two runs per side was 0.936 ms. Treat tail timing as noisy. A separate [three-mode run](baselines/20261222-draws-final.json) measured 6.203 ms without the volume or shafts, 6.776 ms with the volume alone and 6.984 ms with both. This measures the marginal cost of enabling each feature in this view.

Still areas reuse flow samples. Zero blend weights skip the neighbouring cascade. Total internal reflection keeps the near optical path and skips the transmitted scene. The eight matched stills in `screenshots/review/20261222-151211-underwater-render` had a maximum mean absolute RGB difference of 0.020/255 and at most 0.062% of pixels changed by more than 4/255 in a channel. The largest changes occurred during resurfacing.

The runs below used Godot 4.7.2 custom, Forward+, Vulkan and an NVIDIA GeForce RTX 3060 Ti. Compare the two paths within each test. FFT batch timings, local solver round trips and viewport rendering measure different work. Their gains cannot be added.

## 2026-12-21 · Original measurements

These summaries were recovered from the test output. The original per-step series were not retained. The FFT timing used 19 measured batches of 100 transform pairs after five warmup batches. The local solver comparisons alternated 50-step batches, discarded 100 warmup steps per path and measured 1,000 steps per path with three queries at 60 Hz. The local timing includes submission, synchronization and readback.

| Change and workload | Before p50 | After p50 | Before p95 | After p95 | Before mean | After mean |
|---|---:|---:|---:|---:|---:|---:|
| Packed FFT rows, 128², time per pair | 62.88 µs | 37.96 µs | — | — | — | — |
| Packed FFT and fused wake composition, local solver without spheres | 2.056 ms | 2.035 ms | 2.608 ms | 2.583 ms | 2.103355 ms | 2.073260 ms |
| Wake tiles, one sphere | 2.079 ms | 1.675 ms | 2.777 ms | 2.278 ms | 2.165675 ms | 1.757775 ms |
| Wake tiles, 8192 m source before fallback, second stress run | 2.381 ms | 2.456 ms | 3.004 ms | 3.559 ms | 2.426940 ms | 2.611056 ms |
| Wake tiles, 8192 m source with dense fallback | 2.307 ms | 2.289 ms | 5.490 ms | 5.532 ms | 2.989667 ms | 2.967640 ms |

| Allocation | Before (bytes) | After (bytes) |
|---|---:|---:|
| FFT and composition, local solver | 113034096 | 92816240 |
| FFT and composition, playable island solver | 164676448 | 160973664 |
| Wake activity map, local solver | 92816240 | 93148016 |

Local comparison folders under `screenshots/review/` are excluded from Git.

- `20261221-173215-water-fft-wakes` covers ten sunset views including the underwater crossing. The earlier `20261221-172400-water-fft` run had unmatched weather.
- `20261221-174615-water-wake-lod` covers the outward and return sweep. All ten central 610 × 318 crops at 960 × 540 measured zero mean absolute RGB difference at capture precision. See the [wake tile design](../../../openspec/changes/skip-empty-wake-tiles/design.md) for the bounds and conditions.
- The two-impact peak and footprint assertions at `tests/test_water_surface.gd` lines 72–73 failed on both the original and optimized implementations. Keep this separate from the performance comparison.

## 2026-12-21 · Saved runs

| Run | Scope | p50 | p95 |
|---|---|---:|---:|
| [Wake retest](baselines/20261221-wake-retest.json) | Single sphere, dense → automatic | 2.082 → 1.672 ms | 2.764 → 2.102 ms |
| [Wake retest](baselines/20261221-wake-retest.json) | Broad input, dense → automatic | 2.136 → 2.130 ms | 2.809 → 2.886 ms |
| [Island baseline](baselines/20261221-island-baseline.json) | Whole viewport GPU, 1920 × 1080, custom weather | 5.753 ms | 6.522 ms |

The island run reported a missing example district mesh at `data/crest510/Island.fbx`. The main island was live and returned all 120 queries. Rebaseline if that mesh or the weather changes. The viewport includes other scene rendering. It cannot isolate individual water passes.

## 2026-12-21 · Shallow water GPU stages

[Before](baselines/20261221-stages-before.json) and [after](baselines/20261221-stages-after.json) used 120 measured frames each at 1920 × 1080, fixed 60 Hz, sunset and seed 2485. Both reported the missing example island mesh. GPU intervals cover simulation through publication. Each timestamp ends a compute list during profiling, so compare these runs with each other. They exclude surface shading, underwater rendering and the rest of the viewport.

| GPU interval | Before p50 (ms) | After p50 (ms) | Before p95 (ms) | After p95 (ms) |
|---|---:|---:|---:|---:|
| Beach solver and display | 1.535 | 1.263 | 1.793 | 1.541 |
| River solver and flow preparation | 0.434 | 0.289 | 0.679 | 0.299 |
| Incident waves | 0.342 | 0.343 | 0.566 | 0.345 |
| Foam | 0.254 | 0.256 | 0.256 | 0.261 |
| All measured compute stages | 3.426 | 3.018 | 4.022 | 3.624 |

The total is measured per frame from the first to the last timestamp. The two shallow solvers now use one float per intermediate margin sample. Only diagnostics accumulate a water budget. The existing 1024² beach and 512² river grids, solver clocks and expansion counts are unchanged.

The ten matched sunset shots in `screenshots/review/20261221-181023-water-shallow` used the same crop as the wake review. Maximum mean absolute RGB error across crops was 0.080/255 or less, with no pixels above 4/255 in any channel. The 30 and 60 Hz pulse fixtures reached 1.1875 m and 0.5625 m on the two slopes. The split channel retained positive flow in both arms.

## 2026-12-21 · Shallow water substeps

[Before](baselines/20261221-beach-base2.json) and [after](baselines/20261221-beach-scalar.json) use the same sunset view, 1920 × 1080 and 120 measured frames. The first baseline had simultaneous spikes across GPU stages (total p95 8.310 ms). We repeated it before editing and used that second run for the comparison. All three runs had similar stage ordering. Substep timestamps split compute lists, so use the same profiling flags for both sides.

| GPU interval | Before p50 (ms) | After p50 (ms) | Before p95 (ms) | After p95 (ms) |
|---|---:|---:|---:|---:|
| Advection | 0.300 | 0.246 | 0.301 | 0.256 |
| Height | 0.224 | 0.176 | 0.232 | 0.183 |
| Peak correction | 0.180 | 0.079 | 0.185 | 0.081 |
| Velocity | 0.177 | 0.184 | 0.185 | 0.193 |
| Beach total | 1.269 | 1.068 | 1.325 | 1.096 |
| River and flow preparation | 0.288 | 0.248 | 0.291 | 0.254 |
| All measured water compute | 3.032 | 2.770 | 3.098 | 2.814 |

The exact zero-velocity shortcut alone reduced the beach median to 1.208 ms. Reusing scalar height planes then reduced peak and height costs, with a small increase in the velocity pass. The shader uses the same grid and simulation rates. Both slopes retained their run-up distances at 30 and 60 Hz. Six matched 1080p stills in `screenshots/review/20261221-183713-shallow-steps` measured zero mean absolute RGB difference at capture precision. See 环境 → 浅水 · 平流与波峰 for three synchronized shoreline shots.

## Repeat measurements

### 2026-12-21 · Isolated water rendering

The isolated renderer hides non-water island geometry and measures the water viewport at 2560 × 1440. This separates water shader cost from the full scene. The profile toggles are diagnostic and keep no feature disabled in the game. Each row below uses three alternating runs with 120 measured frames per run.

| Profile | Median GPU P50 | Median GPU P95 | Meaning |
|---|---:|---:|---|
| Baseline | 9.069 ms | 10.190 ms | Full surface path |
| Normals disabled | 8.023 ms | 9.147 ms | Diagnostic lower bound for normal-map work |
| Far normal LOD at 80 m | 8.928 ms | 10.207 ms | Current tested optimization |

Far normal LOD keeps the existing four normal-pair blends through 80 m and uses one blended pair beyond that distance. The isolated median saving is 0.141 ms, about 1.6% of the water-only render. Full-scene GPU time is not used for this comparison because other scene passes dominate its variance. The disabled-normal row is a diagnostic bound and is not an accepted visual setting.

The first attempt to skip foam gradient taps was rejected. Three alternating full-scene repeats gave a baseline median of 8.164 ms and foam-disabled median of 8.194 ms. The difference is within run variance. The current shader keeps the original foam path.

The isolated records remain in the local ignored runs directory. Promote the three baseline runs and three far-normal runs to `baselines/` after visual acceptance of the distance transition.

Use a fresh label for each command. Run each comparison on an otherwise idle GPU. Keep the same profile, resolution, weather and fixed rate when comparing viewport runs.

```powershell
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_wake_label --wake-benchmark
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_island_label
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_stage_label --gpu-stages
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_beach_label --gpu-stages --shallow-steps
```

Each command saves a local JSON file under `docs/performance/water/runs/`. Each file contains the UTC timestamp, device, engine, renderer, selected source file hashes, ordered samples, mean, maximum, p50 and p95. Percentiles use the sorted sample at zero-based index `floor(p × count)`. The optional `beach_steps_ms` breakdown sums repeated steps per frame and is already included in `compute_stages_ms.Beach`. Copy selected reference runs to `baselines/` and commit those with the associated change. Record the workload and any warnings here.

The wake test times local solver submission through fetch in microseconds. A 1 m sphere at the origin has velocity (1, −1, 0) m/s. The broad test adds an 8192 m source and exercises automatic fallback. The island check records elapsed viewport CPU and GPU milliseconds, query ages in physics ticks and memory in bytes after 60 warmup frames. The screenshot remains under `screenshots/islet/`. Other visual and gameplay flags run their original checks.
