## ADDED Requirements

### Requirement: Action-sensitive water response
Pooled ground SHALL react to the size and motion of supported actors.

#### Scenario: Player crosses a puddle
- **WHEN** a Slime moves and then pounces across pooled ground
- **THEN** slow movement makes small ripples and the launch produces a stronger directional wake

#### Scenario: Airborne player and landing
- **WHEN** a Slime jumps, travels unsupported and lands
- **THEN** the takeoff disturbance decays without new airborne steps and the landing emits an expanding impact

#### Scenario: Other actors
- **WHEN** animals and people step nearby
- **THEN** individual planted feet disturb the surface at their own positions and stationary feet produce no continuous waves

### Requirement: Local wetness and lifetime
Contact waves SHALL remain on liquid puddles and expire in simulation time.

#### Scenario: Rain stops
- **WHEN** a puddle remains after rain
- **THEN** movement still disturbs it and dry or snow-covered areas do not show its waves

#### Scenario: Pause and replacement
- **WHEN** simulation pauses or a player respawns
- **THEN** paused waves do not advance and a new body cannot draw a trail from the old location
