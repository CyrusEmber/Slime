## ADDED Requirements

### Requirement: Calm water preserves reflected detail and depth

The above-water surface SHALL preserve narrow reflected features across smooth wave faces while retaining the depth tint and underwater visibility of the reef.

#### Scenario: Sunset reflection crosses a smooth face
- **WHEN** a player looks across calm open water toward the sunset as a broad wave passes
- **THEN** narrow warm reflections bend continuously around darker faces with distinct edges in the foreground
- **AND** neighbouring dark faces retain colour and detail without a uniform bright veil

#### Scenario: The view tilts down toward the reef
- **WHEN** the view moves from a grazing reflection to a steep view across a partly submerged slime
- **THEN** the reef depth bands and submerged contour remain readable through the water
- **AND** the reflection transition introduces no black patch or streak at the edge of the screen

### Requirement: Short ripples vary locally across the water

Under a steady sunset the surface SHALL show neighbouring smooth and rippled areas that move continuously in the world and remain distinct from a player's wake.

#### Scenario: A ripple patch passes through a reflection
- **WHEN** a patch crosses a smooth reflected line in a fixed view
- **THEN** the line breaks into shorter segments within the patch while remaining continuous nearby
- **AND** the line reforms behind the patch without a visible boundary or sudden switch

#### Scenario: The camera follows a swimming slime
- **WHEN** the slime crosses between smooth and rippled water and releases movement input
- **THEN** the patches remain tied to the water as the camera moves
- **AND** the bow, trailing wake and returning crest remain distinguishable from ambient ripples

### Requirement: Short waves retain detail across viewing distances

The surface SHALL distribute short-wave detail across multiple wavelengths and headings while preserving the existing broad swell and shoreline motion.

#### Scenario: Short waves overlap in the foreground
- **WHEN** a low camera looks across a rippled patch as the ambient phase advances
- **THEN** short crests cross and end locally without a repeating grid or parallel streaks spanning the patch
- **AND** the broad wave faces remain traceable beneath the smaller folds

#### Scenario: Fine waves recede toward the horizon
- **WHEN** a camera pans from nearby folds toward water where the same folds are smaller than a pixel
- **THEN** the individual folds blend into a continuous reflection without a visible distance band, crawling stripes or flashing points

### Requirement: Sunlight follows the local water surface

Direct sunlight SHALL form a single reflection path whose visible structure responds to the local surface slopes, viewing direction and lighting preset.

#### Scenario: Smooth and disturbed water share the sun path
- **WHEN** smooth and disturbed faces pass through the sunset reflection under fixed exposure
- **THEN** the smooth faces carry narrow warm highlights and disturbed faces show separated groups of glints with darker gaps
- **AND** the glints follow moving folds without a persistent white strip covering the folds

#### Scenario: Reflections or weather change
- **WHEN** the planar mirror is toggled at a fixed sunset view
- **THEN** the direct sun path remains aligned with the light and no second highlight appears
- **WHEN** rain replaces sunset at the same viewpoint
- **THEN** the direct glints soften with the light while rain rings remain visible
