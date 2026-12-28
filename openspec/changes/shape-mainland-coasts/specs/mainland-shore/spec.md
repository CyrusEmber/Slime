## ADDED Requirements

### Requirement: Climate-shaped mainland relief
The mainland PCG SHALL derive continuous coastal land and sea profiles from the seeded coastline, prevailing climate, relief and drainage without changing wave settings.

#### Scenario: Opposite exposure
- **WHEN** the shipped climate drives wind eastward
- **THEN** exposed western highlands are generally steeper at the shore than sheltered eastern lowlands, with local variation

#### Scenario: Continuous bed
- **WHEN** the grid crosses the coast
- **THEN** land and bed share a waterline and elevations, and beach shallows deepen gradually without noise-induced pits

#### Scenario: Replay
- **WHEN** a cached world is restored or runtime weather changes
- **THEN** the same seed and climate produce the same relief independent of current wind and preserve channels and navigable piers
