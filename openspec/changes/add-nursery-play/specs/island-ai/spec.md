## MODIFIED Requirements

### Requirement: Independent manual execution
The island SHALL use a shared LimboAI behavior resource per species and a private manually updated player and blackboard per companion or resident. Player input and rabbit behavior SHALL retain their existing owners.

#### Scenario: Two companions and five residents
- **WHEN** two of the three home places are filled on the island
- **THEN** each of the seven actors runs at most one selected action per eligible physics step and has independent execution state

#### Scenario: Full nursery
- **WHEN** the player has split three times
- **THEN** each home companion runs at most one selected action per eligible physics step and has independent execution state

### Requirement: Companion priorities
The companion tree SHALL keep all offspring at home and prioritize growing residents that have not just eaten, breaking ties by birth order. Free youngsters SHALL play. Only the first resident may run the existing adult gathering and campfire actions after maturing.

#### Scenario: Last meal
- **WHEN** the first juvenile reaches the growth limit at the bowl
- **THEN** it consumes one meal and can first gather on the next eligible step while younger playmates remain home

#### Scenario: Maturity before evaluation
- **WHEN** any resident grows to the limit
- **THEN** it is immediately adult, later volume loss preserves adulthood, and querying the next diner never changes any resident

#### Scenario: Nursery eligibility
- **WHEN** the nursery and tree evaluate residents on home duty
- **THEN** both exclude the active diner and the grown first resident and keep younger siblings eligible for nursery activities even after maturity

#### Scenario: Contested harvest
- **WHEN** the player or rabbit takes the target before the adult arrives
- **THEN** the adult turns back on its next decision without duplicating the fruit

#### Scenario: Delivery
- **WHEN** an adult carries a fruit
- **THEN** it delivers the same object to the single leaf slot or drops it once when blocked and observes the existing retry interval
