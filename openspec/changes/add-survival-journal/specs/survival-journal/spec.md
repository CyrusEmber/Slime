## ADDED Requirements

### Requirement: Durable single run
The survival island SHALL provide one automatic save, manual save, and a startup choice when progress exists.

#### Scenario: Continue a settlement
- **WHEN** the player saves and continues in a fresh process
- **THEN** the player resumes at the saved position with both inventories, growth, built facilities, supplies, crops, companions and learned technology intact
- **AND** no construction, birth or research costs are charged again

#### Scenario: Automatic checkpoint
- **WHEN** active play reaches the save interval or the player closes the window
- **THEN** the game checkpoints the run without requiring a manual save

#### Scenario: Protect existing progress
- **WHEN** a player cancels a new game or exits the startup choice
- **THEN** existing progress remains intact

#### Scenario: Damaged data
- **WHEN** the latest snapshot fails validation
- **THEN** offer a valid previous snapshot if available or report the failure and require confirmation to start over

### Requirement: Open survival milestones
The journal SHALL show persistent stages for the settlement, companions and technology in both languages without ending play.

#### Scenario: Out of order completion
- **WHEN** a player completes a later objective before an earlier one and switches language
- **THEN** the journal remains open and reflects both states in the selected language

#### Scenario: All goals met
- **WHEN** every milestone is complete
- **THEN** the player may close the journal and continue normal survival with no reset or ending
