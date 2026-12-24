## ADDED Requirements

### Requirement: Local static collision geometry
The generator SHALL retain the original triangles, winding, transforms and body groups while separating distant city structures and distinct flights.

#### Scenario: Traversing the city
- **WHEN** the generator builds the surface and vault
- **THEN** each structural piece occurs once and each flight retains both triangles on its designated body

### Requirement: Debug checks on creation
Debug runs SHALL inspect newly added collision shapes and report sparse or densely overlapping large mesh bounds without modifying geometry.

#### Scenario: Distant props combined
- **WHEN** one mesh spans two distant groups of stones with an empty gap
- **THEN** the diagnostic identifies the shape and its world dimensions

#### Scenario: Single continuous slab
- **WHEN** a large box covers the entire floor
- **THEN** its extent alone does not trigger a sparse mesh warning

#### Scenario: Multiple overlapping meshes
- **WHEN** several large complex meshes share a common region
- **THEN** the diagnostic identifies the conflicting shapes in that physics world
