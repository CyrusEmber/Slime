## ADDED Requirements

### Requirement: Isolated engine integration

The prototype SHALL run through an external Godot 4.7.2 Mono C++ module and versioned native patches to bundled Jolt. Experimental soft bodies SHALL use the active space’s Jolt PhysicsSystem and native integration, constraints and rigid response. Default play and generation SHALL remain available without the module.

#### Scenario: Build and remove the experiment

- **WHEN** the module build runs a probe and stock Godot subsequently loads both generated entries
- **THEN** the probe reports its solver and engine versions and both entries load without module dependencies or new launch arguments

#### Scenario: Reproduce the engine build

- **WHEN** maintainers apply the recorded patch series to a clean pinned checkout, build the probe and reverse the series
- **THEN** the build succeeds and the upstream tree returns to its original state

#### Scenario: Dispose of a world

- **WHEN** the probe destroys and recreates its world with active contacts
- **THEN** the new world starts with no particles, contact impulses or references retained from the previous world

### Requirement: Native substep synchronization

Jolt jobs SHALL synchronize interacting experimental soft bodies at each substep before contact projection and before advancing. Unrelated native bodies SHALL retain their existing update path.

#### Scenario: Parallel contact with a shared rigid body

- **WHEN** two touching tetrahedral slimes push the same free block in one Jolt world with one worker and then several workers
- **THEN** both deform, each advances once per scheduled substep, and the block receives both reactions exactly once within declared momentum tolerances
- **AND** traces show no overlapping writes or premature substep advances and all runs finish within the declared timeout

#### Scenario: Separate groups push one block

- **WHEN** two slimes that never touch each other strike the same block concurrently
- **THEN** the resulting linear and angular momentum changes agree with the single-worker reference within declared tolerances

#### Scenario: Wake and separate

- **WHEN** an active slime strikes a sleeping partner and then moves away
- **THEN** the partner wakes to participate in contact, the pair is released after separation and isolated bodies can sleep again

### Requirement: Active near-incompressible deformation

Each experimental body SHALL control its own rest shape and compliance through XPBD constraints while retaining its reference volume and mass.

#### Scenario: Release under a low roof

- **WHEN** a compressed slime releases its target beneath a fixed roof and withdraws
- **THEN** contact limits expansion until clearance returns, the body recovers without inverted cells, and the existing squeeze traversal and volume criteria hold

#### Scenario: Cycle shape in free space

- **WHEN** one of two separated instances sharing topology repeatedly flattens, elongates and relaxes without external forces
- **THEN** the command leaves the other instance unchanged, returns target lengths to their original values and preserves center-of-mass velocity within the declared numerical tolerance

### Requirement: Reciprocal soft contact

The solver SHALL resolve contacts between distinct tetrahedral bodies within the same substeps as their internal constraints, with non-attractive normal response and friction limited by normal load.

#### Scenario: Two free slimes collide

- **WHEN** identical relaxed bodies approach head-on in isolation and the test repeats with reversed registration order
- **THEN** both deform, neither passes through the other, penetration resolves and combined linear momentum is conserved within the declared tolerance in both runs

#### Scenario: Sliding and separation

- **WHEN** two bodies slide against each other and then separate
- **THEN** friction opposes slip during contact and neither body receives a residual contact impulse after separation

### Requirement: Jolt contact exchange

The prototype SHALL respect Jolt terrain and exchange contact impulses with movable rigid bodies once per interaction.

#### Scenario: Push a free block off center

- **WHEN** a slime strikes an unconstrained block away from its center with external forces disabled
- **THEN** the block translates and rotates, its linear impulse balances the slime's momentum change and the angular impulse matches the contact lever arm within declared tolerances

#### Scenario: Ride and leave a platform

- **WHEN** a platform rises under the slime and then moves clear
- **THEN** the slime follows the supporting contact without crossing the platform and loses that support when separated

### Requirement: Independent render skin

The prototype SHALL bind visual vertices to a tetrahedral cage independently of simulation topology.

#### Scenario: Change visual resolution during compression

- **WHEN** a dense skin replaces a coarse skin mid-squeeze
- **THEN** particle count, constraints, positions and velocities persist, seam duplicates stay coincident and the subsequent contact trajectory matches the unchanged-skin control within tolerance

#### Scenario: Stream the skin through the GPU

- **WHEN** the Forward+ probe advances after binding the dense mesh
- **THEN** the mesh RID persists and each upload contains one position per exterior particle while the GPU evaluates the dense surface

### Requirement: Explicit tetrahedral connectivity

The experimental node SHALL accept valid indexed tetrahedral volumes before registration, including bodies with multiple interior points and concave boundaries.

#### Scenario: Shared internal face

- **WHEN** two cells meet along a face
- **THEN** the shared face participates in neither surface rendering nor exterior contact and both cells retain their own volume constraints

#### Scenario: Invalid connectivity

- **WHEN** an index is outside the vertex array, a cell degenerates or a shared face has cells on the same side
- **THEN** the node rejects the input before publishing a new mesh

### Requirement: Reproducible evaluation

The probe SHALL declare tolerances before testing, preserve applicable gameplay thresholds and fail on violated assertions, non-finite state or nonpositive signed cell volume.

#### Scenario: Compare the prototype with the current player

- **WHEN** matched single-body and multi-body runs complete
- **THEN** the report identifies unsupported baseline cases, records per-stage and whole-step median and P95 timings, and separates measured results, visual evidence and owner acceptance
