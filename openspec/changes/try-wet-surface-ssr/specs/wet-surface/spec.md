## ADDED Requirements

### Requirement: Wet stone reflection
Outpost masonry SHALL reflect visible nearby objects when wet and sufficiently smooth, using current screen color and depth.

#### Scenario: Rainy gate
- **WHEN** wetness is high and the player is visible near the paving
- **THEN** the paving gains a bounded reflection of the player and surrounding scene
- **AND** dry paving and rough surfaces keep the original Forward+ response

### Requirement: Independent toggle
Wet SSR SHALL have an independent graphics setting and preserve the original material when disabled.

#### Scenario: Toggle and clear
- **WHEN** the setting changes or the weather dries the stone
- **THEN** the shader removes the screen reflection without changing the stone palette, weather response, or water reflection

### Requirement: Gel visibility on paving
The player pass SHALL supply the missing deformable character to wet paving while retaining Forward+ reflections for the rest of the scene.

#### Scenario: Walk into the market and jump
- **WHEN** a visible gel body compresses, jumps and lands on a wet paved street
- **THEN** the character depth and colour follow the current body and reflection separates on lift-off
- **AND** no additional character image appears on dry stone, the sky, walls, timber or behind the camera

#### Scenario: Restore scene only
- **WHEN** the player selects scene SSR alone or switches to a rigid body
- **THEN** the independent character pass stops while ordinary scene SSR remains available

### Requirement: Optional Island mirror reuse
The Island water panel SHALL offer a separate economical planar mode at the original reflection resolution without changing the default or the standard mode.

#### Scenario: Still and moving cameras
- **WHEN** the reflected view and water plane stay fixed in economical mode
- **THEN** the camera may reuse the previous image for one frame at a time
- **AND** a changed view, a plane shift over 1 cm, a side crossing or re-enabling the mirror refreshes the image immediately

### Requirement: Paving scene detail
Both scene reflection modes SHALL preserve visible scene reflections on wet generated paving independently of whether the player is on screen.

#### Scenario: Pan past the stalls
- **WHEN** wet paving reflects visible opaque objects and the player leaves the picture
- **THEN** scene reflection detail continues and follows the camera without reusing stale colour on missed rays
- **AND** disabling SSR, drying the paving or resizing the view invalidates accumulated history

### Requirement: Weather-driven street puddles
Generated paving SHALL form local puddles at low points as retained wetness rises, with a smoother film and visible short-lived disturbances.

#### Scenario: Rain and evaporation
- **WHEN** exposed street blocks get wet and then dry
- **THEN** puddles grow and recede at stable world positions and the dry material returns
- **AND** roofs, snow cover and non-paving masonry exclude the corresponding water response

#### Scenario: Disturb the water
- **WHEN** rain impacts, the player moves on the paving or lands after a jump
- **THEN** local waves perturb the water normals and decay, including with SSR switched off
- **AND** standing still and remaining airborne generate no continuing contact waves

### Requirement: Optional local reflections
The wet street selector SHALL preserve existing preferences and offer a cached environment fallback for the paving.

#### Scenario: Turn away from nearby scenery
- **WHEN** the player selects the probe mode near wet paving and rotates the camera
- **THEN** a local reflection remains available for SSR misses on the paving
- **AND** turning alone does not trigger a new capture or replace the gel probe

#### Scenario: Leave the street
- **WHEN** the road dries, becomes hidden or the player selects an existing mode
- **THEN** the street probe is released and the saved modes retain their original meaning
