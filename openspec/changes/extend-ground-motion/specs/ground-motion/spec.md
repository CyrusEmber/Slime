## ADDED Requirements

### Requirement: Actor-local travel phases
The winning action SHALL own an independent start, travel and recovery cycle without delaying a higher priority danger.

#### Scenario: An animal interrupts a walk
- **WHEN** a walking meadow animal detects danger
- **THEN** its existing escape or defensive response takes priority immediately and any abandoned start cannot resume

#### Scenario: A companion changes jobs
- **WHEN** a companion is interrupted or stops at a target
- **THEN** its old ground motion cannot move it beyond the goal or through another action

### Requirement: Preserve native slime movement
The AI SHALL budget companion ground travel without imposing animal turns or a second deformation on the slime.

#### Scenario: A slime follows a checked route
- **WHEN** a worker approaches a berry or follows the player
- **THEN** it accelerates and brakes along the selected route, takes at most one step per update and retains its own pose

#### Scenario: A preview is requested
- **WHEN** the utility selector is evaluated without execution
- **THEN** the actor's motion state stays unchanged
