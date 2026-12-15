# verification-tools Specification

## Purpose
Defines how headless tests report failures and how visual rounds capture, compare and publish review evidence.

## Requirements

### Requirement: Test results reflect all behavioural assertions

The named and full test commands SHALL return a nonzero exit status when a selected test fails an assertion, fails to run, or times out. The summary SHALL count only passing tests. Fixes to the test harness SHALL retain the existing behavioural thresholds and report any remaining failing assertions.

#### Scenario: A Box phase fails while the remaining checks pass
- **WHEN** a phase-specific box assertion reports false and the other assertions pass
- **THEN** `python tests/run.py box_interaction` identifies the failed check, prints `SUMMARY 0/1`, and exits nonzero

#### Scenario: Landing or bounce fails the existing acceptance check
- **WHEN** a landing or bounce test fails at its existing threshold
- **THEN** the run identifies the failure with the threshold intact, and the review records whether a separate run at the base revision reproduces it

### Requirement: A visual round preserves its baseline

The documented workflow SHALL explain how to create a baseline capture from the chosen base revision before editing. The round command SHALL reject a missing baseline, a candidate label that resolves to the baseline, or a label that would overwrite a completed capture.

#### Scenario: A fresh checkout has no screenshot cache
- **WHEN** a contributor captures the required shots at the base revision using the documented command
- **THEN** a candidate with a fresh label can use those shots for comparison

#### Scenario: The candidate and baseline resolve to the same capture
- **WHEN** the round command receives colliding labels
- **THEN** it exits nonzero before rendering and leaves the existing capture intact

### Requirement: A visual round records complete and comparable evidence

A round SHALL compare matching named views at matching camera settings. Capture, comparison and measurement SHALL succeed and produce their required artifacts before the command returns success or records the round. The review SHALL use applicable targets from `docs/contract.md`, which owns the target values.

#### Scenario: An evidence stage fails
- **WHEN** the capture, comparison or measurement fails, or a required artifact is missing
- **THEN** the command exits nonzero, adds no index entry or published review, and permits a retry of the failed candidate

#### Scenario: Evidence is complete but misses a visual target
- **WHEN** a matching capture pair and measurements are available and the result misses a target
- **THEN** the review identifies the miss and carries a pending verdict until a decision is made

### Requirement: Promotion publishes the reviewed evidence once

Promotion SHALL use the existing round's reviewed comparison image, metrics and metadata and update its index verdict. It SHALL reject missing or inconsistent evidence. Repeated promotion of the same evidence SHALL preserve the published files and the single index entry.

#### Scenario: An accepted capture is promoted twice
- **WHEN** the same accepted label is promoted twice
- **THEN** no render runs, the published evidence matches the reviewed files, and a single index row shows `keep`

#### Scenario: A published file cannot be written
- **WHEN** publishing fails partway
- **THEN** the command exits nonzero and the index does not claim a successful publication
