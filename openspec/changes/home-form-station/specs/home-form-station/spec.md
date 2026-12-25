## ADDED Requirements

### Requirement: Home station
Survival SHALL provide a permanent station at the original den as the only normal form switch, using E for entry, confirmation and exit.

#### Scenario: Outside the station
- **WHEN** the player opens the backpack away from home
- **THEN** the life core offers no change of form

#### Scenario: Selection
- **WHEN** a player points to a form and changes language
- **THEN** the station preserves the choice and shows its description, cost and outcome in the new language

### Requirement: Atomic evolution
The station SHALL spend one carried material and 10 volume for first water or armor, or 20 for first rock or fire. Rock requires learned armor. Rebuilding costs 5 volume only. Returning to primitive is free.

#### Scenario: First success
- **WHEN** the requested body fits and the player meets all requirements
- **THEN** the station performs one change, remembers it across respawn and save reload, and closes

#### Scenario: Invalid request
- **WHEN** an input changes, remaining volume would be at or below 30, or the body cannot fit
- **THEN** no materials, volume or learning are committed
