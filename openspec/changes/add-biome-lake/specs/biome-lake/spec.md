## ADDED Requirements

### Requirement: Temperate lake site selection
The generator SHALL select only surveyed inland lake basins on the shared temperate mainland field, excluding the sea and slow river reaches. Rank shelf-to-deep transitions by submerged clearance and a reachable dry landing. Keep open reflections, rock perches and patches of underwater plants. Reserve open swimming space above the bed. Use existing islets and arches only where traversal fits. Preserve both inlet and outlet.

#### Scenario: Mainland continuity
- **WHEN** a traveler crosses between meadow, forest, river wetland and lake
- **THEN** the same mainland field SHALL preserve climate, carried state and actor identity across the boundary

#### Scenario: Eligible transition
- **WHEN** a shallow shelf borders deep water near an outlet
- **THEN** a turtle can reach a perch, fish remain submerged and the deep encounter stays inside the basin

#### Scenario: Unsuitable terrain
- **WHEN** a basin has no clear deep volume
- **THEN** the planner SHALL omit the deep encounter without pushing it to shore, river or sea

#### Scenario: Repeatable survey
- **WHEN** preview and play survey the same seed and exclusions in different worker orders
- **THEN** their lake home identifiers, tree transforms and omission reasons agree and no neighboring range claims the same home

### Requirement: Temperate lake tree set
The biome SHALL provide exactly three representative tree entries (Lakeside birch, Pond cypress, Shore pine), with three distinguishable natural variants per entry, flexible foliage where present and collision matching supporting wood.

#### Scenario: Tree contact
- **WHEN** a turtle swims past cypress knees to a perch
- **THEN** submerged wood matches the visible roots and leaves a continuous route to the surface

### Requirement: Temperate lake species boundary
The regional roster SHALL register exactly three animal species (Swan, Koi, Pond turtle) and exactly one monster species (Crystal jellyfish). It SHALL exclude bosses and extra monster variants registered as species.

#### Scenario: Roster inspection
- **WHEN** the regional manifest is loaded with existing wildlife and player forms
- **THEN** its three animal keys and sole monster key remain unique, age and coat variants share their parent key and unrelated actors remain available

### Requirement: Swan behavior
The swan SHALL use the following model and motion cues with independent pose state. Long curved neck, folded wings and broad webbed feet. Glide in pairs, preen, dabble, raise wings, peck and run into flight.

#### Scenario: Swan encounter
- **WHEN** a player approaches a nest then retreats
- **THEN** the swan warns with open wings, repels a continuing approach and stops defending outside the nest area

### Requirement: Koi behavior
The koi SHALL use the following model and motion cues with independent pose state. Orange-white, red-white and gold variants with fan tails. Undulate, school, surface feed, dart and breach.

#### Scenario: Koi encounter
- **WHEN** a slime splashes into a feeding school then approaches quietly in Water form
- **THEN** the school scatters from impact and regroups around floating food, allowing quiet approach

### Requirement: Pond turtle behavior
The pond turtle SHALL use the following model and motion cues with independent pose state. Use a flatter shell, striped head and webbed feet distinct from the land tortoise. Bask, crawl, retract, slide, paddle, dive and surface.

#### Scenario: Pond turtle encounter
- **WHEN** a light rider boards and then exceeds carrying capacity
- **THEN** the turtle supports the light load, then submerges and releases the rider without pinning it underwater

### Requirement: Crystal jellyfish behavior
The crystal jellyfish SHALL use the following model and motion cues with independent pose state. Faceted bell, luminous core and trailing flexible tentacles. Pulse, drift vertically, gather light, discharge and retract. Use local light for orientation.

#### Scenario: Crystal jellyfish encounter
- **WHEN** a submerged player leaves the lit reach during charge while a second target stays in range
- **THEN** only the exposed target suffers a brief movement interruption after the light cue and control fully returns

#### Scenario: Interrupted crystal jellyfish action
- **WHEN** the acting monster leaves simulation before its next contact resolves
- **THEN** pending hits and physical attachments are cleared and resuming cannot replay the abandoned action
