## ADDED Requirements

### Requirement: Accessible oil harvest and player-lit fire

The survival island SHALL provide a renewable oil fruit source and a home campfire that the player can light, extinguish and relight before splitting. The warm area SHALL extend beyond the flame. The player SHALL have a safe interaction position outside flame and spark contact. The den, kiln, outpost and ordinary gathering routes SHALL remain usable.

#### Scenario: First discovery without a family

- **WHEN** a fresh player harvests an oil fruit, lights the fire and eats the fruit in Primitive
- **THEN** the player can observe digestion, approach for warmth without touching fire, deliberately touch the flame or leave safely
- **AND** no prior dinner, companion, quest flag or camera event is required

#### Scenario: Prevent the accident

- **WHEN** the player extinguishes the campfire before contact
- **THEN** the fire and its live sparks stop posing a hazard immediately and nearby diners can finish safely
- **AND** relighting the fire neither duplicates a meal nor resets digestion

### Requirement: A visible family dinner

A lit home fire SHALL attract an available grown home companion. The player SHALL be able to observe an ordinary safe visit before the first oil dinner. The companion SHALL bring its own real harvest home, present the first unfamiliar meal when the parent is nearby, eat it and approach warmth. This sequence SHALL use ordinary movement and simulation time without requiring camera takeover or a forced ignition.

#### Scenario: Recognizable change in routine

- **WHEN** the player stays near the home fire for an ordinary visit and a later oil dinner
- **THEN** the same companion can warm safely with a clean surface, then show its fruit, eat, develop droplets and a sheen and approach the fire again
- **AND** the player has a visible chance to intervene between sheen onset and possible spark contact

#### Scenario: Parent is away

- **WHEN** the companion brings its first unfamiliar meal to an unattended den
- **THEN** the meal remains inspectable and the first presentation can resume when the player returns
- **AND** the companion can resume ordinary work without waiting indefinitely for the parent

#### Scenario: A second fruit is evidence

- **WHEN** the companion returns two harvested units and eats one
- **THEN** the other remains available once for the player to inspect or take unless already collected
- **AND** a single harvested unit never produces a second fruit

### Requirement: Discovery in either order

The survival loop SHALL allow the player to learn from either body first and reproduce or prevent the reaction on the other. Missing or preventing an incident SHALL leave future harvests and ordinary meals available without imposing a burn objective.

#### Scenario: Companion first

- **WHEN** the player has never eaten oil fruit and follows the home companion through dinner
- **THEN** the same fruit is available to the player from leftovers or regrowth and produces the same cues in Primitive

#### Scenario: Player first

- **WHEN** a player who previously experienced the reaction sees a coated companion approaching heat
- **THEN** they can prevent ignition by toggling the campfire off before contact
- **AND** no completed accident is required to progress

#### Scenario: Toggle after ignition

- **WHEN** the player toggles the fire off after a diner catches fire
- **THEN** the site and sparks stop posing a hazard immediately while the existing burn continues
