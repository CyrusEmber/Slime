# water-slime-appearance Specification

## Purpose
Keep the water form legible through motion, immersion and cargo changes.

## Requirements

### Requirement: Water slime retains readable depth in motion

The water slime SHALL show a blue body with visible bubbles and a glossy exposed surface. Both the island and refractive materials SHALL keep facial markings and cargo readable.

#### Scenario: Roll on the ground

- **WHEN** the slime rolls and different parts of its surface curl toward the ground
- **THEN** a subtle blue gradient follows the contact area without a white outline or a light pattern fixed below the face

#### Scenario: Jump from shore

- **WHEN** the slime stretches on takeoff and compresses on landing
- **THEN** the contact tint fades as the slime leaves the ground and returns where the surface bends on landing

#### Scenario: Carry an object

- **WHEN** a carried object is visible inside the body
- **THEN** the internal highlights fade over its silhouette and the object remains distinguishable from the gel

#### Scenario: Float at the surface

- **WHEN** the island slime crosses the waterline
- **THEN** the submerged gel remains visible through the island water tint and refraction
