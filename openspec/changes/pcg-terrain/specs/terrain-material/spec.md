# Spec Delta

## Purpose

Defines shared material identity and how a surface responds to world state. One material id means one instance, so a state change reaches every surface wearing that id at once.

## ADDED Requirements

### Requirement: One instance per material id

Asking the library for the same id twice SHALL return the same material instance.

#### Scenario: Identity holds
- **WHEN** two callers request the same id
- **THEN** both receive the same object reference

#### Scenario: Unknown id fails loudly
- **WHEN** an id that is not in the material table is requested
- **THEN** the call returns null and logs an error naming the id, and does not create a default material

### Requirement: State change reaches every registered material

`StateBus` SHALL hold the world state values and push the computed value into every registered material in the same frame the state changes.

#### Scenario: All registered materials update
- **WHEN** `wetness` moves from 0.0 to 1.0
- **THEN** every registered material's wetness-derived parameter changes in the same update

#### Scenario: No change, no write
- **WHEN** the state is set to a value it already holds
- **THEN** no material parameter write occurs

### Requirement: Response curves are per surface type

Each material SHALL declare its own response to a state value, so that surfaces saturate at different rates.

#### Scenario: Curves differ
- **WHEN** `wetness` is 0.5
- **THEN** the rock material's roughness is lower than the grass material's roughness, relative to their dry values

### Requirement: Wetness is monotonic

For a fixed material, increasing `wetness` SHALL never increase roughness, and SHALL never increase albedo luminance.

#### Scenario: Roughness never rises
- **WHEN** `wetness` is sampled over a sweep from 0.0 to 1.0 in ten steps
- **THEN** the roughness sequence is non-increasing

#### Scenario: Colour never brightens
- **WHEN** the same sweep is applied to a material with an albedo response
- **THEN** the albedo luminance sequence is non-increasing

### Requirement: State is clamped and reported

State values SHALL be clamped to their declared range, and a value outside the range SHALL be recorded rather than silently absorbed.

#### Scenario: Clamping is visible
- **WHEN** `wetness` is set to 1.4
- **THEN** the applied value is 1.0 and the bus reports one out-of-range write for that key

### Requirement: Materials survive a scene reload

State SHALL be re-applied to newly created material instances so a reloaded scene does not boot dry after a wet state was set.

#### Scenario: Reload keeps state
- **WHEN** a scene is built while `wetness` is 0.7
- **THEN** every material created during that build already reports the wet value, with no later state change
