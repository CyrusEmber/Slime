## ADDED Requirements

### Requirement: Frozen peaks site selection
The generator SHALL require a dedicated cold alpine profile with persistent snow support, exposed relief and a reachable return path. Rank connected ridges with stepped ledges, a bypass and a safe runout. Cross from sheltered conifers through bent scrub to bare ice, wind-scoured rock and snow bowls. Reserve ice shelves and crevasses away from the sole ascent.

#### Scenario: Distribution gate
- **WHEN** the shared planner lacks the profile or return path, or offers only temporary snowfall on ordinary hills
- **THEN** return no sites and verify the positive case on a generated alpine fixture before enabling distribution

#### Scenario: Eligible transition
- **WHEN** an alpine ridge offers a sheltered bench, a pass and an open chute
- **THEN** trees thin uphill, the pass stays walkable and the rolling lane ends on safe ground

#### Scenario: Unsuitable terrain
- **WHEN** a chute runs into a void or the slope belongs to a temperate hill
- **THEN** the planner SHALL omit the roll start or the entire alpine assignment respectively

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their snow home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Frozen peaks tree set
The biome SHALL provide exactly three representative tree entries (Spruce, Fir, Dwarf mountain pine), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** a loaded spruce is hit twice without fresh snowfall
- **THEN** the branch visibly unloads once and remains bare until replenished

### Requirement: Frozen peaks species boundary
The regional roster SHALL register exactly three animal species (Arctic fox, Ibex, Snow wolf) and exactly one monster species (Snowball spirit). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Arctic fox behavior
The arctic fox SHALL use the following model and motion cues with independent pose state. Adapt fox gait to short ears, thick coat and broad tail. Listen, trot, leap, dive nose-first into snow, shake and curl up.

#### Scenario: Arctic fox encounter
- **WHEN** a hidden visitor moves beneath supported snow
- **THEN** the fox listens and dives toward the last cue, then emerges and shakes clear without clipping rock

### Requirement: Ibex behavior
The ibex SHALL use the following model and motion cues with independent pose state. Curved horns and compact sure-footed legs. Test a ledge, leap, scrape, back up, butt and spar.

#### Scenario: Ibex encounter
- **WHEN** an ibex leads a clinging rider to a ledge whose landing becomes occupied before takeoff
- **THEN** it waits or reroutes with the rider and never launches toward an invalid landing

### Requirement: Snow wolf behavior
The snow wolf SHALL use the following model and motion cues with independent pose state. High shoulders, neck ruff and long legs. Scent tracks, stalk, growl, howl, flank, pounce and retreat. Allow sliding turns on ice.

#### Scenario: Snow wolf encounter
- **WHEN** a pack tracks a visitor until open flame interrupts the approach
- **THEN** wolves abandon their committed approach and disengage without striking from the previous target position

### Requirement: Snowball spirit behavior
The snowball spirit SHALL use the following model and motion cues with independent pose state. Soft round coat with tucked feet and black eyes. Shiver, hop, curl, roll, collect loose snow, break apart and regroup.

#### Scenario: Snowball spirit encounter
- **WHEN** a player pushes and mounts the spirit on snow before rolling across rock toward heat
- **THEN** it gains bounded size only over fresh snow, carries the rider downhill and releases safely on breakup as heat shrinks it

#### Scenario: Interrupted snowball spirit action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
