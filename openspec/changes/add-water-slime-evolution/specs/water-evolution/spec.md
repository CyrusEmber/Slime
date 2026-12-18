## ADDED Requirements

### Requirement: Learn Water through the life core

A fresh survival run SHALL start in Primitive with Water locked until successful assimilation. The selector SHALL expose the missing condition. The player SHALL be able to inspect the life core during gel digestion, see current water and required resources, and choose whether to assimilate. Visiting the gap, splitting and encountering another slime SHALL be optional.

#### Scenario: A new run

- **WHEN** a player opens the form selector before assimilation
- **THEN** Water is visible as unlearned and a selection request cannot activate it
- **AND** oil discovery, campfire control, collecting food and reaching shallow water remain accessible

#### Scenario: Missing water or organic food

- **WHEN** the player inspects the core during gel digestion with insufficient retained water or food
- **THEN** the preview identifies the missing resource and leaves both the inventory and the form unchanged
- **AND** the player can return to shallow water or gather food and try again while digestion is active

#### Scenario: Postpone or fail a request

- **WHEN** the player postpones, the meal expires before confirmation, the selected food leaves the bag or the target body cannot fit
- **THEN** no additional resource is spent, no second gel is requested, and Water remains unlearned
- **AND** postponing or failing does not restart or truncate the running digestion

#### Scenario: Complete the first change

- **WHEN** the player confirms during active gel digestion in Primitive with sufficient water, the previewed organic food and a valid placement
- **THEN** the core pulses, the retained water visibly redistributes and the body becomes translucent blue Water
- **AND** the previewed cost is paid exactly once, the temporary effect ends and the learned structure is retained for the run
- **AND** remaining cargo, the space bag, living volume and growth stage are preserved

### Requirement: Stable storage and reuse

The learned Water body SHALL replenish its water from the environment with an empty inventory. Returning to Water from another form SHALL use the displayed water and energy cost and SHALL NOT require another chia gel. Changing form, resizing and respawning SHALL preserve learning within the run. Fresh runs SHALL reset it.

#### Scenario: Return without a seed

- **WHEN** the player has learned Water, empties their bag and returns to shallow water in that form
- **THEN** storage refills without gel, food, life gain or further assimilation
- **AND** leaving the stream retains water beyond the temporary Primitive effect

#### Scenario: Reconstruct Water

- **WHEN** the player requests the learned Water form from another body
- **THEN** the selector shows the required resources and commits them once only on a successful switch
- **AND** a blocked or unaffordable request preserves the current body, cargo, stored water and learned access

### Requirement: First traversal and continued use

At the original starting size and test load, the existing narrow gap SHALL demonstrate the difference between temporary retention and controlled redistribution. The new route SHALL keep established Water controls, processing, physical thresholds and earlier course access intact.

#### Scenario: Cross and return

- **WHEN** a player tries the same gap in Primitive, then while digesting gel, then after learning Water
- **THEN** the first two attempts allow withdrawal and show the obstruction, while Water can narrow its middle under crawl input and pass through the unchanged opening
- **AND** the player can collect a berry beyond the gap and bring it home without another gel or forced form change

#### Scenario: Use the learned body elsewhere

- **WHEN** the player selects learned Water in survival
- **THEN** swimming, diving, in-body seed soaking, water attacks and direct companion rescue remain available under their existing rules
- **AND** earlier physical courses can still instantiate their designated forms independently of survival learning
