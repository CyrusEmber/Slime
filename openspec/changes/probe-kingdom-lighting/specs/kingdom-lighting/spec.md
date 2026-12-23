## ADDED Requirements

### Requirement: Surface lamps
Kingdom fires and lanterns SHALL light their surroundings at dusk using their generated transforms, with shadows limited by the active viewport's local budget.

#### Scenario: Enter town at night
- **WHEN** daylight fades and the player approaches the gate
- **THEN** the lamps provide warm local illumination and distant lights fade out
- **AND** switching to cutaway hides the surface lights

### Requirement: Independent hardware test
The ray tracing experiment SHALL run outside play and report unsupported devices explicitly.

#### Scenario: Compare direct light
- **WHEN** a supported GPU traces the fixed city snapshot
- **THEN** the benchmark measures reference and sampled light and rejects empty or non-finite results
- **AND** no experimental GPU resources are required by the playable entry
