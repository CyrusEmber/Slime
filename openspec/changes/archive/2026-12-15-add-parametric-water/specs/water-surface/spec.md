## ADDED Requirements

### Requirement: Simulation layers and composed fields

The explicit Crest 5.10 reference port SHALL support the eleven simulation layers registered by Crest 5.10.0. It SHALL preserve their order, enabled states, channel definitions and history dependencies. Animated Waves SHALL use the source spectrum, FFT, composition and level packing passes.

#### Scenario: Pack the level offset
- **WHEN** a configuration enables local water level and wave displacement
- **THEN** the composed field carries XYZ displacement and the level sampled at the horizontally displaced position in W

### Requirement: Direct3D 12 island preview

Windows SHALL prefer Direct3D 12. The explicit Crest preview SHALL draw the composed water displacement, slopes and foam on the island and return water samples to bodies without running a second wake solver.

#### Scenario: A slime swims and stops
- **WHEN** the preview runs on a supported Windows device
- **THEN** the engine log identifies D3D12 and the live provider
- **AND** a moving slime samples changing surface heights while its earlier disturbance continues after it stops

### Requirement: Isolated source port

An explicit source preview SHALL use the imported Crest 5.10 configuration in isolation. It SHALL preserve source defaults and report unsupported bindings. Legacy comparison, source preview and game-owned island water SHALL remain mutually exclusive.

#### Scenario: Start the island with the imported package
- **WHEN** a reference run requests the imported island configuration
- **THEN** the Crest host supplies displacement, contact waves, optical fields, body queries and camera bindings
- **AND** unresolved required inputs produce an error without activating an earlier implementation

#### Scenario: Request a comparison
- **WHEN** the player explicitly selects legacy water
- **THEN** the island creates the comparison water without a Crest host
