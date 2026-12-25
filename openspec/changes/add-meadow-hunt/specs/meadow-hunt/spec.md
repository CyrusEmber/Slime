## ADDED Requirements

### Requirement: Fox hunt
The meadow fox SHALL use its existing utility selector and movement constraints when hunting an exposed rabbit.

#### Scenario: Predator approaches
- **WHEN** the fox detects an exposed rabbit and the player poses no threat
- **THEN** it pursues the rabbit, which interrupts feeding and flees on detecting danger

#### Scenario: Player or obstruction intervenes
- **WHEN** the player frightens the fox or an obstacle blocks contact
- **THEN** the fox cannot claim a catch through the threat or obstruction

#### Scenario: Capture and recovery
- **WHEN** the fox reaches the rabbit outside the burrow
- **THEN** the rabbit temporarily disappears, its bite is canceled, no berry is consumed by the fox and the food race can resume after recovery

### Requirement: Shared food supply
Rabbit and slime foragers SHALL compete over actual available berries without duplicating resources.

#### Scenario: Choice of food
- **WHEN** a nearby ordinary berry has settled closer than the ripe bush
- **THEN** the rabbit may eat it without consuming the bush fruit or touching protected supplies

#### Scenario: Race interrupted
- **WHEN** the rabbit flees or a slime takes its target before the bite completes
- **THEN** the old bite is canceled and only the successful forager gets that item

#### Scenario: Retry after escape
- **WHEN** the rabbit escapes into the burrow and danger passes while food remains
- **THEN** it can resume searching for food and finish a fresh bite
