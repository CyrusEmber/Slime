## 1. Implementation
- [x] 1.1 Generate terrain and structural occluders.
- [x] 1.2 Partition dense tree batches and check active bounds.
- [x] 1.3 Verify playable world, review paired captures and measure cost.
- [x] 1.4 Record GPU Hi-Z feasibility and tradeoffs.
- [ ] 1.5 Obtain playtest acceptance.

## 2. P1 follow-up
- [x] 2.1 Split large static batches and verify moving bindings.
- [x] 2.2 Adapt terrain occluders to ridges and check conservative bounds.
- [x] 2.3 Add localized GM controls and check both modes.
- [x] 2.4 Compare timing, geometry and matching views.

## 3. Tree integration
- [x] 3.1 Share ForestHLOD across settlement tree layers and refine dense valley quadrants.
- [x] 3.2 Verify thresholds, trunk contacts, active bounds and moving-camera CPU cost.
- [x] 3.3 Cache hysteresis limits and share camera inputs, then check boundaries and camera switches.
- [x] 3.4 Compare conservative cell selection against the per-tree reference on six moving routes. The initial guard ran only in tools.
- [x] 3.5 Promote the tight guard, fuse margin updates with selection and compare road and summit P95.
- [x] 3.6 Invalidate stale same-frame camera data, name the motion tolerances and verify first selection independently before warm-up.
