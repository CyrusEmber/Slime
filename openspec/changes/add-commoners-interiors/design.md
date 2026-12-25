# Residential interior generation

## Scope and baseline

Start with seed 2485 in `tests/test_kingdom_ember_block.gd`. Keep the eight lots, 10 × 8 m court, four 3 m street approaches, overlook, cellar and Water drain. The fixture's `Parcel._row_house` calls `KingdomSurface._home`, which fills the footprint with two solid boxes. Replacing only the door would leave both obstacles. Use a separate shell builder for these lots so existing kingdom houses keep their current behavior.

## Plan each lot before building it

Keep the prototype generator under `tests/` and independent of the controller
fixture. One generator owns the shared furniture recipes. Each seed gets a
new parcel with its own surface batches, motion, props, reservations, stairs
and colliders. Return it only after the assembled clearance checks pass.
On failure return null and expose the seed and blocked endpoints on the
generator. Earlier parcels may still be in use. A room planner can also
be reused between lots and resets all per-lot state before drawing a layout.

1. Use the block seed and stable row, side and column identifiers. Derive separate random streams for room layout and furniture. Work in lot coordinates with local +Z facing the porch. Preserve the exterior generator's random sequence.
2. Pick a household role and a layout that fit the measured interior. Reserve the outside approach, door, internal circulation and any stairs before dividing rooms. Use a compact single room where necessary. Give larger plans separate living and sleeping areas. Include a two-storey example with a working stair in the reference block.
3. Generate side and rear walls, front jambs, lintel, floor and an open threshold. Split the stone plinth at the doorway. Keep beams, lamps, shutters and porch props clear of the opening. Cut the stairwell through the upper floor and provide supported landings. Keep the doorway open without an interaction prompt.
4. Choose furnishings by room function. Generate wall and floor candidates, then check their full occupied volume and usable approach against the room, prior objects and reserved routes. Keep wall fixtures on solid wall spans. Preserve access to windows and balconies where a route is provided.
5. Build meshes and collision from the same accepted plan. Check actual colliders, including small pieces that the existing solid batching may omit. Retry a conflicting placement locally, then drop optional clutter or choose a simpler layout. Reject a still-invalid block with seed, lot ID and blocked endpoints. Never silently seal or omit a home.

## Household examples

Use the shared prop recipe cache for furniture. The furniture builder owns local
geometry, metric UVs, finish, contact surfaces, front and support anchors.
The room planner owns household selection, orientation, free space, combinations
and bounded retries. Keep the block isolated. The same selected mesh and rigid
placement feed batching and static contact, including turned and thin pieces.
Keep open spaces under tables and between legs. UV0 is a repeating material
map in metres. Reuse between separate charts is intentional. Inspect a grid
on the final mesh and test stretch, orientation and seams before handoff.

| Role | Room arrangement | Furniture candidates |
|---|---|---|
| Family home | Kitchen and eating area, sleeping nook | Hearth, table, chairs, bed, cupboard |
| Bakery | Work area against an outer wall, dry storage | Oven, preparation table, flour sacks |
| Carpenter | Open workspace, side storage | Bench, timber rack, tool shelf |
| Merchant | Front counter, living space upstairs | Counter, shelves, bed, chest |
| Storehouse dwelling | Clear central aisle with storage bays | Crates, barrels, grain bins |
| Modest home | One shared room | Bedroll, stool, small table |

Roles may repeat across eight lots. Vary room boundaries, stair side where feasible and object arrangement. A change of tint alone does not count as a new layout.

## Dimensions to verify

The current lots are roughly 4.55–5.30 m wide and 4.4 m deep. The earlier 6 × 8 m two-storey sketch illustrates room relationships only. Do not enlarge every lot to fit that sketch. Check usable headroom against the roof and floor structure before assigning an upper storey.

| Feature | Initial target |
|---|---|
| Wall thickness | 0.15–0.25 m |
| Clear entrance | 1.6 m wide × 2.2 m high |
| Threshold rise | At most 0.08 m |
| Storey height | About 2.8 m where the envelope permits |
| Clear stair width | 1.5 m |
| Clear route between furnishings | At least 1.3 m |

Measure clearances after furnishing. The unloaded starting body rests at roughly 1.01 m wide and 0.95 m high. Verify entry, turning and exit with the controller. Use supported stair flights for ordinary circulation. No required jump, squeeze or form change.

## Camera and acceptance

The prior 4.35 m outdoor ray check cannot demonstrate indoor visibility. Use the gameplay follow camera on entry, a turn beside furniture, stair ascent and descent, and exit. Check both porch orientations, low beams and the upper floor. Record where the body or route disappears behind a solid surface. Correct layout conflicts first. Any shared camera behavior change needs separate review.

Keep the seed, lot IDs, routes, failures and paired visual evidence with the eventual implementation. Automated checks and player acceptance are separate.

## Prototype check, 2026-12-24

