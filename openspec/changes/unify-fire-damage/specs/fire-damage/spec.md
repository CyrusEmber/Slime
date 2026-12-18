## ADDED Requirements

### Requirement: Shared flame contact

Every active gameplay fire SHALL supply contact geometry and heat power through the same sampling rule. Each receiver SHALL use only the strongest touching external source per simulation step. Light, decorative particles and inactive sources SHALL supply no heat.

#### Scenario: Equivalent sources

- **WHEN** a vulnerable receiver separately touches a campfire, live spark, kiln, Fire body or burning actor at equal power and duration from the same initial state
- **THEN** each contact produces the same exposure and injury outcome even when the den fire is off for other sources

#### Scenario: Overlapping flames

- **WHEN** a receiver touches its own flame and two external flames simultaneously
- **THEN** only the stronger external flame supplies power and contact position, regardless of registration order

#### Scenario: Safe warmth

- **WHEN** a receiver stands in the glow outside contact or touches only an extinguished source
- **THEN** it gains no heat and cannot ignite from that source

### Requirement: Receiver-owned contact injury

Any fire-vulnerable receiver SHALL be able to take contact damage without oil or a family role. Primitive players, home companions and followers SHALL lose the configured contact volume per injury threshold crossed during contact. Fire form SHALL be immune. Other forms SHALL retain their existing responses.

#### Scenario: Dry receiver leaves fire

- **WHEN** a dry vulnerable receiver crosses the injury threshold and then breaks contact
- **THEN** it takes contact loss without igniting and cools without further loss while separated

#### Scenario: Independent receiver

- **WHEN** a vulnerable test object without digestion or family membership touches a new test flame
- **THEN** it receives contact injury through the shared rule without changes to existing emitters

#### Scenario: Fire form touches a companion

- **WHEN** a Fire player touches a vulnerable companion while standing in kiln fire
- **THEN** the player takes no fire damage and the companion receives heat scaled by Fire intensity when outside kiln contact

### Requirement: Finite burning and transfer

Exposed oil reaching its ignition threshold during live contact SHALL ignite once in preference to contact loss. Burning SHALL continue after separation and emit heat to others from the next simulation step. Active burns SHALL exclude extra contact loss, stacking and timer refresh.

#### Scenario: Carry fire away

- **WHEN** a burning companion leaves the campfire and touches another actor long enough to reach the applicable threshold
- **THEN** a dry vulnerable actor suffers injury while an exposed oily actor can ignite
- **AND** the original burn retains its remaining duration even if both actors burn

#### Scenario: End a burn

- **WHEN** fuel expires, a burning player successfully leaves Primitive or a direct Water whip or marble rescues a burning home companion
- **THEN** future burn ticks and emission from that burn cease, including the next scheduled tick after rescue
- **AND** mere submersion does not stop the burn
