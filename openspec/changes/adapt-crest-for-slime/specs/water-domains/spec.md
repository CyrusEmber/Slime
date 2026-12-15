## ADDED Requirements

### Requirement: Single Crest ocean

The graphical island SHALL share one ocean across the main island, a generated River reach, sample terrain and boats. The GM SHALL offer independent travel and global water selection.

#### Scenario: Generate the expanded world

- **WHEN** play starts with package data available
- **THEN** the play area extends 1024 metres on each side of the origin
- **AND** the eight sample districts and 22 examples share the existing play scene
- **AND** River supplies flow from a prescribed inlet and Beach retains the main island bed

#### Scenario: Travel and change water independently

- **WHEN** a player travels with the GM
- **THEN** the global water preset and player inventory persist
- **WHEN** the player applies another global water preset
- **THEN** the player stays in place and the camera, terrain and boats retain their identities
- **AND** depth and flow remain enabled for shallow water

#### Scenario: Drive and release the boat

- **WHEN** the player takes the helm
- **THEN** steering and thrust control the existing player boat
- **AND** leaving the helm returns camera follow and movement to the slime
