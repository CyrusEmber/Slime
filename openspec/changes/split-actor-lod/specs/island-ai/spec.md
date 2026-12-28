## ADDED Requirements

### Requirement: Independent presentation and simulation
The shared scheduler SHALL protect full near updates and allow eligible distant routines to pause independently of pose delivery.

#### Scenario: Quiet actor leaves view
- **WHEN** a quiet resident, patrolling guard or eligible animal is confirmed hidden beyond 64 m of both player and camera
- **THEN** the owner may skip routine movement while retaining wake checks and collision

#### Scenario: Interrupt or camera cut
- **WHEN** danger, a routine change, approach or uncertain visibility ends suspension
- **THEN** action resumes immediately without replay and nearby actors retain full poses and physics steps

#### Scenario: Flight outside view
- **WHEN** a dragon flies beyond the camera horizon and returns
- **THEN** flight time and landing continue and presentation resumes at the current route position
