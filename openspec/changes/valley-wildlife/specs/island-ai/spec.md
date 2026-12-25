## ADDED Requirements

### Requirement: Wildlife follows the generated geography
Valley and mainland plans SHALL use the current eight animal models and generate repeatable animal ranges from terrain and site inputs.

#### Scenario: Map and play
- **WHEN** an editor preview and play session use identical geography
- **THEN** they use the same species and home points, respect exclusions, roads, grade and water, and avoid duplicate groups on refresh

#### Scenario: Inspect distribution
- **WHEN** the animal layer is enabled and the player pans, zooms or changes language
- **THEN** each visible range is labeled from the plan in the current language and the layer can be turned off

#### Scenario: Resident and wild rabbits
- **WHEN** a wild rabbit moves or flees
- **THEN** its hop follows distance and it cannot change the island race or claim an item

### Requirement: Animals react to their neighbours
Meadow animals SHALL choose interruptible social actions using a shared observation of their neighbours.

#### Scenario: Meeting
- **WHEN** two compatible animals meet in safety
- **THEN** they briefly turn towards one another, resume their routines and do not repeat continuously

#### Scenario: Approach and alarm
- **WHEN** a fox follows a nearby animal or a neighbour is directly startled
- **THEN** tracking ends at the remembered location or timeout, a nearby companion can look toward the danger without relaying it, and direct danger preempts either action
