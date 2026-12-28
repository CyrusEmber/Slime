## ADDED Requirements

### Requirement: Supported actors leave distinct snow tracks
Snow-covered ground SHALL show scaled marks at actual points of contact.

#### Scenario: Walk across a snowy road
- **WHEN** Slimes, wildlife and humans move on the road
- **THEN** their body, paw or hoof and boot marks follow the individual contacts

#### Scenario: Animal and human gait changes
- **WHEN** a planted boot, paw, claw or hoof descends after a jump or moves at a sprint
- **THEN** the foot shape remains identifiable and the landing is wider than a normal step while sprint marks stretch along travel

#### Scenario: Pounce and jump
- **WHEN** a Slime pounces or jumps and lands
- **THEN** the pounce cuts a directional groove, flight adds no marks and landing leaves a wider depression

#### Scenario: Launch between slide samples
- **WHEN** the player moves less than a slide interval before jumping or pouncing
- **THEN** the impulse originates at the last supported position

#### Scenario: Overlapping contacts
- **WHEN** another actor steps on a print, even in the same frame
- **THEN** the most recent contact wins independently of which actor left it

### Requirement: Tracks follow the snow
The renderer SHALL keep tracks fixed in world space while snow remains.

#### Scenario: Burial and thaw
- **WHEN** snowfall continues or the ground thaws
- **THEN** marks fade faster under falling snow and disappear on bare ground

#### Scenario: Delayed accumulation
- **WHEN** a bare patch acquires snow while nearby ground retains older tracks
- **THEN** the bare patch cannot reveal contacts made before it accumulated snow
