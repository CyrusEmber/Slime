## Why

Moving sunlight produces visible patterns on the gel surface. Fixed PCF lost contact hardening and introduced bands. Compare two changes to PCSS without relying on full-screen TAA.

## What Changes

- Prototype a center-weighted blocker search and distance-aware comparisons.
- Prototype separate temporal reconstruction of the sun visibility at the actual shading surface.
- Compare the unmodified algorithm, each change alone and both together in a disposable Forward+ build.
- Promote adaptive world-space PCSS (B) to the pinned Forward+ player and expose independent sun history in F3 after the trial.

## Production impact

The accepted algorithm now affects directional PCSS in the custom engine, the graphics profile and the graphics panel. Retain the disposable comparisons as separate experiments.
