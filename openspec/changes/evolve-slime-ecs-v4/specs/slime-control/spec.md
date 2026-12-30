## ADDED Requirements

### Requirement: Shared Slime body and independent control

The player and companion AI SHALL drive the same full XPBD implementation through a common motion input. Control changes SHALL preserve the individual and its body.

#### Scenario: Independent drivers in a dense crowd

- **WHEN** a player and a full-body companion pursue different goals while a crowd larger than the configured capacity approaches and retreats
- **THEN** the AI drives its own native cage independently of player keys and camera, and ordinary excess AI keep moving with checked lightweight physics without running a cage
- **AND** different sizes use their own clearance and mass, later movers respect earlier landings and predicted exact contacts can prewarm only within the optional budgets
- **AND** optional full bodies stay within budget, ordinary hits and heat do not force mass promotion, protected overruns are reported and each actor advances once per eligible step
- **AND** the mixed path reduces measured crowd physics cost against a feasible equal-size full-body workload while preserving player precision and timing

#### Scenario: Mixed physics beats full bodies but regresses production movement

- **WHEN** mixed physics is faster than full XPBD but repeatedly slower than current production companions on the same supported workload, or the production comparison is missing
- **THEN** the production route remains the default and the report separates physics savings from deployment cost
- **AND** the report identifies the population, goals, completed work, preparation, switching peaks, frame and physics tails and player precision for each route

#### Scenario: A mixed route qualifies for default use

- **WHEN** equal-population comparisons show repeatable savings against full XPBD with no repeatable regression against current production on shared work
- **THEN** the route may become the default only after passing the existing budgets, player precision, takeover and return checks
- **AND** unsupported takeover actions and larger stress populations are reported separately from the matched production comparison

#### Scenario: Take over a live companion and give it back

- **WHEN** a lightweight companion is prepared for full physics, the player takes control during movement and then returns it to AI
- **THEN** preparation preserves the entity and physical state or leaves the original assignments intact on failure
- **AND** both control transfers preserve the prepared cage, momentum, form, health and cargo, and the AI resumes from current observations
- **AND** stale inputs cannot fire an action or access another inventory, and loading a takeover save restores the original roles and each individual's own state

#### Scenario: Optional preparation competes with a takeover

- **WHEN** simultaneous contact forecasts exceed optional capacity, a prediction expires and a takeover requests a blocked landing
- **THEN** takeover has priority over optional preparation, missed predictions release their reservations and blocked preparation preserves the active assignment
- **AND** camera, HUD and interaction authority follow only a successful transfer

#### Scenario: Different volumes cross a cell or water boundary

- **WHEN** full and lightweight bodies with different radii approach the same landing and change representation
- **THEN** movement respects measured player extent, current support, water rules and earlier committed landings
- **AND** each transition preserves mass, velocity and cargo without a second movement update
