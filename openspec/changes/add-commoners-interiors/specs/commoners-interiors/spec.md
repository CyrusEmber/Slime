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
