## ADDED Requirements
### Requirement: Directional impact camera
The survival camera SHALL respond to confirmed impacts according to their direction and magnitude without changing gameplay orientation.

#### Scenario: Oblique strike
- **WHEN** an impact arrives from the opposite horizontal direction
- **THEN** the horizontal image response is mirrored relative to the current view

#### Scenario: Head-on impact
- **WHEN** the strike runs along the viewing axis
- **THEN** an up or down response remains visible without changing the field of view

#### Scenario: Strong and repeated strikes
- **WHEN** the impact magnitude increases or hits overlap
- **THEN** the camera response grows up to a bounded maximum and settles to zero

#### Scenario: Travel or camera takeover
- **WHEN** the orbit resets or another camera takes over
- **THEN** the previous shake is cleared without changing the movement basis
