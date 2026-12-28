## 1. Terrain and ownership

- [x] 1.1 Reserve `meadow` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [ ] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.

## 2. Models and behavior

- [x] 2.1 Produce three white oak variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three apple variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three silver birch variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Rabbit, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Red fox, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Sika deer, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Bounce mushroom, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

- [x] 3.1 Add `tests/test_biome_meadow.gd`. Check roster counts, competing contacts and cleanup. Compare light and heavy drops, side contact and sustained rest. Count releases and measure bounded cap travel. Hit one ripe apple twice and count pickups.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_meadow meadow_animals meadow_hunt foraging` and the joint checks in the shared design. Fail on any assertion.
- [x] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-meadow --strict`. Leave acceptance and archival to a later review.
