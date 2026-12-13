## ADDED Requirements

### Requirement: Processing follows physical conditions

Survival processing SHALL support grinding, soaking and mixing automatically. Holding a key, choosing a recipe or entering a processing mode SHALL NOT be required. Pressing and flax SHALL be absent from the survival catalog, hints and production paths.

#### Scenario: Roll down the island slope

- **GIVEN** the water body contains the configured berry batch and a stone
- **WHEN** the player rolls down the existing ramp with ordinary movement and no processing input
- **THEN** relative motion of the tool and fruit advances grinding, the berries visibly break down and one moving orange mass remains visible inside the stopped slime
- **AND** the original stone remains usable, only the recipe berries are consumed and their food value is preserved

#### Scenario: Avoid accidental grinding

- **WHEN** the player transports berries without a grinding tool or holds a complete grinding batch stationary
- **THEN** the fruit remains intact and grinding work does not increase
- **AND** a key press alone cannot produce an output

#### Scenario: Use the same grinding rule with grain

- **WHEN** the player rolls with grain and a compatible stone for enough grinding work
- **THEN** the configured flour yield replaces the grain and the stone remains

#### Scenario: Soak during travel

- **WHEN** a compatible seed spends the configured simulation time immersed in the water body
- **THEN** it yields plant gel while the player may travel or rest
- **AND** time paused, in storage or in an incompatible form contributes no soaking work

#### Scenario: Mix by movement

- **WHEN** the body contains a matching pair and sufficient relative movement accumulates during turning or tumbling
- **THEN** the configured pair yields either food mash or cultivation substrate
- **AND** still ingredients and unrelated items remain unchanged

#### Scenario: Restart in another direction

- **WHEN** travel slows below the movement threshold and resumes in the opposite direction
- **THEN** the mixing batch SHALL discard its former heading and receive no turn credit for restarting
- **AND** continuous turns SHALL contribute at most one revolution per second of simulation time

### Requirement: Each batch commits exactly once

Processing SHALL bind work to actual input and tool instances, recheck availability and capacity before completion, and commit consumption and output as one inventory change. Processing SHALL preserve edible input value and exclude retained tools from nutrition.

#### Scenario: Ingredients leave before completion

- **WHEN** an ingredient is eaten, stored or dropped, a required tool is removed or the parent dies
- **THEN** the affected batch cannot complete from stale references or transfer progress to a replacement item
- **AND** the remaining ingredients are still usable

#### Scenario: Two recipes compete

- **WHEN** eligible batches share an ingredient
- **THEN** configured priority resolves the conflict before consumption and each input contributes to at most one result
- **AND** a product created this tick cannot be processed again until a later tick

#### Scenario: No space for the result

- **WHEN** the proposed output would exceed the post-conversion capacity or slot limit
- **THEN** the player keeps every input and receives no duplicate output or load change

#### Scenario: Tune food yields

- **WHEN** an edit would change the total integer nutrition points across a conversion
- **THEN** validation SHALL reject the recipe before play and identify the incorrect output
