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

### Requirement: Player-directed paddle experiments
The chamber SHALL let the player try a paddle design through a small set of visible structural, material, muscle and stroke choices. The main loop SHALL foreground the creature's observed movement, while detailed measurements remain supporting feedback. The player SHALL control design choices through the chamber interface rather than editing individual FEM elements.

#### Scenario: Choose an experiment goal
- **WHEN** the player enters the chamber
- **THEN** the chamber offers a small set of movement goals such as forward travel, turning or balance
- **AND** the selected goal gives the next test a readable purpose without forcing a single optimal design

#### Scenario: Run a creature preview
- **WHEN** the player starts a test after choosing a goal, paddle shape, material response, muscle location and a synchronous, alternating or unilateral stroke card
- **THEN** the creature visibly deforms and moves in the chamber using the private simulation
- **AND** the test uses the same initial pose, water conditions and duration for comparable runs

#### Scenario: Read the creature's behavior
- **WHEN** a test completes
- **THEN** the chamber describes the observed result through movement feedback such as travel, turning, wobble, collapse or stability
- **AND** the player can immediately keep the design, change it or run it again

#### Scenario: Open detailed measurements
- **WHEN** the player opens the analysis view after a test
- **THEN** the chamber uses the same initial pose, water conditions, test duration and camera-independent measurements for each run
- **AND** the view reports forward distance or impulse, yaw, energy use, deformation amplitude and structural stability
- **AND** a deformation heatmap and concise adjustment hint remain secondary to the movement preview

#### Scenario: Iterate on a design
- **WHEN** the player changes the visible paddle profile, material response, muscle location or stroke card
- **THEN** the chamber previews the result without changing the player body or persistent save data

#### Scenario: Preserve physical constraints during optimization
- **WHEN** the player changes a visible design choice or stroke pattern
- **THEN** the simulation preserves the paddle tetrahedron budget, local volume constraints, momentum residual limits and release-to-passive behavior
- **AND** a candidate with invalid elements or failed safety checks is marked failed instead of being presented as an improvement
