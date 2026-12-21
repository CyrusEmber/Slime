## ADDED Requirements

### Requirement: Empty wake tiles preserve visible detail and interactions

Island SHALL skip wake work only when all contributing height and velocity samples are empty. The simulation SHALL preserve the existing cascade resolutions, rates and query semantics.

#### Scenario: Distant contact in still water
- **WHEN** a body or an area input first excites a quiet cascade
- **THEN** the impulse enters on the same step as dense simulation and the incident query remains independent of wakes

#### Scenario: A wake crosses an empty tile
- **WHEN** a wave travels after contact ends or a current advects it through a tile boundary
- **THEN** adjacent samples continue to propagate and an empty fine tile still receives coarser displacement

#### Scenario: A broad source stops
- **WHEN** the solver returns from dense evaluation after a broad source stops
- **THEN** activity is refreshed from the latest wake field before any history is skipped

#### Scenario: Camera travels away and returns
- **WHEN** a matched camera sweep crosses cascade scales and returns to the incident area
- **THEN** each measured water crop stays within a mean absolute RGB error of 1/255 and at most 1% of pixels exceed a maximum channel error of 4/255 against the dense reference
