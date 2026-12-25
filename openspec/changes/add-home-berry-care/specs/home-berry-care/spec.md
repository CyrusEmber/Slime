## ADDED Requirements

### Requirement: Gather for the home
Resident adults SHALL gather real ripe sunberries into local storage when space is available.

#### Scenario: An adult stays behind
- **WHEN** an eligible adult reaches a ripe near berry before the rabbit while the player is away
- **THEN** the same berry reaches a home sac once, without using a player inventory

#### Scenario: Storage is unavailable
- **WHEN** the home has no storage sac
- **THEN** the original one-berry leaf delivery remains available

#### Scenario: Contention
- **WHEN** multiple adults are available or the oldest is traveling
- **THEN** only one resident claims the harvest and the traveler performs no home work

### Requirement: Feed growing residents
A resident adult SHALL supply an empty home dish with one stored berry when a juvenile needs food.

#### Scenario: Independent growth
- **WHEN** the player leaves a growing juvenile and an adult at a home with a sac and a dish
- **THEN** the adult can gather, store and serve fruit and the juvenile grows by the ordinary feeding rule

#### Scenario: Interrupted service
- **WHEN** a player takes the berry, fills the dish or the route becomes blocked
- **THEN** no food is duplicated or consumed by the canceled delivery

#### Scenario: No further demand
- **WHEN** all residents have grown or storage has no berries
- **THEN** no stored item is spent on another meal
