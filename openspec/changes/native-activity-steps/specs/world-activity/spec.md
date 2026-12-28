## ADDED Requirements

### Requirement: Equivalent native activity steps
The existing activity owners SHALL retain scheduling, ordering and numerical behavior when using native steps.

#### Scenario: Actor changes visibility, urgency or profile
- **WHEN** the same view and interrupts are delivered
- **THEN** simulation decisions, sleep, pose timing and wake agree with the script

#### Scenario: Loose pickup crosses water
- **WHEN** a pickup moves, sleeps or changes ownership
- **THEN** the original ordering, rest transitions and water registration rules apply

#### Scenario: A procedural step runs
- **WHEN** the same terrain and motion are supplied
- **THEN** anchors, support, body and leg transforms agree with the script
