## 1. Baseline

- [ ] 1.1 Record the baseline build, camera, phase, seed and performance setup from [design.md](design.md). Capture play, both close-ups, the sunset pan and rainy views.
- [ ] 1.2 Capture slime entry, dense swim, turning, release and driftwood in play. Record inherited misses and GPU timing coverage.

## 2. Trial 1 — Ambient wave provider

- [x] 2.1 Pin the GodotOceanWaves generator, shaders and notices. Verify displacement and slope outputs in Forward+.
- [x] 2.2 Use the original cascade scheduler and three map layers with island-scale settings. Keep lighting and local simulation fixed.
- [ ] 2.3 Compare moving folds, tiling, shore excursion, object contact, memory and GPU time with the analytic baseline. Run the shared checks.
- [x] 2.4 Keep FFT waves and island shading after the [material comparison](ocean-material.md).

## 3. Trial 2 — Surface detail

- [ ] 3.1 Allocate visible displacement, fine normals and residual variance by sampling scale. Add local mesh refinement only where the comparison shows a geometry limit.
- [ ] 3.2 Review a near-to-far pan for sliding, seams, shimmer and contact gaps. Measure edge distances and cumulative cost. Run the shared checks.
- [ ] 3.3 Present the comparison and record the player's decision.

## 4. Trial 3 — Sun and sky

- [ ] 4.1 Compare directional slope statistics at two wind strengths. Evaluate the sun once and isolate reflected sky and transmission without the added warm band.
- [ ] 4.2 Check calm lines, moving glints, shadows, both mirror tiers, rain and reef visibility. Record peak counts, edge distances and cost. Run the shared checks.
- [ ] 4.3 Present the comparison and record the player's decision.

## 5. Trial 4 — Moving objects

- [ ] 5.1 Combine ambient and local displacement once. Compare short-wave transport on and off while preserving contact impulses and buoyancy.
- [ ] 5.2 Inspect wake separation, moving window boundaries, crown roots and droplet landings. Replay `impact`, `steering`, `dense`, `spin`, `roll` and the floating log. Run the shared checks.
- [ ] 5.3 Present normal-speed play and the cumulative comparison with the original. Record the player's decision.

## 6. Shared checks and closeout

- [ ] 6.1 For each trial record matched `hero`, `reef` and `beach` rounds and `sunset`, `horizon`, `swell`, `cruise`, `release`, planar and underwater results. Report GPU timings, memory, repeated misses and regressions separately.
- [ ] 6.2 Run `./verify.ps1 weather water_waves ripples splash water_entry buoyancy` on each candidate. Confirm active GPU behavior in play.
- [ ] 6.3 After acceptance remove rejected experiments, reconcile pending optics requirements, update affected contracts, validate strictly and attach the evidence. Promote and archive accepted work only.

## 2026-12-15

Historical record only. Open tasks are retired without acceptance or changes to adopted specifications.
