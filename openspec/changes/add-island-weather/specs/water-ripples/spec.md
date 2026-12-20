# Spec Delta

## MODIFIED Requirements

### Requirement: Rain raises ripples

When rain intensity is above zero, droplets SHALL inject ripples across exposed surrounding water at the configured rate for that intensity. Stopping the rain SHALL stop new impacts immediately and let existing rings decay. Rain ripples SHALL remain independent of buoyancy and body contact waves.

#### Scenario: Rain off is silent

- **WHEN** rain intensity is zero and any earlier rings have subsided
- **THEN** no rain-driven rings appear

#### Scenario: A shower reaches open water

- **WHEN** exposed lake, river and sea patches and water beneath solid cover are observed during sustained rain
- **THEN** small expanding rings appear at exposed surface impacts and no new rain rings originate beneath the cover
- **AND** heavier rain produces more impacts over the same area and duration before the configured maximum rate

#### Scenario: Rain on the central lake

- **WHEN** rain falls on the central lake with all incident sea waves excluded and a crosswind ruffles the reflection
- **THEN** expanding rain rings remain distinguishable from directional wind detail and local swimmer wakes
- **AND** neither rain rings nor wind detail changes the undisturbed lake height, flow or foam source

#### Scenario: Rain stops as a swimmer passes

- **WHEN** rain stops while the swimmer moves through existing rings
- **THEN** no further rain impacts occur, existing rings fade, and the moving body still displaces the water and leaves a wake
- **AND** the rain impacts add no lift or drag to that body
