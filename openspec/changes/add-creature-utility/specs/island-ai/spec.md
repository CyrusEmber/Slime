## ADDED Requirements

### Requirement: Extensible utility selection
An actor SHALL register named score and action callbacks independently and execute only the highest positive score per step, breaking ties by registration order.

#### Scenario: Add a behavior
- **WHEN** a newly registered behavior outscores the existing actions
- **THEN** only that behavior runs without changing the selector

#### Scenario: Tie or no eligible action
- **WHEN** two actions share the highest positive score
- **THEN** the first registered runs and neither runs if both scores fall to zero

#### Scenario: Preview without executing
- **WHEN** a caller evaluates the available actions before stepping
- **THEN** a failed condition skips its score, only finite positive scores compete, and neither the actor nor its last executed action changes

### Requirement: Rabbit food search
Foraging SHALL keep the existing crop schedule, scare distance, travel speeds and bite duration and restrict rabbit search to the contested bush.

#### Scenario: Empty bush and new crop
- **WHEN** a rabbit eligible to forage finds no fruit
- **THEN** it returns toward home while searching and starts moving toward the next eligible fruit on the discovery step

#### Scenario: Interrupted bite
- **WHEN** the player enters scare range during a bite
- **THEN** the rabbit abandons its bite and retreats without retrying this crop

#### Scenario: Target changes hands
- **WHEN** the player or companion takes the targeted fruit
- **THEN** the rabbit clears bite progress and cannot consume the transferred item or inherit progress on the next fruit

#### Scenario: Ownership changes between refresh and action
- **WHEN** an item leaves the loose pickups before the next fruit refresh
- **THEN** neither the adult nor the rabbit can claim it, even if a bite would finish in this step
