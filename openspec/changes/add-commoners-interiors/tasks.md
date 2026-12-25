## 1. Reproduce and plan

- [x] 1.1 Record the current eight blocked doorways in seed 2485. Add a failing controller test that must reach a point inside each home and return to the court.
- [x] 1.2 Capture matched baseline stills and motion before visible edits. Include both porch orientations, a room turn and the intended stair route.
- [x] 1.3 Generate lot-local layouts and furniture plans. Test order independence, multi-seed variation, forced obstruction and bounded repair.

## 2. Build the prototype

- [x] 2.1 Replace solid shells in the fixture only. Generate open thresholds, interior partitions, floors and supported stairs with aligned collision.
- [x] 2.2 Furnish every room by function. Check furniture bounds, reserved aisles, overhead clearance and the return route after final collision assembly.

## 3. Verify and review

- [x] 3.1 Walk all eight homes and every inhabited floor as starting Primitive. Repeat returns with 0.35 kg cargo. Record seed, lot and route results.
- [x] 3.2 Run the existing block routes, including the forced obstruction, outdoor camera, overlook, fall recovery, cellar and Water checks.
- [x] 3.3 Inspect actual follow-camera entry, turning, stairs and exit. Compare matched stills and video in the review board and record limitations.
- [ ] 3.4 Collect player feedback on navigation and room readability before acceptance. Keep mainland activation separate.

## 4. Shared furniture models

- [x] 4.1 Migrate seven furniture types to shared recipes and reusable Blender parts.
- [x] 4.2 Place combinations and test fitted contacts, including thin parts and open gaps.
- [x] 4.3 Audit final UVs and document the manufacturing and review workflow.
- [x] 4.4 Recheck furnished visits, exterior routes and follow-camera limitations.

## 5. Repeatable generation

- [x] 5.1 Separate courtyard generation from the controller fixture and share the recipe pool across independent builds.
- [x] 5.2 Test rebuilding a room and a block after rejection. Check prior outputs, collision and repeatability with `--plans`.
