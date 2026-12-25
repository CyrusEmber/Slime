## ADDED Requirements

### Requirement: Eight accessible homes
The 36 × 30 m prototype SHALL generate eight hollow, furnished homes. Starting Primitive SHALL have a supported route from the courtyard to every inhabited room and back through a real doorway.

#### Scenario: Visit the whole block
- **WHEN** the starting body walks from the court into each home and returns after furnishing
- **THEN** all eight visits reach an interior destination beyond the threshold without teleportation, precision jumps, door interaction or form changes
- **AND** neither the visible shell nor the collision geometry seals a doorway

#### Scenario: Reach an upper room
- **WHEN** the player visits the two-storey home in seed 2485
- **THEN** the player can climb the stairs, enter the upper room, turn around and descend to the street without crossing a solid floor

### Requirement: Procedural rooms and furniture
The generator SHALL derive room geometry and furniture selection and placement from the block seed, stable lot identity, available space and household function.

#### Scenario: Repeat and vary the plan
- **WHEN** a block is rebuilt with the same seed in another lot iteration order
- **THEN** each lot retains its room boundaries, openings, furniture types, transforms and collision
- **AND** across seeds 2485, 76, 173 and 2026 both room layouts and furniture arrangements exhibit variation

#### Scenario: Regenerate an isolated courtyard
- **WHEN** one generator builds several seeds, rejects a blocked street and builds the initial seed again
- **THEN** the accepted parcels share the furniture mesh cache and have independent lot, mesh placement and collision data
- **AND** the failed attempt returns no partial parcel and leaves earlier results unchanged
- **AND** rebuilding an individual room clears the previous stair, partition, reserved spaces, retry count and furniture

#### Scenario: A furnishing blocks circulation
- **WHEN** a forced furnishing placement blocks the only door, stair landing or return aisle
- **THEN** the generator deterministically repairs the affected lot or rejects the block with its seed, lot and blocked endpoints
- **AND** unaffected homes retain their plans

### Requirement: Readable routes after furnishing
The prototype SHALL preserve player visibility with the gameplay follow camera and retain existing outdoor traversal.

#### Scenario: Cross the threshold and turn
- **WHEN** the player enters, turns beside furniture, traverses any stairs and leaves with the follow camera active
- **THEN** walls, roofs and floors do not hide the player or prevent the player from seeing the next opening along the route

#### Scenario: Revisit the exterior
- **WHEN** the existing block route checks run against furnished homes
- **THEN** all four street round trips including loaded returns, the overlook, missed-jump recovery, cellar and Water drain remain passable

#### Scenario: Turn around the northern porch posts
- **WHEN** the player approaches and leaves the two inner northern homes at 60 physics ticks per second
- **THEN** the follow camera moves less than 0.30 m per tick throughout each visit and keeps the player in frame
- **AND** the change in camera orientation stays below 5 degrees per tick on the same loaded and unloaded visits
- **AND** the porch lamp blocks the camera probe even when its decorative parts are omitted from the solid batch

#### Scenario: Recover at the drain exit
- **WHEN** Water crawls through the 40 cm drain in both directions and releases crawl at the court end
- **THEN** the body regains its standing height within one second and remains within the original 0.18 m arrival radius

### Requirement: Reusable furniture
The block SHALL select cached furniture variants with stable support anchors,
usable front clearance, metric material UVs and shape-fitting static contact.

#### Scenario: Furnish two lots
- **WHEN** two placements select the same recipe variant
- **THEN** they share mesh resources and retain their own transforms
- **AND** each accepted tabletop object rests on the selected support surface

#### Scenario: Inspect finished furniture
- **WHEN** a table and its accessories are assembled in either porch orientation
- **THEN** the tabletop and individual legs block contact while the empty space between them stays open
- **AND** each rendered triangle has finite, non-degenerate UVs with measured distortion within the documented tolerance
