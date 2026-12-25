## ADDED Requirements

### Requirement: Choose before generating
The playable title SHALL precede survival world construction.

#### Scenario: Slot chosen
- **WHEN** the player selects a slot
- **THEN** the world starts with the chosen landing priority and full validation precedes restoration

#### Scenario: Invalid snapshot
- **WHEN** a summary passes but the full snapshot is incompatible
- **THEN** the validator tries the backup and never restores an invalid snapshot or overwrites the original during selection

### Requirement: Staged loading
The runtime SHALL overlap CPU work with main-thread phases and prioritize landing and travel.

#### Scenario: Returning traveler
- **WHEN** a saved position is known
- **THEN** nearby world geometry is submitted before remote geometry across multiple frames

#### Scenario: Direction changes
- **WHEN** the player turns or teleports
- **THEN** pending detail batches are reprioritized without removing collision or changing wildlife placement

### Requirement: Reusable generated data
The loader SHALL reuse only matching, intact static buffers.

#### Scenario: Warm or damaged cache
- **WHEN** the game opens the same world again
- **THEN** valid buffers are reused and damaged or incompatible buffers regenerate independently of saves

### Requirement: Restrict initial presentation work
The survival loader SHALL keep the active water and gameplay intact while scheduling offscreen content.

#### Scenario: Open a distant district
- **WHEN** a camera approaches or the player requests a sample, boat or preset
- **THEN** its geometry and depth data become available once and its catalog entry is unchanged

#### Scenario: Approach a landmark
- **WHEN** the player approaches or looks toward an unloaded landmark
- **THEN** deferred visual batches are submitted while collisions, motion and saved progress remain available

#### Scenario: Prepare the capital and pilgrim
- **WHEN** a player chooses a world
- **THEN** nearby Hero1 inputs are prepared concurrently, static city results are reusable and dynamic state is bound to the new world

#### Scenario: Measure first draw
- **WHEN** profiling entry
- **THEN** the probe distinguishes initialization, pre-draw delay, drawing and later frames

### Requirement: Preassemble the resting pilgrim
The game SHALL reuse a preassembled native resource matching the adopted assembly and sword.

#### Scenario: Prebuilt resource available
- **WHEN** the selected assets and build inputs match
- **THEN** the player gets fitted armor, chain and sword without a runtime GLTF import, with independent live animation state

#### Scenario: Stale resource or local trial
- **WHEN** the resource is missing, changed, incompatible or a trial is active
- **THEN** the normal checked source path remains available and the incompatible resource is never used

### Requirement: Stream registered NPC and model visuals
WorldLoad SHALL keep gameplay independent of visual residency and prioritize close models.

#### Scenario: Start far away
- **WHEN** a character or ordinary model is beyond the loading radius
- **THEN** no model read or instance is required and the gameplay anchor stays live

#### Scenario: Approach and leave
- **WHEN** the camera or player approaches, retreats and returns
- **THEN** reads precede display, close effects follow proximity and released assets can return without duplicating logic or losing weather history

#### Scenario: Resume nearby
- **WHEN** the validated slot places the player beside a character and water
- **THEN** the nearby visual and water support are ready together before play resumes

#### Scenario: Water replies before the nearby model
- **WHEN** model preparation outlasts the water query registration window
- **THEN** the water probe stays registered until handoff and a restored swimmer receives lift on the first physics step

### Requirement: Limit player render stalls and unnecessary yields
The scheduler SHALL prepare the initial player surface without making the title wait for it and bound the work between valley loading frames.

#### Scenario: First and repeat launch
- **WHEN** the player selects a slot with cold or reusable engine caches
- **THEN** preparation overlaps loading, uses the gameplay vertex format and can fall back to normal creation if unsupported

#### Scenario: Change reflections
- **WHEN** slime screen reflections change or a form is rebuilt
- **THEN** the player uses the appropriate shader with intact deformation, material parameters and saved graphics controls

#### Scenario: Variable valley cost
- **WHEN** consecutive valley tiles are cheap or expensive
- **THEN** cheap work can share a frame and a batch at its time budget yields before more work, preserving the same world and order

### Requirement: Prepare world recipes before publication
World entry SHALL preserve simulation and save dependencies when reusing or deferring construction.

#### Scenario: Reuse or rebuild the capital
- **WHEN** a slot opens with matching or damaged static data
- **THEN** the matching recipe can skip generation and invalid data is regenerated with equivalent collision, visuals and new live bindings

#### Scenario: Load near a settlement
- **WHEN** a player starts or resumes near a previously distant site
- **THEN** local terrain, visible buildings and survival interactions are available at handoff and distant work can be requested exactly once

#### Scenario: Diagnose overlapping work
- **WHEN** the entry check runs
- **THEN** the log separates capital, valley and survival steps from background time, yield intervals and first playable frames
