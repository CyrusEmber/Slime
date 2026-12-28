[Regional fixture results and outstanding integration checks](verification.md)

## 1. Terrain and ownership

- [x] 1.1 Reserve `snow` paths and implement the regional survey against the [shared contract](../../../docs/design/world/biome-roster.md#parallel). Test the eligible and rejected sites with order shuffled.
- [ ] 1.2 Compare preview and play across the shared seed set. Verify traversal, boundaries and omissions.
  - Regional fixtures pass for 2485 and 76. Production entry comparison awaits the shared alpine profile.

## 2. Models and behavior

- [x] 2.1 Produce three spruce variants and check silhouette, support contacts and clearances.
- [x] 2.2 Produce three fir variants and check silhouette, support contacts and clearances.
- [x] 2.3 Produce three dwarf mountain pine variants and check silhouette, support contacts and clearances.
- [x] 2.4 Build or adapt Arctic fox, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.5 Build or adapt Ibex, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.6 Build or adapt Snow wolf, exercise its action sequence and automate its encounter scenario plus interruption.
- [x] 2.7 Build or adapt Snowball spirit, exercise its action sequence and automate its encounter scenario plus interruption.

## 3. Integration and review

- [x] 3.1 Add `tests/test_biome_snow.gd`. Check roster counts, competing contacts and cleanup. Compare matched runs on fresh snow, a depleted trail and rock. Check clamp, reset, heat response and safe dismount. Verify the ascent without a mount.
- [x] 3.2 Have the integrator register the new test target. Run `./verify.ps1 biome_snow mainland valley_geography` and the joint checks in the shared design. Fail on any assertion.
- [x] 3.3 Review model evidence and hidden player-camera captures at the prescribed resolutions. Record remaining playtest decisions separately.
- [x] 3.4 Run `openspec validate add-biome-snow --strict`. Leave acceptance and archival to a later review.
