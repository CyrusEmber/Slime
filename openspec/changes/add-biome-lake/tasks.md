## 1. Terrain and ownership

- [x] 1.1 Reserve `lake` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [x] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.

## 2. Models and behavior

- [x] 2.1 Produce three lakeside birch variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three pond cypress variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three shore pine variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Swan, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Koi, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Pond turtle, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Crystal jellyfish, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

See [regional checks and handoff](verification.md) for the shared entry, trial and regression results.

- [x] 3.1 Add `tests/test_biome_lake.gd`. Check roster counts, competing contacts and cleanup. Sample surface and bed separation, turtle release, warning visibility and one bounded pulse. Repeat across a solid rock to exclude through-wall effects.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_lake valley_geography wildlife_plan` and the joint checks in the shared design. Fail on any assertion.
- [x] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-lake --strict`. Leave acceptance and archival to a later review.
