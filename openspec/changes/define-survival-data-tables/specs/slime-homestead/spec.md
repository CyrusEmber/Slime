## ADDED Requirements

### Requirement: Gel nest and independent improvements

The existing den SHALL accept a gel lining that enables a nutrient pool, a storage sac and a mycelium bed. Definitions SHALL supply prerequisites, costs, capacity and presentation. Construction SHALL deduct costs only on first successful placement of a facility.

#### Scenario: Begin without gel

- **WHEN** the parent has no gel
- **THEN** the original core, split, kiln, ceramic bowl and companion interactions remain available
- **AND** a failed construction attempt consumes nothing

#### Scenario: Build improvements in a different order

- **WHEN** a lined den meets the ingredient and placement requirements for one improvement
- **THEN** that improvement can be built independently of the other two
- **AND** repeated interaction cannot charge for or duplicate the installed facility

### Requirement: Nutrient pool

The pool SHALL upgrade the bowl in place, preserve any deposited meal, accept compatible food up to its configured capacity and feed juveniles automatically. Its fill level SHALL reflect remaining nutrition.

#### Scenario: Deposit and feed

- **WHEN** the player pours a batch into the pool and a hungry juvenile feeds
- **THEN** the deposited food leaves the bag once and every feeding deducts the corresponding nutrition exactly once
- **AND** a juvenile reaching its growth cap leaves unused nutrition available in the pool

#### Scenario: Reject overfill

- **WHEN** a batch exceeds remaining capacity
- **THEN** both bag and pool retain their original amounts

### Requirement: Storage sac

The sac SHALL transfer items while preserving identity, quantity and food value. Stored items SHALL remain isolated from body processing and the parent's carried load.

#### Scenario: Store and retrieve

- **WHEN** the player stores berries and a stone together, travels, then retrieves them
- **THEN** the berries remain intact and the load changes once per successful transfer
- **AND** a full sac or backpack leaves each rejected item with its prior owner

### Requirement: Mycelium bed

The bed SHALL consume the configured substrate on first planting, support repeated mushroom harvests and display growth independently of wild plants.

#### Scenario: Grow food at home

- **WHEN** the player gathers wild mycelium, mixes substrate, plants it, collects the mature crop and waits through a second cycle
- **THEN** the same bed supplies another harvest without another construction charge
- **AND** the harvested mushrooms can feed a juvenile through the pool
- **AND** harvesting the bed never resets a wild patch

### Requirement: Whole batches and exact nutrition

One point SHALL grant 0.01 volume. A shell SHALL accept one berry or one batch of pulp without requiring gel. Upgrading SHALL carry over the remaining balance exactly once.

#### Scenario: Upgrade during feeding

- **WHEN** the shell holds 30 points of pulp and is upgraded with a juvenile at 115 of 120
- **THEN** the pool loses five points on feeding and retains 25 of its 60 points of capacity
