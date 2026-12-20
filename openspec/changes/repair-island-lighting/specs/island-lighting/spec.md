## ADDED Requirements

### Requirement: Directional illumination follows the visible surface

The island SHALL orient reconstructed face normals consistently with the mesh before blending them. The same surface SHALL respond to the sun, existing local lights and occlusion while retaining the terrain palette, wetness, snow and scorch responses.

#### Scenario: A rock casts a shadow on the beach
- **WHEN** the sunny hero camera sees the rock group and adjacent open sand
- **THEN** the sand in the cast shadow is darker and relatively cooler than the exposed sand of the same band
- **AND** the hero and beach median luminance and clipping meet the existing contract without changing exposure per camera

#### Scenario: The camera orbits the beach
- **WHEN** sunlight grazes the sand and the camera moves around the beach
- **THEN** the sand blends across terrain rings while rock facets remain distinct
- **AND** dark materials retain distinguishable colours under the shared grade

#### Scenario: The camera crosses a wet shoreline
- **WHEN** the player moves between dry ground, wet sand and shallow water
- **THEN** the wet boundary follows the surface, the ground remains lit from above and reflected geometry respects the water plane

#### Scenario: The island uses planar reflections
- **WHEN** the island planar reflection option is enabled
- **THEN** the mirrored camera draws the dedicated shore layer with water-plane clipping, while the main camera excludes mirror-only geometry
- **AND** turning reflections off stops mirror updates without changing the main view

#### Scenario: The viewer crosses the reflection plane
- **WHEN** an island reflection refreshes with the viewer above or below the current water surface
- **THEN** the shore clip keeps the viewer's side of the same plane used to reflect the camera
- **AND** the clip follows changes in that plane without moving the material wetness reference

#### Scenario: A character has a dedicated armour fill light
- **WHEN** a layer-specific light precedes the weather key in the gameplay scene
- **THEN** the water surface and volume still use the weather key and submerging the camera leaves the armour fill unchanged
- **AND** enabling island shadows yields nonzero soft and hard shadow samples at the coast

### Requirement: Contacts and weather preserve route cues

The island SHALL retain a single shadow-casting key light, readable ground contact for nearby characters and props, and drifting low mist independent of distance fog and precipitation.

#### Scenario: The player approaches the kiln
- **WHEN** the slime crosses a shadow and approaches the kiln
- **THEN** the floor responds to the local light and the slime remains distinguishable from the floor without a dark halo around the character or nearby foliage

#### Scenario: Mist passes in front of shoreline rocks
- **WHEN** rain and fog reach their rainy preset at the shore
- **THEN** nearby rocks and vegetation retain visible contrast through gaps in the mist and distant detail still fades
- **AND** clearing fog removes the low mist without changing the sun direction or resetting weather history

### Requirement: Play and inspection use consistent image formation

The main game and inspection viewports SHALL use the same geometry antialiasing as the fixed island captures at native resolution. The existing single fullscreen grade SHALL preserve edge visibility, localized highlights, flash reduction and ungraded interface elements.

#### Scenario: Inspection switches to play
- **WHEN** the fixed camera and gameplay entry render the island
- **THEN** their geometry sampling matches, the camera presets remain unchanged and no additional shadow key or grade is present

#### Scenario: Lightning illuminates the coast
- **WHEN** a flash is played with reduced flash enabled
- **THEN** the illumination pulse is attenuated, the interface remains unaffected and the lighting returns to the current weather profile

### Requirement: Reef measurements use a known camera

The island review SHALL measure water depth span and foam contrast at fixed calibrated locations for recognized reef views using the original metric thresholds.

#### Scenario: The inspection island uses its scaled coordinates
- **WHEN** the named reef camera matches the calibrated scaled island pose, resolution and field of view
- **THEN** the measurement reports both water metrics for that fixed transect

#### Scenario: The camera has moved
- **WHEN** the reef camera does not match a known calibration
- **THEN** measurement fails with a recalibration request
