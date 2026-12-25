# Western residential parcel

The existing 49 m city reservation already contains the keep, market,
abbey, yards and fortifications. Fit the 36 × 30 m block at its original
metre scale on a westward extension. Align the east street with the gap
between the two rows of cottages off Inn Lane. Use the city street grade.

The POI planner owns the expanded footprint, exclusions and vegetation mask.
Survey the original deck for the city lift. The region's courtyard flag
is only used on full-size kingdoms. Both assembly paths pass the same flag
and detail seed to the existing city. The capital generator owns the west
gate, connecting deck and placement. Its child surface owns its furniture
batch, roof cover, lamps and motion. The city builds the collision groups
using the same local transform as the visible child. Keep the compact tour
and sites without the flag unchanged.

The isolated courtyard checks and the world use the same production scripts.
This supersedes the fixture-only scope of add-commoners-interiors for the
selected city. No change to the regional landmark provider is needed.

## Verification

World seed 2485 selects detail seed 3346989536 in region 6. The two scene
entry points each produced one courtyard at X −91, Z −21 with 18 furniture
batches. Only play adds the 4.25 m lift and physical contacts. The old
35 × 32 m radii still work without the flag. The new preset uses 78 × 38 m
radii to contain the west corners in the region ellipse.

Run `tests/test_kingdom_ember_block.gd` with `--plans`, `--capital` and
`--capital --unloaded` separately. The capital checks assemble the world
recipe on level terrain and compare the furniture faces in city space.
They exercise the west gate, eight rooms and loft with the follow camera.
The two return loads are 0.35 kg and zero. The furniture audit covers
19 variants and 10,092 triangles.

The paired review `20261225-010431-kingdom-court` contains 11 matched
views and a video per version. It uses a scripted camera over the city
generator. Player acceptance remains open.
