# Spec Delta

## Purpose

Defines what the water plane looks like from above: how colour, reflection, foam and wave shape respond to viewing angle, water clarity and shore depth, such that a still capture is repeatable.

## ADDED Requirements

### Requirement: Water colour follows view-path absorption

Water colour SHALL be derived from the length of the view ray inside the water column, not from vertical depth alone. Shallow grazing views and deep vertical views over the same bed point SHALL differ in colour.

#### Scenario: Clarity changes the body colour
- **WHEN** two captures are taken of the same reef transect, one at low clarity and one at high clarity
- **THEN** mean luma over the water rows differs by more than 0.05 in absolute value

#### Scenario: Depth span survives the change
- **WHEN** the reef shot is measured after the rewrite
- **THEN** `water_depth_span` is at least 0.10

### Requirement: Reflection strength follows the viewing angle

The share of reflected colour SHALL increase as the view becomes more grazing and stay low at steep angles, following the physical Fresnel response for water.

#### Scenario: Reflection falls back to sky when the ray misses
- **WHEN** the screen-space reflection ray leaves the frame or is occluded
- **THEN** the surface shows the sky colour instead of a black or smeared patch

#### Scenario: Planar reflection is optional and costed
- **WHEN** the planar reflection tier is enabled and disabled at the same camera
- **THEN** `frame_ms` for both captures is recorded, and the frame time difference is reported rather than assumed

### Requirement: The underside of the surface is rendered

Below the surface, the water SHALL show a mirrored view of the water body outside a circular window, and the sky inside that window.

#### Scenario: Submerged debug camera
- **WHEN** a debug capture is taken from below the surface looking horizontally
- **THEN** the image shows a bright sky disc with a dark ring around it, with no hard horizontal seam across the seabed

### Requirement: Wave displacement is depth-damped and bounded

Wave displacement SHALL fade out as the bed rises toward the surface, so the waterline stays aligned with the painted wet-sand band. Total still-water vertical displacement SHALL NOT exceed 0.06 m.

#### Scenario: Waterline agrees with wet sand
- **WHEN** the water is disabled and re-enabled on the beach shot
- **THEN** the wet-sand band boundary does not move relative to the waterline

### Requirement: Foam appears at the shore and at submerged contact

A foam band SHALL appear where the water meets the shore and where water meets any submerged geometry, sharing one threshold rule.

#### Scenario: Reef foam target
- **WHEN** the reef shot is measured after the rewrite
- **THEN** `foam_contrast` is at least 0.13

### Requirement: Review captures use a frozen wave phase

Water animation SHALL be driven by an injected phase value rather than elapsed time, and a frozen phase SHALL be used for captures.

#### Scenario: Wave phase stays fixed during capture
- **WHEN** a review shot is rendered with water animation disabled
- **THEN** the wave phase stays at the configured capture value
