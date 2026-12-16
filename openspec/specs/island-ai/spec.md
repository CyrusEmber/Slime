# island-ai Specification

## Purpose
Define companion and resident decisions, competition and interruptions on the island.

## Requirements

### Requirement: Independent manual execution
The island SHALL use a shared LimboAI behavior resource per species and a private manually updated player and blackboard per companion or resident. Player input and rabbit behavior SHALL retain their existing owners.

#### Scenario: Two companions and five residents
- **WHEN** both companion slots are filled on the island
- **THEN** each of the seven actors runs at most one selected action per eligible physics step and has independent execution state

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
Residents SHALL prioritize recovery, visible in-yard alert, return and patrol in that order. The outpost SHALL arbitrate one active attack and a shared cooldown.

#### Scenario: Village pursuit
- **WHEN** a guard sees the player inside the yard beyond its action range
- **THEN** it runs toward the player around buildings and the hearth and can start its role-specific animation once in range and granted the attack

#### Scenario: Simultaneous detection
- **WHEN** several residents detect the player
- **THEN** only the first eligible resident starts an attack facing the sampled position and the others remain alert

#### Scenario: Interrupted attack
- **WHEN** a guard is incapacitated before release or the player exits the yard
- **THEN** the pending attack is canceled and the guard can rejoin its route after recovery or loss of alert

### Requirement: Contact damage
The outpost SHALL deal damage at most once per attack on contact with the current player body inside the yard, with no warning ring or timed area damage.

#### Scenario: Detached arrow
- **WHEN** an arrow leaves the bow
- **THEN** it moves independently along its launch direction and stops at the first surface crossed, damaging only the player if hit

#### Scenario: Swing or dodge
- **WHEN** a club swings past the player
- **THEN** damage requires contact with the animated mesh during the swing and the shared cooldown applies even on a miss
