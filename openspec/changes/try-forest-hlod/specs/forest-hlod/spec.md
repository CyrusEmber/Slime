## ADDED Requirements

### Requirement: Mainland forest detail
Gameplay terrain-cell trees SHALL use mutually exclusive local and distant visuals while retaining original physics and placement.

#### Scenario: Retreat from a grove
- **WHEN** the camera moves beyond the grove's far threshold
- **THEN** grouped simplified tree batches replace local visuals with the same placements and material layers
- **AND** no collider is created or removed

#### Scenario: Return to the grove
- **WHEN** the camera crosses the near threshold on approach
- **THEN** the original detailed meshes are restored
- **AND** small camera oscillations within a transition margin keep the selected representation

#### Scenario: Mixed projected sizes
- **WHEN** two trees in a cell have different projected crown heights
- **THEN** each tree independently selects one crown and one trunk with matching placement
- **AND** resizing the viewport or changing projection updates the selection without changing physics

#### Scenario: Distant crowns
- **WHEN** a crown shrinks below the detailed foliage range
- **THEN** a closed three-dimensional core with sparse silhouette sprays replaces dense leaf geometry
- **AND** a second smaller representation removes the sprays and reduces triangles further with hysteresis

### Requirement: Species-specific mainland samples
Ordinary oaks and pines SHALL preserve placement and trunk contacts while generating deterministic branch sprays, material data and progressively cheaper crown geometry.

#### Scenario: Approach a tree
- **WHEN** a tree crosses the existing projection thresholds
- **THEN** three authored levels retain whole sprays and the two distant proxies derive from foliage within the existing triangle limits

#### Scenario: Populate woodland
- **WHEN** grass sites in woodland are eligible for ferns
- **THEN** selected sites use non-solid ferns with complete reduced fronds and preserve clearing masks and paths
