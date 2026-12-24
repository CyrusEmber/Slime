## ADDED Requirements
### Requirement: Material impact playback
The audio system SHALL mix both contacting materials once for each qualifying impact.

#### Scenario: Same projectile against different targets
- **WHEN** a slime hits a mushroom and then an armoured guard
- **THEN** the gel cue is retained and the surface response changes

#### Scenario: Different bodies against a wall
- **WHEN** ice and stone hit the same wall below the break threshold
- **THEN** each body retains its own sound with the same surface response

### Requirement: Spatial impact dynamics
Sound SHALL originate at the contact and respond to strength and listener distance.

#### Scenario: Heavy collision
- **WHEN** impact strength increases
- **THEN** the playback gains weight and audible range within bounded limits

#### Scenario: Distant listener
- **WHEN** the listener moves away from the collision
- **THEN** the sound attenuates and becomes silent beyond its range
