# Water query CPU time

Two hidden play_test runs at 3840 × 2160 on an RTX 5070, fixed 60 Hz, VSync off, seed 2485, weather seed 5821, review hour 10. Each run warmed up for 150 draws and measured the next 600. Temporary instrumentation selected the native implementation for physics ticks modulo 8 in {1, 2, 4, 7} on the first run and the complementary set on the second. Each callback used the originating submission tick. Timing excluded selection and reporting.

Each path assembled 600 batches with 14,533 query entries and 42,889 positions. Each decoded and accepted 600 batches with 14,563 entries and 42,979 positions. The asynchronous pipeline shifts the measurement window between submission and completion. Both implementations saw the same totals per phase.

| CPU stage | Script mean µs | Native mean µs | Saved µs | Reduction |
| --- | ---: | ---: | ---: | ---: |
| Select, snapshot and pack | 74.26 | 48.96 | 25.30 | 34.1% |
| Validate, compute velocities and cache | 108.74 | 75.02 | 33.72 | 31.0% |
| Main thread subtotal | 183.00 | 123.98 | 59.02 | 32.3% |
| Async decode, normals and slopes | 133.84 | 78.89 | 54.95 | 41.1% |

The aggregate CPU saving was 113.97 µs per batch. Callback work can overlap the main thread. These timings exclude GPU execution, transfer latency, scene physics and rendering. They do not measure total frame time.

## Checks

The native parity test compares mixed submissions, decoded fields, velocities and obsolete completions against the script. The island GPU fixture and eight gameplay and water checks passed. The paired 4K captures in `screenshots/temporary/渲染/20261227-214309-水体采样` use 90 warmup frames and 180 motion frames. Logged driftwood positions and velocities matched to printed precision at frames 8, 60, 120 and 174. The four screenshot pairs had mean absolute differences below 0.045 per channel on a 0–255 scale. The two 90-frame videos showed consistent motion at matched times.
