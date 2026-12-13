## ADDED Requirements

### Requirement: Data-driven renewable crops

The survival island SHALL support the four plant definitions in the content plan through shared growth, placement, harvest and renewal behavior. Harvest amounts and clocks SHALL come from data.

#### Scenario: A complete growth cycle

- **WHEN** a player harvests a mature plant and returns after its configured recovery period
- **THEN** the available yield is restored up to the configured amount
- **AND** collecting before maturity yields no extra item

#### Scenario: A blocked transfer

- **WHEN** collection fails a reach, capacity or slot check
- **THEN** the uncollected yield remains available and its regrowth clock does not restart

### Requirement: Existing berry sources remain compatible

All existing berry sources SHALL use the same Sunberry ID, one inventory slot per fruit and the original physical values of 0.05 kg, 0.145 m radius and 0.72 buoyancy density. Normal feeding SHALL retain its original growth value and cap.

#### Scenario: Race for the near berry

- **WHEN** the player, adult companion and rabbit compete for the same ripe fruit
- **THEN** exactly one claimant succeeds under existing timing and priority rules
- **AND** transport and reserve berries remain outside the two original patches' refill count

#### Scenario: Return from the outpost

- **WHEN** a player successfully opens the sealed pod in resonance form and returns home with the harvest
- **THEN** the same berry remains usable after switching forms and counts toward delivery
- **AND** the harvest still respects the existing cooldown and bag limits

#### Scenario: Return with a converted pod harvest

- **WHEN** a harvested pod berry is ground, mixed or stored before delivery
- **THEN** the resulting carried item SHALL confer delivery once at the den and an unrelated berry SHALL NOT confer it

#### Scenario: Deposit the harvest on arrival

- **WHEN** the bowl or nutrient pool accepts a pending pod harvest before the den check, including from the outer edge of its reach
- **THEN** that deposit SHALL confer delivery exactly once
- **AND** a refused deposit or a different food item SHALL NOT confer delivery through that interaction

### Requirement: Source-specific yields and renewal

A habitat or cultivated bed SHALL select a harvest for its plant. Collection SHALL remove only the claimed unit.

#### Scenario: Independent sources

- **WHEN** wild and cultivated fungi mature
- **THEN** the wild patch offers mushroom and mycelium and the bed offers only mushroom
- **AND** harvesting one output leaves the others collectible and starts regrowth only after depletion

#### Scenario: Preserve the island quota

- **WHEN** a far fruit is picked just before a 12-second periodic refill
- **THEN** both patches together refill to six counting loose berries including releases and death drops
- **AND** the contested berry, its transport and leaf reserve are excluded and the contested bush waits 30 seconds from depletion
- **AND** berries still attached to independent plants SHALL remain outside the quota until released or dropped
