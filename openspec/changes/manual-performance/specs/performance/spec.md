## ADDED Requirements

### Requirement: Manual measurements
The runner SHALL support individual and full hidden measurements without scheduling.

#### Scenario: Record a baseline
- **WHEN** the operator requests a full baseline
- **THEN** each successful fixture records three samples and their median with environment and revision

#### Scenario: Invalid measurements
- **WHEN** a probe fails or omits required data
- **THEN** the runner reports failure, exits nonzero and excludes that fixture from baselines

### Requirement: History
The project board SHALL display measurements and compatible changes.

#### Scenario: Single fixture
- **WHEN** a compatible fixture is measured again
- **THEN** its history shows the change and retains unrelated results
