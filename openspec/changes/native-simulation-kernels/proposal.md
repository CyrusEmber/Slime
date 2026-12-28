## Why
Per-step weather, steering and buoyancy calculations carry repeated script overhead.
## What Changes
Extend SlimeActivityQuery with synchronous kernels and retain script fallbacks. Measure in the same play scene.
## Impact
Weather, meadow motion and passive pickup buoyancy. No change to GPU water simulation, rates, terrain queries or collision rules.
