## Why

`tests/check_metrics.py` is dead code that owns a second, hard-coded copy of
the visual targets (`frame_ms<16`, `hue_groups<=3`, ...). It reads
`screenshots/round_latest.png`, which no command produces, and disagrees with
`data/metric_targets.json`, the file the documented round command uses. Two
sources of truth for the same thresholds let a target drift silently.

`tests/shoot_scene.gd` has no caller in the repository.

The two assertion channels a headless case may use are documented nowhere.
Sixty-two of the 202 cases print no `PASS_` line and rely on the exit code
alone, so a contributor reading `tests/test_bounce.gd` cannot tell which
channel is required.

## What Changes

- Remove `tests/check_metrics.py` and `tests/shoot_scene.gd`.
- Document that a headless case passes through the exit code, and that
  `PASS_<name>=false` scanning is an additional failure source.
- State that GPU checks under `tools/` run through `tools/capture.py` and are
  deliberately outside the headless runner.
- Record the measured headless suite cost, its conditions and its limits in
  `docs/ai/verification-cost.md`.
- State that a fast layer is a feedback tool and that the full suite remains
  the merge gate.

## Capabilities

### Modified Capabilities
- `verification-tools` gains the single-target rule, the assertion channel
  contract and the boundary between headless and GPU checks.

## Impact

Test harness documentation, one new cost record and two unreferenced files. No
behavioural threshold, case, batch grouping, route, cache or clock selection
changes.
