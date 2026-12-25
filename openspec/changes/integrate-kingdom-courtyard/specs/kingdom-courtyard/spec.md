## ADDED Requirements

### Requirement: Residential placement
The world planner SHALL reserve one residential courtyard for the configured full-size kingdom.

#### Scenario: Select and reroll the capital
- **WHEN** the world preset generates a full-size city with the courtyard enabled
- **THEN** the city bounds and vegetation mask cover the new parcel while the original city centre, bridge and gate remain in place
- **AND** the same detail seed reproduces the same eight lots and furniture

#### Scenario: Compact kingdom
- **WHEN** a miniature or an unconfigured site is built
- **THEN** it retains the old footprint and closed west curtain

### Requirement: Connected, furnished homes
The kingdom SHALL assemble the same visible courtyard in preview and play and add playable collision only in play.

#### Scenario: Walk from the city
- **WHEN** Primitive follows Inn Lane through the west opening
- **THEN** it can reach the courtyard, visit the eight homes including the loft and return to town
- **AND** furniture contact matches the placed meshes and roof cover follows the buildings
