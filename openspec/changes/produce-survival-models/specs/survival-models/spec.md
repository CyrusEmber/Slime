## ADDED Requirements

### Requirement: Review before modeling

The art change SHALL present separately identifiable plant, harvest, processed material and home concepts for owner review. Each visible type SHALL have one proposed appearance. No production geometry, material changes or production model registration SHALL begin for a subject until the owner approves its concept. Temporary primitive bindings owned by gameplay MAY stand in for pending subjects without approving them.

#### Scenario: A first review is delivered

- **WHEN** the owner opens the review index
- **THEN** the four sheets, individual subject keys, model sharing notes and current decision status are visible
- **AND** no unreviewed design is marked approved or imported as a game asset

#### Scenario: A design needs revision

- **WHEN** the owner approves some subjects and requests a revision to another
- **THEN** only the approved subjects are eligible for production
- **AND** the revised subject retains its identity and remains pending until approved

### Requirement: Single model per type across views

Each approved type SHALL use one model binding across its states. Shared materials, parameterized surfaces, instanced attachments and internal shader projections MAY supply state changes without creating additional model variants.

#### Scenario: Trace an intact berry

- **WHEN** a berry moves from a branch to the ground, a water body, a storage sac or a feeding bowl
- **THEN** each view derives its appearance from the approved berry design
- **AND** a change in display scale leaves the physical radius and ownership intact

#### Scenario: Reuse home materials and plants

- **WHEN** a pool fills, a sac empties or the bed grows a mushroom crop
- **THEN** the same facility model remains in place
- **AND** fluid levels and visible contents reflect gameplay state without duplicate pickups

### Requirement: Separate in-game acceptance

Production acceptance SHALL include matched island views at player distance for each approved group and confirmation that the bindings and gameplay states still agree.

#### Scenario: A concept has been approved

- **WHEN** a production model first appears in the survival island
- **THEN** its concept approval is retained and its in-game acceptance stays pending until the runtime views are reviewed
