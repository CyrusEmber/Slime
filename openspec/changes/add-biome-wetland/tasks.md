## 1. Terrain and ownership

- [x] 1.1 Reserve `wetland` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [ ] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.

## 2. Models and behavior

- [x] 2.1 Produce three weeping willow variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three dawn redwood variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three alder variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Frog, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Mallard, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Beaver, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Mud creature, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

- [x] 3.1 Add `tests/test_biome_wetland.gd`. Check roster counts, competing contacts and cleanup. Reverse mass ratio and break the tongue line. Wash twice. Verify a completed pile leaves bridge access and water samples intact.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_wetland valley_geography wildlife_plan` and the joint checks in the shared design. Fail on any assertion.
- [ ] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-wetland --strict`. Leave acceptance and archival to a later review.
