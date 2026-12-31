## ADDED Requirements

### Requirement: Isolated chamber body
The station SHALL provide a private FEM XPBD preview with suspension, local probe contact and damped recovery while preserving existing inspection and eye editing behavior.

#### Scenario: Press and release the body
- **WHEN** the player presses the bare body with the round probe and releases
- **THEN** the contact patch dents, nearby gel bulges and the body settles within the existing station test limits
- **AND** a missed press applies no load

#### Scenario: Inspect from another angle
- **WHEN** the player turns the body, orbits, zooms, resets the view and adjusts the eyes
- **THEN** the probe follows the visible surface and the existing eye draft, confirmation and cancellation rules still apply

#### Scenario: End a running preview
- **WHEN** the player exits, cancels, changes form, respawns or loses the original binding during loading or contraction
- **THEN** pending work and preview state are discarded without applying motion, organ DNA or collision changes to the world, ECS or save

### Requirement: Passive gel tentacle
The editor SHALL grow one rounded gel tentacle from the upper body with a continuous surface and a shared load-bearing tetrahedral root.

#### Scenario: Push the tip
- **WHEN** the probe pushes only the passive tip sideways
- **THEN** the stalk bends and the adjacent body surface deforms relative to distant body points beyond unloaded variation
- **AND** release reduces the tip deflection and local root strain toward rest

#### Scenario: Push the body
- **WHEN** the probe presses the body beside the root without touching the stalk
- **THEN** the root tilts and the tip moves relative to the body after removing rigid motion
- **AND** the root stays closed during contact, recovery and inspection from behind

#### Scenario: Repeat contact
- **WHEN** the supported press and release sequence repeats at each tested size
- **THEN** solved positions stay finite, tetrahedra retain positive signed volume and relaxed volume returns within the recorded passive tolerance without cumulative drift

### Requirement: Local contraction
The preview SHALL produce bending through local fiber contraction under a transient activation signal. Players SHALL be able to inspect the active tissue region.

#### Scenario: Mirror the tissue
- **WHEN** the same pulse is applied from rest to identical tentacles with the contractile region placed on opposite sides
- **THEN** each tip bends toward its active side with opposite signed lateral displacements exceeding passive variation
- **AND** both recover toward their original shapes after release

#### Scenario: Disable contraction
- **WHEN** activation, tissue fraction or strength is zero and there is no contact
- **THEN** the same observation window shows no directed bend beyond passive variation

### Requirement: DNA tuning and regrowth
The player SHALL be able to regrow a default tentacle without entering dimensions, edit length, diameter, gel hardness, tissue fraction, fiber direction and contraction strength, and restore the original design within the session.

#### Scenario: Compare one property
- **WHEN** the player changes one property and regrows from rest
- **THEN** length and diameter determine rest dimensions, hardness changes passive compliance, fraction changes the active region, direction sets the fiber axis and strength changes driven shortening
- **AND** resetting the original DNA reproduces the baseline response under identical inputs without residual probe or activation state

#### Scenario: Reject invalid growth
- **WHEN** a draft cannot produce a valid connected volume
- **THEN** the last valid preview remains usable and the player receives a localized explanation

#### Scenario: Switch language mid-edit
- **WHEN** the player switches between Chinese and English
- **THEN** all prototype controls and feedback update immediately while the draft and experiment state remain intact
