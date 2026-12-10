# Spec Delta

## Purpose

Defines what happens below the surface: how the view is tinted and fogged while submerged, how a deformable body floats, and how a rigid prop settles on the water.

## ADDED Requirements

### Requirement: Submerged view is filtered by the water column

While the camera is below the surface, the image SHALL be absorbed and scattered according to the length of the view segment that lies under water.

#### Scenario: Above and below differ
- **WHEN** the same world position is captured from above the surface and from below it
- **THEN** mean saturation differs by more than 0.08

#### Scenario: Partial submersion has no seam
- **WHEN** the camera sits exactly at the surface
- **THEN** the transition across the frame is continuous, with no horizontal line separating absorbed and unabsorbed regions

### Requirement: The underwater pass costs nothing above water

The submersion filter SHALL become a no-op when no part of the view segment is below the surface, so it can stay enabled permanently.

#### Scenario: The dry view has no underwater effect
- **WHEN** a capture is taken with the camera fully above water
- **THEN** the submersion filter adds no visible underwater tint or haze

### Requirement: A deformable body floats by displaced volume

Buoyancy SHALL be computed from the body's current deformed surface, so that a squashed body displaces a different volume than a round one, and the floating height reflects the body's density relative to water.

#### Scenario: Density sets floating height
- **WHEN** the body density is set to 0.62 of water and the body is left to settle
- **THEN** roughly 62% of its volume is below the surface, and this holds within 10% after 5 s

#### Scenario: Increasing relative density deepens immersion
- **WHEN** identical slimes settle in still water at two different relative densities below 1.0, with the same mass, mesh and buoyancy gain
- **THEN** the denser slime's centre settles lower relative to the surface

#### Scenario: Squashing changes the float height
- **WHEN** the body is compressed and released at the surface
- **THEN** its submerged volume changes with the compression rather than staying constant

#### Scenario: Lateral force pushes a squashed body out
- **WHEN** the body is squashed off-centre at the surface
- **THEN** it drifts sideways rather than staying pinned in place

### Requirement: Buoyancy does not depend on frame rate

The force applied to the body SHALL be frame-rate independent.

#### Scenario: Frame rate comparison
- **WHEN** the same drop is simulated at the normal physics rate and at a doubled rate
- **THEN** the settling time and final float height agree within 10%

### Requirement: A rigid prop floats with orientation

A floating prop SHALL settle with a natural list rather than remaining perfectly level, and SHALL stay near its spawn point in still water.

#### Scenario: Driftwood settles
- **WHEN** the prop is dropped from 0.3 m above the surface
- **THEN** it settles within 2 s, rests within 35° of horizontal, and stays within 0.5 m of its spawn point over the next 10 s

#### Scenario: Prop stays out of review stills
- **WHEN** any review capture is taken
- **THEN** the floating prop does not appear in the frame
