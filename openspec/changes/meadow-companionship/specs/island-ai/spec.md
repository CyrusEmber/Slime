## ADDED Requirements

### Requirement: Continuous meadow motion
Roaming animals SHALL carry speed, facing and joint transitions across decisions without advancing them during utility previews.

#### Scenario: Turn and set out
- **WHEN** a resting animal chooses a destination behind it
- **THEN** it turns over multiple steps, accelerates in its facing direction and brakes as it approaches the goal

#### Scenario: Interrupted pose
- **WHEN** danger breaks a greeting, a hop stops or a fox loses a target mid-bound
- **THEN** the new decision takes effect immediately while the joint pose and vertical displacement settle over time

### Requirement: Short companionship
Compatible animals SHALL be able to travel together briefly after a mutual greeting.

#### Scenario: Depart together
- **WHEN** both finish greeting within range
- **THEN** one leads and one approaches with a stopping gap and bounded duration

#### Scenario: Break away
- **WHEN** the partner disappears or danger interrupts the pair
- **THEN** following ends and the old movement cannot resume after the interruption
