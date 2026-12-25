# mainland-shore Specification

## Purpose

Bring shallow waves to mainland beaches and let listeners hear surf, pile impacts and receding sand wash at their actual positions. Keep these effects independent of music and give physical water queries priority.

## Requirements

### Requirement: Local wave sounds
The effects system SHALL trigger pile impacts and receding water from observed waves, without synchronous readbacks.

#### Scenario: Rising water at a pile
- **WHEN** a nearby wet pile receives a rising surge
- **THEN** its position emits a single slap until the wave recedes

#### Scenario: Receding swash
- **WHEN** a previously flooded sand point drains
- **THEN** the beach emits a single backwash sound and ignores repeated samples or relocated probes

#### Scenario: Limited query budget
- **WHEN** physical probes fill a batch or the water simulation defers a frame
- **THEN** sound probes neither displace physical queries nor force a new submission

### Requirement: Independent coastal ambience
The effects system SHALL play surf at mainland beaches and over nearby open sea without requiring music.

#### Scenario: Walk offshore
- **WHEN** a listener walks from a mainland beach onto a sea bridge
- **THEN** breaking surf fades to a quieter sea bed while weather remains independently audible

#### Scenario: Inland
- **WHEN** the listener is beside an inland lake far from the sea
- **THEN** ocean surf is silent

### Requirement: Mainland shallows
The Beach simulation SHALL use local mainland bathymetry at existing cell resolution.

#### Scenario: Travel between shores
- **WHEN** the viewer reaches mainland sand and later returns to the island
- **THEN** waves, flow and foam use the local bed at each destination without carrying wet history between them
