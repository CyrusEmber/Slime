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

## Repeat measurements

Use a fresh label for each command. Run each comparison on an otherwise idle GPU. Keep the same profile, resolution, weather and fixed rate when comparing viewport runs.

```powershell
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_wake_label --wake-benchmark
python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- fresh_island_label
```

Both commands save a local JSON file under `docs/performance/water/runs/`. Each file contains the UTC timestamp, device, engine, renderer, selected source file hashes, ordered samples, mean, maximum, p50 and p95. Percentiles use the sorted sample at zero-based index `floor(p × count)`. Copy selected reference runs to `baselines/` and commit those with the associated change. Record the workload and any warnings here.

The wake test times local solver submission through fetch in microseconds. A 1 m sphere at the origin has velocity (1, −1, 0) m/s. The broad test adds an 8192 m source and exercises automatic fallback. The island check records elapsed viewport CPU and GPU milliseconds, query ages in physics ticks and memory in bytes after 60 warmup frames. The screenshot remains under `screenshots/islet/`. Other visual and gameplay flags run their original checks.
