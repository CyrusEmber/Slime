## ADDED Requirements

### Requirement: Stable physics layer names
The project SHALL expose the existing bit assignments through shared constants and matching Godot 3D physics layer names.

#### Scenario: Loading existing content
- **WHEN** the game loads a preset or form with serialized physics masks
- **THEN** layers 1, 2, 3, 10, 12 and 13 retain the meanings World, Pickup, Player, Target, ImpactSolid and CameraBlocker respectively
- **AND** gameplay code uses named masks without changing existing serialized values

### Requirement: Query isolation
The project SHALL keep world contacts, combat detection and camera blocking independently selectable.

#### Scenario: Reparenting an explicit world body
- **WHEN** a generator adds, removes and reinserts a World body
- **THEN** its layer and contact mask remain as assigned without an autoload listener or pass-through group

#### Scenario: Starting from a clean checkout
- **WHEN** the project's headless bootstrap prepares a fresh checkout
- **THEN** gameplay and test scripts can use PhysicsLayers without individual script preloads

#### Scenario: Moving past a railing
- **WHEN** a camera sweep and a world query cross a causeway rail
- **THEN** only the world query detects the rail and both detect the deck

#### Scenario: Selecting a combat target
- **WHEN** a query includes World and Target
- **THEN** it can hit world surfaces and target areas without selecting the inset impact solid, player or pickups

#### Scenario: Restoring an object
- **WHEN** a carried ball is released or a door closes
- **THEN** the body regains World and CameraBlocker membership without adding camera filtering to its physical contact mask
