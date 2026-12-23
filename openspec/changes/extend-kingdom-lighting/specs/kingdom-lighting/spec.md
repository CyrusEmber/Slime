## ADDED Requirements

### Requirement: Bounded local shadows
The renderer SHALL bound nearby kingdom shadows independently of the sun.

#### Scenario: Lower quality or leave the street
- **WHEN** the player selects Off or Low, or switches to a hidden surface
- **THEN** surface fixtures release their maps and the existing sun setting is respected

### Requirement: Moving direct illumination
The hardware benchmark SHALL compare single frame sampling with temporal and spatial reservoirs and edge-aware filtering.

#### Scenario: Move and cut
- **WHEN** the camera moves across a wall and changes viewpoint
- **THEN** incompatible surfaces reject history, cuts start clean, and measured radiance stays finite

### Requirement: Indirect light
The high quality indirect lighting option SHALL respond to changing illumination without baking a fixed hour.

#### Scenario: Toggle the effect
- **WHEN** indirect lighting is enabled then disabled in play
- **THEN** the same meshes and clock remain available and the fallback retains its contact lighting
