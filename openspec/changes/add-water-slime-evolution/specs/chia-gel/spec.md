## ADDED Requirements

### Requirement: Accessible shallow-water soaking

The survival island SHALL provide renewable chia seeds, shallow water, food for assimilation and a return route within reach of Primitive before any split, Water unlock or gap crossing. A loose seed in shallow water SHALL visibly swell and yield exactly one existing `gel` pickup after the configured `hydrate` duration in simulation time.

#### Scenario: First gel without Water

- **WHEN** a fresh player releases one seed in reachable shallows and waits for the current three-second soak
- **THEN** the seed becomes one collectable gel at that location and the seed cannot be claimed again
- **AND** a seed soaking naturally in the same shallows follows the same rule

#### Scenario: Interrupted soak

- **WHEN** the player pauses, leaves a dry seed nearby or retrieves a wet seed before completion
- **THEN** pause contributes no soaking time, dry seeds stay intact and early retrieval gives only the original seed
- **AND** a released replacement cannot inherit another seed's progress or yield

#### Scenario: First gel spent elsewhere

- **WHEN** the player builds with, loses or stores the first gel
- **THEN** another seed can be obtained and soaked without changing form or crossing the gap

### Requirement: One edible material

The existing `gel` SHALL be identified as edible chia gel in survival. A player in Primitive SHALL be able to deliberately eat one eligible unit even at full life volume. Eating SHALL grant temporary water retention while preserving the existing zero nutrition value. The same item SHALL remain usable for all existing material recipes until spent.

#### Scenario: Carry or use as a material

- **WHEN** gel is carried, moved to the space bag, stored, released or used in a structure or substrate
- **THEN** no digestion starts and only the single current owner can spend the unit
- **AND** a stored, transferred or consumed unit cannot be eaten through a stale selection

#### Scenario: Eat with a mixed inventory

- **WHEN** the current eat target is shown as chia gel and the player confirms the eat action
- **THEN** exactly that unit is consumed and the load updates once without consuming a berry or another ingredient
- **AND** life volume, growth cap, feeding pool balance and split eligibility do not increase
- **AND** pending processing that depended on that unit cannot produce a result

#### Scenario: A second serving during digestion

- **WHEN** the player tries to eat more gel before the first serving finishes
- **THEN** the second unit remains intact and the first interval is unchanged

### Requirement: Visible temporary retention

Primitive SHALL absorb water on contact, visibly lose it on land and retain it longer during gel digestion. The player SHALL be able to observe the difference while moving and see water shift away from the middle under compression. Water stored this way SHALL remain separate from living volume and from the learned form.

#### Scenario: Repeat the same walk

- **WHEN** the player takes the same route out of shallow water with equal initial water, first carrying intact gel and then digesting it
- **THEN** the second walk shows fewer drips and more remaining water at the same elapsed simulation time
- **AND** the effect lasts long enough for an ordinary walk to the gap and a chance to inspect the core

#### Scenario: Wait instead of assimilating

- **WHEN** the player opens the inventory and later closes it without confirming assimilation
- **THEN** digestion and water retention continue to advance during inspection
- **AND** after digestion expires the normal Primitive loss rate resumes, Water remains locked and another meal can be tried
