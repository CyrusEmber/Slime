## ADDED Requirements

### Requirement: Deformed slime reflection
The slime material SHALL reflect the current frame's deformed scene around its rim and wet folds using screen-space depth and normals.

#### Scenario: Squash and roll
- **WHEN** the SoftBody changes shape or the camera moves with Slime SSR enabled
- **THEN** the reflection follows the current silhouette and rejects samples behind the current surface
- **AND** refraction, bubbles, SSS and the analytic environment sheen remain visible

### Requirement: Independent fallback
Slime SSR SHALL be off by default and independently switchable from hardware ray shadows and reflections.

#### Scenario: Toggle and respawn
- **WHEN** the player enables SSR, respawns the slime, then disables SSR
- **THEN** the current player material receives the setting, the respawn preserves the setting, and disabling restores the original shader output

#### Scenario: Scenery outside the camera
- **WHEN** the player turns in front of the gate with gel reflections enabled
- **THEN** a local environment capture supplies reflections of the surrounding scene even when a screen ray misses
- **AND** only the visible player skin receives the probe, the skin is excluded from capture, and the face remains readable
- **AND** moving away or changing daylight refreshes the capture, and disabling the option restores the skin layers

#### Scenario: Surface and internal details
- **WHEN** a player charges a jump, launches and lands under changing lighting
- **THEN** the depth-matched reflection is weighted by angle, wetness and final roughness
- **AND** the face, cargo, frost, contact patch and oil remain legible, and the fire form compiles without screen reads

### Requirement: Low cost transmission
The playable gel SHALL use its live dimensions to approximate transmission and internal detail without additional scene geometry or hardware ray tracing.

#### Scenario: View through compressed gel
- **WHEN** the optical option is enabled on a regular soft player
- **THEN** the transmitted light and internal features follow the changing optical path while the existing lens pass retains ownership of registered clear shells

#### Scenario: Directional light through the gel
- **WHEN** uncovered player gel is in direct daylight above a supported receiver
- **THEN** a bounded projection follows the sun direction and deformed body dimensions
- **AND** disabling the option, replacing the gel with a solid or fire form, or reaching night clears the projection
