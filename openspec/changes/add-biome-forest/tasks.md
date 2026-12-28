## 1. Terrain and ownership

- [x] 1.1 Reserve `forest` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [ ] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.

## 2. Models and behavior

- [x] 2.1 Produce three ancient oak variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three beech variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three chestnut variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Red squirrel, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Wild boar, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Brown bear, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Root sprite, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

- [x] 3.1 Add `tests/test_biome_forest.gd`. Check roster counts, competing contacts and cleanup. Track a nut from impact to cache. Charge bare stone and test a blocked grab. Interrupt a hold by water, fire and actor unloading.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_forest meadow_animals wildlife_encounters` and the joint checks in the shared design. Fail on any assertion.
- [ ] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-forest --strict`. Leave acceptance and archival to a later review.

[Regional adapter, verification results and pending shared checks](integration.md)
