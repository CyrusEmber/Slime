## ADDED Requirements

### Requirement: Island startup from game resources

The default graphical island SHALL use the game-owned Crest configuration exclusively. It SHALL load its water settings, textures and contact defaults from game resources independently of imported example scenes and the original Unity archive. It SHALL identify missing required data without silently switching solvers.

#### Scenario: Launch with only game content
- **WHEN** play_test starts with the island resources and without Wakes, Storm, Boats or Examples scene data
- **THEN** the player sees ambient water and can trigger the existing contact, floating and dive responses
- **AND** the active provider can be identified in the run log

#### Scenario: Required spectrum is unavailable
- **WHEN** a selected ocean spectrum cannot be resolved
- **THEN** startup reports the missing resource and no alternative water provider takes its place

#### Scenario: Reference data is installed
- **WHEN** the default island launches with the full package, sample presets and comparison resources present
- **THEN** the same game configuration is selected as in the game-only launch
- **AND** no reference or legacy host submits an additional simulation, contact force or camera effect

### Requirement: Default renderer settings and queries

The island SHALL use the Crest 5.10 defaults for the active layers, material and wave spectrum with 10 km/h wind. It SHALL follow Crest Query.cs for displacement velocities, normal samples and registration lifetime.

#### Scenario: Start the island

- **WHEN** the renderer starts
- **THEN** DepthLod, FlowLod, DynamicWavesLod, AnimatedWavesLod and FoamLod are active
- **AND** the damping is 0.05, horizontal displacement is 3 and foam strength is 1

#### Scenario: Sample a moving body

- **WHEN** two consecutive displacement results arrive for the same query segment
- **THEN** velocity uses their difference divided by the elapsed time with flow added once
- **AND** two offset samples supply the normal
