## ADDED Requirements

### Requirement: Procedural meadow animals
The playable meadow SHALL use recipe-driven rabbit, red fox, hedgehog, spotted fawn, red squirrel, hen, tortoise and raccoon models with shared source meshes, private joint poses and individual action selection.

#### Scenario: A visitor lingers
- **WHEN** the player or a relevant predator enters the outer safety margin of a roaming animal without crossing the danger threshold
- **THEN** it looks toward the visitor briefly, resumes its routine without repeated interruptions and can notice a new approach after the visitor leaves

#### Scenario: Danger interrupts attention or rest
- **WHEN** danger closes in on a pecking hen, browsing tortoise or grooming raccoon
- **THEN** the hen runs with wings spread, the tortoise retracts into its shell and the raccoon lowers its paws to run, returning to normal only after danger clears

#### Scenario: Two approaching threats
- **WHEN** a fleeing animal has the player and a fox on opposite sides within its safety radius and a clear lateral escape
- **THEN** it moves away from both instead of running straight toward the second threat

#### Scenario: Existing rabbit race
- **WHEN** the rabbit leaves its burrow, bites a berry and flees
- **THEN** articulated ears and limbs follow the existing motion, the rabbit hides at the burrow, and the movement speed, bite timer and fruit ownership stay unchanged

#### Scenario: New meadow species
- **WHEN** a resting fawn or squirrel detects a nearby threat
- **THEN** it interrupts grazing or watching to escape, and resumes its routine after reaching safety

#### Scenario: Repeatable assembly
- **WHEN** the same species and placement seed are built twice
- **THEN** proportions match, meshes are shared and animating one leaves the other unchanged

#### Scenario: Approach and retreat
- **WHEN** the player approaches a roaming fox and hedgehog
- **THEN** the fox moves away on clear ground and the hedgehog tucks in until safe

#### Scenario: Foraging stays independent
- **WHEN** the animals investigate the meadow near a crop
- **THEN** they leave pickups, rabbit departure, bite progress and companion ownership unchanged
