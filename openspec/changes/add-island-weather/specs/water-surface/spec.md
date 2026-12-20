# Spec Delta

## MODIFIED Requirements

### Requirement: Weather presets control visible rain

The islet SHALL offer selectable sunset and rainy presets. The rainy preset SHALL soften the lighting and show mist, rain streaks and surface drops. Streaks SHALL fall vertically in calm air and lean downwind under a crosswind.

#### Scenario: Same beach view in both presets

- **WHEN** the beach is captured from the same camera under settled sunset and rainy weather
- **THEN** the rainy view shows visible streaks, mist and rain rings, while the sunset view has no weather-driven streaks or rain rings

#### Scenario: Rain intensity scales streaks

- **WHEN** rain intensity is raised at a fixed streak phase in calm air
- **THEN** streak opacity increases while streaks remain vertical

#### Scenario: Wind changes direction

- **WHEN** a crosswind reverses at constant rain intensity
- **THEN** the horizontal drift of falling drops reverses with the wind while the rain continues

#### Scenario: Slow the rain in mixed precipitation

- **WHEN** the reviewer sets the existing vertical streak speed multiplier to 0.25 in sleet
- **THEN** the falling drops advance through one quarter of their default vertical travel for the same interval
- **AND** snow, horizontal wind drift, water rings and wet contact keep their own timing

## ADDED Requirements

### Requirement: Island wind and the water editor

Open sea wind waves SHALL follow the island's mean wind. Explicit water study overrides SHALL take precedence for water alone until released. Weather edits SHALL preserve the selected spectrum, swell source, camera and active contacts.

#### Scenario: Turn the mean wind at sea

- **WHEN** Island water starts at 10 km/h toward world +X and a reviewer turns the mean wind to 90° at the same speed
- **THEN** the next sea spectrum update receives 10 km/h toward +Z and short waves turn while existing swell and wakes continue
- **AND** changing only a local gust leaves the mean sea input unchanged

#### Scenario: Compare with an isolated water setting

- **WHEN** a reviewer overrides water wind, changes island wind and releases the override
- **THEN** land follows the island wind throughout, water keeps the override while set and then receives the current island wind
- **AND** a reference preset indicates its own wind source and returning to island control restores the latest island wind without resetting the camera or local contacts

### Requirement: Wind respects inland water regions

The central lake and river SHALL show directional wind detail in surface shading. Lake wind SHALL leave incident sea waves, sea normals, current and foam excluded. River wind SHALL preserve the downstream current. Local wakes and buoyancy SHALL remain independent of inland wind detail.

#### Scenario: Wind changes over the lake

- **WHEN** the reviewer turns the island wind with a swimmer in the lake
- **THEN** fine directional highlights turn, the swimmer's wake remains traceable and no incident sea swell enters the lake
- **AND** setting calm air removes the fine wind texture while the wake continues to travel

#### Scenario: A calm lake stays physically calm

- **WHEN** an undisturbed central lake sample is observed in calm conditions and again in a strong crosswind
- **THEN** absolute vertical wave displacement stays below 0.01 m and horizontal flow speed stays below 0.01 m/s in both samples
- **AND** the separate calm-entry check retains its peak limit of 0.1 mm

#### Scenario: Blow against the river

- **WHEN** a steady wind along the river is reversed against the prescribed current with a drifting body in view
- **THEN** the visible wind texture reverses while the current and body drift continue downstream
- **AND** the reversal introduces no second current, foam source or interruption of the body's wake

### Requirement: Atmospheric effects stop at the waterline

Airborne precipitation and air mist SHALL affect only the air segment of a view through the moving waterline. Snow SHALL disappear on contact with open water.

#### Scenario: Dive through rain and fog

- **WHEN** the camera crosses a moving crest, looks up through it and returns to air
- **THEN** the underwater segment shows no airborne streaks, flakes or doubled haze
- **AND** the bank, surface reflections and exposed part of the slime return to the same atmospheric lighting and fog without a residual tint

#### Scenario: Snow on the lake

- **WHEN** snow falls on a shoreline and open water with rain off
- **THEN** snow remains on eligible land while the moving water stays free of a snow layer and rain rings
