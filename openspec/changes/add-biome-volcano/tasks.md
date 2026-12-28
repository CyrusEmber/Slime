## 1. Terrain and ownership

- [x] 1.1 Reserve `volcano` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [x] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.

## 2. Models and behavior

- [x] 2.1 Produce three volcanic black pine variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three dragon tree variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three charred snag variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Rock lizard, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Black scorpion, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Cave bat, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Spark spirit, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

- [x] 3.1 Add `tests/test_biome_volcano.gd`. Check roster counts, competing contacts and cleanup. Compare dry and wet fuel on the same flight path. Douse mid-dive and repeat away from heat. Verify no ignition on wet ground and a safe round trip past vents.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_volcano mainland valley_geography` and the joint checks in the shared design. Fail on any assertion.
- [x] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-volcano --strict`. Leave acceptance and archival to a later review.

See [regional verification](verification.md) for fixture scope, captures, and the two outstanding shared checks. Production distribution remains disabled.
