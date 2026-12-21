# Water performance history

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

## 2026-12-21 · Isolated water rendering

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
