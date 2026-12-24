## ADDED Requirements

### Requirement: Traversable grain stores
The mill settlement SHALL provide a covered passage joining two accessible stores.
#### Scenario: Search the drain
- **WHEN** a slime enters the first grain store
- **THEN** it can cross the drain, recover a collectible and exit the second store

### Requirement: Harvest and process oats
The mill SHALL support contact harvesting and voluntary processing through existing cargo controls.
#### Scenario: Harvest
- **WHEN** the slime pushes the roller through its stroke
- **THEN** one oat pickup appears and a new stroke requires time away from the field
#### Scenario: Mill a portion
- **WHEN** the player spits oats at the stone
- **THEN** the miller reacts and a single edible cake appears after processing
- **AND** other cargo remains untouched

### Requirement: Mill discovery
The mill SHALL leave contact interactions unlabelled and show at most one contextual key with no walkthrough or reward caption.

#### Scenario: Explore without instructions
- **WHEN** the player approaches the roller or watches the millstone work
- **THEN** the mechanism itself signals progress and no step, ingredient or outcome is announced
- **AND** the oat description does not reveal the processing sequence

#### Scenario: Feed or collect
- **WHEN** the player can collect the closest visible item within reach and capacity
- **THEN** only the pickup binding appears beside it
- **WHEN** there is no such pickup and the next release would deliver oats to an idle stone nearby
- **THEN** only the release binding appears and disappears once processing starts
