## ADDED Requirements

### Requirement: Generated resident bed navigation
PCG SHALL supply site-local navigation polygons without runtime baking. Loading SHALL resolve unassigned ground-floor night walks before gameplay using these polygons and persist the derived data through the world cache.

#### Scenario: Cold settlement
- **WHEN** the settlement has no cached navigation
- **THEN** workers and watches receive distinct reachable beds, authored lanes remain intact, and no housing search runs in gameplay physics

#### Scenario: Repeated load
- **WHEN** the same site and actors load again
- **THEN** cached polygons and paths are reused without another navigation search

#### Scenario: Invalid data
- **WHEN** geometry changes or the cache is damaged
- **THEN** navigation is regenerated and partial paths through disconnected rooms are rejected
