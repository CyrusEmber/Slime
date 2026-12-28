## ADDED Requirements

### Requirement: Ancient forest site selection
The generator SHALL select temperate sites from the shared field using the following criteria. Prefer contiguous high woodland density on drained inland ground. Rank by connected understory and gaps between buttresses. Follow ravines with fallen logs, moss and bracket fungi. Leave light wells for landings and a walkable route around trunks. Thin the canopy toward meadow edges.

#### Scenario: Eligible transition
- **WHEN** a wooded ridge descends to a clearing above wet ground
- **THEN** trunks occupy drained woodland, a boar can traverse a gap and the low shore stays open

#### Scenario: Unsuitable terrain
- **WHEN** a root arch blocks the only walkable gap
- **THEN** the planner SHALL reject the arch and retain the path

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their forest home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Forest boundary continuity
Forest SHALL use the same temperate mainland field as meadow, river wetland and lake.

#### Scenario: Leaving the canopy
- **WHEN** a player carrying a nut crosses the forest boundary with a pursuing actor
- **THEN** climate, carried state and actor identity are preserved

### Requirement: Ancient forest tree set
The biome SHALL provide exactly three representative tree entries (Ancient oak, Beech, Chestnut), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** a player moves through the base of a hollow oak
- **THEN** root solids match the visible opening and the exit remains clear of fallen logs

### Requirement: Ancient forest species boundary
The regional roster SHALL register exactly three animal species (Red squirrel, Wild boar, Brown bear) and exactly one monster species (Root sprite). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Red squirrel behavior
The red squirrel SHALL use the following model and motion cues with independent pose state. Reuse the plume tail and grasping paws. Carry, climb, look down, leap between supported branches, dig, cache and eat.

#### Scenario: Red squirrel encounter
- **WHEN** a squirrel carries a loose nut to soil
- **THEN** the same nut enters a discoverable cache without duplication or taking stored food

### Requirement: Wild boar behavior
The wild boar SHALL use the following model and motion cues with independent pose state. Heavy shoulders, mobile snout and tusks. Root for tubers, paw, lower head, charge straight, skid and stagger. Break eligible weak obstacles on impact.

#### Scenario: Wild boar encounter
- **WHEN** the player sidesteps a charge lined up with a ripe chestnut
- **THEN** the boar keeps its committed line, stops at the trunk and knocks down available fruit once before recovery

### Requirement: Brown bear behavior
The brown bear SHALL use the following model and motion cues with independent pose state. Round ears, heavy torso and large paws. Walk, sit, sniff upright, scratch, swipe, dash and sleep in shelter. Warn before a knockback.

#### Scenario: Brown bear encounter
- **WHEN** sweet food becomes reachable before a swipe commits
- **THEN** the bear diverts to the food and cancels the hit, ignoring lures behind solid roots

### Requirement: Root sprite behavior
The root sprite SHALL use the following model and motion cues with independent pose state. Split bark face, sapling crown and four articulated roots. Root, blink, uproot, waddle, reach, bind and settle.

#### Scenario: Root sprite encounter
- **WHEN** a root grabs a slime and the sprite encounters water or fire
- **THEN** the hold ends, the wet sprite settles or the threatened sprite flees and no old root keeps pulling

#### Scenario: Interrupted root sprite action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
