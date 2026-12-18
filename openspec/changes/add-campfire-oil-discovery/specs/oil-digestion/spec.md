## ADDED Requirements

### Requirement: Primitive birth in survival

A fresh survival run SHALL start the player at the den in a distinct translucent `primitive` soft body. The player SHALL be able to forage, eat, light the campfire and discover the oil reaction before splitting. The survival form selector SHALL respect Water learning requirements and show the current prerequisite or available Water actions. Existing courses SHALL retain their starting forms.

#### Scenario: First trip

- **WHEN** a player starts the generated play entry with no previous session
- **THEN** they see Primitive, can reach oily fruit and return to the fire without a companion or debug controls
- **AND** once Water is learned, they can use it for the narrow passage, combat and processing, then return to Primitive with remaining cargo intact

### Requirement: One meal per actor

The game SHALL distinguish transport from eating. An eligible primitive actor SHALL consume one oily fruit exactly once to start a timed digestion. The parent SHALL use the existing eat input and the home companion SHALL eat its own claimed meal. Each actor SHALL maintain independent progress. This meal SHALL be edible at full size without exceeding the volume cap. Ordinary food SHALL retain its existing growth and refusal rules.

#### Scenario: Stored fruit

- **WHEN** the player collects, transfers, stores or releases intact oily fruit without eating it
- **THEN** the fruit has exactly one owner and neither actor develops droplets or film from that transfer

#### Scenario: Eat at full size

- **WHEN** a full-size primitive actor eats an oily fruit
- **THEN** a single item leaves its owner, digestion starts and volume stays at the cap
- **AND** another oily meal during the active digestion or burn is refused without loss or timer reset

#### Scenario: Independent meals

- **WHEN** the player eats while the home companion is already digesting
- **THEN** each actor has its own start time, visible oil and contact outcome
- **AND** each meal grants its configured nutrition at most once, limited by available growth space

### Requirement: Visible digestion in simulation time

Both actors SHALL show mobile golden droplets inside the gel followed by a visible surface sheen while digestion is still in progress. The sheen SHALL correspond to an ignitable film. Pausing SHALL freeze digestion, contact progression and burn duration. Normal movement SHALL continue during digestion.

#### Scenario: Droplets precede the film

- **WHEN** an actor moves during the first part of digestion
- **THEN** the player can see internal droplets moving separately from the core and cargo before the body develops a sheen
- **AND** flame contact during this early stage cannot ignite the actor

#### Scenario: Uninterrupted safe meal

- **WHEN** the actor avoids flame and sparks throughout the film interval
- **THEN** the film and droplets fade by the end of digestion without damage or a delayed ignition

#### Scenario: Inspect inventory or rebuild the body

- **WHEN** a player opens the inventory or the body is recreated at a different size
- **THEN** simulation time and fuel consumption continue without duplicate meals, effects or damage

### Requirement: Contact ignition and recovery

For both actors, only live flame or spark contact with exposed oil SHALL ignite a local burn, at most once per meal. The burn SHALL consume the film and visibly shrink the actor until fuel runs out, the actor successfully leaves Primitive or a direct Water hit rescues the home companion. Scorch marks SHALL persist until death or reset. Burning SHALL grant no resistance, permanent ability or Fire form.

#### Scenario: Flame catches while digestion continues

- **WHEN** a coated actor contacts a live flame or spark while the meal is still digesting
- **THEN** a small local flame appears before spreading over the surface, with control and digestion continuing
- **AND** sustained or simultaneous contacts cannot stack burns or restart the duration

#### Scenario: Submersion

- **WHEN** a coated or burning actor is submerged
- **THEN** film exposure, contact ignition, fuel duration and scheduled volume loss remain unchanged

#### Scenario: Direct companion rescue

- **WHEN** a Water whip or marble directly hits a home companion with exposed oil or an active burn
- **THEN** the hit clears the film and stops burning before the next damage tick without attack damage or knockback
- **AND** digestion continues and the same meal cannot ignite again

#### Scenario: Burnout

- **WHEN** fuel runs out
- **THEN** the final complete damage interval shrinks the actor once and the flame disappears
- **AND** scorch persists across resizing, later meals and form changes until death or reset

#### Scenario: Form change and death

- **WHEN** the player successfully leaves Primitive during the reaction
- **THEN** the exposed film and burn end, returning to Primitive cannot recreate that meal's film, and the spent item stays spent
- **AND** a rejected switch leaves the reaction unchanged
- **AND** death clears the player's transient reaction while normal drop and respawn rules still apply
