## ADDED Requirements

### Requirement: Directional mainland wind waves
The ocean SHALL use the current Crest wind direction and speed with mainland terrain to modulate incident wind waves without introducing a local water source or changing the mean water level.

#### Scenario: Change heading
- **WHEN** a steady eastward wind reverses
- **THEN** an exposed western shore loses wind wave energy and an open eastern shore gains it without regenerating terrain

#### Scenario: Coastline shelter
- **WHEN** an exposed cape and a sheltered bay receive the same wind
- **THEN** intervening land reduces the wind waves in the bay relative to the cape

#### Scenario: Local disturbances
- **WHEN** a boat or swimmer creates wakes in shelter
- **THEN** wind exposure scales neither the local wake nor river flow
