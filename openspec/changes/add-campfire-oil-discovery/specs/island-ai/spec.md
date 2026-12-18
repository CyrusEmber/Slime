## MODIFIED Requirements

### Requirement: Companion priorities

The companion tree SHALL keep followers on Follow. A home companion SHALL prioritize escape from a burn, juvenile feeding, juvenile roaming, delivery of held cargo, an eligible dinner or warming visit, normal gathering and waiting in that order. Dinner SHALL be bounded so an active fire cannot indefinitely preempt gathering. The existing per-actor manual update and single-action budget SHALL apply throughout.

#### Scenario: Last meal

- **WHEN** a juvenile reaches the growth limit at the bowl
- **THEN** it consumes one meal and can first gather on the next eligible step while the follower retains its role

#### Scenario: Contested harvest

- **WHEN** the player or rabbit takes the target before the adult arrives
- **THEN** the adult turns back on its next decision without duplicating the fruit

#### Scenario: Delivery

- **WHEN** an adult carries a contested berry
- **THEN** it delivers the same object to the single leaf slot or drops it once when blocked and observes the existing retry interval

#### Scenario: Dinner trip

- **WHEN** a grown home companion claims one or two free oil fruits at the plant and returns to the den
- **THEN** it deposits those same items at the dinner spot separately from the berry leaf and juvenile food
- **AND** a blocked trip drops each carried item once and observes the existing retry interval
- **AND** a fruit taken by the player before the companion eats it cannot start a companion meal

#### Scenario: Leave the fire

- **WHEN** the home companion catches fire
- **THEN** its next eligible action interrupts warmth and dinner and flees the heat without seeking water
- **AND** the companion shrinks as fuel burns down and retains adulthood
- **AND** after burnout it retains scorch until death or reset, briefly approaches the nearby parent or returns to the den, then resumes normal work without restarting the meal

#### Scenario: No dinner available

- **WHEN** the fire is out or the companion is between visits and no dinner cargo is held
- **THEN** ordinary feeding, roaming, berry competition and delivery remain available
- **AND** the follower and space companion never claim dinner ingredients
