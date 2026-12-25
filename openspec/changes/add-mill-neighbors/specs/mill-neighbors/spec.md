## ADDED Requirements

### Requirement: Independent village life
The playable mill village SHALL run the householder and bread seller on independent utility selectors with shared island time.

#### Scenario: Daily rounds
- **WHEN** island time crosses the work, meal, afternoon and rest periods
- **THEN** villagers follow their respective routines without removing collectible food

#### Scenario: A conversation is interrupted
- **WHEN** the two available villagers meet in the yard and danger interrupts their exchange
- **THEN** they stop talking and respond, and previews cannot advance their actions

### Requirement: Local assistance
Villagers SHALL distinguish an uncertain disturbance from a call for help and use the existing patrol.

#### Scenario: A harmless noise
- **WHEN** the seller hears a nearby sound without evidence of an attack
- **THEN** the seller investigates and resumes the day without alarming the guard

#### Scenario: A report reaches the patrol
- **WHEN** a villager is attacked or hears an unobstructed call and reaches an available guard
- **THEN** the guard checks the reported area and only attacks with confirmed sight

#### Scenario: A blocked report
- **WHEN** distance, a wall or an unavailable guard prevents the call
- **THEN** no remote alarm begins and an unanswered report eventually expires
