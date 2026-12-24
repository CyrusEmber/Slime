## ADDED Requirements

### Requirement: Reproducible landmark geometry
The landmark generator SHALL describe the full-size capital and external church envelopes before world placement and SHALL produce matching landmarks in preview and play from accepted inputs.

#### Scenario: Rebuild after a regional edit
- **WHEN** a plan is rebuilt with the same capital and the external church array reordered, then one chapel removed
- **THEN** unchanged sites retain their geometry and source positions, one capital and one corona remain, and the removed chapel leaves no emitter, cover or collider

#### Scenario: Approach from the road
- **WHEN** a primitive slime follows the agreed approach to either church size
- **THEN** it can reach the visible threshold on supported ground, the built footprint fits the reservation and the road stays clear of walls
- **AND** the capital gate, bridge and existing abbey descent remain usable

#### Scenario: Invalid placement input
- **WHEN** the layer receives a duplicate site ID, unsupported kind or mismatched profile version
- **THEN** it rejects the rebuild with an actionable diagnostic and preserves the previous valid layer

### Requirement: Staged capital expansion
The expansion plan SHALL center a 250 m long cathedral with a 250 m main spire above five descending concentric rings. The palace SHALL occupy the second ring below the clergy. The prototype SHALL remain isolated from v1 placement.

#### Scenario: Existing mainland reservation
- **WHEN** the mainland planner requests a v1 profile
- **THEN** the existing capital fits its original bounds and the block prototype and enlarged cathedral do not enter the build

### Requirement: Traversable commoners' block
The generated fourth-ring prototype SHALL connect all public entries and the courtyard with a bidirectional ground route usable by starting Primitive after decoration. Optional shortcuts SHALL allow recovery without respawning.

#### Scenario: Cross and return
- **WHEN** the actual starting body visits the courtyard from each entrance and returns through the furnished block
- **THEN** each trip succeeds without changing form or requiring a precision jump, with no blocked doorway or trapped body

#### Scenario: Optional elevated route
- **WHEN** the player takes the stairs to the overlook and descends by the other route or misses an optional jump
- **THEN** the player can return to the courtyard under ordinary controls
- **AND** a successful jump requires settled support and continued movement on the destination surface

#### Scenario: Obstruction after furnishing
- **WHEN** a generated prop blocks the last ground route to an entrance
- **THEN** generation deterministically repairs the route or reports the failed seed and endpoints without accepting the block

### Requirement: A recognizable capital and a spatial corona
The capital SHALL expose skyline targets matching its built silhouette. The sky SHALL contain one eclipsed sun with a dark ash shell, luminous rim and broken ring. Human crests SHALL preserve the lower-left opening and centered two-lobed flame where depicted.

#### Scenario: A single sun follows the world clock
- **WHEN** the player travels directly from the mainland nest at 17:40 to the cave lip near 18:00 at normal speed
- **THEN** the evening sun is centered above the capital with visible sky between the broken ring and the spires, and extended white-gold streamers are legible at gameplay distance
- **WHEN** the observer travels or the clock advances
- **THEN** the sun retains its angular diameter, rises in the east, climbs at noon and sets in the west with the daylight shadow direction
- **AND** below the horizon the sun gives way to a moonless star field

#### Scenario: Moonless night
- **WHEN** the clock is at midnight in clear or rainy weather outside a lightning flash
- **THEN** no lunar disc or directional moonlight appears and diffuse skylight and local lamps remain available

#### Scenario: Opposite viewpoints and changing light
- **WHEN** the player observes from the opening, the far side of the capital and a close backlit viewpoint in daylight and at night
- **THEN** the skyline targets correspond to visible towers from the intended opening, the daytime corona has volume without terrestrial parallax, and its ash shell conceals the central ember even at peak brightness
- **AND** the sphere has no cutout shaped like the human crest

### Requirement: Traceable church sparks
Each generated church SHALL emit intermittent sparks from its own structure along a curved path toward the daylight corona, fading with distance and rising locally after sunset.

#### Scenario: Compare a chapel and a cathedral
- **WHEN** both sources run for the same recorded interval covering their emission cycles
- **THEN** the cathedral produces more sparks, individual points remain separated and a viewer can trace them back to their actual roofs without a continuous light column

#### Scenario: Intervening ridge
- **WHEN** a building or ridge crosses the sightline to part of a spark path
- **THEN** the hidden segment is occluded and visible points remain in world space when the viewer moves

### Requirement: Paired visual response
The landmark layer SHALL respond to the opening signal with one synchronized visual pulse and SHALL leave ordinary ambient animation independent of the life core.

#### Scenario: Trigger followed by normal play
- **WHEN** the integrator invokes the response on the current body
- **THEN** the corona and that body's core begin brightening in the same rendered frame, return to ambient appearance and subsequent ambient fluctuations do not pulse the core
- **AND** camera, movement, companions, weather and time remain unaffected
