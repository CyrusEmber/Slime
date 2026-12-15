# space-slime-follower Specification

## Purpose
Define how the space slime stays near the player and expresses attention through flight, refraction and blinking in island survival.

## Requirements

### Requirement: Continuous flight

The play entry SHALL provide exactly one hovering space slime independent of colony followers, gravity and physical collisions.

#### Scenario: Travel across terrain and water

- **WHEN** the player starts, jumps and dives
- **THEN** she stays nearby on any side, slightly above the head at rest, rising after takeoff and following below the surface without pushing the player
- **AND** rotating the camera alone does not move her resting anchor

#### Scenario: Turn in place or reverse

- **WHEN** the player changes heading while the companion is within comfortable range
- **THEN** she may stay on her current side without circling to a prescribed bearing
- **AND** she follows again when the player moves out of range

#### Scenario: Recover separation

- **WHEN** the player respawns or separation exceeds the catch-up distance
- **THEN** she briefly distorts the background and relocates to the current hover point with zero residual velocity
- **AND** no duplicate or waiting companion remains behind

### Requirement: Smooth acceleration and braking

The follower SHALL interpolate its velocity toward a distance-dependent target velocity using time-adjusted lerp for both acceleration and braking.

#### Scenario: Start and stop on a straight path

- **WHEN** the player runs from rest and stops outside the recovery condition
- **THEN** chase speed builds over successive updates and eases down toward zero near the stationary anchor
- **AND** she settles without sustained oscillation or a visible snap

#### Scenario: Pause and resume

- **WHEN** play pauses during pursuit
- **THEN** translation, breathing and optical animation freeze and resume without integrating paused time

### Requirement: Refractive companion

The space slime SHALL appear as a nearly colorless lens with pronounced background magnification, a thin Fresnel edge, a crisp pinpoint reflection and a nominal diameter of 35% of the player's default diameter.

#### Scenario: Observe at rest

- **WHEN** viewed against grass over two idle cycles
- **THEN** the silhouette and refracted region expand and contract together by ±5% every four seconds while the body gently bobs
- **AND** a local rainbow arc fades in and out over about one second at irregular intervals with clear gaps

#### Scenario: Recognize motion and attention

- **WHEN** she accelerates and brakes sharply
- **THEN** the lens stretches along travel and briefly compresses before recovering
- **AND** two focused highlights appear during occasional glances and fade after each glance

#### Scenario: Look around while hovering

- **WHEN** the player rests through a glance
- **THEN** her gaze turns away from the player and her eyes tilt together as she rotates
- **AND** she returns her attention to the player without needing to change sides

#### Scenario: Blink during a glance

- **WHEN** she holds a glance toward the player
- **THEN** the light points sit about 30% of the disk diameter apart
- **AND** they briefly flatten together into two separate short lines and reopen before the gaze fades

#### Scenario: Cross a foreground edge

- **WHEN** the lens passes behind an opaque rock or approaches the screen boundary
- **THEN** the rock occludes her and no rectangular outline or dragged foreground appears
