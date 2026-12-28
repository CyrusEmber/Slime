## ADDED Requirements

### Requirement: Learn building recipes
The game SHALL learn a recipe once all distinct material types have been obtained and all prerequisite facilities built, regardless of order or amounts held.

#### Scenario: Learn without payment
- **WHEN** the player uses up the first ingredient and processes the last distinct ingredient after building the prerequisite
- **THEN** the recipe appears with a translated notice but placement still requires full payment

#### Scenario: Missing prerequisite
- **WHEN** a required facility is missing
- **THEN** an unlearned recipe is hidden and unavailable through shortcuts until the facility is built

#### Scenario: Continue a world
- **WHEN** the player resumes after spending ingredients or upgrading a facility
- **THEN** learned recipes remain available without replaying notifications
