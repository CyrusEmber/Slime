## ADDED Requirements

### Requirement: Crest Shallow Water on the existing island

The island SHALL run the Godot port of Shallow Water 1.4.7 Beach with the existing Crest 5.10 core and game resources.

#### Scenario: Play at the coast

- **WHEN** the island is created and the water simulation runs
- **THEN** Beach uses the existing seabed and incident waves before Dynamic Waves are added
- **AND** the renderer receives shallow displacement, flow and foam without changing the original island bed or adding wet-ground history

#### Scenario: Exercise River independently

- **WHEN** the GPU fixture supplies a channel bed and inlet levels
- **THEN** the River preset routes water around the obstacle without loading a Unity package
