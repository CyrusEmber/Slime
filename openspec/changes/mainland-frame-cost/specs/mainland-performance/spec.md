## ADDED Requirements

### Requirement: Distance-aware presentation
Gameplay SHALL retain the original close detail and limit distant grass, chain and worker animation work.

#### Scenario: Approach from the causeway
- **WHEN** a camera approaches distant cover or an accessory
- **THEN** full detail resumes without regenerating terrain or altering collisions

### Requirement: Worker scheduling
Workers SHALL continue their routines with full-rate urgent responses.

#### Scenario: Noise reaches a distant worker
- **WHEN** a distant routine is interrupted by danger
- **THEN** the next physics tick can select the urgent action

### Requirement: Local pickup lookup
Pickup searches SHALL preserve reach, line of sight, eligibility and ties.

#### Scenario: Move a loose pickup between cells
- **WHEN** a pickup moves into reach or leaves the loose list
- **THEN** the next search reflects that change

### Requirement: Home presentation
Home updates SHALL keep simulation and interactions active while skipping unchanged presentation.

#### Scenario: A crop grows away from the player
- **WHEN** the den is distant
- **THEN** growth and meal clocks continue and returning shows current contents
