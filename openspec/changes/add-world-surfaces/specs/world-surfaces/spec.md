## ADDED Requirements
### Requirement: Resolve the actual contact
The world SHALL identify the surface at a contact using the struck part, collider and terrain position.

#### Scenario: Shared collider
- **WHEN** two shapes on a physics body represent timber and rock
- **THEN** each ray returns the material of its own shape

#### Scenario: Mixed terrain
- **WHEN** a contact moves between grass, bare rock, sand, a road and paving
- **THEN** the survey at the contact point determines the result without requiring separate colliders

#### Scenario: Shallow water
- **WHEN** the bed is below the reference water level
- **THEN** the base material and positive water depth are both available

### Requirement: Support and compatibility
The resolver SHALL distinguish missing support from an unknown solid and preserve existing impact tags.

#### Scenario: Jump or removal
- **WHEN** a supported body loses its contact
- **THEN** querying support returns no surface

#### Scenario: Weapon and armour
- **WHEN** a wood weapon on a metal guard is countered
- **THEN** weapon contact resolves wood while ordinary body contact resolves metal

#### Scenario: Unknown solid
- **WHEN** a collider has no surface information
- **THEN** the existing hard response is retained
