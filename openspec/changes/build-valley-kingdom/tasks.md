## 1. World foundation
- [x] 1.1 Capture baseline views and motion from the actual working tree.
- [x] 1.2 Define the 512 m plan, seeds, cells, serialization, validation and editor lifecycle.
- [x] 1.3 Test legacy drafts, boundary ownership, round trips and deterministic replay.

## 2. Terrain and environment
- [x] 2.1 Generate the connected watershed and biome data.
- [x] 2.2 Share heights between render, physics and water without lowering existing resolution.
- [x] 2.3 Generate terrain-aware cover and spatially local collisions.

## 3. Settlement and exploration
- [x] 3.1 Place industry sites, a port, mine, and ruins against terrain and masks.
- [x] 3.2 Generate roads, crossings, access from the gate and alternative routes.
- [x] 3.3 Generate architectural detail, activity, materials and local resources.
- [x] 3.4 Extend the F7 editor for whole-world and local editing.

## 4. Verification
- [x] 4.1 Check movement, terrain, water, seeds, both entries and F7 compatibility.
- [x] 4.2 Inspect paired images, video, board discovery and performance.
- [x] 4.3 Document operation, measurements and remaining limits. Validate the change.
- [x] 4.4 Isolate and retest the shared GPU regression with history off, on and off again.
- [x] 4.5 Reproduce the chia shallows, preserve the continuous beach mesh, compare fixed-step contact traces and time native collision queries before and after.
- [x] 4.6 Carry the working view across trials and ordinary play, including restart. Check survival interactions from their den and keep gate-start coverage separate.
- [x] 4.7 Reuse shore shadow-plane coefficients across PCG batches and verify instance and LOD selection over distance sweeps.
- [x] 4.8 Check the draft integer limit, rejected saves and all twelve regular pickups, including a swim through the submerged lock.
- [x] 4.9 Reproduce script shutdown failures, correct traversal in the engine overlay and test automatic cleanup.
- [x] 4.10 Bind mainland finishes to the optional shore reflection, preserving the normal view and weather responses.
- [x] 4.11 Reproduce and correct stale road tiles and Crest storage after an F7 edit. Check the same site with its chance set to zero and restored.
- [x] 4.12 Check every F7 trial entrance. Correct the sustained slide at the lock road and verify stable contact, reversible edits and passage in both directions.
