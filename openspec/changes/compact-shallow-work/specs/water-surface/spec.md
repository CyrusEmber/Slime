## ADDED Requirements

### Requirement: Shallow work follows liquid and terrain coverage

The shallow solver SHALL avoid redundant work in stationary interiors while retaining the current grid and physical timestep.

#### Scenario: High dry land and incoming waves
- **WHEN** dry tiles are surrounded by quiet dry neighbours and a front later approaches
- **THEN** the interior can sleep and the front can advance across the former boundary at the original rate

#### Scenario: Shallow influence ends offshore
- **WHEN** the beach mask is zero throughout the sampling footprint
- **THEN** display work may be omitted while transport, boundaries and lateral supply to the beach remain valid

#### Scenario: Return after a level change
- **WHEN** the water level resets or the camera moves away from the coast and returns
- **THEN** active water, wet sand decay and the river inlet remain consistent with the unculled reference
