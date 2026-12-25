## ADDED Requirements

### Requirement: Independent water preparation
The playable world SHALL compute its bed independently of scene construction without changing the sampled data.

#### Scenario: Background sampling
- **WHEN** a playable GPU world builds
- **THEN** its bed matches the existing samples and reef overlay order at full resolution

#### Scenario: Replaced world
- **WHEN** a world exits during preparation
- **THEN** its worker cannot publish to another world

### Requirement: Entry priority
Water readiness SHALL depend on the destination of the active slot.

#### Scenario: Sheltered spawn
- **WHEN** the player enters the dry birth chamber
- **THEN** a pending water sample does not block entry

#### Scenario: High city spawn
- **WHEN** the position lies in the city footprint above the wave clearance
- **THEN** no support query blocks entry

#### Scenario: Shore or submerged restore
- **WHEN** a slot restores a swimmer or a shore position
- **THEN** physics stays paused until the water simulation has returned a local sample, including a valid dry-ground response
