## ADDED Requirements

### Requirement: Establish an executable baseline before refactoring

The team SHALL attempt every in-scope runnable check before changing its behavior or structure. The baseline report SHALL link inventory entries to actual outcomes, reproduction commands, conditions, timing, diagnostics and a justified disposition.

#### Scenario: An early resource check stops the suite
- **WHEN** the full command exits before gameplay tests start
- **THEN** the report preserves the failing command and distinguishes passed, failed, skipped and blocked cases with reasons
- **AND** independent runnable cases are exercised separately and never counted as a successful full run

#### Scenario: Language assertions fail together
- **WHEN** persistence and later translation assertions fail
- **THEN** an isolated write and reload probe and independent input checks distinguish the first failure from downstream symptoms
- **AND** the report separates environment, harness, driver and gameplay findings and leaves unsupported diagnoses unresolved

### Requirement: Refactor existing tests from observed findings

The implementation SHALL repair confirmed harness defects and deliver driver changes tied to measured findings. Each refactor SHALL preserve effective checks, thresholds and input paths, trace old observations to new ones and demonstrate failure detection with isolated negative cases.

#### Scenario: A single driver times out after partial output
- **WHEN** the process helper raises a timeout in the direct runner or journey CLI
- **THEN** both entry points return nonzero, identify the timeout and preserve available output without a secondary exception

#### Scenario: Placement is extracted from an integrated driver
- **WHEN** placement can run independently
- **THEN** the integrated route still exercises placement, storage and menu transitions and reports the failing action
- **AND** an injected storage failure fails the integrated run while independent placement retains its own verdict
- **AND** the review compares focused cost and full-suite cost including additional launches

### Requirement: Demonstrate the result of the refactor

The final report SHALL pair baseline and candidate runs by equivalent workload, include evidence for each claimed improvement and disclose lost coverage, regressions, unresolved defects and unmeasured outcomes. Missing required coverage SHALL prevent a successful refactor verdict.

#### Scenario: A faster run skips previously exercised behavior
- **WHEN** a candidate omits a baseline check or changes its conditions
- **THEN** the comparison flags the discrepancy and withholds a speedup claim for that workload
- **AND** new coverage is measured separately from matched checks

#### Scenario: Review matched runs
- **WHEN** the baseline commands are repeated after changes
- **THEN** the report compares focused and full duration, launches, repeated outcomes, redundant work, player input coverage, failure localization and open defects with sample counts and artifact links
- **AND** a fresh session follows the skill to reproduce a representative result and diagnose a known failure without relying on prior chat context

#### Scenario: A measurement spans an interruption
- **WHEN** an interruption makes a group's elapsed time incomparable
- **THEN** the report retains the original verdict, timing and retry as separate observations
- **AND** paired timing totals exclude that group on both sides and identify the remaining sample size

#### Scenario: A follow-up run recovers a failed check
- **WHEN** a follow-up run passes after a failed attempt
- **THEN** the report identifies the original failure, the scope and result of the retry and any change in the number of cases
- **AND** unresolved full-suite failures remain visible

### Requirement: Reconcile the verification inventory

A repeatable read-only inventory SHALL account for GDScript and Python tests, supporting fixtures and verification tools within declared roots. It SHALL report source paths, purpose, invocation or caller, execution mode, prerequisites, observed checks, overlap candidates and unresolved items. It SHALL separate discovered files, runnable cases and feature coverage.

#### Scenario: Repeat discovery in the same working tree
- **WHEN** inventory runs twice without changes
- **THEN** the sorted entries agree and reconcile with independently enumerated files and runner selections
- **AND** local-only files, exclusions and unresolved differences are visible without launching Godot or changing tests

#### Scenario: Two drivers appear to overlap
- **WHEN** two drivers exercise placement with different setup or input
- **THEN** the report identifies shared observations and distinct paths for review and preserves both drivers

### Requirement: Navigate from player intent to evidence

The Verification Skill SHALL use one searchable Feature Map linking player actions and technical responsibilities to maintained rules, setup, actual steps, checks, expected observations, related regressions and limits. Every discovered check SHALL have a mapping or an explicit review status.

