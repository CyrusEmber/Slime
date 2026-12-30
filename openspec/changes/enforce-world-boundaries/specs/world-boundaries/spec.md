## ADDED Requirements

### Requirement: Checked custody and publication
Resources SHALL validate the current item, original generation, holder and world at delivery. Consumption SHALL commit once before gameplay effects are published.

#### Scenario: A carrier changes worlds
- **WHEN** a carrier claims wood in one world and attempts delivery from another
- **THEN** delivery fails without withdrawing the wood, and the original reservation can be safely released without producing a deposit

#### Scenario: Storage changes during delivery
- **WHEN** a courier arrives after removal, rebinding or a change of container
- **THEN** no serving is awarded and no replacement item is removed

#### Scenario: A valid meal is observed twice
- **WHEN** a courier deposits a stored berry and a listener attempts to consume it again
- **THEN** the item has left storage before notification and exactly one serving succeeds

### Requirement: World-local heat
The heat pass SHALL preserve source order and snapshot timing within the owning runtime.

#### Scenario: Coincident worlds
- **WHEN** two active worlds share coordinates and only one has fire
- **THEN** only that world samples the fire and each receiver runs only in its own pass

### Requirement: Recoverable production
Resident and transferred production SHALL report success only after a valid product exists.

#### Scenario: Output unavailable at completion
- **WHEN** a paid job cannot create its output at the final step
- **THEN** it retains outstanding work through retry or save and restore without spending another input, advancing settlement counts or marking the site spent
- **AND** once creation succeeds exactly one item is published on either order clock

### Requirement: Gameplay decisions remain local
The shared services SHALL preserve input sequencing, species-specific choices and the established rest boundary.

#### Scenario: Gameplay paths share common rules
- **WHEN** a player releases a pickup or animals select food
- **THEN** the release participates in same-step physics and bear and rabbit choices retain their distinct sight, distance and tie rules

#### Scenario: Sleeping pickup crosses a boundary
- **WHEN** a pickup crosses the player or camera rest distance
- **THEN** native refresh and script use the same thresholds and equality behavior

### Requirement: Executable maintenance constraints
Quick checks SHALL reject recognized unauthorized gameplay mutations and dependencies.

#### Scenario: A gameplay script bypasses an owner
- **WHEN** a script directly edits protected custody, flushes shared ECS changes, writes protected fields outside its owner, broadcasts heat globally or imports another species' berry policy
- **THEN** verification fails with the offending file and line, while approved owner paths and read-only uses pass
