## ADDED Requirements

### Requirement: Start menu
The game SHALL show a paused, bilingual start menu with new game, continue, slot selection and settings.

#### Scenario: Starting with no saves
- **WHEN** the player starts without a valid checkpoint
- **THEN** continue is disabled and new game opens three independent destinations

#### Scenario: Choosing a run
- **WHEN** more than one valid checkpoint exists
- **THEN** continue opens the most recently saved run and selecting a different slot opens that run
- **AND** saving only updates the selected slot and its own backup

#### Scenario: Replacing progress
- **WHEN** the player chooses an occupied destination and cancels
- **THEN** the save and its backup are unchanged

#### Scenario: Settings
- **WHEN** the player adjusts language, game volume or camera sensitivity
- **THEN** preferences survive restart independently of the active save

### Requirement: World progress
A checkpoint SHALL retain the player's position, time, weather, exploration, harvest availability, loose items, production and encounter progress alongside colony and technology.

#### Scenario: Returning to a harvested area
- **WHEN** a player collects an item, leaves another on the ground and resumes in a fresh process
- **THEN** collected items do not duplicate, dropped items remain and depleted plots continue their countdowns

#### Scenario: Continuing exploration
- **WHEN** a player saves after visiting a settlement or advancing an encounter
- **THEN** the visited site and encounter progress remain while destructive changes to scenery reset

#### Scenario: Existing saves
- **WHEN** a compatible original single-slot save exists
- **THEN** it is available in the first slot with defaults for missing world data