#### Scenario: Search for a charged jump
- **WHEN** a contributor follows the skill from a fresh session and searches for the jump action
- **THEN** the result shows the room setup, injected inputs, driver, rerun command, both rise measurements to inspect and the limits on binding and feel claims

#### Scenario: An action lacks end-to-end coverage
- **WHEN** an existing driver supplies materials or emits a switch signal directly
- **THEN** the map distinguishes setup, direct calls, simulated input, complete journeys and manual review
- **AND** resource collection or pointer hit testing stays uncovered until independently exercised

### Requirement: Preview and run a scoped verification plan

The Control CLI SHALL expose help and machine-readable discovery, planning and execution. It SHALL preserve existing entry points, select checks by feature and requested scope, and delegate execution to existing owners.

#### Scenario: Preview related regressions
- **WHEN** a contributor requests a plan for a shared movement change
- **THEN** the preview explains focused and related checks, prerequisites, commands and outstanding manual work without running them
- **AND** Quick, full, GPU and performance scopes are distinguishable and only selected work runs

#### Scenario: Multiple actions share a driver
- **WHEN** placement and storage resolve to the same invocation and storage fails
- **THEN** the plan runs that invocation once, preserves the placement observation and returns nonzero for the failed driver
- **AND** different arguments, timing, required order or isolation keep distinct runs separate

#### Scenario: A selected action cannot run
- **WHEN** a requested action is unknown, manual only or blocked by a dependency
- **THEN** the CLI reports the reason and next step, returns nonzero and never substitutes the full suite

### Requirement: Review comparable evidence by action

Reports SHALL identify the requested claim, inputs, conditions, observations, verdict, rerun command and relevant durable artifacts. They SHALL preserve failures and distinguish measured behavior from visual judgment and player acceptance.

#### Scenario: Compare two jump runs
- **WHEN** two matching runs record tap and charged rises
- **THEN** the report shows baseline, candidate, units, differences and existing verdicts with links to both records
- **AND** missing measurements or incompatible conditions prevent a successful comparison without overwriting either record

#### Scenario: A required artifact is unavailable
- **WHEN** a required log, screenshot, recording, measurement or trace cannot be written or read after teardown
- **THEN** the command returns nonzero with the affected path and available diagnostics
- **AND** prior evidence remains intact and optional media is identified separately

### Requirement: Build reusable controls for demonstrated gaps

A confirmed gap SHALL lead to a repeatable driver or tool extension when automated, with explicit setup, readiness, action and observable outcome. Controls SHALL preserve existing simulation, resolution, assertion, timeout and process ownership contracts.

#### Scenario: Exercise a missing input path
- **WHEN** a new control claims to exercise a player interaction
- **THEN** a live run records the ready state, injected event and subsequent state change
- **AND** a negative fixture that prevents the interaction fails even if the process exits zero

#### Scenario: Retry after a timeout
- **WHEN** an owned hidden run times out and the same action is retried
- **THEN** the timeout returns nonzero with available diagnostics and the retry has separate readable evidence
- **AND** both runs release owned processes and scratch state while preserving unrelated processes, player settings and files

### Requirement: Detect stale coverage and maintain the skill

Maintenance SHALL provide an on-demand read-only structural audit and a separate live replay procedure for affected paths. Reports SHALL distinguish map drift, driver limitations, unavailable prerequisites, suspected product regressions and unresolved causes.

#### Scenario: A driver is renamed and another is introduced
- **WHEN** the map still references the old path and the new check lacks a disposition
- **THEN** the audit returns nonzero and identifies both entries and corrective actions without modifying the map
- **AND** explicitly documented gaps remain visible after reconciliation

#### Scenario: A valid path describes obsolete controls
- **WHEN** a fresh replay cannot reach the mapped state despite a valid driver path
- **THEN** the report records the attempted steps, expected and observed state, evidence and unmet conditions
- **AND** corrected instructions or drivers require a replay before coverage is restored
