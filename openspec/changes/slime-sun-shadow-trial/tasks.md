## 1. Prototype

- [x] 1.1 Implement reversible directional PCSS and independent shadow history variants.
- [x] 1.2 Validate restoration and build the temporary engine.

## 2. Verification

- [x] 2.1 Capture matching screenshots and motion in four modes with TAA off.
- [x] 2.2 Compare noise, edge appearance, temporal stability and cost. Report limitations.

## 3. World-space radius

- [x] 3.1 Convert orthographic depth separation to world distance and compare both angle conventions.
- [x] 3.2 Validate cascade mapping, contact and dense estimates. Compare highlights, bridge shadows and moving sun with TAA off.

## 4. Reference

- [x] 4.1 Trace the disk from actual receiver positions and compare both PCSS estimates at 17:12.
- [x] 4.2 Independently bound full disk occlusion, validate the matched gallery and report scope.

## 5. Partial visibility

- [x] 5.1 Select a ray-confirmed penumbra, compare adaptive B and verify the fully covered view.
- [x] 5.2 Compare independent history, correct persistent glint quantization and test it during a solar sweep.

## 6. Moving receiver

- [x] 6.1 Record shared-world jump, deformation, fast traversal and reversal in both variants.
- [x] 6.2 Validate alignment, inspect key frames and count newly revealed pixels retaining history.

## 7. Production integration

- [x] 7.1 Install adaptive B and per-viewport optional history in the pinned build.
- [x] 7.2 Save a separate F3 preference and test restoration and independence.
- [x] 7.3 Validate all shadow tiers and all four combinations with TAA in Forward+.
