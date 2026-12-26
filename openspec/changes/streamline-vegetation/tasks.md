## 1. Implementation
- [x] 1.1 Separate ecological coverage and verify nested coverage across supported whorl counts.
- [x] 1.2 Share pine branch data and skip redundant runtime meshes. Compare source bounds and proxies.
- [x] 1.3 Validate species controls and build repeatable previews.
- [x] 1.4 Verify procedural props, forest selection, valley integration and matched captures.

## 2. Verification notes
The full and compact builders produced equal card arrays at all three levels for eight variants. The forest retained the same tree positions and five fungi sites on seed 2485. The temporary board entry 植被/20261226-185200-植被管线 has ten matching views and a 96-frame sweep per revision.

The seed 2485 count audit found 1,297 tree candidates after road clearance. The hinterland capital sightline excluded 123 oaks and 45 pines, leaving 1,129. All 49 cover cells matched their installed tree and ground cover counts. The previous snapshot omitted thickets. `test_pcg_vegetation.gd` now checks the two shrub types separately, compares each cell with its placement counts and retains exact species and district totals.
