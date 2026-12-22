## Why

The 1024² beach still dispatches every workgroup for intermediate copies and shoreline expansion, even across high dry land and deep areas with no shallow contribution.

## What Changes

- Build GPU work lists from the existing shallow state, terrain mask and neighbouring activity.
- Preserve propagation, river forcing, wet history and camera-independent simulation.
- Record dispatched work and paired timings on the island.

## Impact

- Affected specs: water-surface
- Affected code: shallow solver, incident water input and GPU fixtures
