## ADDED Requirements

### Requirement: Invite one adult at home
The colony SHALL retain at most three residents and let one adult join the player at the original den.

#### Scenario: Cohort changes
- **WHEN** the player cycles through eligible adults and back to solo at the den
- **THEN** only the selected adult follows, juveniles remain home, and the first adult resumes home work when dismissed

#### Scenario: A delivery is pending
- **WHEN** the first adult is carrying a home harvest
- **THEN** it finishes the delivery before it can join

### Requirement: Shared field work
A traveling companion SHALL gather reachable ripe berries, carry real pickups and assist in close outpost combat.

#### Scenario: Carry and unload
- **WHEN** a ripe berry is gathered or a pickup exceeds player capacity
- **THEN** it belongs to the companion alone until taken or released, and dismissal releases remaining cargo once

#### Scenario: Defend the player
- **WHEN** a reachable alert guard approaches inside an active outpost
- **THEN** the companion periodically hits that guard and stops when combat ends

### Requirement: Ordinary adult companions
Every traveling adult SHALL use the same base abilities regardless of food, location and previous trips.

#### Scenario: Travel with an ordinary adult
- **WHEN** the player travels with an adult near a bush, water or a campfire
- **THEN** the adult searches within 2.5 metres, carries one item and deals one damage per hit

### Requirement: Restore the traveling adult
The survival snapshot SHALL retain the traveling adult and its cargo without duplicating items.

#### Scenario: Resume a trip
- **WHEN** a traveling adult carries one item at save time
- **THEN** the same adult resumes with that item on load

#### Scenario: Reject excess cargo
- **WHEN** a snapshot contains more than one item for the traveling adult
- **THEN** validation fails
