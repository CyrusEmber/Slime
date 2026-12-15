## ADDED Requirements

### Requirement: Single camera cascade history

The island SHALL use the default camera settings with nine slices, a base resolution of 384 and a teleport threshold of 100 m. The viewer and all bodies SHALL share the same cascades. The material SHALL use the Crest surface defaults without additional highlight variance or rain attenuation.

#### Scenario: Separate the viewer and two active probes

- **WHEN** two contacts are far apart and the viewer changes position
- **THEN** both contacts query the same camera field and neither receives a private simulation
- **AND** the existing near and far measurements retain their original thresholds

#### Scenario: Change the wind

- **WHEN** the wind input changes
- **THEN** the next spectrum update receives the requested wind without an added smoothing filter

### Requirement: Shared optical waterline

The water surface, transparent gel, reflected scene and submerged view SHALL use a consistent moving boundary. The view SHALL retain distant wave detail without masking nearby contacts.

#### Scenario: Track a half-submerged slime through a crest
- **WHEN** the camera moves from above to below the surface as a wave passes the slime
- **THEN** the gel outline stays continuous wherever visible and the water tint applies only to the submerged path
- **AND** no duplicate boundary, dry-land refraction streak or residual underwater haze remains on exit

### Requirement: Readable submerged gel

The optical composition SHALL retain readable eyes, silhouette and visible carried items through transitions between air, gel and water, subject to physical occlusion and water clarity.

#### Scenario: Cross the same gel from both sides
- **WHEN** matched above-water and underwater views follow a transparent slime carrying a visible item through clear shallow water
- **THEN** eyes, outline and item remain continuous where unobstructed, with one waterline and no doubled refraction or sorting pop
