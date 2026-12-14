## ADDED Requirements

### Requirement: Deformed contact drives local lift

A partly immersed soft body SHALL sample the displaced surface along its changing wetted contour. Its current submerged geometry SHALL determine the distribution of lift and drag. The integrated response SHALL remain stable when sampling density changes.

#### Scenario: One side enters first
- **WHEN** a tilted slime enters calm water on one side
- **THEN** the submerged side receives lift before the opposite side wets
- **AND** the observed contact position agrees with the visible waterline

#### Scenario: Compress without translating
- **WHEN** a partly immersed body spreads and retracts with its centre held fixed
- **THEN** the wetted footprint and force distribution follow the deformation, positive displacement drives outward motion and withdrawal permits refill
- **AND** repeating with additional overlapping probes preserves net lift, moment and integrated displacement within declared tolerances

### Requirement: Relative motion drives both sides of contact

Body resistance and wave input SHALL follow actual motion relative to the water. The response SHALL count ambient flow once, preserve external wave motion and avoid self-propulsion from recently injected wake data.

#### Scenario: Drift and stop
- **WHEN** a floating body moves with a steady stream at its local velocity and then encounters an incoming wave
- **THEN** uniform drift alone generates no sustained bow wave and the incoming wave can still lift the body
- **AND** in still water a released body cannot gain sustained speed from its own old wake

#### Scenario: Reset contact history
- **WHEN** a body teleports, splits or changes form
- **THEN** new contact histories begin at the resulting geometry without a high-speed path between unrelated positions
- **AND** a water form can dive and resurface while a stone form sinks and can roll up the exit slope

### Requirement: Filter buoyancy by physical contact size

The provider SHALL select wave detail using the contact width of the object independently of camera distance. Rigid probes SHALL preserve orientation-dependent entry and torque.

#### Scenario: A fruit and a log share a wave train
- **WHEN** short waves pass a small fruit and a long log as the camera zooms
- **THEN** the fruit responds to small crests and the log follows the sampled slope along its length without camera-dependent jitter
- **AND** the log displaces a broader footprint and slows sooner on broadside entry than on end-first entry

### Requirement: Hydrostatic balance through full submersion

Buoyancy SHALL follow immersed volume and centre of buoyancy even when no skin intersects the surface. The sum and moment of local forces SHALL agree with the hydrostatic target in still water at unit gain. Drag and active dive forces SHALL be measured separately.

#### Scenario: Change shape at equal displaced volume
- **WHEN** two held shapes displace the same volume in still water but have different buoyancy centres
- **THEN** total lift matches water density times gravity times submerged volume within the declared tolerance for both shapes
- **AND** the moments about the same origin reflect the different buoyancy centres

#### Scenario: Pass below the surface and exit
- **WHEN** a fully submerged slime moves laterally, releases dive, rises and clears the surface
- **THEN** lift persists without a surface intersection, drag opposes relative travel and constant-volume translation adds no net liquid
- **AND** fully dry samples remove residual lift and water drag without suppressing a previously released wave

### Requirement: Loaded water response

The gameplay path SHALL account for carried mass and effective displacement once per item. A release or split SHALL transfer the appropriate mass and displaced volume without duplicating contact forces.

#### Scenario: Compare and release cargo
- **WHEN** the same body floats empty, with the wood fixture and with the stone fixture in still water
- **THEN** wood floats the carrier higher than stone or keeps it afloat while stone sinks it
- **AND** after underwater stone release the stone sinks independently and the carrier returns toward its empty equilibrium

#### Scenario: Split while floating
- **WHEN** a loaded body divides at the waterline
- **THEN** each resulting body has its own mass, volume and wet contact history
- **AND** the aggregate load ledger agrees with the transfer and no removed probe still contributes force

#### Scenario: Change form on the bed
- **WHEN** a submerged stone form returns to water form with no dive input in the existing lake fixture
- **THEN** support resumes from the new geometry and the body returns to its prescribed floating range without a false entry impact

### Requirement: Controlled motion in moving water

Gameplay resistance SHALL respond to relative motion through a stream without accelerating the body from its own emitted wake.

#### Scenario: Reverse in the same reach
- **WHEN** matched passes maintain equal ground speed upstream and downstream against the same current
- **THEN** upstream travel requires greater sustained horizontal effort and a released floating body drifts downstream
