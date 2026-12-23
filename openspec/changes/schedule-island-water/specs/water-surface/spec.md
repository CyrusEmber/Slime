## ADDED Requirements

### Requirement: Island water responds to visibility and interaction demand

Island SHALL reduce redundant distant updates while keeping active contacts, query identities and the configured physical timestep.

#### Scenario: Hidden coast with a floating body
- **WHEN** the camera is inland but a floating object still samples the sea
- **THEN** passive remote bodies may use a local surface estimate between observations while near and active gameplay contacts keep full updates

#### Scenario: Sustained occlusion
- **WHEN** two consecutive fresh depth samples from the same view show no water at a stable 60 fps
- **THEN** the surface textures and waterline publish at 1 Hz while near or urgent contacts keep their original cadence
- **AND** an idle simulation submits at least once per four frames so reducing presentation frequency does not increase the catch-up batch
- **AND** the first visible observation restores immediate publication even if the water is distant

#### Scenario: Slow pan across distant water
- **WHEN** the camera moves between texture publications
- **THEN** the surface mesh origin, sampling coordinates, scale and LOD blend remain paired with the last published texture set
- **AND** physics continues to sample against the current view

#### Scenario: Distant buoyancy
- **WHEN** passive debris is far from both viewer and player
- **THEN** each scheduled passive body uses one central force and exactly one GPU position per refresh, with no normal offsets or hull queries
- **AND** the cached centre supports the body until the next refresh or the first detailed reply on approach
- **AND** closing distance, sudden motion and newly registered queries restore frequent observations

#### Scenario: Several passive bodies share one ocean
- **WHEN** floating debris enters the same sampling tier on different physics ticks
- **THEN** its next regular refresh shares one deadline and one existing ocean submission
- **AND** missing a render frame keeps that refresh pending until a submission
- **AND** gravity and collision response continue between observations

#### Scenario: Approach or camera cut
- **WHEN** the player approaches water or the view changes rapidly
- **THEN** the next submission restores full presentation before a stale field can be reused

### Requirement: Oblique swash remains smooth

Sand SHALL reconstruct the display history without changing the physics grid or drying time.

#### Scenario: A receding diagonal front
- **WHEN** the front moves through four sub-cell phases on three slopes
- **THEN** its half-cell second-difference RMS is at most 0.06 cells, its 10–90 percent width is at most three cells and its mean position error is at most 0.15 cells
