## ADDED Requirements

### Requirement: Independent radial plan
The survey SHALL generate five descending districts around a central plaza, preserving reserved ring streets and radial approaches.

#### Scenario: Rebuild a city
- **WHEN** the same seed and dimensions are generated twice
- **THEN** the lots repeat in clergy, crown, commerce, commoners and industry order, with one palace in the second ring

#### Scenario: Change the avenues
- **WHEN** four or eight gates are requested
- **THEN** each gate connects to all five landings and the plaza without cutting through a building lot

### Requirement: Cathedral hierarchy
The survey SHALL measure the cathedral and skyline from the generated pieces.

#### Scenario: Inspect the skyline
- **WHEN** the built cathedral is measured at its local grade
- **THEN** the front to apse length and the main spire height are each 250 metres and the palace roof stays below the main spire
