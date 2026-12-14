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

### Requirement: Time-aware water queries

The gameplay provider SHALL distinguish valid wet, valid dry and unavailable samples. It SHALL associate results with the requesting body, probe, contact generation, domain revision, world position, filter width and source tick. Waterline events SHALL occur once per confirmed crossing.

#### Scenario: Delayed readback during a form change
- **WHEN** an older result arrives after a new probe has replaced the previous form
- **THEN** it cannot overwrite the new state, transfer velocity or trigger an entry or exit
- **AND** a missing result alone does not count as dry ground

#### Scenario: Cross a moving surface
- **WHEN** a probe passes below a crest, stays immersed for several updates and emerges
- **THEN** it reports one entry and one exit at the moving waterline
- **AND** the column depth equals the positive part of surface elevation minus bed elevation at the queried world position

### Requirement: Bounded simulation work

The runtime SHALL keep active contact queries independent of visible detail and SHALL expose enough measurements to attribute frame time and memory to the active water configuration.

#### Scenario: Compare quiet and busy water
- **WHEN** the baseline and candidate replay the same available workloads on one device, using controlled inputs for later capabilities
- **THEN** the record includes active field coverage, CPU and GPU frame times, peak memory and query age against predeclared limits for each case
- **AND** changing camera distance does not invalidate an immersed body's active samples

### Requirement: Recoverable query loss

Samples SHALL distinguish column coverage, point immersion and availability. The provider SHALL enforce declared age, travel and generation limits. Continuous support during a short readback gap SHALL use only compatible bounded estimates. Missing data alone SHALL never generate crossings or inject waves.

#### Scenario: Miss a readback and then expire
- **WHEN** a stationary floating body loses samples first within and then beyond its age limit
- **THEN** a brief gap does not abruptly remove support and the expired estimate is discarded at the limit
- **AND** recovery stays within the declared force-change limit without synthetic spray or replaying missed ticks

#### Scenario: Change sides during a gap
- **WHEN** the last confirmed point was above a wet column and fresh samples resume below it in the same contact generation
- **THEN** the unavailable interval produces no event and recovery reports one net entry
- **AND** the old sample cannot support a body across a dry divide

### Requirement: Unambiguous water motion

The provider SHALL expose wave and flow components separately with a common world position, source time and sampling scale. Contact paths SHALL account for each velocity contribution once.

#### Scenario: Move along a stationary slope
- **WHEN** a probe travels over a frozen sloped surface with zero current
- **THEN** the sampled elevation changes but the reported water velocity stays zero within measurement precision

#### Scenario: Translate with a uniform current
- **WHEN** a test body and still wave field drift with a 2 m/s current at the same horizontal velocity
- **THEN** the provider reports 2 m/s total current-aligned water motion and the interaction receives zero relative horizontal motion

### Requirement: Resources follow active work

Inactive optional fields SHALL have defined fallback values without dedicated simulation history or recurring dispatch. A quiet lake SHALL support local contacts without ocean spectrum evaluation. Reconfiguration SHALL retire unused allocations safely.

#### Scenario: Profile a quiet configuration
- **WHEN** a lake-only fixture runs with wind, swell and shallow updates disabled and receives a scripted contact
- **THEN** the contact produces a local disturbance and the trace contains no ocean FFT or shallow dispatch
- **AND** repeated configuration changes leave no accumulating buffers after readers finish

#### Scenario: Integrated cost review
- **WHEN** all six capabilities are available
- **THEN** still lake, open ocean, run-up, multiple contacts and split-waterline workloads are checked against their declared budgets on the same device
- **AND** a missing budget or missing measurement leaves that case pending
