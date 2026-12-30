## ADDED Requirements

### Requirement: Script decisions on validated data

The game SHALL use a single script definition of each species decision across stored and local actors. Native batches SHALL enforce typed access, current identity, region and order before mutation.

#### Scenario: Change a school reaction without rebuilding

- **WHEN** a script changes threat or feeding criteria
- **THEN** both paths use the same criteria and retain pause, action order, movement, feeding and recovery semantics
- **AND** stale, reordered or foreign rows cause no partial commit or event

#### Scenario: Lose a region while the entity survives

- **WHEN** the old region interrupts, resumes or exits after reassignment
- **THEN** it cannot change the new owner's state or import its feeding latch

### Requirement: Script resource eligibility

Resources SHALL determine current claim eligibility for both local selection and final transfer. Native indexing SHALL retain local ordering without encoding species or reservation rules.

#### Scenario: Reserve the nearest branch

- **WHEN** a beaver reserves the first visible pickup and another is reachable
- **THEN** the hint and pickup select the available item on either backend and releasing the reservation restores eligibility within the same step

#### Scenario: Restore mixed wood

- **WHEN** outdoor and ordinary wood exchange pooled nodes during load
- **THEN** each saved key retains its own eligibility and only eligible branches are registered once
- **AND** transient reservations expire and older saves still load

### Requirement: Complete results before publication

Resource and domain owners SHALL finish custody, load and gameplay effects before exposing success. Rejection SHALL preserve the source, inventory and deadlines.

#### Scenario: Synchronous observer

- **WHEN** a harvest or deposit observer reads inventory and domain state or repeats the action
- **THEN** it sees settled ownership and cooldown or nutrition and delivery, with one effect per accepted input

### Requirement: Control continuity

Delayed pickups and pending takeovers SHALL require continuous authority from selection to commit.

#### Scenario: Rebuild or transfer during a request

- **WHEN** the player body is replaced, control is given away and returned, or a request is cancelled
- **THEN** the old request cannot move an item or transfer control and a fresh valid request can succeed

### Requirement: Bound delivery work

The optional crowd route SHALL publish only consumed movement fields and retain the motor lease and existing production default.

#### Scenario: Move a mixed group

- **WHEN** lightweight and full companions move or switch
- **THEN** pose and cargo follow the solved position and no unused intent or reservation columns are copied
