## ADDED Requirements

### Requirement: Water coverage agrees with the generated island

Surface rendering, underwater filtering, collision queries and buoyancy SHALL agree on connected water coverage, bed height and local water level for the current PCG seed. Dry ground SHALL separate unconnected domains.

#### Scenario: Two waters separated by a narrow ridge
- **WHEN** a player disturbs the sea beside a still lake separated by dry land
- **THEN** no sea wave, foam or flow crosses the ridge into the lake
- **AND** a body on the ridge receives neither buoyancy nor underwater tint even below the adjacent lake's rest level

#### Scenario: Rebuild the bed
- **WHEN** the island is regenerated with a different seed or a blocking feature changes
- **THEN** affected bed samples and shoreline distances match the current geometry
- **AND** dried cells contain no inherited current or active wave from the previous geometry

### Requirement: Distinct connected waters

Lake, ocean and stream SHALL support independent rest levels, wave forcing, current and clarity. A connected outlet SHALL expose one continuous surface and one effective current to a crossing body.

#### Scenario: Change ocean weather locally
- **WHEN** ocean swell increases while lake wind and rain remain zero
- **THEN** open water moves against a fixed rock while the undisturbed lake retains a calm reflection

#### Scenario: Drift through a stream mouth
- **WHEN** a probe follows prescribed flow around a rock through a connected outlet into the receiving water
- **THEN** its samples follow one continuous flow without overlapping surfaces or a spurious exit at the join
- **AND** the sampled current keeps the same world direction when the probe reverses

### Requirement: One water owner at a join

A connected transition SHALL resolve a single rest level, wave composition, current and physical owner at each point. Disconnected areas SHALL remain isolated even when their horizontal bounds overlap. Ambiguous ownership SHALL be reported before applying forces.

#### Scenario: Traverse a region overlap in both directions
- **WHEN** two overlapping region inputs describe the same connected channel with a declared transition
- **THEN** traversing the same samples in reverse order returns the same ownership and level at each fixed world point and phase
- **AND** a configuration with conflicting owners and no resolution rule reports the affected regions instead of choosing by registration order

### Requirement: Terrain topology survives view changes and edits

Domain membership and barriers SHALL derive from the current generated bed and blocking geometry independently of rendering detail. A change in connectivity SHALL invalidate affected samples and rebuild the affected connections.

#### Scenario: Remove and restore a barrier
- **WHEN** a generated rock closes a narrow channel, is removed and is restored while the camera zooms
- **THEN** the connection is closed, open and closed in that order at each camera distance
- **AND** old geometry results cannot reopen the path or carry a previous seed's water history

#### Scenario: Revisit a narrow channel from afar
- **WHEN** a fixed probe crosses a narrow ridge and adjacent open channel at several view scales
- **THEN** the ridge stays dry and the channel stays connected with matching bed elevations and shoreline signs
