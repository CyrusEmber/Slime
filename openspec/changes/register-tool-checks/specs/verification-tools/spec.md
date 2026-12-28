## ADDED Requirements

### Requirement: One owner per visual target
Visual thresholds SHALL come only from `data/metric_targets.json`. No check
SHALL keep a private copy of the metric targets.

#### Scenario: A metric check is written
- **WHEN** a contributor adds or changes a visual metric check
- **THEN** it reads its bounds from `data/metric_targets.json`
- **AND** the repository contains no second table of visual thresholds

#### Scenario: An unreferenced metric script is found
- **WHEN** a script under `tests/` reads a screenshot path that no command
  produces and carries its own target table
- **THEN** it is removed rather than repointed

### Requirement: A headless case reports through a documented channel
A headless case SHALL report its result through its exit code. A `PASS_` line
SHALL be optional, and any `PASS_<name>=false` line SHALL fail the run even
when the exit code is zero. A `PASS_` name SHALL contain no whitespace.

#### Scenario: A case relies on the exit code alone
- **WHEN** a case calls `_case_done(code)` or `quit(code)` and prints no
  `PASS_` line
- **THEN** the runner records it as passed for code zero and failed otherwise

#### Scenario: An assertion fails with a zero exit code
- **WHEN** a case prints `PASS_<name>=false` and exits zero
- **THEN** the run identifies that check and fails

#### Scenario: A case prints a spaced check name
- **WHEN** a case prints a `PASS_` line whose name contains a space
- **THEN** the documentation states that the scanner does not match it, so
  the name is written without whitespace

### Requirement: GPU checks stay outside the headless runner
A check that needs a rendering device SHALL run through `tools/capture.py` and
SHALL NOT be registered in the headless runner. The headless runner SHALL keep
its existing clock selection, batch grouping, routes and caches.

#### Scenario: A rendering check needs a device
- **WHEN** a `tools/` check requires a real rendering device
- **THEN** it runs through `tools/capture.py` on a hidden desktop
- **AND** the headless runner's case list is unchanged

#### Scenario: The runner's execution model is reviewed
- **WHEN** the headless runner's clock, grouping, route or cache rules are
  reviewed
- **THEN** they remain as documented in `docs/ai/windows.md` without being
  merged into a single execution model

### Requirement: Verification cost is recorded with its conditions
The measured cost of the headless suite SHALL be recorded in
`docs/ai/verification-cost.md` together with the machine, the engine and
whether the working tree was quiet during the run. A measurement taken while
the working tree was being edited SHALL NOT be presented as a regression
baseline.

#### Scenario: A cost figure is recorded
- **WHEN** the headless suite's wall time and result are written down
- **THEN** the record states the case count, launch count and whether the
  working tree changed during the run

#### Scenario: A run overlaps an edit
- **WHEN** a measured run overlaps edits to tracked files
- **THEN** the record names the affected cases and does not treat the
  pass/fail split as a defect baseline

#### Scenario: A subset is measured
- **WHEN** a subset of the suite is timed
- **THEN** the record states how the subset was selected and which full-run
  failures the subset did not contain

### Requirement: A fast layer does not claim coverage
A fast layer SHALL be described as a feedback tool, not as a coverage
substitute. Case shape SHALL NOT be used as a proxy for which cases a change
affects. The full headless suite SHALL remain the gate before merging to the
main branch.

#### Scenario: A case outside the fast layer fails
- **WHEN** a case outside the fast layer fails in the full suite
- **THEN** the full suite reports it and the fast layer's result is not
  treated as covering that case

#### Scenario: A case shape is proposed as an impact signal
- **WHEN** a change's affected cases are inferred from whether a case enters
  the play entry or from its clock selection
- **THEN** that inference is not used to skip cases in the merge gate