The fixture uses a 5 cm threshold and a 1.64 m clear opening. The south inner
merchant has a 2.10 m loft rise within the existing roof. Its 1.55 m flight
uses two support planes. A shallow first step lets Primitive start climbing
without a jump. The north inner porches allow side entry around the overlook
and cellar. The northeast return turns clear of the posts before joining the
street. The 7 cm awning strips share one solid in this fixture.

Lot IDs are side, row and column. Baseline values are world Z at the end of
1,500 ticks of forward input from each porch. No baseline body reached the
interior. Each new visit starts in the court. The loaded run carries 0.35 kg
on the return only.

| Seed 2485 lot | Baseline Z (m) | Household | Unloaded / loaded return |
|---|---:|---|---|
| -1_0_0 | -9.600 | Family | Pass / pass |
| -1_0_1 | -9.622 | Baker | Pass / pass |
| -1_1_0 | 8.245 | Merchant, both levels | Pass / pass |
| -1_1_1 | 8.158 | Joiner | Pass / pass |
| 1_0_0 | -9.695 | Modest | Pass / pass |
| 1_0_1 | -9.637 | Family | Pass / pass |
| 1_1_0 | 8.154 | Modest | Pass / pass |
| 1_1_1 | 8.049 | Joiner | Pass / pass |

Run `tests/test_kingdom_ember_block.gd` headless at `--fixed-fps 60` with
`-- --routes` for the continuous loaded visits and exterior checks. Use
`-- --unloaded <lot>` for a fresh unloaded visit. The layout checks also
cover 76, 173 and 2026. Only 2485 has controller evidence.

The local board entry is `20261224-230800-commoners-interiors` under
`screenshots/review/`. The paired 4K clips use a fixed inspection path
through both porch orientations. Before construction that path goes inside
the solid boxes. The final stair frame faces the wall. See `follow-canopy/`
for separate gameplay stills, `routes-final.txt` and `unloaded-final.txt`
for controller evidence and `loft-camera.txt` for the strict visibility run.
The gameplay stills precede the northeast waypoint correction.

**Camera review remains open.** The canopy collision restored the view at
the sampled thresholds. The rear landing still pushes the camera too close
on the turn toward the stairs. In `-- --visibility -1_1_0`, 149 of 2,192
samples put the body centre outside the frustum and 42 had an obstructed
centre ray. These counts include the approach and return and can overlap.
The strict command exits 1. No shared camera change or player acceptance
is included.

## Furniture review, 2026-12-25

Board entry `20261225-000414-furniture-pcg` compares seven pieces in the
original furnished prototype and the new recipe pool. The paired 3840 × 2160
clips contain 84 frames each at 12 fps. The clips follow identical camera
arcs. See `grid/` for the 19 checker views, `parts.blend` for the two turned
templates, and `audit.txt` for triangle counts. These are local review files.

The 11 recipes produced 19 variants and 10,092 triangles across the library.
The largest relative edge or area error on UV0 was 0.0015%. The grid repeats
across separate pieces. Each lathe band has its own seam. This check covers
repeating furniture materials only. The contact test compares all transformed
faces, then probes the table top, leg, gap, oven opening and back in Jolt.
Exact static faces trade higher physics cost for the hollow spaces. This
prototype has no mainland performance sign-off.

At seed 2485 all eight fresh unloaded visits and the continuous loaded route
passed, including the loft, street, overlook, fall recovery, cellar and drain.
See `unloaded.txt`, `routes.txt` and `follow/`. The strict loft camera run
still exits 1, with 41 blocked centre rays and 160 offscreen centres in 2,245
samples. See `loft-camera.txt` and `follow/-1_1_0-1280.png`. The shared
camera and player settings are unchanged. Review and acceptance stay open.

## Follow camera correction, 2026-12-25

This run supersedes the earlier visibility failures. Test the actual body
centre against the eye ray and frustum. Also require four points 0.45 m from
the centre along the camera's horizontal and vertical axes to stay in frame.
Apply these checks to every visit, including unloaded and continuous runs.
The camera reduces shoulder and height bias at short range and searches for
clearance above a landing. No edits to the home geometry, controller or input
heading were required.

Local comparison `20261225-001248-interior-camera` uses seed 2485. Run
`tests/test_kingdom_ember_block.gd` at 60 fixed ticks per second. Use
`-- --visibility <lot>` or `-- --unloaded <lot>` for one fresh visit,
`-- --routes` for the continuous run and `-- follow_movie <frames> <stills>`
for the two camera passes on the hidden desktop. Each clip samples every
tenth tick at 6 fps. Both contain 140 frames at 3840 × 2160, with 17 matched
stills. Probe inputs steer to the same waypoints. The body can cross a
waypoint on different ticks, so a matched frame may differ slightly in pose.

| Visits | Samples | Obstructed centre | Centre outside | Edge outside |
|---|---:|---:|---:|---:|
| Loaded baseline, fresh per lot | 16,997 | 161 | 478 | Unmeasured |
| Loaded, fresh per lot | 16,946 | 0 | 0 | 0 |
| Unloaded, fresh per lot | 15,595 | 0 | 0 | 0 |
| Loaded continuous | 16,987 | 0 | 0 | 0 |

