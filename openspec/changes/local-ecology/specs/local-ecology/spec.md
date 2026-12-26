## ADDED Requirements

### Requirement: Habitat distribution
The generator SHALL scale wildlife opportunities with terrain area and vary local density by seed and habitat.

#### Scenario: Survey a mainland
- **WHEN** the same terrain is generated twice
- **THEN** home ranges repeat, include locally clustered and sparse areas and respect excluded ground

#### Scenario: Explore near a settlement
- **WHEN** roadside plants are generated
- **THEN** wild plots exclude wheat and human grain stock remains available

#### Scenario: Leave a range
- **WHEN** the player moves beyond 64 metres from its centre
- **THEN** that group remains hidden and inactive
