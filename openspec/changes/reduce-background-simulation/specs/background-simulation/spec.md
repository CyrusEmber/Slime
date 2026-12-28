## ADDED Requirements

### Requirement: Preserve gameplay while reducing background work
The island SHALL preserve gameplay timing and spatial thresholds while skipping redundant updates.

#### Scenario: Wildlife returns
- **WHEN** a dormant range becomes active with danger nearby
- **THEN** sensing and reactions resume immediately and camera visibility does not determine sight

#### Scenario: Pickup wakes
- **WHEN** a dry resting pickup moves or water can reach it
- **THEN** its normal contact checks resume without waiting for a camera update

#### Scenario: Harvest changes
- **WHEN** the last fixed item leaves a plot or a save restores it
- **THEN** regrowth and real harvest items follow the original timing even outside the camera
