# Spec Delta

## Purpose

Defines visible water disturbances from object crossings, wakes and rain. These effects never feed buoyancy.

## ADDED Requirements

### Requirement: Entry ripples scale with impact

An object crossing the surface downward SHALL raise waves whose amplitude and expansion speed increase with impact speed up to their caps. Object size sets the wave scale and lifetime.

#### Scenario: Impact speed scales amplitude
- **WHEN** two entries are made at one third and at full impact speed
- **THEN** their peak source amplitudes below the cap differ in approximately a 3:1 ratio, within 15%

#### Scenario: Weak entry stays quiet
- **WHEN** an object crosses the surface at very low speed
- **THEN** no visible ring is produced

#### Scenario: Slime splash reaches the edge of the body
- **WHEN** the playable slime drops from 1.0 m above still water
- **THEN** the initial round crest starts near its body radius and the source amplitude is at least 7 mm

### Requirement: The entry footprint shapes the ripple

The ripple footprint SHALL respond to the cross-section and shape an entering object presents to the surface. Directional footprints stay oriented with the contact that produced them.

#### Scenario: An elongated object strikes in two orientations
- **WHEN** the same elongated body enters end-first and broadside at matched impact speeds
- **THEN** the end-first entry produces a compact round ripple, and the broadside entry produces a wider, stronger ripple elongated along the contact

### Requirement: Slime splashes show water displaced by energetic contact

An energetic slime crossing SHALL disturb the water when the lower skin passes the waterline. The footprint SHALL scale with the body. Fine outgoing ripples SHALL bend the surface normals and refraction, alongside broad mesh displacement. The curved crown mesh SHALL carry the main splash silhouette and release smaller ballistic droplets from its lip. Fast or sharply turning shallow wading SHALL throw a small sideways spray.

#### Scenario: A fast drop splashes
- **WHEN** the slime drops from 1 m into still water
- **THEN** the surface mesh dips near the body as the crown curls outward, then a rounded crest and finer ripples travel away from the contact
- **AND** 2–6 larger drops and 8–20 smaller drops peel away from the crown over the course of the impact
- **AND** the crown and impact droplets clear within 0.55 s while the crest continues expanding, slowing and fading

#### Scenario: An oblique drop carries momentum into the splash
- **WHEN** the slime enters with comparable downward speed and appreciable horizontal motion
- **THEN** the crest pushes farther and rises higher along the direction of travel
- **AND** the crown and airborne drops carry the same directional bias

#### Scenario: The slime leaves the water
- **WHEN** upward motion carries the slime clear of the water
- **THEN** the surface briefly lifts under the departing body and settles into a depression with ripples spreading outward
- **AND** a narrower crown lifts toward the departing body, sheds droplets and falls outward
- **AND** the next energetic landing produces a fresh entry splash

#### Scenario: Gentle movement stays quiet
- **WHEN** the slime crosses the waterline gently, floats at rest or wades slowly without turning sharply
- **THEN** no airborne spray appears

#### Scenario: Fast wading throws spray to the sides
- **WHEN** the wet slime moves quickly or makes a sharp turn at speed in shallow water
- **THEN** it throws a small sideways spray separate from the trailing wake

### Requirement: A moving body leaves a wake

A body floating and moving across still water SHALL leave a trailing wake pattern.

#### Scenario: Wake visibility
- **WHEN** a floating prop moves at 0.6 m/s across still water
- **THEN** a V-shaped wake is visible in the seabed-detail capture

### Requirement: Rain raises ripples

When rain intensity is above zero, droplets SHALL inject ripples across the surrounding water area at the configured rate.

#### Scenario: Rain off is silent
- **WHEN** rain intensity is zero
- **THEN** no rain-driven rings appear

### Requirement: Ripple animation advances on a fixed step

The ripple field SHALL advance on a fixed simulation step accumulated from frame time.

#### Scenario: A frame spans multiple steps
- **WHEN** the accumulated frame time covers two simulation steps
- **THEN** the field advances two steps and carries the remaining time into the next frame

### Requirement: Ripples are centred without swimming

The ripple region SHALL be positioned so that its contents do not drift relative to the seabed as a body moves.

#### Scenario: No drift over a long walk
- **WHEN** a body moves the ripple window for 10 s
- **THEN** visible rings within the overlap stay anchored to fixed seabed features
