## ADDED Requirements

### Requirement: Skip direct sunlight only for sheltered views

The renderer SHALL preserve sky lighting, local lamps and their dynamic shadows while suppressing direct sun and directional cascades in a verified sheltered view.

#### Scenario: Spawn behind the vault
- **WHEN** the active perspective camera is sheltered from visible direct sunlight in the buried laboratory
- **THEN** only local shadow passes remain and the sun still illuminates the sky

#### Scenario: Opening or other view
- **WHEN** a camera approaches the exposed stairs or observes the exterior independently
- **THEN** its direct sunlight and shadows are active before the exterior is visible

#### Scenario: Reentry
- **WHEN** the active camera returns to shelter
- **THEN** the optimization resumes without changing other cameras or quality settings