The fresh merchant visit went from a maximum 3.75 m camera step to 0.28 m.
Fast corrections remain possible at the two north inner approaches, up to
1.90 m in one tick by the cellar roof. The collision check takes priority
over easing. These probes do not measure every pixel of a deforming body.
Player feedback remains open.

The camera results above cover the home visits. The subsequent Water drain
return in `routes.txt` failed at (5.222, 0.349, 4.488) after 1,500 ticks.
The same stop reproduced in `drain-alone.txt` with the home and street visits
omitted and no follow camera instantiated. The full block regression remains
open independently of the camera checks.

## North approaches and drain recovery, 2026-12-25

The previous sightline could clip a porch post while the next view was
already clear on the other side. Sweep the previous arm with the existing
wide probe. Retract first when the arm is at risk. If the interpolated view
is obstructed, test nearby steps along the camera axes and vertically.
Keep the body clearance and check each candidate with the same sphere
and centre ray. A trapped camera can still correct immediately.

At the court end of the drain the post planter extended to x = 4.76 m.
Water contacted it as the body expanded. Reserve 0.85 m along the route
and 0.60 m across it on each side of the return point. Size the planter
from the post out to that boundary with room for the rim and leaves.
Check the assembled solids against the reserve during generation. The
40 cm opening, controller, input sequence and arrival radius are unchanged.

See `screenshots/review/20261225-004022-porch-drain/` for `routes.txt` and
`unloaded.txt`. At seed 2485 the eight continuous visits produced 16,987
loaded and 15,691 unloaded observations with no occluded centres, offscreen
centres or missed edge samples. Neither inner north visit exceeded 0.281 m
per physics tick in either run. Water returned in 292 ticks and settled at
(5.066, 0.463, 4.501) one second after releasing crawl. The complete block
route passed, including the overlook, fall recovery and cellar.

The controller changed during recording. For a matched comparison use
`20261225-004148-porch-return`. The pre-fix camera and original planter
were replayed in a temporary fixture using the same movement code as the
result. Both Forward+ runs recorded 1,721 and 1,702 samples on the two
north visits. The largest camera steps went from 2.122 and 1.886 m to
0.280 m each. The 3840 × 2160 clips contain 150 frames at 15 fps, one
frame every four physics ticks, with 17 matching stills. The drain segment
uses a fixed view and shows the exit under crawl. Forward+ can eventually
push past the old planter. The 1,500-tick timeout was reproduced headless.
Use the route assertions above for return and recovery. Player review of
close turns remains open.

## Close porch turns, 2026-12-25

At a short radius a small lateral step can rotate the camera through a
large angle, particularly above the player. Full lateral steps also reversed
direction repeatedly at a post. Limit angular travel around the moving
body separately from retraction. Check each intermediate arm for clearance.
Allow a stationary view or a quarter step at the post. Smooth the remaining
aim change only if the player still fits in the projection. Add a contact
box spanning the two caps of each porch lamp. The decorative mesh alone
could hide the player without blocking the centre ray.

The matched Forward+ comparison is `20261225-005042-porch-camera`.
The two inner north visits at seed 2485 used 1,683 and 1,778 physics ticks
with identical waypoint times. Each 3840 × 2160 clip samples every other
tick at 30 fps for 200 frames. The 18 stills include the lamp on exit at
`-1_0_0-1070.png`. The original east approach failed the 0.30 m step
check on this replay at 0.946 m. Both corrected visits peaked at 0.280 m.

| Maximum rotation per 60 Hz tick | West | East |
|---|---:|---:|
| Forward+ before | 17.94° | 79.11° |
| Forward+ after | 3.41° | 4.17° |
| Continuous loaded | 3.40° | 4.21° |
| Continuous unloaded | 3.40° | 4.33° |

The two continuous runs cover all eight homes. Their 32,678 samples
had no blocked centre rays or failed centre and edge framing checks.
The new 5° threshold applies to the two inner north visits. It measures
the full camera orientation including the turn on exit. Review the player
experience separately from these scripted routes.

## Rebuilding the courtyard

Instantiate `scripts/pcg/ember/commoners_block.gd` once and call `generate(seed)` for each
parcel. Check for null and read `error` before using the result. Use the
returned parcel's `attach(host)`, `solid_chunks()`, `stairs` and `ramps` together.
The caller owns the host and its lifetime. Regeneration leaves attached
objects and earlier parcels alone. The mainland generator remains unchanged.

Run `tests/test_kingdom_ember_block.gd` with `-- --plans` for a generation-only
check. It builds seeds 2485, 76, 173 and 2026, rejects a forced street
obstruction and regenerates 2485 from the same pool. The final parcel must
match the first in render batches, lot poses, props and contact geometry.
The room check reuses the planner in reverse lot order. `tests/test_furniture.gd`
also covers a repaired loft, a rejected narrow room and a successful ground
floor rebuild. Before isolation, two runs of 2485 accumulated 74 furniture
placements. Both builds now contain 37. The four single-build output
fingerprints matched the pre-extraction fixture.
