## ADDED Requirements

### Requirement: Laboratory entry
The direct PCG entry SHALL start at the laboratory vessel and omit selected-site trials.

#### Scenario: A region is selected
- **WHEN** the player starts the default mainland layout with a selected region
- **THEN** the initial checkpoint remains inside the broken vessel

#### Scenario: Editing the connected world
- **WHEN** the player opens F7 in pcg_test
- **THEN** both regions remain present without a map switch

#### Scenario: Legacy entry
- **WHEN** the player opens play_test
- **THEN** the original gate start remains available

### Requirement: Capital crossing
The PCG world SHALL keep the valley joined to the mainland and provide one long sea bridge to the capital island.

#### Scenario: Crossing on foot
- **WHEN** a primitive slime walks across the deck from either approach
- **THEN** it reaches the opposite dry bank in the same scene without swimming or replacing the player
