# Spec Delta

## ADDED Requirements

### Requirement: Each capture set uses its own baseline and metrics

Capture and review commands SHALL default to the islet set. With `--set pcg`, the capture command SHALL use the existing `pcg_test` entry with the terrain preset, and comparison and promotion SHALL use evidence from `screenshots/pcg`. PCG evidence SHALL include image statistics and the render counters `frame_ms`, `draw_calls` and `primitives` for each shot. Islet-only metrics SHALL apply only to the islet set.

#### Scenario: A PCG round uses matching PCG evidence
- **WHEN** a baseline and candidate use the same PCG presets and camera settings
- **THEN** the round compares those views and records image statistics and all three render counters for each shot

#### Scenario: The baseline exists only in the other set
- **WHEN** a PCG round requests a baseline label present only in the islet set
- **THEN** the command exits nonzero before capture

#### Scenario: An existing islet command omits the set
- **WHEN** the same islet capture is measured with the original command
- **THEN** it produces the same metrics, including the reef transect when the reef shot is present
