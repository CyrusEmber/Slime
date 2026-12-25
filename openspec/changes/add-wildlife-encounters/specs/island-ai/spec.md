## ADDED Requirements

### Requirement: Local cross-species encounters
Wildlife, humans and slime companions SHALL notice visible members of the other
groups in the same active world, without using the player's position as a proxy.

#### Scenario: Passing acquaintance
- **WHEN** a calm animal and a free person or companion see each other
- **THEN** they briefly face each other and a free companion can bounce in reply
- **AND** keeping the same neighbor in range does not restart the greeting

#### Scenario: Hidden or removed neighbor
- **WHEN** a wall blocks sight or the neighbor leaves, sleeps outside an active range or is removed
- **THEN** the neighbor stops attracting attention

#### Scenario: Danger interrupts curiosity
- **WHEN** a human or a burning slime enters an animal's danger radius
- **THEN** the animal uses its species-specific reaction before social actions
- **AND** a calm slime does not frighten the contested rabbit away from its food

#### Scenario: Existing responsibilities
- **WHEN** a guard must respond to an intruder or a companion must escape fire, eat or carry supplies
- **THEN** that responsibility takes precedence over the social encounter
- **AND** noticing wildlife alone cannot start an attack or renew an alarm
