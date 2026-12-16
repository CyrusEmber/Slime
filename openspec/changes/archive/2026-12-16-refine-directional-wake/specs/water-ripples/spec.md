## ADDED Requirements

### Requirement: The airborne lip retains forward motion during release

The leading tip of a developed sheet SHALL continue along its launch heading while falling after a stop or sharp turn. Returning water SHALL leave shorter broken folds between the spreading shoulders of the wake.

#### Scenario: Brake after a sustained push

- **WHEN** a half-submerged slime brakes after building a leading sheet
- **THEN** the visible tip continues forward as its height falls, without first retracting toward the body
- **AND** the old sheet drains away while its outgoing wave continues across the surface

#### Scenario: Cross the old trail during a turn

- **WHEN** the slime changes heading across its own wake
- **THEN** the old shoulder waves keep their earlier direction and the folds within them subside as the new bow grows

### Requirement: Crest motion and landing water interact

During horizontal movement in Forward+, the local surface current and crest height SHALL influence the leading sheet. Landing water from the sheet and detached spray SHALL disturb the surface at the landing site. Gameplay buoyancy SHALL retain its existing water level.

#### Scenario: A moving sheet crosses uneven water

- **WHEN** a rising wave reaches one shoulder of a partly immersed slime
- **THEN** the sheet responds unevenly along the rim and stretched sections can break into droplets
- **AND** a change in the moving simulation window preserves earlier waves in the overlapping region

#### Scenario: A released sheet lands unevenly

- **WHEN** the two sides of a released sheet reach the surface at different times
- **THEN** each side returns momentum as it lands and detached beads return at their own impact points
- **AND** the disturbance decays after the last contact


### Requirement: A developed crest keeps its direction until it falls

A developed crest SHALL keep its launch heading when contact turns away. The next sheet SHALL grow from the new contact while the previous sheet falls. Sustained fast swimming SHALL allow successive crests to rise and break.

#### Scenario: Swim around a bend

- **WHEN** a partly immersed slime steers through a continuous bend in small steps
- **THEN** the developed crest loses support along its original axis and continues forward
- **AND** a younger crest grows along the new axis

#### Scenario: Hold a steady speed

- **WHEN** the slime maintains an intermediate speed in a straight line
- **THEN** the pressure ridge stays low
- **AND** sustained fast motion can break a crest and build another without a change of heading

### Requirement: Wake detail follows moving water

The moving surface SHALL carry local foam patches with the current. Ambient waves SHALL spread across several directions, with unresolved slopes contributing to filtered reflections.

#### Scenario: Look back along a trail

- **WHEN** the slime turns or brakes in open water
- **THEN** irregular foam patches disperse within the expanding wake
- **AND** the surrounding waves remain independent of the player's heading

#### Scenario: Look toward the distant waterline

- **WHEN** the camera looks across the water at a grazing angle
- **THEN** the distant sky reflection follows the surface slopes and softens where the waves are smaller than a pixel


### Requirement: Spray separates from the visible rim

The moving sheet SHALL round its raised edge while retaining local peaks. Each jet SHALL draw from its own peak. When an attached end bead detaches, its initial position and diameter SHALL match the bead at the end of the neck.

#### Scenario: Swim under uneven load

- **WHEN** one shoulder lifts higher than the other during a sustained push
- **THEN** the two jets fill at different rates and can shed fine drops separately
- **AND** stretching opens the thin upper film with a curved edge

#### Scenario: Brake with a bead on the rim

- **WHEN** a developed sheet loses support with a large bead at a raised tip
- **THEN** the droplet leaves from the end of the visible neck and inherits forward motion
- **AND** the falling sheet no longer draws a second copy of that bead

### Requirement: Returning water keeps its motion through changes of course

In Forward+ the two flank currents SHALL roll in opposite directions during a sustained straight swim. The near surface SHALL follow the lower edge of the raised sheet as it drains.

#### Scenario: Swim past a patch of foam and turn

- **WHEN** the player changes course and the simulation window moves
- **THEN** existing foam continues along the local current at its position in the lake
- **AND** the rise under the old sheet fades as that sheet falls

### Requirement: Waves outlast the returning spray

In Forward+ the outgoing wave SHALL remain visible beyond the landing spray after a fast swim ends. High-speed shoulder flow SHALL widen the lifted sheet and each strong tip impact SHALL shed additional drops.

#### Scenario: Watch the surface after braking

- **WHEN** the partly immersed slime swims at 2.2 m/s for half a second and brakes in open water
- **THEN** the leading wave is still travelling beyond the falling sheet two seconds after braking
- **AND** the wave subsides without a jump in height when the field goes to sleep

#### Scenario: A high jet and a falling sheet touch down

- **WHEN** a raised sheet falls back with spray still airborne
- **THEN** the tip throws spray according to its impact speed and remaining direction
- **AND** free droplets return under gravity without spawning more droplets

### Requirement: Rotation adds spray to a swim

A partly immersed slime SHALL shed side spray as it spins or rolls fast enough to lift water. This spray SHALL coexist with a developed swimming bow and retain its launch direction after release.

#### Scenario: Swim with yaw or roll

- **WHEN** the slime swims at 2 m/s and spins about the vertical axis or rolls about a horizontal axis at 4.6 rad/s
- **THEN** a side sheet and detached droplets accompany the leading wave
- **AND** a straight swim at the same speed without rotation produces no rotation spray

#### Scenario: Reverse a spin in place

- **WHEN** the partly immersed slime spins in place and then reverses
- **THEN** the old spray follows its launch arc while fresh spray takes the new direction
- **AND** in Forward+ the tangential current reverses before the accumulated foam displacement changes sign

#### Scenario: Bob without spinning

- **WHEN** all points on an uneven waterline move by the same translation and vertical rise
- **THEN** this motion alone produces no rotation spray

### Requirement: Roll displaces water on both sides

During a sustained roll at the waterline the descending skin SHALL push a crest out through the Forward+ water field and throw low spray. The rising side SHALL pull up a taller film that thins, opens and drains. Both effects SHALL coexist with the bow during a swim.

#### Scenario: Roll forward, backward or sideways while swimming

- **WHEN** the partly immersed slime swims at 2 m/s and rolls at 4.6 rad/s
- **THEN** the descending side strikes first and the rising film follows as the skin travels
- **AND** free droplets separate at the moving edge and return to the lake

#### Scenario: Reverse a roll in place

- **WHEN** the slime rolls in place and then reverses
- **THEN** the larger near-body pressure crest shifts to the new descending side
- **AND** previously released sheets finish along their original arcs
