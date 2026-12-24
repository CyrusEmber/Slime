# Residential interior generation

## Scope and baseline

Start with seed 2485 in `tests/test_kingdom_ember_block.gd`. Keep the eight lots, 10 × 8 m court, four 3 m street approaches, overlook, cellar and Water drain. The fixture's `Parcel._row_house` calls `KingdomSurface._home`, which fills the footprint with two solid boxes. Replacing only the door would leave both obstacles. Use a separate shell builder for these lots so existing kingdom houses keep their current behavior.

## Plan each lot before building it

1. Use the block seed and stable row, side and column identifiers. Derive separate random streams for room layout and furniture. Work in lot coordinates with local +Z facing the porch. Preserve the exterior generator's random sequence.
2. Pick a household role and a layout that fit the measured interior. Reserve the outside approach, door, internal circulation and any stairs before dividing rooms. Use a compact single room where necessary. Give larger plans separate living and sleeping areas. Include a two-storey example with a working stair in the reference block.
3. Generate side and rear walls, front jambs, lintel, floor and an open threshold. Split the stone plinth at the doorway. Keep beams, lamps, shutters and porch props clear of the opening. Cut the stairwell through the upper floor and provide supported landings. Keep the doorway open without an interaction prompt.
4. Choose furnishings by room function. Generate wall and floor candidates, then check their full occupied volume and usable approach against the room, prior objects and reserved routes. Keep wall fixtures on solid wall spans. Preserve access to windows and balconies where a route is provided.
5. Build meshes and collision from the same accepted plan. Check actual colliders, including small pieces that the existing solid batching may omit. Retry a conflicting placement locally, then drop optional clutter or choose a simpler layout. Reject a still-invalid block with seed, lot ID and blocked endpoints. Never silently seal or omit a home.

## Household examples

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
