## ADDED Requirements

### Requirement: Native water query parity
The native water query path SHALL preserve the provider's ordered requests, asynchronous delivery and numerical results.

#### Scenario: Mixed query types
- **WHEN** centre-only, detailed and ambient queries share a submission
- **THEN** physical owners keep priority and the GPU receives the same positions, widths and minimum slices

#### Scenario: GPU result arrives
- **WHEN** a valid result completes
- **THEN** the layers, normals, slopes and consecutive-sample velocities match the script provider

#### Scenario: Obsolete completion
- **WHEN** a result has stale generation, non-increasing time, excessive age or inconsistent byte count
- **THEN** it cannot replace the current sample
