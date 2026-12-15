# island-ai Specification

## Purpose
Define companion and resident decisions, competition and interruptions on the island.

## Requirements

### Requirement: Independent manual execution
The island SHALL use a shared LimboAI behavior resource per species and a private manually updated player and blackboard per companion or resident. Player input and rabbit behavior SHALL retain their existing owners.

#### Scenario: Two companions and three residents
- **WHEN** both companion slots are filled on the island
- **THEN** each of the five actors runs at most one selected action per eligible physics step and has independent execution state

### Requirement: Companion priorities
The companion tree SHALL prioritize following, feeding, juvenile roaming, cargo delivery, gathering and waiting in that order.

#### Scenario: Last meal
- **WHEN** a juvenile reaches the growth limit at the bowl
- **THEN** it consumes one meal and can first gather on the next eligible step while the follower retains its role

#### Scenario: Contested harvest
- **WHEN** the player or rabbit takes the target before the adult arrives
- **THEN** the adult turns back on its next decision without duplicating the fruit

#### Scenario: Delivery
- **WHEN** an adult carries a fruit
- **THEN** it delivers the same object to the single leaf slot or drops it once when blocked and observes the existing retry interval

### Requirement: Resident priorities
Residents SHALL prioritize recovery, visible in-yard alert, return and patrol in that order. The outpost SHALL arbitrate a single shared warning and cooldown.

#### Scenario: Simultaneous detection
- **WHEN** several residents detect the player
- **THEN** only the first eligible resident starts a warning at the sampled position and the others remain alert

#### Scenario: Interrupted warning
- **WHEN** the caster is incapacitated or the player exits the yard during a warning
- **THEN** the outpost cancels that warning without damage and the resident can rejoin its route after recovery or loss of alert

#### Scenario: Dodge
- **WHEN** the player stays visible inside the yard but outside the ring at resolution
- **THEN** the pulse deals no damage and the shared cooldown starts
