## ADDED Requirements

### Requirement: Audible body actions
The game SHALL play guard, pounce and water exit sounds on realized actions and reserve flight noise for fast dry airborne motion.

#### Scenario: A blocked action
- **WHEN** a menu prevents a pounce or guard
- **THEN** the action emits no sound

#### Scenario: Left mouse input
- **WHEN** the player clicks the soft body
- **THEN** the click applies no deformation or body sound and the water form retains its whip attack

#### Scenario: Rebound versus block
- **WHEN** a braced hit is reflected
- **THEN** a distinct release accompanies the existing weapon contact without a second damage sound

#### Scenario: Water transition
- **WHEN** a moving body leaves water after sustained contact
- **THEN** it emits one exit and remains quiet on dry frames or respawn

### Requirement: Contact materials
Motion and impact audio SHALL respond to the sampled support or hit material while preserving the body's own cue.

#### Scenario: Support changes
- **WHEN** a player rolls or crawls across materials and loses support
- **THEN** the ground texture changes and fades away in air

#### Scenario: Elemental landing
- **WHEN** a non-primitive body lands
- **THEN** the body keeps its own impact sample and the new support provides the surface response

#### Scenario: Impact selection
- **WHEN** a hit reports grass, sand, dirt, water, gel or ice
- **THEN** the response uses that material and unknown solids still use the hard fallback

#### Scenario: Glancing contact
- **WHEN** a wall impact has greater tangential than normal speed
- **THEN** a short material scrape accompanies the impact and releases its voice

#### Scenario: Water whip against a wall
- **WHEN** the same swing intersects a wooden wall on multiple ticks
- **THEN** one splash and one wood response play without applying damage to a target behind it
