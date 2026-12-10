# Playground

## ADDED Requirements

### Requirement: The playground is the island

Running the project or opening the playground scene SHALL launch the generated playable island with the blue slime protagonist, water, and the playground controls. The same protagonist SHALL appear after returning to shore and on a new water drop.

#### Scenario: Open either entry point
- **WHEN** the player runs the project or runs the playground scene
- **THEN** the island gameplay and controls are available

#### Scenario: Review the island
- **WHEN** a named review view is captured
- **THEN** playground controls and test objects stay out of the frame

### Requirement: Weather and water behavior can be tested in place

The playground SHALL let the player switch between sunset and rain, return the slime to shore, drop the slime over water, and try different slime density ratios. It SHALL retain the current density when starting a new slime drop.

#### Scenario: Change weather in play
- **WHEN** the player switches to rain and then back to sunset
- **THEN** lighting and precipitation follow the selected weather without restarting the island

#### Scenario: Compare water entry
- **WHEN** the player selects the end-first and broadside log drops in turn
- **THEN** both drops use the same location and initial lowest-point clearance, and the prior test log is replaced

#### Scenario: Inspect the water
- **WHEN** the player cycles the camera
- **THEN** the player can inspect the water test area, shoreline and underside, and return to the follow camera

#### Scenario: Observe a wake
- **WHEN** the player launches a log along the water surface
- **THEN** the log uses the normal water forces and wake emitter
