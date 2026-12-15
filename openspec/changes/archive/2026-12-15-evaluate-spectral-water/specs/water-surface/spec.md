## ADDED Requirements

### Requirement: Natural wave motion at gameplay distance

The ambient surface SHALL show coherent moving folds interspersed with calmer stretches in the normal play camera and the low sunset view.

#### Scenario: A player looks across open water
- **WHEN** the camera follows the player across the island shore with no local disturbance
- **THEN** broad wave faces remain traceable as smaller ripples cross them
- **AND** the player sees no repeating square patches, straight seams or synchronized resets

### Requirement: Continuous surface detail across viewing scales

The water SHALL preserve the visible shape of a wave as the camera moves between close and distant views.

#### Scenario: The camera approaches a crest
- **WHEN** a moving camera approaches a crest beside a partly submerged object and pulls back
- **THEN** the crest and reflected detail stay aligned with the object and shoreline
- **AND** detail fades into the distance without a visible transition ring, crawling grid or sudden change of brightness

### Requirement: Sunset light reveals the shape of the water

The reflected sun and sky SHALL reveal both smooth and disturbed wave faces with readable dark gaps under the existing exposure.

#### Scenario: A smooth patch crosses the light path
- **WHEN** a smooth face passes through the reflection and becomes disturbed
- **THEN** a narrow warm reflection bends along the smooth face with a distinct dark edge
- **AND** the disturbed face breaks the reflection into groups of short glints without a persistent glowing outline or isolated flashing dots

#### Scenario: The reflected sky or direct light changes
- **WHEN** the mirror switches to fallback at a fixed sunset view
- **THEN** the sun path stays aligned without a second bright band
- **WHEN** the sun is obscured by an object or the weather changes to rain
- **THEN** the affected glints dim while the surrounding surface and local ripples remain readable
