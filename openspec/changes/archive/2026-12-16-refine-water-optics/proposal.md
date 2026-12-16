# Refine the island water surface in four trials

> Archived on 2026-12-16 when the previous water renderer was retired. The proposal was never accepted. Its tasks and spec changes remain historical records only.

## Why

At sunset, long streaks run through the foreground and a broad white reflection hides the shape of the water. The two reference photographs show how the same light can trace a narrow line across a smooth face or break into small gold reflections across disturbed water. Both leave room for darker, quiet areas.

## What Changes

Run these trials in order. Review each result in play before starting the next.

1. Balance reflected sky and transmitted light so calm water retains clear reflections and readable depth.
2. Vary short waves locally so smooth patches can coexist with moving ripples.
3. Distribute short-wave energy across wavelengths and directions using a directional ocean spectrum.
4. Evaluate direct sunlight on water with a dedicated reflection model so glints follow the local wave faces.

Each trial can be kept, revised or dropped independently. Only accepted behavior enters the final specification.

## Impact

- Extends `water-surface`. The main work is in the island water shader, ambient wave data and existing review probes.
- Preserves the island palette, lighting presets, atmospheric exposure, camera, swell displacement, shoreline, buoyancy and slime interaction. No change to the two generated entries.
- Uses the current Forward+ path. Full FFT displacement, new gameplay wind, photographic depth of field and changes to splash dynamics are outside this proposal.
