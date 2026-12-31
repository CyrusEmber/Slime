## ADDED Requirements

### Requirement: Paired ventral paddles
The chamber SHALL grow two independently driven ventral paddles alongside the fins with at most 60 added tetrahedra per side.

#### Scenario: Inspect the pair
- **WHEN** the player selects paddles and turns the body
- **THEN** both roots stay closed and the original player tetrahedra remain unchanged

#### Scenario: Stroke in water
- **WHEN** the player selects paired, alternating, unilateral or downward strokes
- **THEN** the solved moving surfaces produce drag, unilateral strokes give opposite yaw and downward strokes give lift
- **AND** release settles without inverted elements

#### Scenario: Leave the experiment
- **WHEN** the player changes language, then exits
- **THEN** the controls update in place and the private simulation is discarded without changing the player

#### Scenario: Local muscle control
- **WHEN** a paddle contracts with water and suspension disabled
- **THEN** local axial shortening bends the paddle without motor impulses or sustained net momentum
- **AND** zero shortening produces no stroke and releasing the signal restores passive rest gradients

### Requirement: Player-directed paddle optimization
The chamber SHALL let the player iterate on a paddle design through a bounded set of structural, material, muscle and stroke choices. The player SHALL control design parameters through the chamber interface rather than editing individual FEM elements.

#### Scenario: Run a comparable design test
- **WHEN** the player starts a design test
- **THEN** the chamber uses the same initial pose, water conditions, test duration and camera-independent measurements for each run
- **AND** the test reports forward distance or impulse, yaw, energy use, deformation amplitude and structural stability

#### Scenario: Diagnose a design
- **WHEN** a test completes
- **THEN** the chamber highlights active and over-folded paddle regions
- **AND** it identifies the largest measured tradeoff or imbalance with a concise adjustment hint

#### Scenario: Iterate within the first design tier
- **WHEN** the player edits a first-tier design
- **THEN** the player can choose a paddle profile, material response, one muscle region and synchronous or alternating stroke timing
- **AND** the chamber previews the result without changing the player body or persistent save data

#### Scenario: Preserve physical constraints during optimization
- **WHEN** the player changes a design parameter or stroke pattern
- **THEN** the simulation preserves the paddle tetrahedron budget, local volume constraints, momentum residual limits and release-to-passive behavior
- **AND** a candidate with invalid elements or failed safety checks is marked failed instead of being presented as an improvement
