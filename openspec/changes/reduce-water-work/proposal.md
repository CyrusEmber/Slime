## Why

The water mesh covers the full horizon, the beach solver runs across dry land and the fullscreen volume can be hidden by nearer water. Test which work can be omitted while preserving the existing buffers, physical steps and image quality.

## What Changes

- Test frustum rejection and a projected-detail mesh inside the existing cascade boundaries.
- Check empty shallow-water tiles and redundant underwater shading independently.
- Compare paired GPU and CPU timings and matched camera sweeps. Keep expensive or visibly lossy experiments off by default.

## Impact

- Affected specs: water-surface
- Affected code: island water mesh, shallow solver, underwater rendering and diagnostics
