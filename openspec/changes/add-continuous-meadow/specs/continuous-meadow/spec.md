## ADDED Requirements

### Requirement: Continuous grassland
Eligible dry valley grassland SHALL have a continuous low layer of overlapping leaf groups beneath taller accents with real height, shaded roots and clustered lighter tips.

#### Scenario: Traverse a meadow
- **WHEN** a player views an open grassy verge at slime height and then from the normal follow camera
- **THEN** low leaves connect the taller clumps and leave the slime and collectibles legible

#### Scenario: Regenerate an edited cell
- **WHEN** the same seed and masks are applied again
- **THEN** the same grass returns without moving existing objects or adding collision, and water, steep rock, reserved lots, paths and excluded patches stay clear

#### Scenario: Wind crosses a rocky meadow
- **WHEN** a gust bends the meadow near a generated rock, including across a terrain cell boundary
- **THEN** plain grass stays outside the projected rock footprint, with shorter growth at its edge
- **AND** continuous grass replaces overlapping plain tufts while flower groups retain their seeded poses

### Requirement: Meadow quality
The player SHALL be able to switch Low, Medium and High grass quality independently of world shadow quality. The graphics profile SHALL retain the selection, defaulting to High.

#### Scenario: Change density at runtime
- **WHEN** the player changes grass quality without leaving the map
- **THEN** Low, Medium and High draw nested subsets averaging 25, 75 and 100 candidates per square metre with matching ground contact
- **AND** Low concentrates its candidates in connected patches with Medium-density interiors and open ground between patches
- **AND** only High submits moving blade shadows when world shadows are enabled
- **AND** the weather, flowers, collision and remaining grass roots do not move or reset

#### Scenario: Cross a low-quality patch boundary
- **WHEN** the camera crosses adjacent meadow tiles along either horizontal axis
- **THEN** the low tier uses distinct adjacent patch patterns with continuous transitions across internal and wrap boundaries
- **AND** ground contact follows the same world-space pattern
- **AND** Medium and High reuse their spatially ordered mesh independently of patch ranking

#### Scenario: Restore grass quality
- **WHEN** graphics settings are restored before or after valley generation
- **THEN** the meadow applies the saved quality and switching UI languages preserves the selection

### Requirement: Distance continuity
Rendering SHALL limit distant geometry while retaining the visual coverage of the meadow.

#### Scenario: Cross a cell edge
- **WHEN** the camera travels from a close grazing view to a distant hill
- **THEN** coverage transitions to terrain without a visible rectangular boundary or a patch jumping to a different location

### Requirement: Weather-driven movement
Grass SHALL follow the existing wind, precipitation and shelter state with roots attached to the slope.

#### Scenario: A gust passes
- **WHEN** wind crosses trees and open grass
- **THEN** tips follow the shared gust direction and travel while roots remain planted

#### Scenario: Rain, snow and drying
- **WHEN** exposed foliage becomes wet or snowy and dries later
- **THEN** droop and recovery follow local exposure and return to dry behavior as conditions clear

### Requirement: Reversible local deformation
Grounded actors SHALL displace nearby blades with bounded overlap and gradual recovery.

#### Scenario: Release dry grass
- **WHEN** the last actor leaves a calm dry patch
- **THEN** the trail recovers smoothly over one to three seconds and stops progressing while paused

#### Scenario: Scroll or teleport
- **WHEN** a moving player crosses the interaction field boundary or teleports beyond it
- **THEN** retained trails stay at their original world positions and newly exposed space contains no copied trails

### Requirement: Distinct body and gait contacts
Slime and AI contacts SHALL use their grounded footprint and motion, with height separation between floors.

#### Scenario: Slime crawls and jumps
- **WHEN** the slime crawls, compresses, jumps and lands
- **THEN** grass parts at the sides and flattens beneath the changing belly, releases in the air and responds to landing

#### Scenario: Wildlife and people cross
- **WHEN** a rabbit hops through grass beside a walking NPC and another actor crosses a bridge above them
- **THEN** grounded contacts overlap without runaway displacement and the bridge actor leaves the grass below untouched

### Requirement: Measured rendering cost
The meadow SHALL use shared geometry and bounded local updates without per-blade physics.

#### Scenario: Compare a rendering change
- **WHEN** a stage is evaluated
- **THEN** matched captures and warmed performance measurements report frame time, GPU time, draw calls and primitive counts at unchanged resolution apart from capture overhead
