## ADDED Requirements

### Requirement: Compare independent sun shadow variants
The trial SHALL retain contact-hardening sunlight and disable full-screen TAA for all modes.

#### Scenario: Matched capture
- **WHEN** a reviewer captures the baseline, modified PCSS, temporal-only and combined modes
- **THEN** each uses the same receiver pose, camera trajectory, solar settings, sample budget and resolution

### Requirement: Isolate sun history
The trial SHALL filter only the directional shadow contribution and guard against invalid history.

#### Scenario: History discontinuity
- **WHEN** a viewport has no compatible previous depth or a mode begins
- **THEN** the current shadow is used without importing an unrelated surface

### Requirement: Isolate the test build
The trial SHALL leave the installed game executable and original engine source files intact.

#### Scenario: Build exit
- **WHEN** a normal build completes or compilation returns an error
- **THEN** the original source files are restored and the test binary stays in scratch storage

### Requirement: Evaluate the world-space directional radius
The world-space trial SHALL use the current light's angular radius and convert the orthographic blocker gap to world units separately for each split.

#### Scenario: Constant world-space gap
- **WHEN** the same world-space gap is represented by different cascade depth ranges
- **THEN** the computed world-space penumbra radius stays constant and falls to zero at contact

#### Scenario: Isolated radius change
- **WHEN** the trial captures the four filter equations
- **THEN** the search kernel, camera, solar settings and sample count agree and temporal filtering stays off

### Requirement: Validate direct sunlight at the gel highlight
The reference SHALL use rendered receiver positions and opaque caster geometry independently of shadow map depth.

#### Scenario: Occluded solar disk
- **WHEN** rays from the previous highlight window intersect opaque boxes across the solar disk
- **THEN** report the visible fraction alongside both PCSS estimates with the same camera, sun, TAA state and gel pose

### Requirement: Improve partial visibility
Adaptive B SHALL preserve contact hardening and keep full-screen TAA disabled.

#### Scenario: Part of the solar disk is occluded
- **WHEN** the camera observes a ray-confirmed transition
- **THEN** compare single-frame visibility error and fine detail before measuring the incremental history cost

#### Scenario: Protection against returning light leaks
- **WHEN** the same receiver is revisited in the 17:12 obstruction
- **THEN** check the earlier highlight window separately for excess direct sunlight

#### Scenario: A moving shadow hides a direct highlight
- **WHEN** the current receiver and both adjacent fragments agree on full occlusion
- **THEN** the corrected history drops stale sunlight and a stable quantized target is reachable

### Requirement: Verify temporal shadows on moving receivers
The motion test SHALL record the same live simulation through the same camera pose with adaptive B and with corrected shadow history.

#### Scenario: A moving receiver exposes a background surface
- **WHEN** the gel jumps, deforms or changes direction at speed
- **THEN** compare matched images and measure temporal influence separately for gel pixels and newly uncovered background pixels

### Requirement: Production sun shadows
The Forward+ player SHALL use adaptive world-space PCSS for soft sunlight and keep shadow history off by default.

#### Scenario: Changing shadow quality
- **WHEN** the player chooses Low, Balanced or High
- **THEN** all cascades use the selected kernel size and refine partial visibility without changing solar parameters or local light budgets

#### Scenario: Independent denoising
- **WHEN** the player toggles shadow history in F3 with TAA on or off
- **THEN** the preference persists independently and TAA remains unchanged

#### Scenario: History lifetime
- **WHEN** shadows are disabled, a target is resized or frames are skipped
- **THEN** do not reuse stale visibility and retain the player's denoising preference
