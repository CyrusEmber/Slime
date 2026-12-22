## ADDED Requirements

### Requirement: Water work follows visible and physical contributions

Island SHALL retain the existing water grid resolutions, timing and interaction semantics when omitting redundant work.

#### Scenario: Turn or zoom
- **WHEN** the camera turns, zooms or moves through the surface
- **THEN** displaced water entering the frustum is visible without cracks between the selected mesh patches

#### Scenario: A wave reaches dry sand
- **WHEN** shallow water advances into an empty tile
- **THEN** the front can enter the tile and the existing run-up and wet history checks still pass

#### Scenario: Underwater overlap
- **WHEN** the player looks up underwater or crosses the waterline
- **THEN** the view retains foreground receivers, the meniscus, fog and three sun shafts under the same lighting conditions
