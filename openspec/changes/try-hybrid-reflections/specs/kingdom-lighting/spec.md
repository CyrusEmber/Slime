## ADDED Requirements

### Requirement: Optional reflected light
The main view SHALL support hardware reflections independently of cached lamp shadows and retain the default appearance when disabled.

#### Scenario: Move around the knight and gate
- **WHEN** a supported device enables reflections and the camera moves
- **THEN** the incident direction follows the viewer, reflected geometry comes from the world and misses keep environment lighting

#### Scenario: Change mode
- **WHEN** the player turns reflections off or the active backend lacks the ray tracing pipeline
- **THEN** the raster path remains available without an active ray reflection pass
