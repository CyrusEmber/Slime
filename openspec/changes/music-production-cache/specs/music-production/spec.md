## ADDED Requirements

### Requirement: Inspect production storage
The tool SHALL list storage totals and declared dependencies, distinguishing missing inputs and unmanaged files without modifying production files.

#### Scenario: Missing base
- **WHEN** a required Water base is absent
- **THEN** the report identifies the missing file and the stage that supplies it

### Requirement: Incremental offline rendering
The tool SHALL reuse only verified stage outputs with unchanged inputs and recipes.

#### Scenario: Local mix edit
- **WHEN** only the finishing script changes
- **THEN** complete performances and the unchanged base can be reused

#### Scenario: Changed or corrupt performance
- **WHEN** a performance input changes or a cached output fails its digest check
- **THEN** the affected stage runs again before mixing

#### Scenario: Updated MuseSounds installation
- **WHEN** the sampler or the instrument pack used by a performance changes without a MuseScore update
- **THEN** the affected performance cannot reuse its old cache entry

### Requirement: Preserve production originals
The tool SHALL keep unverified renders separate from accepted recordings and preserve original file content during storage optimization.

#### Scenario: Unverified rebuild
- **WHEN** a rebuilt A28 file differs from its approved digest or a local destination conflicts
- **THEN** no restored files are published

#### Scenario: Interrupted restore
- **WHEN** copying a file fails before verification
- **THEN** no partial file is published and a retry can finish without removing existing originals

#### Scenario: Review variants
- **WHEN** two reviews share an A28 WAV but differ in MP3 encoding or source takes
- **THEN** both sets remain independently accessible and the same set can be saved again

#### Scenario: Historical storage
- **WHEN** historical takes are compressed
- **THEN** every original path remains readable with its original SHA-256
