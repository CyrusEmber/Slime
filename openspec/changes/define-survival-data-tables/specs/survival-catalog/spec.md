## ADDED Requirements

### Requirement: Data tables and independent instances

The survival route SHALL collect individual Godot item resources recursively from `data/items/` and link them by ID to JSON rows for plants, harvest outputs, habitats, recipes, facilities and models. Each live instance SHALL own its mutable state separately from shared definitions.

#### Scenario: Reuse a pickup model

- **WHEN** a designer duplicates a pickup resource, assigns a new ID and preserves the model and mesh key
- **THEN** the next island load includes both item definitions without a manual table entry
- **AND** duplicate IDs fail validation before publication

#### Scenario: Change a single item property

- **WHEN** a test edits only the berry mass and reloads the survival route
- **THEN** all newly collected berries contribute that configured mass regardless of source
- **AND** appearance, food value, growth clocks and other items stay unchanged

#### Scenario: Add a row using existing behavior

- **WHEN** a test fixture adds a crop using an existing model, growth behavior and harvest rule
- **THEN** its placement, harvesting, storage and regrowth work without a new per-species script branch or asset
- **AND** harvesting one instance leaves the other instances unchanged

### Requirement: One model binding per visible type

Each visible gameplay type SHALL resolve to exactly one model. Multiple instances and different types MAY share that model. Different views and states SHALL reuse that binding through display parameters. This constraint SHALL apply only to content in this change.

#### Scenario: Follow the same intact berry

- **WHEN** a test edits the tint of `item_berry` and observes the fruit on a plant, on the ground, in a water body, in companion transport, on the leaf, inside storage and in the occupied bowl
- **THEN** all views derive their tint from the single edited definition
- **AND** the collider, mass, core, pod shell, foliage and serving value are unchanged

#### Scenario: Change plant and facility states

- **WHEN** a plant grows and is picked, a sac fills and empties or a bed matures
- **THEN** each type retains its own single model reference across those states
- **AND** visual differences use instance parameters or show and hide existing parts

### Requirement: Validation precedes publication

The loader SHALL reject invalid types, duplicate IDs, unresolved references, invalid ranges, unsupported behavior, ambiguous recipe priorities, cyclic facility dependencies and missing or multiple model bindings before publishing any definitions.

#### Scenario: Report an invalid row

- **WHEN** a fixture breaks a reference, sets a nonpositive physical radius, references a missing asset or supplies two model variants for one plant
- **THEN** the validator exits nonzero and reports the table, row, field and invalid value
- **AND** partially loaded definitions never enter the running island

#### Scenario: Keep earlier routes independent

- **WHEN** the Phase 1 or Phase 2 entry runs
- **THEN** its food rules, visibility and pickup behavior remain independent of the survival data migration

#### Scenario: Reject an impossible slot count

- **WHEN** a recipe's combined inputs and retained tools or a facility's costs exceed the shared carry slot limit
- **THEN** validation SHALL reject that row and report its required and available slots
- **AND** a total equal to the limit SHALL pass the slot check

#### Scenario: Resolve the displayed harvest

- **WHEN** a harvest has multiple output kinds
- **THEN** validation SHALL require a `primary_item_id` that names one of those outputs
- **AND** reordering the output keys SHALL preserve the displayed crop, pickup positions and visibility after partial collection

#### Scenario: Run before artwork approval

- **WHEN** approved assets are unavailable
- **THEN** each model ID SHALL resolve to one explicitly declared temporary primitive for gameplay and tests
- **AND** a missing binding or invalid asset path still fails validation
