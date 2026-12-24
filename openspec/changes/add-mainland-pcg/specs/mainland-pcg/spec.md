## ADDED Requirements

### Requirement: Seeded mainland with compatible entries
The planner SHALL generate a reproducible mainland around the preserved island and capital, share the accepted plan between preview and play and preserve existing valley and island workflows.

#### Scenario: Replay and variation
- **WHEN** the same settings and seed are rebuilt in different cell orders, saved, loaded and played
- **THEN** terrain, water, cave, resources, routes and occupied lots agree across both entries
- **AND** changing the terrain seed across the reference set varies the surrounding geography while keeping the island and capital usable

#### Scenario: Existing drafts and trials
- **WHEN** a legacy valley plan is opened, edited, played, restarted and returned to F7
- **THEN** its original start, unsaved edits, gate tour and explicit site access remain available
- **AND** an explicit mainland site trial takes precedence over the normal underground spawn

### Requirement: Connected world and sacred lots
The mainland SHALL connect traversable terrain, water, biome cover, resource habitats, roads, crossings, secular settlements and landmarks using consistent visible and physical surfaces. It SHALL reserve the provider's lots and assemble exactly one active landmark layer.

#### Scenario: Follow a route into a church
- **WHEN** the joint fixture includes the capital, a chapel and a cathedral on differently oriented lots
- **THEN** the player can travel to the gate and both thresholds from the mainland without teleportation, plot overlaps, floating entrances or blocked approaches
- **AND** roads meet actual entrances and terrain, settlements, vegetation and water respect the reservations

#### Scenario: Replan around an exclusion
- **WHEN** F7 excludes an existing external church site and regenerates
- **THEN** the previous site, approach specific to that site and effects disappear or move together, unrelated locked sites stay fixed and no duplicate corona appears

#### Scenario: No valid opening or provider
- **WHEN** a required provider is unavailable or every eligible candidate violates a constraint
- **THEN** generation stops with a reproducible diagnostic identifying the failing input and preserves the last valid plan without forced placement

### Requirement: An underground home with a reversible exit
Normal mainland play SHALL begin in a sheltered underground nest linked to a spacious looping hall, an optional side discovery and a narrowing exit. A primitive slime SHALL be able to leave and return using basic movement.

#### Scenario: Leave without completing a tutorial
- **WHEN** the player ignores optional interactions and explores both branches of the hall
- **THEN** the branches return to familiar ground, water and wind guide the player toward daylight and a supported path leads outside and back without evolution, clipping or camera compression into the body

#### Scenario: Revisit a visible discovery
- **WHEN** the player sees a side space inaccessible to the starting body and searches the reachable surroundings
- **THEN** all ingredients and interaction locations needed to acquire the water form are reachable first
- **AND** returning with the water form permits entry and a safe return

### Requirement: First sight of the corona
The opening SHALL withhold the complete corona underground, then frame the capital silhouette and entire corona from the normal outgoing follow view. The integrator SHALL trigger the paired response only on the first clear view with the player's core visible.

#### Scenario: Forward exit
- **WHEN** a player moves normally over the lip with the final trees, buildings and opening weather present
- **THEN** the actual follow camera shows the recognizable capital, unobstructed corona and core together, and the paired flash occurs once without a cutscene, prompt or loss of control

#### Scenario: Backwards exit and return
- **WHEN** the player exits facing away, pauses, turns toward the clear view, then returns underground and emerges again
- **THEN** no flash fires before the view is clear, exactly one fires on turning, and neither re-entry nor a layer rebuild repeats it in that run

### Requirement: Exploration and voluntary settlement
The generated world SHALL offer meaningful choices on foot before evolution, including an option away from the capital, and alternative places to live with different access and exposure.

#### Scenario: Choose a direction without markers
- **WHEN** the player stands outside with objectives hidden
- **THEN** at least two distinguishable destinations can be approached in primitive form, including one away from the capital
- **AND** prominent peaks, opposite banks, churches and the capital have real routes with appropriate bodies or detours, with a way back from descents

#### Scenario: Compare a home and an alternative
- **WHEN** the player explores beyond the birthplace
- **THEN** another sheltered location offers a different observable tradeoff involving food, water, travel or nearby roads
- **AND** the world permits revisiting the birth cave without requiring settlement or migration
