## ADDED Requirements

### Requirement: Discover player journeys through a project skill

The project SHALL expose a discoverable `verify-slime` skill that maps player actions to runnable checks, prerequisites, expected observations and coverage limits. Discovery SHALL work without starting Godot.

#### Scenario: Choose a check by player intent
- **WHEN** an agent looks up movement, building placement or language switching
- **THEN** the map identifies the corresponding driver, a reproducible invocation, the player interaction, any direct fixture setup and what proves success

#### Scenario: Unknown journey
- **WHEN** the requested journey is absent
- **THEN** the command exits nonzero, explains how to list valid journeys and launches no tests

### Requirement: Diagnose readiness and isolate execution

The verification interface SHALL provide read-only diagnostics and run selected journeys in an owned hidden instance. It SHALL preserve the project's existing simulation and verification contracts.

#### Scenario: A required dependency is unavailable
- **WHEN** diagnostics detect a missing engine, required dependency or driver
- **THEN** diagnostics identify the missing prerequisite and corrective action, exit nonzero and leave project and player settings unchanged

#### Scenario: The process starts but the requested interaction is unavailable
- **WHEN** the driver cannot reach its required starting state within the existing time budget
- **THEN** the command reports the unmet condition or timeout and exits nonzero without claiming the interaction was verified

### Requirement: Evidence identifies the action and observed outcome

Each journey SHALL exercise its claimed input path and retain relevant observations. Results SHALL distinguish simulated input, direct setup and untested paths. Existing checks and thresholds SHALL remain in force.

#### Scenario: Compare tap and charged jump
- **WHEN** the movement journey exercises both jump actions
- **THEN** it records both measured rises and the existing movement and jump verdicts

#### Scenario: Confirm and cancel placement
- **WHEN** the building journey selects a valid preview and sends Enter, left click and right click
- **THEN** it verifies Enter leaves placement unchanged, left click places the building and right click dismisses the placement hint

#### Scenario: Switch language with a panel open
- **WHEN** the language journey changes language while a selection is active
- **THEN** it records the text and selection checks and identifies which changes used F10 and which used a direct button signal
- **AND** the report leaves mouse hit testing unverified

### Requirement: Retain trustworthy results after cleanup

The interface SHALL emit a machine-readable result and retain a per-run record with inputs, rerun command, observations, verdict and available diagnostics. Failed checks, timeouts, incomplete proof and evidence write failures SHALL produce a nonzero exit.

#### Scenario: A successful process omits required evidence or reports a failed assertion
- **WHEN** Godot exits zero but a required observation is absent or a behavioral assertion is false
- **THEN** the command identifies the missing observation or failed assertion and returns failure

#### Scenario: Repeat a journey after a timeout
- **WHEN** a run times out and a later run completes
- **THEN** each run has its own readable evidence after cleanup, including available timeout diagnostics
- **AND** the runs release only their own processes and temporary state and preserve the user's session and earlier evidence

### Requirement: Maintain verification coverage independently of gameplay

The maintenance procedure SHALL check mapped journeys against source and live behavior, distinguishing documentation drift, driver limitations, missing prerequisites and product regressions.

#### Scenario: A mapped behavior stops working
- **WHEN** a live check disagrees with its documented expectation
- **THEN** the review reports the affected path and evidence, reruns any corrected verification procedure and leaves gameplay changes and user acceptance separate
- **AND** an unreachable path is recorded with the attempted route and prerequisite
