## ADDED Requirements

### Requirement: Shared actor update policy
All island AI families SHALL use one distance and visibility policy while retaining ownership of their actions and exact local gameplay.

#### Scenario: Near or urgent
- **WHEN** a character is within 24 metres of the player or active camera, or requires an immediate gameplay response
- **THEN** existing decision and movement behavior continues independently of camera visibility

#### Scenario: Remote routine
- **WHEN** a distant character repeats a routine
- **THEN** the owner can reuse the decision, stagger sensing and skip offscreen visual work while advancing movement, timers and critical interactions

#### Scenario: Wake
- **WHEN** an actor comes into range, changes routine or receives a threat
- **THEN** stale routine decisions do not block a response and visible animation resumes

### Requirement: AI diagnostics
The GM panel SHALL expose localized actor counts and sampled AI work.

#### Scenario: Language changes
- **WHEN** the panel is open and the language changes
- **THEN** the AI readout switches language without restarting the simulation
