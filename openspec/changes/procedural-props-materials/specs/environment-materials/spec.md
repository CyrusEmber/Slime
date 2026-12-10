# Spec Delta

## Purpose

Defines how environment surfaces share materials and respond to weather.

## ADDED Requirements

### Requirement: One instance per material id

Asking the same scene's library for a shared material id twice SHALL return the same material instance.

#### Scenario: Identity holds
- **WHEN** two callers request the same id
- **THEN** both receive the same object reference

#### Scenario: Unknown id fails loudly
- **WHEN** an id that is not in the material table is requested
- **THEN** the call returns null and logs an error naming the id, and does not create a default material

#### Scenario: Material configuration names an invalid shader uniform
- **WHEN** a material entry assigns a constant to an undeclared or non-float shader uniform
- **THEN** validation reports the material id and offending uniform before the material is used

#### Scenario: The islet loads its own material entries
- **WHEN** the islet loads valid sand and grass entries in a library containing an invalid PCG entry
- **THEN** the islet materials load and a full-table validation reports the invalid PCG entry

### Requirement: Responsive surfaces share one world wetness

The session SHALL expose one surface wetness value. Every responsive surface SHALL use the current value on its next rendered frame and apply its own material response.

#### Scenario: Responsive surfaces follow world wetness
- **WHEN** world wetness moves from 0.0 to 1.0
- **THEN** every responsive surface uses its wet response on its next draw

### Requirement: Wetness responses are per surface type

Each wetness-responsive material SHALL define its own response to world wetness.

#### Scenario: Visible prop shaders use the configured responses
- **WHEN** world wetness changes from 0.0 to 1.0 with PCG grass and rock instance inputs fixed
- **THEN** each shader uses the configured roughness and albedo values and both surfaces have lower roughness at 1.0

#### Scenario: Curves differ
- **WHEN** `wetness` is 0.5
- **THEN** rock retains a smaller fraction of its dry roughness than grass

### Requirement: Wetness is monotonic

For a wetness-responsive material, increasing `wetness` SHALL never increase roughness or albedo luminance.

#### Scenario: Roughness never rises
- **WHEN** `wetness` is sampled over a sweep from 0.0 to 1.0 in ten steps
- **THEN** the roughness sequence is non-increasing

#### Scenario: Colour never brightens
- **WHEN** the same sweep is applied to a material with an albedo response
- **THEN** the albedo luminance sequence is non-increasing

### Requirement: Invalid wetness is reported

Finite wetness writes SHALL be clamped to 0–1. Each out-of-range or non-finite write SHALL increment the wetness error counter once. Non-finite input SHALL preserve the current value.

#### Scenario: Clamping is visible
- **WHEN** `wetness` is set to 1.4
- **THEN** the applied value is 1.0 and the error counter increments once

#### Scenario: Repeated invalid values are counted
- **WHEN** the session at default wetness receives two successive writes of 1.4
- **THEN** the error counter increases by two and wetness stays at 1.0 after the second write

#### Scenario: Non-finite wetness is rejected
- **WHEN** a caller writes a non-finite wetness value
- **THEN** the error counter increases by one and the current wetness is unchanged

### Requirement: Wetness persists across a scene reload

The session's wetness SHALL be available to newly created surfaces at their first draw. An explicit scene wetness setting SHALL take effect before that scene first renders.

#### Scenario: Reload keeps state
- **WHEN** a scene and its material library are freed and rebuilt without a scene wetness override while session wetness is 0.7
- **THEN** every wetness-responsive surface renders its configured response to wetness 0.7 from its first draw

#### Scenario: An explicit islet setting applies at scene entry
- **WHEN** the islet is built with `weather.wetness` set to 0.0 after session wetness was 0.7
- **THEN** the sand renders its dry-weather response from the first draw

### Requirement: Islet sand retains its height-based wetness floor

The islet sand shader SHALL treat the height-based wetness as the minimum. The shader SHALL reduce albedo when external wetness raises effective wetness above that floor. External wetness SHALL default to 0.0 and preserve the existing sand albedo at that setting.

#### Scenario: The dry migration preserves the sand appearance
- **WHEN** the original dry islet and migrated islet at external wetness 0.0 are compared with matching camera, lighting and scene inputs
- **THEN** the exposed sand and the shoreline's height-based wet band retain their appearance

#### Scenario: Wet weather darkens exposed sand
- **WHEN** external wetness is raised from 0.0 to 1.0 with the migrated scene, beach camera, lighting and other inputs fixed
- **THEN** the mean luma of the same exposed sand rectangle decreases by more than 0.02

#### Scenario: Wet frames meet the visual contract
- **WHEN** the `beach` and `reef` frames are captured at external wetness 1.0
- **THEN** each frame meets its applicable visual targets, including full-frame `luma_p50` and `sand_share`

#### Scenario: The wet capture misses a target
- **WHEN** the ROI luma drop or a required frame target misses its acceptance threshold
- **THEN** the review records the measured miss and the round stays pending

#### Scenario: The original dry control misses a target
- **WHEN** a required frame target already fails in the original dry control
- **THEN** the review records the shot, target and original value as a baseline failure and keeps the visual round pending until the baseline is repaired
