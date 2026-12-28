## ADDED Requirements

### Requirement: Editable movement defaults
The game SHALL read motion, deformation, jumping, pouncing, guarding, swimming and input timing from a persistent Inspector resource.

#### Scenario: Local reset
- **WHEN** a player resets local volume controls
- **THEN** the session restores the project resource values without changing the resource

### Requirement: Supported pounce movement
The default pounce charge SHALL target half normal walking speed on open dry ground.

#### Scenario: Charge while moving
- **WHEN** a primitive holds a direction during a charged pounce
- **THEN** supported steady travel approximates 50 percent of walking at that volume and release still launches
