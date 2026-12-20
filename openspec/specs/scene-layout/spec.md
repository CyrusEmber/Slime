# scene-layout Specification

## Purpose
Start both generated entries in the same kingdom and village.

## Requirements

### Requirement: Two generated scene entries
The project SHALL contain exactly two Godot scene files, pcg_test and play_test. Alternate scenarios and components SHALL use scripts and presets.

#### Scenario: Play the generated world
- **WHEN** the developer runs pcg_test
- **THEN** the player starts at the kingdom approach and can walk to the village on the same map

#### Scenario: Inspect generation
- **WHEN** the developer presses F7 in either entry
- **THEN** the run ends and region editing opens with the current map
- **AND** pressing F7 again starts survival on the edited layout

#### Scenario: Play the project
- **WHEN** the developer starts the project with default settings
- **THEN** play_test SHALL load the same kingdom and village as pcg_test and spawn the playable slime at the kingdom approach
