# Spec Delta

## Purpose

Defines sub-centimetre surface detail: rings raised by an object entering the water, the wake a slow-moving body leaves, and rain. These details are visual only and never feed buoyancy.

## ADDED Requirements

### Requirement: Entry ripples scale with impact

An object crossing the surface downward SHALL raise concentric rings whose amplitude, wavelength, expansion speed and lifetime scale with the object's size and impact speed.

#### Scenario: Impact speed scales amplitude
- **WHEN** two entries are made at one third and at full impact speed
- **THEN** their peak field amplitudes differ in approximately a 3:1 ratio, within 15%

#### Scenario: Weak entry stays quiet
- **WHEN** an object crosses the surface at very low speed
- **THEN** no visible ring is produced

### Requirement: A moving body leaves a wake

A body floating and moving across still water SHALL leave a trailing wake pattern.

#### Scenario: Wake visibility
- **WHEN** a floating prop moves at 0.6 m/s across still water
- **THEN** a V-shaped wake is visible in the seabed-detail capture

### Requirement: Rain raises ripples

When rain intensity is above zero, droplets SHALL inject ripples across the surrounding water area at the configured rate.

#### Scenario: Rain off is silent
- **WHEN** rain intensity is zero
- **THEN** no rain-driven rings appear and the surface matches a clear-weather capture

### Requirement: Ripple animation is deterministic

The ripple field SHALL advance on a fixed step accumulated from frame time, and SHALL be reproducible for the same sequence of inputs.

#### Scenario: Repeat capture matches
- **WHEN** the same scenario is captured twice with the ripple debug output enabled
- **THEN** the two debug images are byte-identical

### Requirement: Ripples are centred without swimming

The ripple region SHALL be positioned so that its contents do not drift relative to the seabed as a body moves.

#### Scenario: No drift over a long walk
- **WHEN** a body walks across the ripple region for 10 s
- **THEN** the pattern does not slide relative to fixed seabed features
