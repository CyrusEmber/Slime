## ADDED Requirements

### Requirement: Native simulation parity
The game SHALL preserve the reference step when native acceleration is enabled or unavailable.

#### Scenario: Mobile surface moves or becomes wet
- **WHEN** shelter, location, water or precipitation changes
- **THEN** exposure, moisture, snow and replay remain consistent with the original receiver order

#### Scenario: Animal turns and stops
- **WHEN** an animal steers, brakes or flees
- **THEN** the same movement proposal passes through the original collision and pose logic

#### Scenario: A pickup enters waves
- **WHEN** probes are missing, returning from local support or fully registered
- **THEN** registration, immersion, forces and wake use the existing sampling and integration order
