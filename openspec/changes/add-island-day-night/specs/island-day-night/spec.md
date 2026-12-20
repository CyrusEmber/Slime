## ADDED Requirements

### Requirement: Continuous island day
F5 SHALL start at 18:00 and advance one game minute per second of unpaused simulation by default. Daylight including twilight SHALL span 04:00–20:00 and night the remaining eight hours.

#### Scenario: A trip across midnight
- **WHEN** a new session advances for 120, 360, 600 and 1440 cumulative simulation seconds
- **THEN** the island reaches 20:00, 00:00, 04:00 and 18:00 respectively, independent of draw rate
- **AND** the transition through midnight has no visible reset

#### Scenario: Pause during sunset
- **WHEN** the game pauses and resumes
- **THEN** the light stays at the paused hour and resumes without catching up to wall time

### Requirement: Coherent moving light
The sky, ambient illumination, directional key and water highlights SHALL follow the same hour. The island SHALL use at most one shadow-casting directional light and respect the selected shadow quality.

#### Scenario: Clear shoreline
- **WHEN** the same shore is viewed at 07:00, 12:00 and 18:00 with shadows enabled
- **THEN** a tree casts a shorter shadow at noon than at either low sun angle, with morning and evening shadows on opposite sides
- **AND** the sun and reflected glint agree with the lit side of the tree and buildings
- **AND** the clear 18:00 view preserves the existing golden sunset direction and appearance

#### Scenario: Dusk and dawn
- **WHEN** the camera follows a clear evening into night and back through dawn
- **THEN** sunlight fades into cool moonlight and visible stars, then returns without a flash, double shadow or visible shadow flip
- **AND** with shadows disabled the sky and water still change while directional shadows remain off

#### Scenario: Return without a torch
- **WHEN** a player travels the same shoreline at clear midnight without a nearby fire
- **THEN** the slime silhouette, bank edge and next landing remain distinguishable
- **AND** an existing campfire stands out as a local warm light when approached

### Requirement: Independent weather and repeatable review
Weather SHALL modify lighting at the current hour. Fixed views and weather takes SHALL reproduce their intended time of day.

#### Scenario: Rain at night
- **WHEN** the player blends to rain at midnight, holds weather for ten simulation seconds and selects clear
- **THEN** clouds attenuate moonlight, the clock advances ten minutes during Hold and clearing restores night lighting at the current hour
- **AND** crossing dawn does not select a new weather preset or clear surface deposits

#### Scenario: Replay at another hour
- **WHEN** a weather take spanning dusk is replayed later
- **THEN** the same recorded steps show the same hours and weather, and stopping returns to the independently advancing live hour

#### Scenario: Fixed reference
- **WHEN** F6 or a standard fixed capture runs without an explicit hour
- **THEN** the existing sunset lighting remains fixed throughout warmup and capture under the selected weather
- **AND** an explicit review hour yields the same lighting regardless of shot order or weather sample time for identical conditions
