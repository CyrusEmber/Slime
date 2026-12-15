# scene-layout Specification

## Purpose
Keep generation review and playable survival separate while sharing the same island presets.

## Requirements

### Requirement: Two generated scene entries
The project SHALL contain exactly two Godot scene files, pcg_test and play_test. Alternate scenarios and components SHALL use scripts and presets.

#### Scenario: Inspect generation
- **WHEN** the developer opens pcg_test
- **THEN** the generated island has a review camera and no player

#### Scenario: Play the project
- **WHEN** the developer starts the project with default settings
- **THEN** play_test opens the island with the playable slime and gameplay controls
