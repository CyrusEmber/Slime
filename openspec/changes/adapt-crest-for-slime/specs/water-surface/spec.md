## ADDED Requirements

### Requirement: Contact detail survives cascade movement

The island SHALL preserve local wave detail at the player throughout the playable area. Spatial cascade changes SHALL preserve world-space history in overlapping regions. Wave bands SHALL contribute once across scale transitions.

#### Scenario: Repeat a contact away from the origin
- **WHEN** the same recorded contact enters matched water near the centre and at a remote beach with equal depth and relative speed
- **THEN** the first crest remains identifiable at both positions
- **AND** footprint width, peak height and propagation distance at matching times remain within predeclared differences

#### Scenario: Move the camera across a travelling wave
- **WHEN** a camera pans and changes altitude while a crest and foam patch cross a cascade boundary
- **THEN** both continue relative to fixed rocks without a grid-shaped seam, duplicated crest or camera-driven lateral motion
- **AND** returning after the disturbance has faded does not revive it

### Requirement: Shared optical waterline

The water surface, transparent gel, reflected scene and submerged view SHALL use a consistent moving boundary. The view SHALL retain distant wave detail without masking nearby contacts.

#### Scenario: Track a half-submerged slime through a crest
- **WHEN** the camera moves from above to below the surface as a wave passes the slime
- **THEN** the gel outline stays continuous wherever visible and the water tint applies only to the submerged path
- **AND** no duplicate boundary, dry-land refraction streak or residual underwater haze remains on exit

#### Scenario: Pull back in clear and rainy weather
- **WHEN** the camera retreats from a shallow reef to a wide ocean view in matched weather runs
- **THEN** distant glints broaden without popping between scale bands and the player's wake remains distinguishable
- **AND** rain softens underwater caustics while exposed sand remains free of them

### Requirement: Independent sea state and wavelength filtering

Ocean wind speed, direction, directional spread, steepness and long swell SHALL be controllable independently of lake forcing. Scale selection SHALL retain broad motion and filter unresolved short waves into stable shading. Changes to forcing SHALL preserve phase continuity.

#### Scenario: Change only the ocean wind
- **WHEN** the ocean wind rotates and strengthens while swell, lake forcing and rain stay fixed
- **THEN** the short wave pattern follows the new direction without a phase reset, long swell keeps its heading and the lake remains calm

#### Scenario: Move from a crest to a wide view
- **WHEN** short waves shrink below a pixel during a continuous pullback
- **THEN** broad crests remain traceable and highlights soften without isolated bright flashes or doubled wave bands

### Requirement: World-aligned cascade history

Rendering and physics SHALL support different coverage while preserving physical filter widths at active bodies. Shifted grids SHALL retain overlap in world coordinates, initialize exposed cells from the relevant domain and reject unrelated history.

#### Scenario: Separate the viewer and two active probes
- **WHEN** two scripted contacts remain far apart and the viewer rapidly pans, zooms and teleports between them
- **THEN** neither contact loses physical coverage and the camera alone creates no wave or change in lift
- **AND** newly exposed water matches the local phase without copying a wake from the previous grid origin

### Requirement: Readable submerged gel

The optical composition SHALL retain readable eyes, silhouette and visible carried items through transitions between air, gel and water, subject to physical occlusion and water clarity.

#### Scenario: Cross the same gel from both sides
- **WHEN** matched above-water and underwater views follow a transparent slime carrying a visible item through clear shallow water
- **THEN** eyes, outline and item remain continuous where unobstructed, with one waterline and no doubled refraction or sorting pop
