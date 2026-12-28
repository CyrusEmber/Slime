## ADDED Requirements

### Requirement: River wetland site selection
The generator SHALL follow main and tributary channels outside lake basins on the shared temperate mainland. Rank shallow bends by low mud, dry exits and clear downstream lanes. Alternate reed pockets, cattails, lily pads, bars and submerged logs. Keep spans and tidal channels clear. Amphibious homes need a continuous bank-to-swim path.

#### Scenario: Eligible transition
- **WHEN** a bend feeds a lake through a narrow mouth
- **THEN** shallow ranges stay on the channel side and the basin belongs to the lake

#### Scenario: Unsuitable terrain
- **WHEN** the exit is behind a steep lip or a wood pile would block a crossing
- **THEN** the planner SHALL omit that home or pile and keep the waterway open

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their wetland home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Temperate boundary continuity
The wetland SHALL share the mainland field with meadow, forest and lake and preserve active visitors across boundaries.

#### Scenario: Crossing the bank
- **WHEN** a loaded visitor crosses from meadow or forest onto the wetland bank and continues to the lake
- **THEN** climate, carried state and actor identity persist

### Requirement: River wetland tree set
The biome SHALL provide exactly three representative tree entries (Weeping willow, Dawn redwood, Alder), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** a visitor passes through willow foliage and lands on a main branch
- **THEN** the curtain yields and the structural bough supports the visitor above the channel

### Requirement: River wetland species boundary
The regional roster SHALL register exactly three animal species (Frog, Mallard, Beaver) and exactly one monster species (Mud creature). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Frog behavior
The frog SHALL use the following model and motion cues with independent pose state. Bulging eyes, vocal sac, folded hind legs and extensible tongue. Call, blink, crouch, leap, latch, swim and dive away from heat.

#### Scenario: Frog encounter
- **WHEN** a tongue latches onto a light target and in another trial a heavier one
- **THEN** the lighter body moves farther toward its counterpart each time and the latch breaks on obstruction or retreat

### Requirement: Mallard behavior
The mallard SHALL use the following model and motion cues with independent pose state. Green head, broad bill and paddling feet with a duckling variant. Waddle, paddle, dabble, peck, flap, skim and lead young.

#### Scenario: Mallard encounter
- **WHEN** a visitor startles a feeding family by reeds
- **THEN** the parent splashes into open water and ducklings follow around cover

### Requirement: Beaver behavior
The beaver SHALL use the following model and motion cues with independent pose state. Large incisors, carrying paws and flat tail. Gnaw, drag, paddle, slap and lay sticks to form a small crossing. Keep the water solver unchanged.

#### Scenario: Beaver encounter
- **WHEN** the player removes a targeted stick then supplies another
- **THEN** the beaver retargets and advances the pile only when it deposits one real stick

### Requirement: Mud creature behavior
The mud creature SHALL use the following model and motion cues with independent pose state. Asymmetric mud arms with twigs and leaves. Flatten, surface, lumber, lob, smother and reform. Ice arrests movement and heat cracks the crust.

#### Scenario: Mud creature encounter
- **WHEN** a mud hit coats the player and water washes it off
- **THEN** a visible coating adds temporary load and washing restores prior load exactly while preserving cargo

#### Scenario: Interrupted mud creature action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
