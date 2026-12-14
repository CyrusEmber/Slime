## ADDED Requirements

### Requirement: Crest simulation inputs

The data port SHALL preserve the source configuration, asset references, defaults, overrides and per-layer settings from Crest 5.10.0. Spectrum inputs SHALL retain their original units and octave order.

#### Scenario: Resolve source values
- **WHEN** a source configuration supplies an override and leaves another setting unset
- **THEN** the overridden value and the source default reach their respective data bindings

### Requirement: Live Crest preview controls

The island Crest preview SHALL allow live wind and spectrum edits without changing the imported assets or comparison modes.

#### Scenario: Restore package settings
- **WHEN** a player opens Sea in a fresh island
- **THEN** the 14 power values and switches, wind and foam settings come from Wakes
- **AND** selecting another imported spectrum changes its wave settings without overwriting the package
- **AND** the renderer reset restores the original spectrum and wind

### Requirement: Source renderer selection

The preview SHALL use the selected sample's resolved water components and enabled layers on the island.

#### Scenario: Waterfall mesh inputs
- **WHEN** Waterfall is selected
- **THEN** parent transforms and material values drive the local level, flow and foam inputs
- **AND** clearing local edits preserves imported inputs

### Requirement: Local water edits

The preview SHALL store tuning and editable areas in explicit local slots scoped to the source package and renderer.

#### Scenario: Restore an area
- **WHEN** the player saves a flow area, clears it and loads the slot
- **THEN** its transform and velocity are restored together with the saved tuning

#### Scenario: Reject incompatible data
- **WHEN** a slot has an incompatible package, renderer or truncated spectrum
- **THEN** loading fails and preserves the current settings

### Requirement: Standalone source scenes

The launcher SHALL offer independent source scenes and preserve the default island entry.

#### Scenario: Exercise package examples
- **WHEN** the player selects Examples
- **THEN** the controller order follows the package prefab list
- **AND** N and M wrap around the list and release the previous host
- **AND** per-instance managed reference edits affect only their own simulation layers

#### Scenario: Clip the inside of a moving hull
- **WHEN** the Open Container moves in Boat
- **THEN** its clip follows its transform and buoyancy continues to sample the surrounding water

#### Scenario: Edit a local slot outside play
- **WHEN** a player reads, edits and writes a local slot through CrestWaterPreset
- **THEN** Sea loads those changes for the same renderer and source package
