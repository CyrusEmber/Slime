## ADDED Requirements

### Requirement: Green meadow site selection
The generator SHALL select dry, gently rolling sites outside the coast, wet banks, uplands and closed canopy on the temperate mainland field shared by meadow, forest, river wetland and lake. Rank grass hollows by open landing space then shrub-edge proximity. Scatter flowers, boulders and solitary trees outside the opening lane. Preserve the burrow, food and chase line.

#### Scenario: Continuous mainland
- **WHEN** a player crosses a boundary between temperate habitats
- **THEN** the crossing SHALL preserve climate, carried state and actor identity

#### Scenario: Eligible transition
- **WHEN** a dry hollow borders woods and a road
- **THEN** the hollow gets a clear cap approach while trees leave a view toward the mill

#### Scenario: Unsuitable terrain
- **WHEN** rock walls enclose the only landing or it lies in the arrival reserve
- **THEN** the planner SHALL skip the cap and keep the original road and berries accessible

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their meadow home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Green meadow tree set
The biome SHALL provide exactly three representative tree entries (White oak, Apple, Silver birch), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** a player strikes a loaded apple branch twice
- **THEN** only the attached ripe fruit falls and the branch remains visibly empty until regrowth

### Requirement: Green meadow species boundary
The regional roster SHALL register exactly three animal species (Rabbit, Red fox, Sika deer) and exactly one monster species (Bounce mushroom). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Rabbit behavior
The rabbit SHALL use the following model and motion cues with independent pose state. Reuse the long-eared forager. Sniff, swivel ears, rear, nibble, turn, bound, dive and peek. Familiar feeding may shorten observation without changing flight thresholds. Separate small visitor tunnels from the protected refuge.

#### Scenario: Rabbit encounter
- **WHEN** danger interrupts a bite on a legal loose berry
- **THEN** the rabbit abandons the bite and reaches cover, leaving the berry available and protected cargo untouched

### Requirement: Red fox behavior
The red fox SHALL use the following model and motion cues with independent pose state. Reuse the brush tail and low stance. Patrol, scent, crouch, pounce, search, shake and curl up. Inspect small visitors at a safe distance, avoid flame and carry loose food when idle.

#### Scenario: Red fox encounter
- **WHEN** a player closes in during a rabbit stalk
- **THEN** the fox breaks pursuit and never completes the old strike after retreat

### Requirement: Sika deer behavior
The sika deer SHALL use the following model and motion cues with independent pose state. Retain the spotted fawn. Add an antlered adult with mobile ears. Graze, drink, flick, bound, guide young and lower antlers before a defensive nudge.

#### Scenario: Sika deer encounter
- **WHEN** a light rider clings to the adult and jumps clear
- **THEN** it travels with the deer until release and the next stride no longer drags it

### Requirement: Bounce mushroom behavior
The bounce mushroom SHALL use the following model and motion cues with independent pose state. Broad spotted cap and two springy feet. Breathe, hop, compress under load, launch, wobble upright and hide. Repeated stomps warn with a wobble before a stronger return.

#### Scenario: Bounce mushroom encounter
- **WHEN** a falling body loads the cap and lands again after separating
- **THEN** the cap releases one upward impulse per landing with no repeated boost at rest or on side contact

#### Scenario: Interrupted bounce mushroom action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
