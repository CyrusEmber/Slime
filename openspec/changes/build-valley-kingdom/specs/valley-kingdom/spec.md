## ADDED Requirements

### Requirement: Reproducible world plan
The default plan SHALL represent exactly 512 × 512 metres in world coordinates. It SHALL assign cells without gaps or double ownership, separate terrain and regional rolls, and preserve legacy drafts.

#### Scenario: Shared edge
- **WHEN** a point lies on an internal cell edge
- **THEN** it has one owning cell and both terrain tiles agree on the shared heights

#### Scenario: Regional edits
- **WHEN** the editor changes or locks a region and rerolls another
- **THEN** the terrain and unrelated region seeds remain stable and a saved draft reproduces the authored result

#### Scenario: Legacy draft
- **WHEN** a plan without valley settings is loaded
- **THEN** the old settlement and natural placement rules remain available without injecting a second world

### Requirement: Playable watershed
The default valley SHALL have a connected main river with multiple branches, two lake basins, distinct coastal, riparian, cultivated, wooded, marsh and upland habitats, and usable wet and dry routes. The generator SHALL use common ground data for geometry, contact, water and site placement.

#### Scenario: Terrain and water
- **WHEN** traversal crosses a tile boundary, bank or bridge
- **THEN** visual and collision surfaces coincide, the water follows the bed and the old island shallow water resolution is preserved

#### Scenario: Living settlements
- **WHEN** the default seed is played
- **THEN** the player can leave the kingdom approach, follow connected paths to distinct industries and reach a harbour, a mine and flooded ruins, with an alternate small or submerged route
- **AND** all twelve goods at these places remain reachable through ordinary pickup after settling

### Requirement: F7 compatibility
Both existing entries SHALL support the same editable valley plan, regional controls, zoomed inspection, draft save/load, kingdom tour, F7 play switch and restart.

#### Scenario: Unsaved world
- **WHEN** the player edits the plan, plays it, restarts and returns to F7
- **THEN** both the edited sites and their generated dependencies agree with the draft without duplicating old geometry
- **AND** the editor returns to the same selected region, atlas centre and zoom for ordinary play and site trials without writing a draft

#### Scenario: Terrain seed in F7
- **WHEN** the player applies a different terrain seed from the atlas
- **THEN** the terrain, routes and water bed are rebuilt from that seed, while unsaved region inputs, locks, selected region and atlas view survive
- **AND** an invalid or unchanged input leaves the active plan intact

#### Scenario: Waiting at the flooded lock
- **WHEN** the player starts a site trial at the lock and gives no movement input
- **THEN** the character settles on the dry road without sliding down the bank
- **AND** removing the site restores the original shore and water bed

#### Scenario: Conflict
- **WHEN** an edited site conflicts with an exclusion or unsuitable terrain
- **THEN** the editor reports the rejected placement without rerolling the region or changing protected neighbouring results

#### Scenario: Draft integrity
- **WHEN** an authored region uses the highest supported identifier or revision
- **THEN** adding and rerolling regions preserves unique identifiers and valid integer ranges
- **AND** a failed validation leaves the last saved draft intact

#### Scenario: Replan from the editor
- **WHEN** an edit reroutes roads or changes grading while the same valley is open
- **THEN** every affected ground tile and vegetation batch follows the new survey, including distant tiles with unchanged elevation
- **AND** the active GPU bed matches the same 833 × 833 data as a fresh run without rebuilding the island water solver

### Requirement: Preserve rendering quality during performance work
The renderer SHALL retain the selected shadow filtering, history behaviour, MSAA and native viewport settings across the six-region control and valley play.

#### Scenario: Toggle directional shadow history
- **WHEN** a player turns temporal sun denoising on and off at the gate or shore
- **THEN** the active view uses the complete history filter while enabled and a specialized colour pipeline without history writes while disabled
- **AND** both modes keep the same directional sample counts and leave unrelated graphics settings intact

#### Scenario: Optional planar reflection
- **WHEN** the player enables either Island planar reflection mode above or below a valley lake
- **THEN** the terrain, vegetation, stonework and timber participate in the existing clipped shore pass with their original weather response
- **AND** disabling planar reflection keeps the ordinary view and the user's other settings intact

### Requirement: Preserve dense shore contacts
The opt-in cage solver SHALL evaluate every existing vertex against every previously selected leaf shape, retaining nearest-triangle selection, substep order, sensors and rigid reactions.

#### Scenario: Floating above or landing on the beach
- **WHEN** a large cage queries the island or the mainland with one or multiple Jolt workers
- **THEN** each vertex is processed once and all queries finish before the group starts solving
- **AND** a fixed-step dense triangle fixture produces identical surface positions and contact counts across worker configurations
- **AND** the beach retains all of its triangles, normals and physical tolerances
