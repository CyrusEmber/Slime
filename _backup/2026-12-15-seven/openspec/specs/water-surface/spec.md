# water-surface Specification

## Purpose
Defines what the water plane looks like from above: how colour, reflection, foam and wave shape respond to viewing angle, water clarity and shore depth, such that a still capture is repeatable.

## Requirements

### Requirement: Water colour follows view-path absorption

Water colour SHALL be derived from the length of the view ray inside the water column, not from vertical depth alone. Shallow grazing views and deep vertical views over the same bed point SHALL differ in colour.

#### Scenario: Clarity changes the body colour
- **WHEN** two captures are taken of the same reef transect, one at low clarity and one at high clarity
- **THEN** mean luma over the water rows differs by more than 0.05 in absolute value

#### Scenario: Depth span survives the change
- **WHEN** the reef shot is measured after the rewrite
- **THEN** `water_depth_span` is at least 0.10

### Requirement: Reflection strength follows the viewing angle

The share of reflected colour SHALL increase as the view becomes more grazing and stay low at steep angles, following the physical Fresnel response for water.

#### Scenario: Reflection falls back to sky when the ray misses
- **WHEN** the screen-space reflection ray leaves the frame or is occluded
- **THEN** the surface shows the sky colour instead of a black or smeared patch

#### Scenario: Planar reflection is optional and costed
- **WHEN** the planar reflection tier is enabled and disabled at the same camera
- **THEN** `frame_ms` for both captures is recorded, and the frame time difference is reported rather than assumed

### Requirement: Water preserves the playable slime silhouette

The slime's shallow submerged portion SHALL remain readable through water while receiving the water tint and refraction.

#### Scenario: Partly submerged slime at the shore
- **WHEN** the slime crosses the shoreline and is viewed from above at steep and grazing angles
- **THEN** its visible contour continues across the waterline wherever terrain or props do not block the view

### Requirement: The underside of the surface is rendered

Below the surface, the water SHALL show a mirrored view of the water body outside a circular window, and the sky inside that window.

#### Scenario: Submerged debug camera
- **WHEN** a debug capture is taken from below the surface looking horizontally
- **THEN** the image shows a bright sky disc with a dark ring around it, with no hard horizontal seam across the seabed

### Requirement: Wave displacement is depth-damped and bounded

Wave displacement SHALL fade out as the bed rises toward the surface, so the waterline stays aligned with the painted wet-sand band. Total still-water vertical displacement SHALL NOT exceed 0.06 m.

#### Scenario: Waterline agrees with wet sand
- **WHEN** the water is disabled and re-enabled on the beach shot
- **THEN** the wet-sand band boundary does not move relative to the waterline

### Requirement: Foam appears at the shore and at submerged contact

A foam band SHALL appear where the water meets the shore and where water meets any submerged geometry, sharing one threshold rule.

#### Scenario: Reef foam target
- **WHEN** the reef shot is measured after the rewrite
- **THEN** `foam_contrast` is at least 0.13

### Requirement: Review captures use a frozen wave phase

Water animation SHALL be driven by an injected phase value rather than elapsed time, and a frozen phase SHALL be used for captures.

#### Scenario: Wave phase stays fixed during capture
- **WHEN** a review shot is rendered with water animation disabled
- **THEN** the wave phase stays at the configured capture value

### Requirement: Weather presets control visible rain

The islet SHALL offer selectable sunset and rainy presets. The rainy preset SHALL soften the lighting and show mist, vertical rain streaks and surface drops.

#### Scenario: Same beach view in both presets
- **WHEN** the beach is captured from the same camera under sunset and rainy weather
- **THEN** the rainy view shows visible streaks, mist and rain rings, while the sunset view has no weather-driven streaks or rain rings

#### Scenario: Rain intensity scales streaks
- **WHEN** the rain intensity is raised at a fixed streak phase
- **THEN** streak opacity increases while streaks remain vertical

### Requirement: Caustics illuminate shallow submerged surfaces

Sand, rocks and plants visible through shallow water SHALL receive softly drifting, irregular pools of light anchored to the submerged geometry. The pools SHALL dominate a fainter broken network with variable edge width and brighter junctions. The light SHALL modulate the visible material shading before water absorption and reflection. It SHALL fade toward the shoreline and with depth, and soften and dim as rain intensity increases.

#### Scenario: Light flows over the seabed
- **WHEN** the shallow reef is viewed through the surface and the water phase advances
- **THEN** broad light pools drift slowly over sand, rock faces and plants, with short strands and brighter points visible within the pools

#### Scenario: Caustics stay below the shoreline
- **WHEN** the surface refracts a view across the wet-to-dry boundary
- **THEN** the effect fades in the thin shore water and no caustic light reaches dry sand

#### Scenario: Rain softens the caustics
- **WHEN** the same reef view switches from sunset to rainy
- **THEN** the light pools become dimmer and the network recedes with softer edges

### Requirement: Calm islet water has a visibly larger swell

With no rain or moving body, the water surface SHALL rise and fall more than the pre-change surface under matched conditions. Broad moving slopes SHALL be visible at normal playback speed and gameplay camera distance. Use the open water surrounding the action in `ref/directional splash.png` for visual scale. Establish temporal amplitude from a baseline clip.

#### Scenario: A clear-water patch rises and falls without a disturbance
- **WHEN** the same open-water patch is filmed before and after from a fixed camera, at the same water level, over the same advancing ambient phases
- **THEN** successive crests and troughs can be followed across the patch at normal speed, with a larger measured peak-to-trough surface-height span at the same sample point than in the baseline
- **AND** a stationary partly submerged rock shows a greater waterline excursion over the matched interval, and reflections move along the passing slopes
- **AND** in a single frame clear of the body wake, the far water breaks the sky reflection into groups of differently inclined wave faces. Judge their spacing against the open lake in the reference

#### Scenario: Stronger open-water swell tapers at the beach
- **WHEN** a crest travels from open water into the shallows
- **THEN** its vertical excursion diminishes toward the wet-sand band and the waterline remains aligned with that band
- **AND** during a separate forward-push replay the leading splash and disturbed path remain distinguishable against the ambient swell
