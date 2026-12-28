## ADDED Requirements

### Requirement: Reuse compatible headless processes
The runner SHALL report each selected case exactly once and preserve standalone runs.

#### Scenario: Multiple compatible checks
- **WHEN** several compatible checks run together
- **THEN** they share a Godot process and each receives fresh fixture state

#### Scenario: Incomplete batch
- **WHEN** Godot exits or times out before reporting all results
- **THEN** verification fails and the unstarted checks still run

#### Scenario: Assertion failure
- **WHEN** a case prints a failed assertion or reports a nonzero status
- **THEN** the runner identifies the failed case and exits unsuccessfully

#### Scenario: Different clocks
- **WHEN** tick-driven physics checks and real-time audio checks are selected
- **THEN** the runner keeps their processes separate and preserves the physics step

### Requirement: Gameplay fixture isolation
The runner SHALL share the starting world only for compatible checks that observe
the same physics frame and have disjoint side effects.

#### Scenario: Den surveys
- **WHEN** the surface, wildlife and crop probes run together
- **THEN** one play scene reaches frame five and each probe reports its own result

#### Scenario: Mutating gameplay
- **WHEN** a gameplay scenario advances simulation or changes player state
- **THEN** it receives a new play scene with fresh actors, input and inventory

### Requirement: Reuse static world data
Gameplay batches SHALL reuse matching static inputs without sharing mutable nodes or player storage.

#### Scenario: Warm rebuild
- **WHEN** two gameplay scenes use the same world
- **THEN** the next build reuses island geometry, relief, capital and collision data and mounts new bodies

#### Scenario: Changed island
- **WHEN** terrain dimensions or the terrace change
- **THEN** the island surface and its collision partitions are regenerated together

#### Scenario: Batch exit
- **WHEN** the batch finishes or times out
- **THEN** the runner removes its private cache directory

### Requirement: Repeatable gameplay preparation
The runner SHALL reuse deterministic preparation within a gameplay batch while
preserving independent simulation state.

#### Scenario: Matching world
- **WHEN** another scene starts with unchanged world and tree inputs
- **THEN** it restores the surveyed sites and roads and reuses tree variants
- **AND** the player and colony start with fresh state from prepared data

#### Scenario: Changed survey
- **WHEN** a draft, terrain input or water level differs
- **THEN** the scene runs the survey again before attaching settlements

### Requirement: Static instance mounting
Batch builds SHALL preserve vegetation placement, contact geometry and village
logic while reducing repeated static node construction.

#### Scenario: Repeated static cells and villages
- **WHEN** a scene repeats matching vegetation cells and village recipes
- **THEN** it reuses prepared instance and building data with fresh materials and bodies
- **AND** a changed cell mask or village seed invalidates the corresponding preparation

#### Scenario: Static contacts
- **WHEN** a batch mounts static shapes directly on a body
- **THEN** the shapes retain their original order, transforms and surface identity

### Requirement: Cold preparation and settlement reuse
Gameplay batches SHALL finish background work before disposing a scene and
preserve the standalone generation rules.

#### Scenario: First build
- **WHEN** a batch prepares its first scene
- **THEN** independent preparation may overlap but all jobs finish before teardown

#### Scenario: Repeated capital and housing
- **WHEN** the local ring seed and resident navigation inputs match
- **THEN** the batch reuses ring geometry and validated paths with independent live actors
- **AND** changed seeds, floors, starts or bed inputs trigger new preparation

### Requirement: Warm scene and frame costs
Headless gameplay batches SHALL retain simulation cadence and test assertions.

#### Scenario: Static inputs repeat
- **WHEN** island recipes, grass mode and inland samples match a previous scene
- **THEN** fresh meshes are mounted from pristine templates
- **AND** changed inputs rebuild the corresponding geometry

#### Scenario: Headless simulation
- **WHEN** a gameplay batch exercises physics and AI
- **THEN** decorative pilgrim detail can sleep while gameplay and tested poses continue
- **AND** the runner reports ticks and elapsed scenario time separately from teardown
