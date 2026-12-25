## ADDED Requirements

### Requirement: Shared production lots
Each populated site SHALL generate its enclosed buildings and furnishings
from seeded kit recipes in both preview and play.

#### Scenario: Rebuild a site
- **WHEN** both scene entries assemble the same site and seed
- **THEN** lot frames, building types, exterior materials, glass and furnishing poses agree
- **AND** only play installs contact shapes for the walkable building

#### Scenario: Keep local construction
- **WHEN** the recipe is applied to a croft, a timber lodge, a clay terrace or a wharf store
- **THEN** its thatch, logs, rooftop studio or stepped loading gable survives
- **AND** furnishings leave doorways, through paths and occupied work positions clear

### Requirement: Working windows
The kit SHALL leave a clear view through glass from inside and outside.

#### Scenario: Inspect a pane
- **WHEN** an observer looks through a glazed bay
- **THEN** an object on the far side remains visible in the rendered frame
- **AND** a ray from each side hits the glass at the measured depth
- **AND** no wall or full building collider fills the bay

#### Scenario: Keep a usable view
- **WHEN** a building is installed with a tall furnishing, a passage or a neighbouring wing
- **THEN** each occupied enclosed room retains a lower-storey view with 0.58 m clear inside and 1 m clear outside
- **AND** the doorway and every pane are tested against the mounted surroundings

#### Scenario: Check production UVs
- **WHEN** the lot stretches a profile or places a rigid assembly
- **THEN** the mounted triangles retain metric UVs and valid normal and tangent frames

### Requirement: Safe circulation
The generated shell SHALL preserve playable routes and the follow view.

#### Scenario: Walk a furnished room
- **WHEN** the actor enters, turns inside and returns to the approach
- **THEN** it moves through the actual doorway with no teleport
- **AND** the camera retains visibility, framing and the existing continuity limits

#### Scenario: Keep specialised access
- **WHEN** the mill resident, the player or the Water form uses an existing route
- **THEN** the kitchen, pantry, drain, flights and work anchors still support the intended access

#### Scenario: Return from the sanctuary
- **WHEN** the actor reverses at the abbey crystal and climbs back through the street underpass
- **THEN** the landing meets the platform, the ramp clears the street and the same body can walk back within the existing limit
- **AND** the follow view clears the low ceiling without sudden rotation

#### Scenario: Leave an occupied deck
- **WHEN** a guard pursues the player into a narrow house
- **THEN** the guard can still attack within reach and leaves the doorway clear for the return

#### Scenario: Rest beside the courtyard market
- **WHEN** the bread seller takes a break and the player turns from the stall into the south-west house
- **THEN** the resting worker and the watch path leave the porch landing usable
- **AND** the player can enter, turn with cargo and return to the courtyard

#### Scenario: Look through the two gatehouse walls
- **WHEN** the walled layout closes the perimeter behind the gatehouses
- **THEN** the low windows pass through both the house walls and the stone curtain
- **AND** a ray from the street reaches glass in the opening and masonry beside it

#### Scenario: Shelter at a deck entrance
- **WHEN** a character stands under the projecting rain hood
- **THEN** the roof projection and the drip rail use the same dimensions
- **AND** the original exposed point beyond the edge remains outside the shelter

#### Scenario: Return through a constrained passage in Water form
- **WHEN** the player crawls through the locked kitchen gap or the courtyard drain, turns with or without cargo and recovers outside
- **THEN** the full moving body stays in the camera frustum and the four silhouette probes have clear sight
- **AND** the installed follow camera stays within the existing step and turn limits through the reversal
- **AND** changing the approach yaw or facing back through the slot does not change the input basis or obstruct the return

#### Scenario: Reserve both sides of a small opening
- **WHEN** garden foliage and market props are generated beside the pantry gap and the drain
- **THEN** decorative meshes leave the garden approach clear, including leaves with no physics body
- **AND** neither the planter nor the barrel intrudes into the drain recovery areas

#### Scenario: Pass beneath the transparent training roof
- **WHEN** Water crawls past the starting crate and under the transparent roof
- **THEN** the camera retracts to less than two metres at the crate and stays farther than three metres inside the tunnel
